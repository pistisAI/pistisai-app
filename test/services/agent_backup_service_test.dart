import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/agent_backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kTestKdf =
    AgentBackupKdfParams(memoryKiB: 8, iterations: 1, parallelism: 1);
const kTestPass = 'correct horse battery';

Future<LocalBrain> _newBrain() async {
  final brain = LocalBrain.withExecutor(NativeDatabase.memory());
  await brain.customSelect('SELECT 1').get();
  await brain.ensureHubChannelTables();
  return brain;
}

AgentBackupService _service(LocalBrain brain) =>
    AgentBackupService(kdfParams: kTestKdf, brain: brain);

bool _containsBytes(List<int> haystack, List<int> needle) {
  for (var i = 0; i + needle.length <= haystack.length; i++) {
    var ok = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        ok = false;
        break;
      }
    }
    if (ok) return true;
  }
  return false;
}

Future<int> _count(LocalBrain brain, String table) async {
  final row = await brain
      .customSelect('SELECT COUNT(*) AS c FROM "$table"')
      .getSingle();
  return row.read<int>('c');
}

void main() {
  late LocalBrain source;
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'settings_hermes_enabled': true,
      'settings_hermes_url': 'http://127.0.0.1:8642',
      'settings_language': 'fr',
      // Secrets and consent switches that must never be written.
      'settings_hermes_api_key': 'SECRET-API-KEY-123',
      'settings_remote_hub_token': 'SECRET-HUB-TOKEN-456',
      'settings_cloud_services_enabled': true,
    });
    source = await _newBrain();
    tempDir = await Directory.systemTemp.createTemp('agent_backup_test_');

    await source.into(source.users).insert(UsersCompanion.insert(
          id: 'user-1',
          email: const Value('person@example.com'),
        ));
    await source.into(source.conversations).insert(
          ConversationsCompanion.insert(
            id: 'conv-1',
            userId: 'user-1',
            title: 'Plan the week',
            model: 'hermes',
          ),
        );
    await source.into(source.messages).insert(MessagesCompanion.insert(
          conversationId: 'conv-1',
          role: 'user',
          content: 'remember that I prefer short answers',
        ));
    await source.customStatement(
      'INSERT INTO hub_channels (id, kind, title, created_at, updated_at) '
      "VALUES ('chan-1', 'main', 'Hub chat', '2026-11-01', '2026-11-02')",
    );
    await source.customStatement(
      'INSERT INTO hub_channel_messages '
      '(channel_id, position, message_id, payload_json) '
      "VALUES ('chan-1', 0, 'm1', '{\"text\":\"hello hub\"}')",
    );
    // Not agent state: must stay out of the snapshot.
    await source.into(source.llmProviders).insert(
          LlmProvidersCompanion.insert(
            id: 'prov-1',
            name: 'Provider',
            type: 'openai_compatible',
            url: 'http://localhost:1234',
            config:
                const Value('{"headers":{"Authorization":"Bearer LEAKED"}}'),
          ),
        );
    await source.into(source.fileIndex).insert(FileIndexCompanion.insert(
          path: '/docs/business-plan.pdf',
          filename: 'business-plan.pdf',
        ));
  });

  tearDown(() async {
    await source.close();
    await tempDir.delete(recursive: true);
  });

  test('round trip: snapshot file restores agent state on a fresh install',
      () async {
    final snapshot =
        await AgentBackupService(kdfParams: kTestKdf, brain: source)
            .createSnapshot(passphrase: kTestPass);
    final file = File('${tempDir.path}/agent-backup.json');
    await file.writeAsString(snapshot);

    // New machine: empty brain, no preferences.
    SharedPreferences.setMockInitialValues({});
    final target = await _newBrain();
    addTearDown(target.close);
    final service = AgentBackupService(kdfParams: kTestKdf, brain: target);

    final manifest =
        await service.inspect(await file.readAsString(), passphrase: kTestPass);
    expect(manifest.tableRowCounts['conversations'], 1);
    expect(manifest.tableRowCounts['hub_channel_messages'], 1);

    await service.restore(await file.readAsString(),
        passphrase: kTestPass, confirmed: true);

    final conv = await target.select(target.conversations).get();
    expect(conv.single.title, 'Plan the week');
    final msgs = await target.select(target.messages).get();
    expect(msgs.single.content, 'remember that I prefer short answers');
    expect(await _count(target, 'hub_channels'), 1);
    final hubMsg = await target
        .customSelect('SELECT payload_json FROM hub_channel_messages')
        .getSingle();
    expect(hubMsg.read<String>('payload_json'), contains('hello hub'));

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('settings_hermes_url'), 'http://127.0.0.1:8642');
    expect(prefs.getBool('settings_hermes_enabled'), isTrue);
    expect(prefs.getString('settings_language'), 'fr');
    expect(prefs.getString('settings_hermes_api_key'), isNull);
    expect(prefs.getBool('settings_cloud_services_enabled'), isNull);
  });

  test('restore replaces existing agent state', () async {
    final snapshot =
        await AgentBackupService(kdfParams: kTestKdf, brain: source)
            .createSnapshot(passphrase: kTestPass);
    final target = await _newBrain();
    addTearDown(target.close);
    await target.into(target.conversations).insert(
          ConversationsCompanion.insert(
            id: 'old',
            userId: 'user-x',
            title: 'Old chat',
            model: 'm',
          ),
        );

    await AgentBackupService(kdfParams: kTestKdf, brain: target)
        .restore(snapshot, passphrase: kTestPass, confirmed: true);

    final ids =
        (await target.select(target.conversations).get()).map((c) => c.id);
    expect(ids, ['conv-1']);
  });

  test('secrets, accounts and business data are not in the snapshot', () async {
    final snapshot =
        await _service(source).createSnapshot(passphrase: kTestPass);
    expect(AgentBackupService.isEncrypted(snapshot), isTrue);

    // The file is encrypted, so check what restoring it brings back.
    SharedPreferences.setMockInitialValues({});
    final target = await _newBrain();
    addTearDown(target.close);
    final service = _service(target);
    final manifest = await service.inspect(snapshot, passphrase: kTestPass);
    for (final table in [
      'users',
      'llm_providers',
      'file_index',
      'file_content_cache',
    ]) {
      expect(manifest.tableRowCounts.containsKey(table), isFalse);
    }
    await service.restore(snapshot, passphrase: kTestPass, confirmed: true);
    expect(await _count(target, 'users'), 0);
    expect(await _count(target, 'llm_providers'), 0);
    expect(await _count(target, 'file_index'), 0);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('settings_hermes_api_key'), isNull);
    expect(prefs.getString('settings_remote_hub_token'), isNull);
    expect(prefs.getBool('settings_cloud_services_enabled'), isNull);
  });

  test('reconnect URL carrying credentials is dropped', () async {
    SharedPreferences.setMockInitialValues({
      'settings_hermes_url': 'http://user:hunter2@127.0.0.1:8642',
    });
    final snapshot =
        await _service(source).createSnapshot(passphrase: kTestPass);
    final manifest =
        await _service(source).inspect(snapshot, passphrase: kTestPass);
    expect(manifest.preferenceKeys, isNot(contains('settings_hermes_url')));
  });

  group('encryption', () {
    test('file holds no plaintext conversation, memory or preference text',
        () async {
      final snapshot =
          await _service(source).createSnapshot(passphrase: kTestPass);
      final bytes = utf8.encode(snapshot);
      for (final needle in [
        'Plan the week',
        'remember that I prefer short answers',
        'hello hub',
        'conv-1',
        'conversations',
        'settings_hermes_url',
        '127.0.0.1',
        'payloadSha256',
        'tableRowCounts',
        kTestPass,
      ]) {
        expect(_containsBytes(bytes, utf8.encode(needle)), isFalse,
            reason: needle);
        expect(
            _containsBytes(
                bytes, utf8.encode(base64Encode(utf8.encode(needle)))),
            isFalse,
            reason: 'base64 of $needle');
      }
      final file = jsonDecode(snapshot) as Map<String, dynamic>;
      expect(file['formatVersion'], 2);
      expect(file['encrypted'], isTrue);
      expect(file.containsKey('payload'), isFalse);
      expect((file['kdf'] as Map)['name'], 'argon2id');
      expect((file['cipher'] as Map)['name'], 'aes-256-gcm');
      expect(base64Decode((file['kdf'] as Map)['salt'] as String).length, 16);
      expect(
          base64Decode((file['cipher'] as Map)['nonce'] as String).length, 12);
    });

    test('round trip with the passphrase restores the agent', () async {
      final snapshot =
          await _service(source).createSnapshot(passphrase: kTestPass);
      SharedPreferences.setMockInitialValues({});
      final target = await _newBrain();
      addTearDown(target.close);
      final manifest = await _service(target)
          .restore(snapshot, passphrase: kTestPass, confirmed: true);
      expect(manifest.encrypted, isTrue);
      expect((await target.select(target.messages).get()).single.content,
          'remember that I prefer short answers');
    });

    test('a passphrase shorter than 12 characters is refused', () async {
      await expectLater(
        _service(source)
            .createSnapshot(passphrase: 'short-11-chr'.substring(0, 11)),
        throwsA(isA<AgentBackupException>()),
      );
    });

    test('wrong passphrase is rejected and nothing is written', () async {
      final snapshot =
          await _service(source).createSnapshot(passphrase: kTestPass);
      final target = await _newBrain();
      addTearDown(target.close);
      await target.into(target.conversations).insert(
            ConversationsCompanion.insert(
                id: 'keep', userId: 'u', title: 'Keep me', model: 'm'),
          );
      var beforeRestoreCalls = 0;
      final service = AgentBackupService(
        kdfParams: kTestKdf,
        brain: target,
        beforeRestore: () async => beforeRestoreCalls++,
      );
      await expectLater(
        service.restore(snapshot,
            passphrase: 'not the passphrase', confirmed: true),
        throwsA(isA<AgentBackupWrongPassphraseException>()),
      );
      await expectLater(
        service.restore(snapshot, confirmed: true),
        throwsA(isA<AgentBackupException>()),
      );
      expect(beforeRestoreCalls, 0);
      expect((await target.select(target.conversations).get()).map((c) => c.id),
          ['keep']);
    });

    test('tampered ciphertext, header or kdf parameters are rejected',
        () async {
      final service = _service(source);
      final snapshot = await service.createSnapshot(passphrase: kTestPass);
      final original = jsonDecode(snapshot) as Map<String, dynamic>;

      Map<String, dynamic> copy() =>
          jsonDecode(snapshot) as Map<String, dynamic>;

      final variants = <String, Map<String, dynamic>>{};

      final flipped = copy();
      final ct = base64Decode(original['ciphertext'] as String);
      ct[ct.length ~/ 2] ^= 0x01;
      flipped['ciphertext'] = base64Encode(ct);
      variants['ciphertext bit flip'] = flipped;

      final badTag = copy();
      final ct2 = base64Decode(original['ciphertext'] as String);
      ct2[ct2.length - 1] ^= 0x01;
      badTag['ciphertext'] = base64Encode(ct2);
      variants['tag bit flip'] = badTag;

      final truncated = copy();
      truncated['ciphertext'] = base64Encode(
          base64Decode(original['ciphertext'] as String).sublist(0, 10));
      variants['truncated'] = truncated;

      final nonce = copy();
      (nonce['cipher'] as Map)['nonce'] = base64Encode(List.filled(12, 7));
      variants['nonce'] = nonce;

      final salt = copy();
      (salt['kdf'] as Map)['salt'] = base64Encode(List.filled(16, 7));
      variants['salt'] = salt;

      final iterations = copy();
      (iterations['kdf'] as Map)['iterations'] = 2;
      variants['kdf iterations'] = iterations;

      final memory = copy();
      (memory['kdf'] as Map)['memoryKiB'] = 16;
      variants['kdf memory'] = memory;

      for (final e in variants.entries) {
        await expectLater(
            service.open(jsonEncode(e.value), passphrase: kTestPass),
            throwsA(isA<AgentBackupException>()),
            reason: e.key);
      }

      // Parameters beyond the read limits are refused without deriving a key.
      final huge = copy();
      (huge['kdf'] as Map)['memoryKiB'] = 4 * 1024 * 1024;
      await expectLater(service.open(jsonEncode(huge), passphrase: kTestPass),
          throwsA(isA<AgentBackupException>()));

      // 256 MiB is the cap; one KiB above it is refused before any key work.
      final justOver = copy();
      (justOver['kdf'] as Map)['memoryKiB'] = 256 * 1024 + 1;
      await expectLater(
          service.open(jsonEncode(justOver), passphrase: kTestPass),
          throwsA(isA<AgentBackupException>()));

      // Not downgraded to the plain format by dropping the version marker.
      final downgraded = copy()..remove('formatVersion');
      await expectLater(
          service.open(jsonEncode(downgraded), passphrase: kTestPass),
          throwsA(isA<AgentBackupException>()));

      // The untouched file still opens.
      await service.open(snapshot, passphrase: kTestPass);
      expect(await _count(source, 'conversations'), 1);
      await expectLater(service.open('not json', passphrase: kTestPass),
          throwsA(isA<AgentBackupException>()));
    });

    test('two backups of the same data use different salt, nonce and bytes',
        () async {
      final service = _service(source);
      final a = jsonDecode(await service.createSnapshot(passphrase: kTestPass))
          as Map<String, dynamic>;
      final b = jsonDecode(await service.createSnapshot(passphrase: kTestPass))
          as Map<String, dynamic>;
      expect((a['kdf'] as Map)['salt'], isNot((b['kdf'] as Map)['salt']));
      expect(
          (a['cipher'] as Map)['nonce'], isNot((b['cipher'] as Map)['nonce']));
      expect(a['ciphertext'], isNot(b['ciphertext']));
    });

    test('newer file format version is refused', () async {
      final service = _service(source);
      final file =
          jsonDecode(await service.createSnapshot(passphrase: kTestPass))
              as Map<String, dynamic>;
      file['formatVersion'] = 3;
      await expectLater(service.open(jsonEncode(file), passphrase: kTestPass),
          throwsA(isA<AgentBackupException>()));
    });
  });

  group('legacy plain snapshot (format version 1)', () {
    String legacyFile() {
      final payload = jsonEncode({
        'tables': {
          'conversations': [
            {
              'id': 'old-1',
              'user_id': 'u',
              'title': 'From v1',
              'model': 'm',
            },
          ],
        },
        'preferences': <String, Object?>{},
      });
      return jsonEncode({
        'format': 'pistisai-agent-backup',
        'manifest': {
          'manifestVersion': 1,
          'createdAt': '2026-11-01T00:00:00.000Z',
          'dbSchemaVersion': 1,
          'tableRowCounts': {'conversations': 1},
          'preferenceKeys': <String>[],
          'payloadSha256': sha256.convert(utf8.encode(payload)).toString(),
        },
        'payload': payload,
      });
    }

    test('is detected and reported as unencrypted', () async {
      final legacy = legacyFile();
      expect(AgentBackupService.isLegacyPlain(legacy), isTrue);
      expect(AgentBackupService.isEncrypted(legacy), isFalse);
      final manifest = await _service(source).inspect(legacy);
      expect(manifest.encrypted, isFalse);
      expect(manifest.totalRows, 1);
    });

    test('restores only with explicit acceptance of the warning', () async {
      final target = await _newBrain();
      addTearDown(target.close);
      final service = _service(target);
      await expectLater(
        service.restore(legacyFile(), confirmed: true),
        throwsA(isA<AgentBackupException>()),
      );
      expect(await _count(target, 'conversations'), 0);

      await service.restore(legacyFile(),
          confirmed: true, acceptUnencrypted: true);
      expect((await target.select(target.conversations).get()).single.title,
          'From v1');
    });

    test('a damaged legacy file is still rejected', () async {
      final file = jsonDecode(legacyFile()) as Map<String, dynamic>;
      file['payload'] =
          (file['payload'] as String).replaceFirst('From v1', 'Pwned');
      await expectLater(
        _service(source).open(jsonEncode(file)),
        throwsA(isA<AgentBackupException>()),
      );
    });

    test('new backups can no longer be created without a passphrase', () {
      // createSnapshot requires a passphrase and always encrypts.
      expect(
        () => _service(source).createSnapshot(passphrase: ''),
        throwsA(isA<AgentBackupException>()),
      );
    });
  });

  group('audit log in the backup', () {
    Future<void> addAudit(LocalBrain brain, String action,
        {DateTime? at}) async {
      await brain.insertAgentActionAudit(AgentActionAuditEntriesCompanion.insert(
        action: action,
        dataTouched: 'none',
        authorizationStatus: 'authorized',
        outcome: 'success',
        timestamp: at == null ? const Value.absent() : Value(at),
        authorizedBy: const Value('user'),
        detailsJson: Value('{"note":"$action"}'),
      ));
    }

    Future<List<String>> actions(LocalBrain brain) async => [
          for (final r in await brain
              .customSelect('SELECT action FROM agent_action_audit_entries '
                  'ORDER BY id')
              .get())
            r.read<String>('action'),
        ];

    test('entries round-trip through an encrypted backup', () async {
      await addAudit(source, 'tool.started',
          at: DateTime.utc(2026, 11, 1, 10));
      await addAudit(source, 'e2e_marker', at: DateTime.utc(2026, 11, 1, 11));
      final snapshot =
          await _service(source).createSnapshot(passphrase: kTestPass);
      expect(snapshot, isNot(contains('tool.started')),
          reason: 'audit text must be inside the ciphertext');

      final target = await _newBrain();
      addTearDown(target.close);
      final service = _service(target);
      final manifest = await service.inspect(snapshot, passphrase: kTestPass);
      expect(manifest.tableRowCounts[AgentBackupService.auditTable], 2);
      expect(manifest.includesAuditHistory, isTrue);

      await service.restore(snapshot, passphrase: kTestPass, confirmed: true);
      expect(await actions(target), ['tool.started', 'e2e_marker']);
      final row = (await target.getAgentActionAuditEntries()).last;
      expect(row.authorizedBy, 'user');
      expect(row.detailsJson, '{"note":"tool.started"}');
      expect(row.timestamp.toUtc(), DateTime.utc(2026, 11, 1, 10));
    });

    test('restore keeps the post-wipe record and adds no duplicates',
        () async {
      await addAudit(source, 'before_1', at: DateTime.utc(2026, 11, 1, 10));
      await addAudit(source, 'before_2', at: DateTime.utc(2026, 11, 1, 11));
      final snapshot =
          await _service(source).createSnapshot(passphrase: kTestPass);

      // Same device after a wipe: the wipe record is the only entry, and its
      // id collides with a backup id.
      final device = await _newBrain();
      addTearDown(device.close);
      await addAudit(device, 'local_data_wipe',
          at: DateTime.utc(2026, 11, 2, 9));
      final service = _service(device);

      await service.restore(snapshot, passphrase: kTestPass, confirmed: true);
      expect(await actions(device),
          unorderedEquals(['local_data_wipe', 'before_1', 'before_2']));

      // Restoring the same backup again changes nothing.
      await service.restore(snapshot, passphrase: kTestPass, confirmed: true);
      expect(await actions(device),
          unorderedEquals(['local_data_wipe', 'before_1', 'before_2']));
      expect(await _count(device, 'agent_action_audit_entries'), 3);

      // Restoring on the machine that made the backup (entries still there)
      // does not duplicate either.
      await _service(source)
          .restore(snapshot, passphrase: kTestPass, confirmed: true);
      expect(await actions(source), ['before_1', 'before_2']);
    });

    test('identical entries in a backup are not collapsed', () async {
      final at = DateTime.utc(2026, 11, 1, 10);
      await addAudit(source, 'same', at: at);
      await addAudit(source, 'same', at: at);
      final snapshot =
          await _service(source).createSnapshot(passphrase: kTestPass);
      final target = await _newBrain();
      addTearDown(target.close);
      await _service(target)
          .restore(snapshot, passphrase: kTestPass, confirmed: true);
      expect(await actions(target), ['same', 'same']);
    });

    test('an older backup without the table restores and keeps the log',
        () async {
      // Build a file the way an earlier version did: no audit table.
      final payload = jsonEncode({
        'tables': {
          'conversations': [
            {'id': 'old-1', 'user_id': 'u', 'title': 'From v1', 'model': 'm'},
          ],
        },
        'preferences': <String, Object?>{},
      });
      final legacy = jsonEncode({
        'format': 'pistisai-agent-backup',
        'manifest': {
          'manifestVersion': 1,
          'createdAt': '2026-11-01T00:00:00.000Z',
          'dbSchemaVersion': 1,
          'tableRowCounts': {'conversations': 1},
          'preferenceKeys': <String>[],
          'payloadSha256': sha256.convert(utf8.encode(payload)).toString(),
        },
        'payload': payload,
      });
      final device = await _newBrain();
      addTearDown(device.close);
      await addAudit(device, 'local_data_wipe');
      final service = _service(device);

      final opened = await service.open(legacy);
      expect(opened.manifest.includesAuditHistory, isFalse);
      await service.restoreOpened(opened,
          confirmed: true, acceptUnencrypted: true);
      expect((await device.select(device.conversations).get()).single.title,
          'From v1');
      expect(await actions(device), ['local_data_wipe']);
    });
  });

  test('restore without confirmation does nothing', () async {
    final snapshot =
        await AgentBackupService(kdfParams: kTestKdf, brain: source)
            .createSnapshot(passphrase: kTestPass);
    final target = await _newBrain();
    addTearDown(target.close);
    await expectLater(
      AgentBackupService(kdfParams: kTestKdf, brain: target)
          .restore(snapshot, passphrase: kTestPass, confirmed: false),
      throwsA(isA<AgentBackupException>()),
    );
    expect(await _count(target, 'conversations'), 0);
  });

  test('status records success only when marked and keeps failures visible',
      () async {
    final service = AgentBackupService(kdfParams: kTestKdf, brain: source);
    expect((await service.readStatus()).lastResult, isNull);

    await service.createSnapshot(passphrase: kTestPass);
    expect((await service.readStatus()).lastSuccessAt, isNull);

    await service.markBackupSaved();
    var status = await service.readStatus();
    expect(status.lastSuccessAt, isNotNull);
    expect(status.lastResult, 'ok');

    await service.markBackupFailed('disk full');
    status = await service.readStatus();
    expect(status.lastFailed, isTrue);
    expect(status.lastSuccessAt, isNotNull);
  });

  test('restore keeps the later transcript import floor (no revived history)',
      () async {
    SharedPreferences.setMockInitialValues({
      'chat_transcript_import_floor': '2026-11-10T00:00:00.000Z',
    });
    final snapshot =
        await AgentBackupService(kdfParams: kTestKdf, brain: source)
            .createSnapshot(passphrase: kTestPass);

    // Device wiped later than the snapshot: its floor must stay.
    SharedPreferences.setMockInitialValues({
      'chat_transcript_import_floor': '2026-11-20T00:00:00.000Z',
    });
    final target = await _newBrain();
    addTearDown(target.close);
    await AgentBackupService(kdfParams: kTestKdf, brain: target)
        .restore(snapshot, passphrase: kTestPass, confirmed: true);
    var prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('chat_transcript_import_floor'),
        '2026-11-20T00:00:00.000Z');

    // Fresh device: the snapshot's floor is applied.
    SharedPreferences.setMockInitialValues({});
    await AgentBackupService(kdfParams: kTestKdf, brain: target)
        .restore(snapshot, passphrase: kTestPass, confirmed: true);
    prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('chat_transcript_import_floor'),
        '2026-11-10T00:00:00.000Z');
  });
}
