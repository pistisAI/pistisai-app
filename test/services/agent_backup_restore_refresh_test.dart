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
    final snapshot = await AgentBackupService(brain: source).createSnapshot();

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
      brain: target,
      reloadSteps: [
        AgentBackupReloadStep(
          AgentBackupParts.chat,
          chat.reloadAfterRestore,
        ),
      ],
    );
    await service.restore(snapshot, confirmed: true);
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
    final snapshot = await AgentBackupService(brain: source).createSnapshot();

    final target = await _newBrain();
    addTearDown(target.close);
    final store = _FlakyStore();
    await store.replaceAll([_chatWith('current chat')]);
    final chat = await _chat(store);
    await _waitUntil(() => chat.isStorageReady);

    store.failReads = true;
    final service = AgentBackupService(
      brain: target,
      reloadSteps: [
        AgentBackupReloadStep(
            AgentBackupParts.chat, chat.reloadAfterRestore),
        AgentBackupReloadStep(AgentBackupParts.theme, () async {}),
      ],
    );
    await service.restore(snapshot, confirmed: true);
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
    final service = AgentBackupService(brain: brain, reloadSteps: [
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
}
