/// Agent backup (module 1 of 2): the agent's own state, so it can be recovered
/// after a reinstall or a machine change.
///
/// Scope is deliberately narrow:
///  * included: conversations and chat timeline, memories, personality and
///    identity rows from the local brain (including the hub channel tables),
///    and a short allowlist of agent preferences (Hermes reconnect URL etc.);
///  * never included: secrets (API keys, tokens, passwords), account rows,
///    business data and documents (file index/content cache), clipboard and
///    action history, logs, and cloud-consent switches.
///
/// The snapshot is one JSON file with a versioned manifest and a SHA-256
/// checksum of the payload. It is NOT encrypted in v1 (the existing local data
/// export is plain JSON too); the UI and docs say so.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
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

/// Manifest summary shown to the person before they confirm a restore.
class AgentBackupManifest {
  const AgentBackupManifest({
    required this.manifestVersion,
    required this.createdAt,
    required this.tableRowCounts,
    required this.preferenceKeys,
    required this.payloadSha256,
    required this.dbSchemaVersion,
  });

  final int manifestVersion;
  final DateTime createdAt;
  final Map<String, int> tableRowCounts;
  final List<String> preferenceKeys;
  final String payloadSha256;
  final int dbSchemaVersion;

  int get totalRows => tableRowCounts.values.fold(0, (a, b) => a + b);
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
  })  : _brain = brain,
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

  static const String format = 'pistisai-agent-backup';
  static const int manifestVersion = 1;
  static const String fileExtension = '.json';

  static const String _lastSuccessKey = 'agent_backup_last_success_at';
  static const String _lastResultKey = 'agent_backup_last_result';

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

  /// Build the snapshot file content. Does not touch the status; the caller
  /// reports [markBackupSaved] once the file is on disk.
  Future<String> createSnapshot() async {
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
    return const JsonEncoder.withIndent('  ').convert(<String, Object?>{
      'format': format,
      'manifest': manifest,
      'payload': payloadJson,
    });
  }

  // --------------------------------------------------------------- restore

  /// Validate a snapshot (format, version, checksum, allowlists) and return
  /// its manifest. Throws [AgentBackupException] when anything is wrong.
  AgentBackupManifest inspect(String content) => _parse(content).manifest;

  /// Replace the local agent state with the snapshot. Restoring overwrites
  /// existing conversations, memories and agent preferences, so [confirmed]
  /// must be true: the caller sets it only after a person approved.
  Future<AgentBackupManifest> restore(
    String content, {
    required bool confirmed,
  }) async {
    if (!confirmed) {
      throw const AgentBackupException('Restore was not confirmed.');
    }
    final parsed = _parse(content);
    await _beforeRestore?.call();
    try {
      return await _restoreParsed(parsed);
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
          await _brain.customStatement('DELETE FROM "$name"');
          final columns = columnsByTable[name]!;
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

  _ParsedSnapshot _parse(String content) {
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
