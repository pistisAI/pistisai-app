import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart'
    hide Conversation, Message;
import 'package:pistisai/database/local_brain_key_store.dart';
import 'package:pistisai/models/conversation.dart';
import 'package:pistisai/services/agent_session/conversation_trash.dart';
import 'package:pistisai/services/agent_session/drift_channel_store.dart';
import 'package:pistisai/services/approval_gate_service.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/conversation_storage_service.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';
import 'package:pistisai/services/local_conversation_storage.dart';
import 'package:pistisai/services/streaming_chat_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mock_services.dart';

class _MemoryVault implements LocalBrainKeyVault {
  final Map<String, String> store = {};

  @override
  Future<String?> read(String key) async => store[key];

  @override
  Future<void> write(String key, String value) async => store[key] = value;

  @override
  Future<void> delete(String key) async => store.remove(key);
}

Future<LocalBrain> _newBrain() async {
  final brain = LocalBrain.withExecutor(NativeDatabase.memory());
  await brain.customSelect('SELECT 1').get();
  await brain.ensureHubChannelTables();
  addTearDown(brain.close);
  return brain;
}

Future<StreamingChatService> _chat(
  LocalBrain brain, {
  String? hermesUrl,
}) async {
  final temp = await Directory.systemTemp.createTemp('pistisai-trash-test-');
  addTearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });
  final connection = ConnectionManagerService(
    hermesStreamingService: HermesStreamingService(
      baseUrl: 'http://127.0.0.1:1',
    ),
    autoDetectOnInitialize: false,
  );
  if (hermesUrl != null) {
    connection.configureHermesRuntime(url: hermesUrl);
    connection.switchBackend(BackendType.hermes);
  }
  final chat = StreamingChatService(
    connection,
    createMockAuthService(),
    storageService: ConversationStorageService(
      channelStore: DriftChannelStore(brain),
      localStorage: LocalConversationStorage(
        documentsDirectory: () async => temp,
        keyVault: _MemoryVault(),
      ),
    ),
  );
  addTearDown(chat.dispose);
  final until = DateTime.now().add(const Duration(seconds: 5));
  while (!chat.isStorageReady && DateTime.now().isBefore(until)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(chat.isStorageReady, isTrue);
  return chat;
}

Future<String> _addTopic(StreamingChatService chat, String title) async {
  await chat.startNewChannel();
  final id = chat.currentConversation!.channelId;
  await chat.renameChannel(id, title);
  return id;
}

