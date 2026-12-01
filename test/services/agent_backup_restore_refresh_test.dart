import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:pistisai/database/drift_local_brain.dart'
    hide Conversation, Message;
import 'package:pistisai/database/local_brain_key_store.dart';
import 'package:pistisai/models/conversation.dart';
import 'package:pistisai/models/message.dart';
import 'package:pistisai/services/agent_backup_reload.dart';
import 'package:pistisai/services/agent_backup_service.dart';
import 'package:pistisai/services/agent_session/channel_store.dart';
import 'package:pistisai/services/agent_session/drift_channel_store.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/conversation_storage_service.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';
import 'package:pistisai/services/local_conversation_storage.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:pistisai/services/streaming_chat_service.dart';
import 'package:pistisai/services/theme_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mock_services.dart';

const kTestKdf =
    AgentBackupKdfParams(memoryKiB: 8, iterations: 1, parallelism: 1);
const kTestPass = 'correct horse battery';

Future<LocalBrain> _newBrain() async {
  final brain = LocalBrain.withExecutor(NativeDatabase.memory());
  await brain.customSelect('SELECT 1').get();
  await brain.ensureHubChannelTables();
  return brain;
}

Conversation _chatWith(String text) =>
    Conversation.mainChannel(model: 'hermes', agentName: 'Agent')
        .addMessage(Message.user(content: text));

class _MemoryVault implements LocalBrainKeyVault {
  final Map<String, String> store = {};

  @override
  Future<String?> read(String key) async => store[key];

  @override
  Future<void> write(String key, String value) async {
    store[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    store.remove(key);
  }
}

/// A store whose reads can be made to fail.
class _FlakyStore extends InMemoryChannelStore {
  bool failReads = false;

  @override
  Future<List<Conversation>> loadAll() async {
    if (failReads) throw StateError('store unreadable');
    return super.loadAll();
  }
}

/// Drift store whose writes can be held back, and which counts them.
class _GatedStore extends DriftChannelStore {
  _GatedStore(super.db);
  Completer<void>? gate;
  int writes = 0;

