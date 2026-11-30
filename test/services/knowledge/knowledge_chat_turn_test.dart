// End to end through StreamingChatService and the Hermes adapter (#1178):
// what the agent receives for a turn, and what is recorded on the reply.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/database/local_brain_key_store.dart';
import 'package:pistisai/models/message.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/conversation_storage_service.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';
import 'package:pistisai/services/knowledge/knowledge_base_service.dart';
import 'package:pistisai/services/knowledge/knowledge_chat_context.dart';
import 'package:pistisai/services/local_conversation_storage.dart';
import 'package:pistisai/services/settings_preference_service.dart'
    hide BackendType;
import 'package:pistisai/services/streaming_chat_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_services.dart';

class _MemoryVault implements LocalBrainKeyVault {
  final Map<String, String> store = {};
  @override
  Future<String?> read(String key) async => store[key];
  @override
  Future<void> write(String key, String value) async => store[key] = value;
  @override
  Future<void> delete(String key) async => store.remove(key);
}

/// A Hermes API server that records the turn it receives and answers it.
class _FakeHermes {
  _FakeHermes(this.reply) {
    client = MockClient.streaming((request, body) async {
      final path = request.url.path;
      if (request.method == 'POST' && path == '/api/sessions') {
        return _json('{"session":{"id":"api_1"}}', 201);
      }
      if (request.method == 'POST' &&
          path == '/api/sessions/api_1/chat/stream') {
        received = await utf8.decodeStream(body);
        final sse = StringBuffer()
          ..write('event: run.started\ndata: {"run_id":"r1"}\n\n')
          ..write('event: assistant.completed\ndata: '
              '${jsonEncode({'run_id': 'r1', 'message_id': 'm1', 'content': reply})}'
              '\n\n');
        return http.StreamedResponse(
            Stream.value(utf8.encode(sse.toString())), 200);
      }
      return _json('{}', 404);
    });
  }

  final String reply;
  late final http.Client client;
  String? received;

  http.StreamedResponse _json(String body, int status) =>
      http.StreamedResponse(Stream.value(utf8.encode(body)), status);
}

Future<void> _until(bool Function() done) async {
  final until = DateTime.now().add(const Duration(seconds: 5));
  while (!done() && DateTime.now().isBefore(until)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

KnowledgeChatContext _context({
  required bool enabled,
  required bool cloud,
  required List<String> searched,
}) {
  return KnowledgeChatContext(
    isEnabled: () async => enabled,
    cloudAllowed: () async => cloud,
    search: (q, limit) async {
      searched.add(q);
      return const [
        KnowledgeSearchResult(
          text: 'The quarterly invoice total is 4200 dollars.',
          filePath: '/docs/offer.txt',
          chunkIndex: 0,
          startOffset: 0,
          endOffset: 44,
          score: 1,
        ),
      ];
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<({StreamingChatService chat, _FakeHermes hermes})> run({
    required bool enabled,
    required bool cloud,
    required List<String> searched,
    String reply = 'The total is 4200 [1].',
  }) async {
    final hermes = _FakeHermes(reply);
    late StreamingChatService chat;
    await http.runWithClient(() async {
      final temp = await Directory.systemTemp.createTemp('pistisai-know-');
      addTearDown(() async {
        if (await temp.exists()) await temp.delete(recursive: true);
      });
      final auth = createMockAuthService(authenticated: true);
      await auth.login();
      final storage = ConversationStorageService(
        authService: auth,
        cloudAllowed: SettingsPreferenceService().isCloudServicesEnabled,
        localStorage: LocalConversationStorage(
          documentsDirectory: () async => temp,
          keyVault: _MemoryVault(),
        ),
      );
      final connection = ConnectionManagerService(
        hermesStreamingService:
            HermesStreamingService(baseUrl: 'http://127.0.0.1:8642'),
        autoDetectOnInitialize: false,
      );
      connection.switchBackend(BackendType.hermes);
      chat = StreamingChatService(
        connection,
        auth,
        storageService: storage,
        knowledgeContext:
            _context(enabled: enabled, cloud: cloud, searched: searched),
      );
      addTearDown(chat.dispose);
      await _until(
          () => chat.currentConversation != null && chat.isStorageReady);
      await chat.sendMessage('what is the invoice total');
      await _until(() => !chat.isLoading && hermes.received != null);
    }, () => hermes.client);
    return (chat: chat, hermes: hermes);
  }

  Message lastReply(StreamingChatService chat) => chat
      .currentConversation!.messages
      .lastWhere((m) => m.role == MessageRole.assistant);

  test('setting off: the agent gets the plain message, nothing is searched',
      () async {
    final searched = <String>[];
    final r = await run(enabled: false, cloud: true, searched: searched);
    expect(searched, isEmpty);
    expect(r.hermes.received, contains('what is the invoice total'));
    expect(r.hermes.received, isNot(contains('4200 dollars')));
    expect(r.hermes.received, isNot(contains(KnowledgeChatContext.blockStart)));
    final meta = lastReply(r.chat).metadata;
    expect(meta?['knowledge_sources'], isNull);
    expect(meta?['knowledge_notice'], isNull);
  });

  test('setting on, cloud consent on: passages are sent and recorded',
      () async {
    final searched = <String>[];
    final r = await run(enabled: true, cloud: true, searched: searched);
    expect(searched, ['what is the invoice total']);
    expect(r.hermes.received, contains('4200 dollars'));
    expect(r.hermes.received, contains('[1] offer.txt'));
    final reply = lastReply(r.chat);
    final sources = reply.metadata!['knowledge_sources'] as List;
    expect(sources, hasLength(1));
    expect((sources.single as Map)['file'], 'offer.txt');
    // The person's own message stays as typed.
    final user = r.chat.currentConversation!.messages
        .lastWhere((m) => m.role == MessageRole.user);
    expect(user.content, 'what is the invoice total');
  });

  test('setting on, cloud consent off: no document text, a notice is recorded',
      () async {
    final searched = <String>[];
    final r = await run(enabled: true, cloud: false, searched: searched);
    expect(searched, isEmpty);
    expect(r.hermes.received, contains('what is the invoice total'));
    expect(r.hermes.received, isNot(contains('4200')));
    expect(r.hermes.received, isNot(contains('offer.txt')));
    final meta = lastReply(r.chat).metadata!;
    expect(meta['knowledge_notice'], 'cloudConsentOff');
    expect(meta['knowledge_sources'], isNull);
  });
}
