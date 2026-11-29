/// Agent backup (module 1 of 2): the agent's own state, so it can be recovered
/// after a reinstall or a machine change.
///
/// Scope is deliberately narrow:
///  * included: conversations and chat timeline, memories, personality and
///    identity rows from the local brain (including the hub channel tables),
///    and a short allowlist of agent preferences (Hermes reconnect URL etc.);
///  * the agent action audit log (`agent_action_audit_entries`), so entries
///    made before a wipe come back with a restore. Unlike every other table,
///    restore merges it into the log on the device instead of replacing it
///    (see [AgentBackupService.auditTable]);
///  * never included: secrets (API keys, tokens, passwords), account rows,
///    business data and documents (file index/content cache), clipboard and
///    desktop action history, logs, and cloud-consent switches.
///
/// A backup is always encrypted (format version 2). The inner document is the
/// versioned manifest plus the payload with a SHA-256 checksum; it is sealed
/// with AES-256-GCM under a key derived from a user passphrase with Argon2id.
/// The file keeps only a small header in the clear (format version, KDF name
/// and parameters, salt, nonce), and that header is authenticated as AES-GCM
/// associated data, so changing any of it makes decryption fail. The
/// passphrase is never stored, logged or written to the file; a lost
/// passphrase makes the backup unrecoverable.
///
/// Files from format version 1 were plain JSON. New ones can no longer be
/// created; an old one can still be restored, but only when the caller says it
/// accepts restoring an unencrypted file ([AgentBackupService.restore]).
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:pistisai/brand/brand.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/hermes/transcript_import_floor.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Thrown when a snapshot cannot be created, validated or restored.
class AgentBackupException implements Exception {
  const AgentBackupException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Thrown when the passphrase does not open the backup, or when the file was
/// changed or damaged (AES-GCM cannot tell the two apart, by design).
class AgentBackupWrongPassphraseException extends AgentBackupException {
  const AgentBackupWrongPassphraseException()
      : super('Wrong passphrase, or the backup file was changed or damaged. '
            'Nothing was restored.');
}

/// Argon2id cost parameters stored in the backup header.
class AgentBackupKdfParams {
  const AgentBackupKdfParams({
    required this.memoryKiB,
    required this.iterations,
    required this.parallelism,
  });

  /// Memory in KiB.
  final int memoryKiB;
  final int iterations;
  final int parallelism;

  /// What new backups use. Tests inject smaller values.
  static const AgentBackupKdfParams production = AgentBackupKdfParams(
    memoryKiB: 65536,
    iterations: 3,
    parallelism: 2,
  );

  /// Upper bounds accepted when reading a header, so a crafted file cannot
  /// make the app allocate gigabytes or spin for minutes.
  bool get withinReadLimits =>
      memoryKiB >= 8 &&
      memoryKiB <= 256 * 1024 &&
      iterations >= 1 &&
      iterations <= 20 &&
      parallelism >= 1 &&
      parallelism <= 16;
}

/// Manifest summary shown to the person before they confirm a restore.
class AgentBackupManifest {
  const AgentBackupManifest({
    required this.manifestVersion,
    required this.createdAt,
    required this.tableRowCounts,
    required this.preferenceKeys,
    required this.payloadSha256,
    required this.dbSchemaVersion,
    this.encrypted = true,
  });

  /// False only for an old plain-JSON (format version 1) snapshot.
  final bool encrypted;

  final int manifestVersion;
  final DateTime createdAt;
  final Map<String, int> tableRowCounts;
  final List<String> preferenceKeys;
  final String payloadSha256;
  final int dbSchemaVersion;

  int get totalRows => tableRowCounts.values.fold(0, (a, b) => a + b);

  /// False for a backup made before the audit log was part of backups: it
  /// carries no audit history, and restoring it leaves the device's audit log
  /// as it is.
  bool get includesAuditHistory =>
      tableRowCounts.containsKey(AgentBackupService.auditTable);
}

/// Last backup attempt, shown in Settings.
class AgentBackupStatus {
  const AgentBackupStatus({this.lastSuccessAt, this.lastResult});

  /// Time of the last backup that was actually written, if any.
  final DateTime? lastSuccessAt;