  @override
  Future<void> replaceAll(List<Conversation> conversations) async {
    final held = gate;
    if (held != null) await held.future;
    writes++;
    return super.replaceAll(conversations);
  }
}

Future<void> _waitUntil(bool Function() done) async {
  final until = DateTime.now().add(const Duration(seconds: 3));
  while (!done() && DateTime.now().isBefore(until)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue);
}

Future<StreamingChatService> _chat(ChannelStore store) async {
  final temp = await Directory.systemTemp.createTemp('pistisai-restore-chat-');
  addTearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });
  final hermes = HermesStreamingService(baseUrl: 'http://127.0.0.1:1');
  final connection = ConnectionManagerService(
    hermesStreamingService: hermes,
    autoDetectOnInitialize: false,
  );
  final chat = StreamingChatService(
    connection,
    createMockAuthService(),
    storageService: ConversationStorageService(
      channelStore: store,
      localStorage: LocalConversationStorage(
        documentsDirectory: () async => temp,
        keyVault: _MemoryVault(),
      ),
    ),
  );
  addTearDown(chat.dispose);
  return chat;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('restore shows the restored conversations without a restart', () async {
    // The backup holds one conversation with a known message.
    final source = await _newBrain();
    addTearDown(source.close);
    await DriftChannelStore(source)
        .replaceAll([_chatWith('question from the backup')]);
    final snapshot =
        await AgentBackupService(kdfParams: kTestKdf, brain: source)
            .createSnapshot(passphrase: kTestPass);

    // The running app has different history in memory.
    final target = await _newBrain();
    addTearDown(target.close);
    final store = DriftChannelStore(target);
    await store.replaceAll([_chatWith('question made after the backup')]);
    final chat = await _chat(store);
    await _waitUntil(() => chat.isStorageReady);
    expect(
      chat.currentConversation!.messages.map((m) => m.content),
      contains('question made after the backup'),
    );

    var notified = 0;
    chat.addListener(() => notified++);

    final service = AgentBackupService(
      kdfParams: kTestKdf,
      brain: target,
      reloadSteps: [
        AgentBackupReloadStep(
          AgentBackupParts.chat,
          chat.reloadAfterRestore,
        ),
      ],
      // The app wires both hooks when it builds its restore service (see
      // `buildAgentBackupReloadSteps` callers in `lib/di/locator.dart`): the
      // chat pauses saves and waits for in-flight ones before restore writes,
      // so a save queued from the old in-memory chat cannot land on top of the
      // restored rows. Without them this test races its own startup save.
      beforeRestore: chat.prepareForRestore,
      onRestoreFailed: chat.cancelRestore,
    );
    await service.restore(snapshot, passphrase: kTestPass, confirmed: true);
    final result = await service.refreshRunningApp();

    expect(result.complete, isTrue);
    expect(result.reloaded, [AgentBackupParts.chat]);
    final texts = chat.currentConversation!.messages.map((m) => m.content);
    expect(texts, contains('question from the backup'));
    expect(texts, isNot(contains('question made after the backup')));
    expect(notified, greaterThan(0));
  });

  test('a chat that cannot be reloaded is reported and keeps its state',
      () async {
    final source = await _newBrain();
    addTearDown(source.close);
    await DriftChannelStore(source).replaceAll([_chatWith('from the backup')]);
    final snapshot =
        await AgentBackupService(kdfParams: kTestKdf, brain: source)
            .createSnapshot(passphrase: kTestPass);

    final target = await _newBrain();
    addTearDown(target.close);
    final store = _FlakyStore();
    await store.replaceAll([_chatWith('current chat')]);
    final chat = await _chat(store);
    await _waitUntil(() => chat.isStorageReady);

    store.failReads = true;
    final service = AgentBackupService(
      kdfParams: kTestKdf,
      brain: target,
      reloadSteps: [
        AgentBackupReloadStep(AgentBackupParts.chat, chat.reloadAfterRestore),
        AgentBackupReloadStep(AgentBackupParts.theme, () async {}),
      ],
    );
    await service.restore(snapshot, passphrase: kTestPass, confirmed: true);
    final result = await service.refreshRunningApp();

    expect(result.complete, isFalse);
    expect(result.failed.keys, [AgentBackupParts.chat]);
    expect(result.failed[AgentBackupParts.chat], contains('store unreadable'));
    // The other part still reloaded, and the chat was not replaced by a
    // blank welcome conversation.
    expect(result.reloaded, [AgentBackupParts.theme]);
    expect(
      chat.currentConversation!.messages.map((m) => m.content),
      contains('current chat'),
    );
  });

  test('one failing part does not stop the others', () async {
    final brain = await _newBrain();
    addTearDown(brain.close);
    final order = <String>[];
    final service =
        AgentBackupService(kdfParams: kTestKdf, brain: brain, reloadSteps: [
      AgentBackupReloadStep('a', () async => order.add('a')),
      AgentBackupReloadStep('b', () async => throw StateError('boom')),
      AgentBackupReloadStep('c', () async => order.add('c')),
    ]);

    final result = await service.refreshRunningApp();

    expect(order, ['a', 'c']);
    expect(result.reloaded, ['a', 'c']);
    expect(result.failed.keys, ['b']);
    expect(result.complete, isFalse);
  });

  test('restored preferences take effect: theme and Hermes URL', () async {
    SharedPreferences.setMockInitialValues({
      'theme_mode': 'light',
      'settings_hermes_enabled': true,
      'settings_hermes_url': 'http://127.0.0.1:1',
    });
    final settings = SettingsPreferenceService();
    final theme = ThemeProvider(skipLoad: true);
    await theme.reload();
    expect(theme.themeMode, ThemeMode.light);

    final hermes = HermesStreamingService(baseUrl: 'http://127.0.0.1:2');
    final connection = ConnectionManagerService(
      hermesStreamingService: hermes,
      settingsPreferenceService: settings,
      autoDetectOnInitialize: false,
    );
    final locator = GetIt.asNewInstance()
      ..registerSingleton<ThemeProvider>(theme)
      ..registerSingleton<SettingsPreferenceService>(settings)
      ..registerSingleton<ConnectionManagerService>(connection);
    addTearDown(locator.reset);

    // What a restore writes.
    SharedPreferences.setMockInitialValues({
      'theme_mode': 'dark',
      'settings_hermes_enabled': true,
      'settings_hermes_url': 'http://127.0.0.1:3',
    });
    var themeNotified = 0;
    theme.addListener(() => themeNotified++);

    final brain = await _newBrain();
    addTearDown(brain.close);
    final service = AgentBackupService(
      kdfParams: kTestKdf,
      brain: brain,
      reloadSteps: buildAgentBackupReloadSteps(locator),
    );
    final result = await service.refreshRunningApp();

    expect(result.complete, isTrue, reason: '${result.failed}');
    expect(theme.themeMode, ThemeMode.dark);
    expect(themeNotified, greaterThan(0));
    expect(hermes.baseUrl, 'http://127.0.0.1:3');
    expect(connection.currentBackend, isNotNull);
  });

  group('restore does not lose data to a stale chat save', () {
    late LocalBrain target;
    late _GatedStore store;
    late StreamingChatService chat;
    late String snapshot;

    AgentBackupService serviceFor(LocalBrain brain) => AgentBackupService(
          kdfParams: kTestKdf,
          brain: brain,
          reloadSteps: [
            AgentBackupReloadStep(
                AgentBackupParts.chat, chat.reloadAfterRestore),
          ],
          beforeRestore: chat.prepareForRestore,
          onRestoreFailed: chat.cancelRestore,
        );

    Future<List<String>> storedTexts() async => [
          for (final c in await DriftChannelStore(target).loadAll())
            for (final m in c.messages) m.content,
        ];

    setUp(() async {
      final source = await _newBrain();
      addTearDown(source.close);
      await DriftChannelStore(source)
          .replaceAll([_chatWith('from the backup')]);
      snapshot = await AgentBackupService(kdfParams: kTestKdf, brain: source)
          .createSnapshot(passphrase: kTestPass);

      target = await _newBrain();
      addTearDown(target.close);
      store = _GatedStore(target);
      await store.replaceAll([_chatWith('old chat')]);
      chat = await _chat(store);
      await _waitUntil(() => chat.isStorageReady);
    });

    test('a save in flight during restore does not overwrite restored data',
        () async {
      store.gate = Completer<void>();
      chat.updateConversationTitle(chat.currentConversation!, 'renamed');
      final restoring = serviceFor(target)
          .restore(snapshot, passphrase: kTestPass, confirmed: true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      store.gate!.complete();
      store.gate = null;
      await restoring;
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(await storedTexts(), contains('from the backup'));
      expect(await storedTexts(), isNot(contains('old chat')));
    });

    test('a chat change between restore and reload does not overwrite it',
        () async {
      final service = serviceFor(target);
      await service.restore(snapshot, passphrase: kTestPass, confirmed: true);
      final before = store.writes;
      chat.updateConversationTitle(chat.currentConversation!, 'late rename');
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(store.writes, before, reason: 'save must be paused');
      expect(await storedTexts(), contains('from the backup'));

      await service.refreshRunningApp();
      expect(chat.currentConversation!.messages.map((m) => m.content),
          contains('from the backup'));
      // Saves work again after the reload.
      chat.updateConversationTitle(chat.currentConversation!, 'after reload');
      await _waitFor(() => store.writes > before);
      expect(store.writes, greaterThan(before));
    });

    test('a failed restore keeps the chat and allows saves again', () async {
      final broken = await _newBrain();
      await broken.close();
      await expectLater(
        serviceFor(broken)
            .restore(snapshot, passphrase: kTestPass, confirmed: true),
        throwsA(anything),
      );
      final before = store.writes;
      chat.updateConversationTitle(chat.currentConversation!, 'still saving');
      await _waitFor(() => store.writes > before);

      expect(store.writes, greaterThan(before));
      expect(chat.currentConversation!.messages.map((m) => m.content),
          contains('old chat'));
    });

    test('restore OK but chat reload fails: saves stay paused', () async {
      final service = serviceFor(target);
      await service.restore(snapshot, passphrase: kTestPass, confirmed: true);
      // Make the reload read fail.
      await target.customStatement('DROP TABLE hub_channel_messages');
      final result = await service.refreshRunningApp();
      expect(result.failed.keys, contains(AgentBackupParts.chat));

      final before = store.writes;
      chat.updateConversationTitle(chat.currentConversation!, 'must not save');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(store.writes, before);
    });
  });
}

/// Polls [condition] until it holds or [timeout] passes. A fixed short sleep
/// flaked under load (#1199); the assertion after the call still decides.
Future<void> _waitFor(bool Function() condition,
    {Duration timeout = const Duration(seconds: 5)}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition() && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
