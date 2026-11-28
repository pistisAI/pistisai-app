import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/agent_backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<LocalBrain> _newBrain() async {
  final brain = LocalBrain.withExecutor(NativeDatabase.memory());
  await brain.customSelect('SELECT 1').get();
  await brain.ensureHubChannelTables();
  return brain;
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
            config: const Value('{"headers":{"Authorization":"Bearer LEAKED"}}'),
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
    final snapshot = await AgentBackupService(brain: source).createSnapshot();
    final file = File('${tempDir.path}/agent-backup.json');
    await file.writeAsString(snapshot);

    // New machine: empty brain, no preferences.
    SharedPreferences.setMockInitialValues({});
    final target = await _newBrain();
    addTearDown(target.close);
    final service = AgentBackupService(brain: target);

    final manifest = service.inspect(await file.readAsString());
    expect(manifest.tableRowCounts['conversations'], 1);
    expect(manifest.tableRowCounts['hub_channel_messages'], 1);

    await service.restore(await file.readAsString(), confirmed: true);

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
    final snapshot = await AgentBackupService(brain: source).createSnapshot();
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

    await AgentBackupService(brain: target).restore(snapshot, confirmed: true);

    final ids =
        (await target.select(target.conversations).get()).map((c) => c.id);
    expect(ids, ['conv-1']);
  });

  test('secrets, accounts and business data are not in the snapshot',
      () async {
    final snapshot = await AgentBackupService(brain: source).createSnapshot();

    for (final forbidden in [
      'SECRET-API-KEY-123',
      'SECRET-HUB-TOKEN-456',
      'LEAKED',
      'person@example.com',
      'business-plan.pdf',
      'settings_cloud_services_enabled',
    ]) {
      expect(snapshot.contains(forbidden), isFalse, reason: forbidden);
    }
    final manifest = AgentBackupService(brain: source).inspect(snapshot);
    for (final table in [
      'users',
      'llm_providers',
      'file_index',
      'file_content_cache',
    ]) {
      expect(manifest.tableRowCounts.containsKey(table), isFalse);
    }
  });

  test('reconnect URL carrying credentials is dropped', () async {
    SharedPreferences.setMockInitialValues({
      'settings_hermes_url': 'http://user:hunter2@127.0.0.1:8642',
    });
    final snapshot = await AgentBackupService(brain: source).createSnapshot();
    expect(snapshot.contains('hunter2'), isFalse);
    expect(
      AgentBackupService(brain: source).inspect(snapshot).preferenceKeys,
      isNot(contains('settings_hermes_url')),
    );
  });

  test('corrupted checksum or edited payload is rejected, state untouched',
      () async {
    final service = AgentBackupService(brain: source);
    final snapshot = await service.createSnapshot();
    final envelope = jsonDecode(snapshot) as Map<String, dynamic>;

    final badSum = Map<String, dynamic>.from(envelope);
    final manifest = Map<String, dynamic>.from(envelope['manifest'] as Map);
    manifest['payloadSha256'] = '0' * 64;
    badSum['manifest'] = manifest;

    final edited = Map<String, dynamic>.from(envelope);
    edited['payload'] =
        (envelope['payload'] as String).replaceFirst('Plan the week', 'Pwned');

    for (final bad in [badSum, edited]) {
      expect(() => service.inspect(jsonEncode(bad)),
          throwsA(isA<AgentBackupException>()));
      await expectLater(service.restore(jsonEncode(bad), confirmed: true),
          throwsA(isA<AgentBackupException>()));
    }
    expect(await _count(source, 'conversations'), 1);
    expect(() => service.inspect('not json'),
        throwsA(isA<AgentBackupException>()));
  });

  test('restore without confirmation does nothing', () async {
    final snapshot = await AgentBackupService(brain: source).createSnapshot();
    final target = await _newBrain();
    addTearDown(target.close);
    await expectLater(
      AgentBackupService(brain: target).restore(snapshot, confirmed: false),
      throwsA(isA<AgentBackupException>()),
    );
    expect(await _count(target, 'conversations'), 0);
  });

  test('status records success only when marked and keeps failures visible',
      () async {
    final service = AgentBackupService(brain: source);
    expect((await service.readStatus()).lastResult, isNull);

    await service.createSnapshot();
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
    final snapshot = await AgentBackupService(brain: source).createSnapshot();

    // Device wiped later than the snapshot: its floor must stay.
    SharedPreferences.setMockInitialValues({
      'chat_transcript_import_floor': '2026-11-20T00:00:00.000Z',
    });
    final target = await _newBrain();
    addTearDown(target.close);
    await AgentBackupService(brain: target).restore(snapshot, confirmed: true);
    var prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('chat_transcript_import_floor'),
        '2026-11-20T00:00:00.000Z');

    // Fresh device: the snapshot's floor is applied.
    SharedPreferences.setMockInitialValues({});
    await AgentBackupService(brain: target).restore(snapshot, confirmed: true);
    prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('chat_transcript_import_floor'),
        '2026-11-10T00:00:00.000Z');
  });
}