  /// `ok`, or `failed: <reason>`; null when no backup was ever attempted.
  final String? lastResult;

  bool get lastFailed => lastResult != null && lastResult != 'ok';
}

/// Parts of the running app that hold agent state in memory. Used in
/// [AgentBackupRefreshResult] so the UI can name what was not refreshed.
class AgentBackupParts {
  const AgentBackupParts._();

  /// Conversations, channels and the chat timeline.
  static const String chat = 'chat';

  /// Name, traits and evolution stage.
  static const String personality = 'personality';

  /// Light / dark / system theme.
  static const String theme = 'theme';

  /// Hermes URL, enabled flag and active backend.
  static const String runtime = 'runtime';
}

/// One in-memory part to reload after a restore. [run] reads the restored
/// state through the part's own load path and throws when that fails.
class AgentBackupReloadStep {
  const AgentBackupReloadStep(this.part, this.run);

  final String part;
  final Future<void> Function() run;
}

/// What a restore changed in the running app.
class AgentBackupRefreshResult {
  const AgentBackupRefreshResult({
    this.reloaded = const [],
    this.failed = const {},
  });

  /// Parts that were reloaded and now show the restored state.
  final List<String> reloaded;

  /// Parts whose reload threw, with the error text. The restored data is in
  /// the database; these parts show the previous state until a restart.
  final Map<String, String> failed;

  /// True only when every part is showing the restored state.
  bool get complete => failed.isEmpty;
}

class AgentBackupService {
  AgentBackupService({
    required LocalBrain brain,
    List<AgentBackupReloadStep> reloadSteps = const [],
    Future<void> Function()? beforeRestore,
    void Function()? onRestoreFailed,
    AgentBackupKdfParams kdfParams = AgentBackupKdfParams.production,
  })  : _kdfParams = kdfParams,
        _brain = brain,
        _reloadSteps = reloadSteps,
        _beforeRestore = beforeRestore,
        _onRestoreFailed = onRestoreFailed;

  /// Called before restore writes anything, so running services can stop
  /// writing their own copy of the state (chat saves).
  final Future<void> Function()? _beforeRestore;

  /// Called when restore throws after [_beforeRestore] ran.
  final void Function()? _onRestoreFailed;

  final LocalBrain _brain;
  final List<AgentBackupReloadStep> _reloadSteps;
  final AgentBackupKdfParams _kdfParams;

  static const String format = 'pistisai-agent-backup';

  /// Version of the inner manifest (unchanged since v1).
  static const int manifestVersion = 1;

  /// Version of the file. 1 was plain JSON (read-only now); 2 is encrypted.
  static const int fileFormatVersion = 2;
  static const int minPassphraseLength = 12;
  static const String _kdfName = 'argon2id';
  static const String _cipherName = 'aes-256-gcm';
  static const int _saltLength = 16;
  static const int _nonceLength = 12;
  static const String fileExtension = '.json';

  static const String _lastSuccessKey = 'agent_backup_last_success_at';
  static const String _lastResultKey = 'agent_backup_last_result';

  /// The agent action audit log. Every other backed-up table is replaced on
  /// restore; this one is merged: rows already on the device are kept (the
  /// record a wipe writes after deleting everything is not in the backup, and
  /// it must survive), and a backup row is added only when no identical row
  /// is there yet. Identity is the row content (time, action, data touched,
  /// authorization, outcome, agent, approver, details) and not the integer
  /// id, because ids are local counters: the same id on another device or
  /// after a reinstall can name a different entry. Restoring the same backup
  /// twice therefore adds nothing the second time. Backup rows get fresh ids.
  static const String auditTable = 'agent_action_audit_entries';

  /// Local brain tables that hold the agent's own state.
  static const List<String> agentTables = <String>[
    'conversations',
    'messages',
    'main_chat_timeline_records',
    'conversation_memories',
    'conversation_depth_metrics',
    'avatar_profiles',
    'avatar_memory_entries',
    'avatar_personality_profiles',
    'evolution_history_table',
    'achievements',
    'agent_identities',
    'agent_thoughts',
    'conscience_decisions',
    // Client-visible audit journal. Restored by merge, not replace.
    // Client-visible audit journal. Restored by merge, not replace.
    auditTable,
    // Hub channel tables (conversation channels, created with raw SQL).
    'hub_channels',
    'hub_channel_messages',
    'hub_store_flags',
  ];