Future<PurgeResult> _purge(
  StreamingChatService chat,
  ApprovalGateService gate,
  String id,
  ApprovalVerdict verdict,
) async {
  final future = chat.purgeConversation(
    id,
    approvalTitle: 'Delete a conversation permanently',
    approvalSummary: 'Delete it',
    gate: gate,
  );
  final until = DateTime.now().add(const Duration(seconds: 5));
  while (gate.pendingRequests.isEmpty && DateTime.now().isBefore(until)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(gate.pendingRequests, hasLength(1));
  gate.resolve(gate.pendingRequests.single.id, verdict);
  return future;
}

Future<int> _count(LocalBrain brain, String table) async {
  final rows =
      await brain.customSelect('SELECT COUNT(*) AS n FROM $table').get();
  return rows.single.read<int>('n');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('three conversations survive a restart and each one opens', () async {
    final brain = await _newBrain();
    final first = await _chat(brain);
    final topicA = await _addTopic(first, 'Taxes');
    final topicB = await _addTopic(first, 'Trip');

    final second = await _chat(brain);
    expect(second.activeChannels, hasLength(3));
    // The conversation open at the last run is open again.
    expect(second.currentConversation!.channelId, topicB);
    expect(
      second.activeChannels.map((c) => c.title),
      containsAll(<String>['Taxes', 'Trip']),
    );
    // The main conversation is listed first.
    expect(
      second.activeChannels.first.channelId,
      Conversation.pistisaiChannelId,
    );
    for (final id in [
      Conversation.pistisaiChannelId,
      topicA,
      topicB,
    ]) {
      expect(await second.openChannel(id), isTrue);
      expect(second.currentConversation!.channelId, id);
    }

    // The last one opened is the one a third start shows.
    final third = await _chat(brain);
    expect(third.currentConversation!.channelId, topicB);
  });

  test('Trash hides a conversation, survives a restart, and restores',
      () async {
    final brain = await _newBrain();
    final chat = await _chat(brain);
    final topic = await _addTopic(chat, 'Old plans');
    expect(chat.currentConversation!.channelId, topic);

    expect(await chat.moveToTrash(topic), TrashOutcome.trashed);
    // The open conversation falls back to the main one.
    expect(
      chat.currentConversation!.channelId,
      Conversation.pistisaiChannelId,
    );
    expect(chat.activeChannels.map((c) => c.channelId), isNot(contains(topic)));
    expect(chat.trashedChannels.map((c) => c.channelId), [topic]);
    expect(await chat.openChannel(topic), isFalse);

    final restarted = await _chat(brain);
    expect(restarted.trashedChannels.map((c) => c.channelId), [topic]);
    expect(restarted.currentConversation!.channelId,
        Conversation.pistisaiChannelId);

    expect(await restarted.restoreFromTrash(topic), isTrue);
    expect(restarted.trashedChannels, isEmpty);
    expect(await restarted.openChannel(topic), isTrue);
    expect(restarted.currentConversation!.title, 'Old plans');
  });

  test('the main conversation cannot be moved to Trash', () async {
    final brain = await _newBrain();
    final chat = await _chat(brain);
    expect(
      await chat.moveToTrash(Conversation.pistisaiChannelId),
      TrashOutcome.notAllowed,
    );
    expect(chat.trashedChannels, isEmpty);
  });

  test('purge needs approval, removes the Drift rows and writes an audit entry',
      () async {
    final brain = await _newBrain();
    final chat = await _chat(brain);
    final topic = await _addTopic(chat, 'To purge');
    expect(await chat.moveToTrash(topic), TrashOutcome.trashed);
    final audited = <ApprovalAuditEntry>[];
    final gate = ApprovalGateService(
      auditLogger: (entry) async => audited.add(entry),
    );
    addTearDown(gate.dispose);

    // Not in Trash yet: refused before any prompt.
    final other = await _addTopic(chat, 'Still active');
    final refused = await chat.purgeConversation(
      other,
      approvalTitle: 't',
      approvalSummary: 's',
      gate: gate,
    );
    expect(refused.status, PurgeStatus.notInTrash);
    expect(gate.pendingRequests, isEmpty);

    // Denied: nothing is removed, and the denial is audited.
    final denied = await _purge(chat, gate, topic, ApprovalVerdict.denied);
    expect(denied.status, PurgeStatus.denied);
    expect(
      (await DriftChannelStore(brain).loadAll()).map((c) => c.channelId),
      contains(topic),
    );
    expect(chat.trashedChannels, hasLength(1));

    final rowsBefore = await _count(brain, 'hub_channels');
    final result = await _purge(chat, gate, topic, ApprovalVerdict.approved);
    expect(result.purged, isTrue);
    expect(result.runtimeCopy, RuntimeCopyOutcome.none);
    expect(await _count(brain, 'hub_channels'), rowsBefore - 1);
    final left = await brain.customSelect(
      'SELECT COUNT(*) AS n FROM hub_channel_messages WHERE channel_id = ?',
      variables: [Variable<String>(topic)],
    ).get();
    expect(left.single.read<int>('n'), 0);
    expect(chat.channels.map((c) => c.channelId), isNot(contains(topic)));

    // The gate recorded both decisions, with the conversation's workflow.
    final purgeEntries = gate.auditTrail
        .where((e) => e.action.workflowId == 'conversation.purge')
        .toList();
    expect(purgeEntries.map((e) => e.verdict), [
      ApprovalVerdict.denied,
      ApprovalVerdict.approved,
    ]);
    await Future<void>.delayed(Duration.zero);
    expect(audited, hasLength(2));
    // The audit entry names no message text.
    expect(purgeEntries.last.action.details.keys,
        unorderedEquals(<String>['channelId', 'messages']));
  });

  test('purge without an approval gate removes nothing', () async {
    final brain = await _newBrain();
    final chat = await _chat(brain);
    final topic = await _addTopic(chat, 'Kept');
    await chat.moveToTrash(topic);
    final result = await chat.purgeConversation(
      topic,
      approvalTitle: 't',
      approvalSummary: 's',
    );
    expect(result.status, PurgeStatus.approvalUnavailable);
    expect(chat.trashedChannels, hasLength(1));
  });

  group('runtime copy wording', () {
    late HttpServer server;
    late List<String> calls;
    var status = 200;

    setUp(() async {
      // flutter_test answers every HTTP request with 400; use the real one.
      HttpOverrides.global = null;
      calls = [];
      status = 200;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) {
        calls.add('${request.method} ${request.uri.path}');
        request.response
          ..statusCode = status
          ..write('{}')
          ..close();
      });
      addTearDown(() => server.close(force: true));
    });

    String urlOf() => 'http://127.0.0.1:${server.port}';

    Future<PurgeResult> purgeLinked(
      LocalBrain brain, {
      required String? hermesUrl,
      required bool linked,
    }) async {
      final seed = Conversation.create(title: 'Linked', id: 'topic-linked');
      final trashed =
          (linked ? seed.withRuntimeSession('hermes', 'sess-1') : seed)
              .moveToTrash(DateTime.now());
      await DriftChannelStore(brain).upsert(trashed);
      final chat = await _chat(brain, hermesUrl: hermesUrl);
      final gate = ApprovalGateService();
      addTearDown(gate.dispose);
      calls.clear();
      return _purge(chat, gate, 'topic-linked', ApprovalVerdict.approved);
    }

    test('ended when the runtime deletes its session', () async {
      final brain = await _newBrain();
      final result = await purgeLinked(brain, hermesUrl: urlOf(), linked: true);
      expect(result.purged, isTrue);
      expect(result.runtimeCopy, RuntimeCopyOutcome.ended);
      expect(calls, contains('DELETE /api/sessions/sess-1'));
    });

    test('notReached when the runtime refuses, and the local copy is gone',
        () async {
      final brain = await _newBrain();
      status = 500;
      final result = await purgeLinked(brain, hermesUrl: urlOf(), linked: true);
      expect(result.purged, isTrue);
      expect(result.runtimeCopy, RuntimeCopyOutcome.notReached);
      expect(
        (await DriftChannelStore(brain).loadAll()).map((c) => c.channelId),
        isNot(contains('topic-linked')),
      );
    });

    test('notReached when no runtime is connected', () async {
      final brain = await _newBrain();
      final result = await purgeLinked(brain, hermesUrl: null, linked: true);
      expect(result.runtimeCopy, RuntimeCopyOutcome.notReached);
    });

    test('none when no runtime session was linked', () async {
      final brain = await _newBrain();
      final result =
          await purgeLinked(brain, hermesUrl: urlOf(), linked: false);
      expect(result.runtimeCopy, RuntimeCopyOutcome.none);
      expect(calls.where((c) => c.startsWith('DELETE')), isEmpty);
    });

    test('moving to Trash never deletes the runtime session', () async {
      final brain = await _newBrain();
      final seed = Conversation.create(title: 'Linked', id: 'topic-linked')
          .withRuntimeSession('hermes', 'sess-1');
      await DriftChannelStore(brain).upsert(seed);
      final chat = await _chat(brain, hermesUrl: urlOf());
      calls.clear();
      expect(await chat.moveToTrash('topic-linked'), TrashOutcome.trashed);
      expect(calls.where((c) => c.startsWith('DELETE')), isEmpty);
    });
  });
}