  /// Preferences that describe the agent and how to reconnect it. Cloud
  /// consent, telemetry, proxy and window settings are intentionally absent,
  /// and so is every key that holds a secret.
  static const List<String> agentPreferenceKeys = <String>[
    'settings_language',
    'settings_pro_mode',
    'settings_active_backend',
    'settings_support_provider',
    'settings_hermes_enabled',
    'settings_hermes_url',
    'settings_gateway_url',
    'settings_gateway_auto_restart',
    'settings_max_conversation_history',
    'theme_mode',
    // Deleted history must not come back: the wipe time travels with the
    // snapshot and restore never lowers the floor already set on this device.
    TranscriptImportFloorStore.preferenceKey,
  ];

  /// Preference values that are URLs; dropped when they could carry a secret.
  static const Set<String> _urlPreferenceKeys = <String>{
    'settings_hermes_url',
    'settings_gateway_url',
  };

  // ---------------------------------------------------------------- status

  Future<AgentBackupStatus> readStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_lastSuccessKey);
    return AgentBackupStatus(
      lastSuccessAt: raw == null ? null : DateTime.tryParse(raw),
      lastResult: prefs.getString(_lastResultKey),
    );
  }

  /// Call after the snapshot file was actually written.
  Future<void> markBackupSaved() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastSuccessKey, DateTime.now().toIso8601String());
    await prefs.setString(_lastResultKey, 'ok');
  }

  /// Call when creating or writing the snapshot failed.
  Future<void> markBackupFailed(Object error) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastResultKey, 'failed: $error');
  }

  // ---------------------------------------------------------------- backup

  String generateFilename() {
    final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    return '${Brand.current.artifactPrefix}-agent-backup-$timestamp'
        '$fileExtension';
  }

  /// Build the encrypted backup file content. Does not touch the status; the
  /// caller reports [markBackupSaved] once the file is on disk. There is no
  /// way to create an unencrypted backup.
  Future<String> createSnapshot({required String passphrase}) async {
    if (passphrase.length < minPassphraseLength) {
      throw const AgentBackupException(
          'The passphrase must be at least $minPassphraseLength characters.');
    }
    final inner = await _buildInnerDocument();
    return _seal(inner, passphrase);
  }

  /// The inner document: manifest, payload and checksum (the same layout
  /// format version 1 wrote as the whole file).
  Future<String> _buildInnerDocument() async {
    await _brain.ensureHubChannelTables();
    final tables = <String, List<Map<String, dynamic>>>{};
    for (final name in agentTables) {
      final rows = await _brain.customSelect('SELECT * FROM "$name"').get();
      tables[name] = [
        for (final row in rows)
          {for (final e in row.data.entries) e.key: _encodeValue(e.value)},
      ];
    }

    final prefs = await SharedPreferences.getInstance();
    final preferences = <String, Object?>{};
    for (final key in agentPreferenceKeys) {
      final value = prefs.get(key);
      if (value == null) continue;
      if (_urlPreferenceKeys.contains(key) &&
          (value is! String || !_isSafeUrl(value))) {
        continue;
      }
      preferences[key] = value;
    }

    final payloadJson = jsonEncode(<String, Object?>{
      'tables': tables,
      'preferences': preferences,
    });
    final manifest = <String, Object?>{
      'manifestVersion': manifestVersion,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'dbSchemaVersion': _brain.schemaVersion,
      'tableRowCounts': {
        for (final e in tables.entries) e.key: e.value.length,
      },
      'preferenceKeys': preferences.keys.toList()..sort(),
      'payloadSha256': _sha256(payloadJson),
    };
    return jsonEncode(<String, Object?>{
      'format': format,
      'manifest': manifest,
      'payload': payloadJson,
    });
  }

  // ------------------------------------------------------------ encryption

  static final Random _random = Random.secure();

  static Uint8List _randomBytes(int n) =>
      Uint8List.fromList(List<int>.generate(n, (_) => _random.nextInt(256)));

  /// The header bytes bound to the ciphertext as AES-GCM associated data.
  /// Built from the parsed values, never from the raw file text.
  static List<int> _associatedData(
    int version,
    String kdf,
    AgentBackupKdfParams params,
    String saltB64,
    String cipher,
    String nonceB64,
  ) =>
      utf8.encode('$format|v$version|$kdf|m=${params.memoryKiB}'
          '|t=${params.iterations}|p=${params.parallelism}|salt=$saltB64'
          '|$cipher|nonce=$nonceB64');

  static Future<SecretKey> _deriveKey(
    String passphrase,
    AgentBackupKdfParams params,
    List<int> salt,
  ) {
    final kdf = Argon2id(
      memory: params.memoryKiB,
      parallelism: params.parallelism,
      iterations: params.iterations,
      hashLength: 32,
    );
    return kdf.deriveKeyFromPassword(password: passphrase, nonce: salt);
  }

  Future<String> _seal(String inner, String passphrase) async {
    final salt = _randomBytes(_saltLength);
    final nonce = _randomBytes(_nonceLength);
    final key = await _deriveKey(passphrase, _kdfParams, salt);
    final saltB64 = base64Encode(salt);
    final nonceB64 = base64Encode(nonce);
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(inner),
      secretKey: key,
      nonce: nonce,
      aad: _associatedData(fileFormatVersion, _kdfName, _kdfParams, saltB64,
          _cipherName, nonceB64),
    );
    return const JsonEncoder.withIndent('  ').convert(<String, Object?>{
      'format': format,
      'formatVersion': fileFormatVersion,
      'encrypted': true,
      'kdf': {
        'name': _kdfName,
        'memoryKiB': _kdfParams.memoryKiB,
        'iterations': _kdfParams.iterations,
        'parallelism': _kdfParams.parallelism,
        'salt': saltB64,
      },
      'cipher': {'name': _cipherName, 'nonce': nonceB64},
      'ciphertext': base64Encode([...box.cipherText, ...box.mac.bytes]),
    });
  }

  Future<String> _unseal(Map<dynamic, dynamic> file, String passphrase) async {
    final kdf = file['kdf'];
    final cipher = file['cipher'];
    final ct = file['ciphertext'];
    if (kdf is! Map || cipher is! Map || ct is! String) {
      throw const AgentBackupException('Not a valid agent backup file.');
    }
    final memory = kdf['memoryKiB'];
    final iterations = kdf['iterations'];
    final parallelism = kdf['parallelism'];
    final saltB64 = kdf['salt'];
    final nonceB64 = cipher['nonce'];
    if (kdf['name'] != _kdfName ||
        cipher['name'] != _cipherName ||
        memory is! int ||
        iterations is! int ||
        parallelism is! int ||
        saltB64 is! String ||
        nonceB64 is! String) {
      throw const AgentBackupException(
          'This backup uses an unsupported encryption format.');
    }
    final params = AgentBackupKdfParams(
      memoryKiB: memory,
      iterations: iterations,
      parallelism: parallelism,
    );
    final Uint8List salt;
    final Uint8List nonce;
    final Uint8List bytes;
    try {
      salt = base64Decode(saltB64);
      nonce = base64Decode(nonceB64);
      bytes = base64Decode(ct);
    } catch (_) {
      throw const AgentBackupException('Not a valid agent backup file.');
    }
    if (!params.withinReadLimits ||
        salt.length != _saltLength ||
        nonce.length != _nonceLength ||
        bytes.length < 16) {
      throw const AgentBackupException('Not a valid agent backup file.');
    }
    final key = await _deriveKey(passphrase, params, salt);
    try {
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(
          bytes.sublist(0, bytes.length - 16),
          nonce: nonce,
          mac: Mac(bytes.sublist(bytes.length - 16)),
        ),
        secretKey: key,
        aad: _associatedData(fileFormatVersion, _kdfName, params, saltB64,
            _cipherName, nonceB64),
      );
      return utf8.decode(clear);
    } on SecretBoxAuthenticationError {
      throw const AgentBackupWrongPassphraseException();
    } on FormatException {
      throw const AgentBackupWrongPassphraseException();
    }
  }

  // --------------------------------------------------------------- restore

  /// True when [content] is an old plain-JSON (format version 1) snapshot.
  /// Such a file holds readable conversations; see [restore].
  static bool isLegacyPlain(String content) {
    final decoded = _tryDecode(content);
    return decoded != null &&
        decoded['format'] == format &&
        decoded['formatVersion'] == null &&
        decoded['payload'] is String;
  }

  /// True when [content] is an encrypted (format version 2) backup.
  static bool isEncrypted(String content) {
    final decoded = _tryDecode(content);
    return decoded != null &&
        decoded['format'] == format &&
        decoded['formatVersion'] == fileFormatVersion &&
        decoded['encrypted'] == true;
  }

  static Map<dynamic, dynamic>? _tryDecode(String content) {
    try {
      final d = jsonDecode(content);
      return d is Map ? d : null;
    } catch (_) {
      return null;
    }
  }

  /// Decrypt and validate a backup (format, version, checksum, allowlists)
  /// and return it, ready for [restoreOpened]. Writes nothing. Throws
  /// [AgentBackupWrongPassphraseException] for a wrong passphrase or a changed
  /// file, [AgentBackupException] for anything else that is wrong.
  ///
  /// A legacy plain snapshot needs no passphrase; check
  /// [AgentBackupManifest.encrypted] and warn before restoring it.
  Future<AgentBackupOpened> open(String content, {String? passphrase}) async {
    final decoded = _tryDecode(content);
    if (decoded == null || decoded['format'] != format) {
      throw const AgentBackupException('Not a valid agent backup file.');
    }
    final fileVersion = decoded['formatVersion'];
    if (fileVersion == null) {
      return AgentBackupOpened._(_parse(content, encrypted: false));
    }
    if (fileVersion is! int || fileVersion > fileFormatVersion) {
      throw const AgentBackupException(
          'This backup was made by a newer version of the app.');
    }
    if (fileVersion != fileFormatVersion || decoded['encrypted'] != true) {
      throw const AgentBackupException('Not a valid agent backup file.');
    }
    if (passphrase == null || passphrase.isEmpty) {
      throw const AgentBackupException('This backup needs its passphrase.');
    }
    final inner = await _unseal(decoded, passphrase);
    return AgentBackupOpened._(_parse(inner, encrypted: true));
  }

  /// [open] and return only the manifest.
  Future<AgentBackupManifest> inspect(String content,
          {String? passphrase}) async =>
      (await open(content, passphrase: passphrase)).manifest;

  /// Replace the local agent state with the backup. Restoring overwrites
  /// existing conversations, memories and agent preferences, so [confirmed]
  /// must be true: the caller sets it only after a person approved.
  ///
  /// An old unencrypted snapshot is restored only when
  /// [acceptUnencrypted] is true (the person was warned that the file is
  /// readable by anyone); users keep the data they saved with v1 rather than
  /// losing it. Nothing is written when the passphrase is wrong.
  Future<AgentBackupManifest> restore(
    String content, {
    String? passphrase,
    required bool confirmed,
    bool acceptUnencrypted = false,
  }) async {
    if (!confirmed) {
      throw const AgentBackupException('Restore was not confirmed.');
    }
    return restoreOpened(
      await open(content, passphrase: passphrase),
      confirmed: confirmed,
      acceptUnencrypted: acceptUnencrypted,
    );
  }

  /// Restore a backup already returned by [open], without a second key
  /// derivation.
  Future<AgentBackupManifest> restoreOpened(
    AgentBackupOpened opened, {
    required bool confirmed,
    bool acceptUnencrypted = false,
  }) async {
    if (!confirmed) {
      throw const AgentBackupException('Restore was not confirmed.');
    }
    if (!opened.manifest.encrypted && !acceptUnencrypted) {
      throw const AgentBackupException(
          'This backup is not encrypted. Restoring it needs explicit '
          'approval.');
    }
    await _beforeRestore?.call();
    try {
      return await _restoreParsed(opened._parsed);
    } catch (_) {
      _onRestoreFailed?.call();
      rethrow;
    }
  }

  Future<AgentBackupManifest> _restoreParsed(_ParsedSnapshot parsed) async {
    await _brain.ensureHubChannelTables();

    final columnsByTable = <String, Set<String>>{};
    for (final name in agentTables) {
      final info =
          await _brain.customSelect('PRAGMA table_info("$name")').get();
      columnsByTable[name] = {for (final r in info) r.read<String>('name')};
    }

    // Same foreign-key handling as the local data wipe: the app runs with
    // foreign keys off, so restore the previous setting afterwards.
    final fkRows = await _brain.customSelect('PRAGMA foreign_keys').get();
    final hadForeignKeys =
        fkRows.isNotEmpty && fkRows.first.data.values.first == 1;
    await _brain.customStatement('PRAGMA foreign_keys = OFF');
    try {
      await _brain.transaction(() async {
        for (final name in agentTables) {
          final columns = columnsByTable[name]!;
          if (name == auditTable) {
            await _mergeAuditRows(parsed.tables[name], columns);
            continue;
          }
          await _brain.customStatement('DELETE FROM "$name"');
          for (final row in parsed.tables[name] ?? const []) {
            final usable = [
              for (final e in row.entries)
                if (columns.contains(e.key)) e.key,
            ];
            if (usable.isEmpty) continue;
            await _brain.customStatement(
              'INSERT INTO "$name" (${usable.map((c) => '"$c"').join(', ')}) '
              'VALUES (${List.filled(usable.length, '?').join(', ')})',
              [for (final c in usable) _decodeValue(row[c])],
            );
          }
        }
      });
    } finally {
      if (hadForeignKeys) {
        await _brain.customStatement('PRAGMA foreign_keys = ON');
      }
    }

    final prefs = await SharedPreferences.getInstance();
    for (final key in agentPreferenceKeys) {
      final value = parsed.preferences[key];
      if (key == TranscriptImportFloorStore.preferenceKey) {
        final incoming = value is String ? DateTime.tryParse(value) : null;
        final current = await TranscriptImportFloorStore.read();
        if (incoming != null && (current == null || incoming.isAfter(current))) {
          await TranscriptImportFloorStore.write(incoming);
        }
        continue;
      }
      if (value == null) {
        await prefs.remove(key);
      } else if (value is bool) {
        await prefs.setBool(key, value);
      } else if (value is int) {
        await prefs.setInt(key, value);
      } else if (value is double) {
        await prefs.setDouble(key, value);
      } else if (value is String) {
        await prefs.setString(key, value);
      }
    }
    return parsed.manifest;
  }

  /// Add the backup's audit rows that the device does not have yet. Runs
  /// inside the restore transaction. A backup without the table (older file)
  /// changes nothing.
  Future<void> _mergeAuditRows(
    List<Map<String, dynamic>>? backupRows,
    Set<String> columns,
  ) async {
    if (backupRows == null || backupRows.isEmpty) return;
    final contentColumns = (columns.toList()..remove('id'))..sort();
    String keyOf(Object? Function(String column) valueOf) =>
        jsonEncode([for (final c in contentColumns) valueOf(c)]);

    // Count identical rows already here, so that two genuinely identical
    // entries in the backup are not collapsed into one, and an entry that is
    // already on the device is not added again.
    final present = <String, int>{};
    final existing =
        await _brain.customSelect('SELECT * FROM "$auditTable"').get();
    for (final row in existing) {
      final key = keyOf((c) => _encodeValue(row.data[c]));
      present[key] = (present[key] ?? 0) + 1;
    }
    for (final row in backupRows) {
      final key = keyOf((c) => row[c]);
      final left = present[key] ?? 0;
      if (left > 0) {
        present[key] = left - 1;
        continue;
      }
      final usable = [
        for (final c in contentColumns)
          if (row.containsKey(c)) c,
      ];
      if (usable.isEmpty) continue;
      await _brain.customStatement(
        'INSERT INTO "$auditTable" (${usable.map((c) => '"$c"').join(', ')}) '
        'VALUES (${List.filled(usable.length, '?').join(', ')})',
        [for (final c in usable) _decodeValue(row[c])],
      );
    }
  }

  /// Reload the running app's in-memory state from what [restore] just wrote,
  /// one step at a time in the order the steps were given. A step that throws
  /// is reported in [AgentBackupRefreshResult.failed] and the next step still
  /// runs; nothing is reported as reloaded unless its step finished.
  Future<AgentBackupRefreshResult> refreshRunningApp() async {
    final reloaded = <String>[];
    final failed = <String, String>{};
    for (final step in _reloadSteps) {
      try {
        await step.run();
        reloaded.add(step.part);
      } catch (e) {
        failed[step.part] = '$e';
      }
    }
    return AgentBackupRefreshResult(reloaded: reloaded, failed: failed);
  }

  // --------------------------------------------------------------- helpers

  _ParsedSnapshot _parse(String content, {required bool encrypted}) {
    final Object? decoded;
    try {
      decoded = jsonDecode(content);
    } catch (_) {
      throw const AgentBackupException('Not a valid agent backup file.');
    }
    if (decoded is! Map || decoded['format'] != format) {
      throw const AgentBackupException('Not a valid agent backup file.');
    }
    final m = decoded['manifest'];
    final payload = decoded['payload'];
    if (m is! Map || payload is! String) {
      throw const AgentBackupException('Backup manifest is missing.');
    }
    final version = m['manifestVersion'];
    final dbVersion = m['dbSchemaVersion'];
    if (version is! int ||
        version > manifestVersion ||
        dbVersion is! int ||
        dbVersion > _brain.schemaVersion) {
      throw const AgentBackupException(
          'This backup was made by a newer version of the app.');
    }
    final expected = m['payloadSha256'];
    if (expected is! String || expected != _sha256(payload)) {
      throw const AgentBackupException(
          'Backup checksum does not match: the file is damaged or was edited.');
    }

    final Object? body;
    try {
      body = jsonDecode(payload);
    } catch (_) {
      throw const AgentBackupException('Backup payload is unreadable.');
    }
    if (body is! Map || body['tables'] is! Map || body['preferences'] is! Map) {
      throw const AgentBackupException('Backup payload is unreadable.');
    }

    final tables = <String, List<Map<String, dynamic>>>{};
    for (final e in (body['tables'] as Map).entries) {
      final name = '${e.key}';
      if (!agentTables.contains(name) || e.value is! List) {
        throw AgentBackupException('Backup contains unexpected data: $name.');
      }
      tables[name] = [
        for (final r in e.value as List) Map<String, dynamic>.from(r as Map),
      ];
    }
    final preferences = <String, Object?>{};
    for (final e in (body['preferences'] as Map).entries) {
      final key = '${e.key}';
      if (!agentPreferenceKeys.contains(key)) {
        throw AgentBackupException('Backup contains unexpected data: $key.');
      }
      final value = e.value;
      if (_urlPreferenceKeys.contains(key) &&
          (value is! String || !_isSafeUrl(value))) {
        continue;
      }
      preferences[key] = value;
    }

    return _ParsedSnapshot(
      manifest: AgentBackupManifest(
        manifestVersion: version,
        createdAt: DateTime.tryParse('${m['createdAt']}') ?? DateTime.now(),
        tableRowCounts: {
          for (final e in tables.entries) e.key: e.value.length,
        },
        preferenceKeys: preferences.keys.toList()..sort(),
        payloadSha256: expected,
        dbSchemaVersion: dbVersion,
        encrypted: encrypted,
      ),
      tables: tables,
      preferences: preferences,
    );
  }

  static String _sha256(String text) =>
      sha256.convert(utf8.encode(text)).toString();

  /// A reconnect URL is kept only when it carries no credentials.
  static bool _isSafeUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.hasScheme &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment;
  }

  static Object? _encodeValue(Object? v) =>
      v is Uint8List ? {r'$b64': base64Encode(v)} : v;

  static Object? _decodeValue(Object? v) {
    if (v is Map && v[r'$b64'] is String) {
      return base64Decode(v[r'$b64'] as String);
    }
    return v;
  }
}

/// A decrypted, validated backup that has not been restored yet.
class AgentBackupOpened {
  AgentBackupOpened._(this._parsed);
  final _ParsedSnapshot _parsed;

  AgentBackupManifest get manifest => _parsed.manifest;
}

class _ParsedSnapshot {
  _ParsedSnapshot({
    required this.manifest,
    required this.tables,
    required this.preferences,
  });
  final AgentBackupManifest manifest;
  final Map<String, List<Map<String, dynamic>>> tables;
  final Map<String, Object?> preferences;
}
