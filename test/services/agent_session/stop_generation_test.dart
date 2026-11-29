import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/database/local_brain_key_store.dart';
import 'package:pistisai/models/message.dart';
import 'package:pistisai/services/agent_session/harness_adapter.dart';
import 'package:pistisai/services/agent_session/harness_event.dart';
import 'package:pistisai/services/agent_session/hermes_harness_adapter.dart';
import 'package:pistisai/services/agent_session/hermes_owned_session.dart';
import 'package:pistisai/services/agent_session/runtime_session_map.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/conversation_storage_service.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';
import 'package:pistisai/services/local_conversation_storage.dart';
import 'package:pistisai/services/settings_preference_service.dart'
    hide BackendType;
import 'package:pistisai/services/streaming_chat_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_services.dart';

/// Stopping a running reply (#1185): the stop endpoint is called with the
/// run id from the stream, the stream is closed, and nothing more is applied.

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

/// A Hermes API server that keeps the chat stream open until the test ends
/// it, and records every request.
class _FakeHermes {
  _FakeHermes({this.stopStatus = 200}) {
    events = StreamController<List<int>>(
      onCancel: () => streamClosedByClient = true,
    );
    client = MockClient.streaming((request, body) async {
      final path = request.url.path;
      requests.add(request);
      if (request.method == 'POST' && path == '/api/sessions') {
        return _json('{"session":{"id":"api_1"}}', 201);
      }
      if (request.method == 'POST' &&
          path == '/api/sessions/api_1/chat/stream') {
        return http.StreamedResponse(events.stream, 200);
      }
      if (request.method == 'POST' && path.startsWith('/v1/runs/')) {
        return _json('{"run_id":"run_abc","status":"stopping"}', stopStatus);
      }
      return _json('{}', 404);
    });
  }

  final int stopStatus;
  late final StreamController<List<int>> events;
  late final http.Client client;
  final List<http.BaseRequest> requests = [];
  bool streamClosedByClient = false;

  http.StreamedResponse _json(String body, int status) =>
      http.StreamedResponse(Stream.value(utf8.encode(body)), status);

  void sse(String name, Map<String, Object?> data) {
    if (events.isClosed) return;
    events.add(utf8.encode('event: $name\ndata: ${jsonEncode(data)}\n\n'));
  }

  bool get streamOpened => requests
      .any((r) => r.url.path == '/api/sessions/api_1/chat/stream');

  Iterable<http.BaseRequest> get stopCalls =>
      requests.where((r) => r.url.path.endsWith('/stop'));
}

typedef _Started = ({
  _FakeHermes hermes,
  StreamingChatService chat,
  Future<void> send,
});

Future<void> _until(bool Function() done) async {
  final until = DateTime.now().add(const Duration(seconds: 3));
  while (!done() && DateTime.now().isBefore(until)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

Future<HermesHarnessAdapter> _adapter(
  _FakeHermes hermes, {
  String? apiKey,
  bool streamTurns = true,
}) async {
  return HermesHarnessAdapter(
    HermesStreamingService(client: hermes.client, apiKey: apiKey),
    sessions: await RuntimeSessionMap.load(InMemoryRuntimeSessionMapStore()),
    streamTurns: streamTurns,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('capabilities', () {
    test('cancel is off by default and follows the streaming path', () async {
      expect(const HarnessCapabilities().cancel, isFalse);
      final hermes = _FakeHermes();
      expect((await _adapter(hermes, streamTurns: false)).capabilities.cancel,
          isFalse);
      expect((await _adapter(hermes)).capabilities.cancel, isTrue);
    });

    test('run.cancelled is a cancelled event, not an error', () {
      final event = harnessEventForSse(
        channelId: 'c',
        event: const HermesSseEvent(name: 'run.cancelled', data: {}),
      );
      expect(event, isA<HarnessCancelled>());
    });
  });

  group('HermesHarnessAdapter.cancelTurn', () {
    Future<
        ({
          _FakeHermes hermes,
          HermesHarnessAdapter adapter,
          List<HarnessEvent> seen,
          Future<void> turn,
        })> startTurn({String? apiKey}) async {
      final hermes = _FakeHermes();
      final adapter = await _adapter(hermes, apiKey: apiKey);
      final seen = <HarnessEvent>[];
      adapter.events('c1').listen(seen.add);
      final turn = adapter.sendTurn('c1', 'hello');
      await _until(() => hermes.streamOpened);
      hermes.sse('run.started', {'run_id': 'run_abc'});
      hermes.sse('assistant.delta',
          {'run_id': 'run_abc', 'message_id': 'm1', 'delta': 'Par'});
      await _until(() => seen.isNotEmpty);
      return (hermes: hermes, adapter: adapter, seen: seen, turn: turn);
    }

    test('calls the stop endpoint with the run id and the key, then closes '
        'the stream', () async {
      final t = await startTurn(apiKey: 'test-key');
      await t.adapter.cancelTurn('c1');
      final stop = t.hermes.stopCalls.single;
      expect(stop.method, 'POST');
      expect(stop.url.path, '/v1/runs/run_abc/stop');
      expect(stop.headers['Authorization'], 'Bearer test-key');
      await t.turn.timeout(const Duration(seconds: 1));
      await _until(() => t.hermes.streamClosedByClient);
      expect(t.hermes.streamClosedByClient, isTrue);
    });

    test('drops every event that arrives after the stop', () async {
      final t = await startTurn();
      final before = t.seen.length;
      await t.adapter.cancelTurn('c1');
      t.hermes.sse('tool.started', {'run_id': 'run_abc', 'tool_name': 'x'});
      t.hermes.sse('assistant.delta', {'run_id': 'run_abc', 'delta': 'more'});
      t.hermes.sse('run.cancelled', {'run_id': 'run_abc'});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(t.seen.length, before);
      expect(t.seen.whereType<HarnessToolStarted>(), isEmpty);
    });

    test('still closes the stream when the stop endpoint fails', () async {
      final hermes = _FakeHermes(stopStatus: 500);
      final adapter = await _adapter(hermes);
      final turn = adapter.sendTurn('c1', 'hello');
      await _until(() => hermes.streamOpened);
      hermes.sse('run.started', {'run_id': 'run_abc'});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await adapter.cancelTurn('c1');
      await turn.timeout(const Duration(seconds: 1));
      expect(hermes.streamClosedByClient, isTrue);
    });

    test('does nothing when no turn is running', () async {
      final hermes = _FakeHermes();
      final adapter = await _adapter(hermes);
      await adapter.cancelTurn('c1');
      expect(hermes.requests, isEmpty);
    });
  });

  group('StreamingChatService.stopGeneration', () {
    Future<_Started> startChat(_FakeHermes hermes) async {
      final temp = await Directory.systemTemp.createTemp('pistisai-stop-');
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
        hermesStreamingService: HermesStreamingService(
          baseUrl: 'http://127.0.0.1:8642',
        ),
        autoDetectOnInitialize: false,
      );
      connection.switchBackend(BackendType.hermes);
      final chat =
          StreamingChatService(connection, auth, storageService: storage);
      addTearDown(chat.dispose);
      await _until(
          () => chat.currentConversation != null && chat.isStorageReady);
      final send = chat.sendMessage('write a long answer');
      await _until(() => hermes.streamOpened);
      return (hermes: hermes, chat: chat, send: send);
    }

    // The connection manager builds its own Hermes client, so the fake
    // server is injected as the default http client of the whole test.
    void chatTest(String name, Future<void> Function(_Started t) body) {
      test(name, () async {
        final hermes = _FakeHermes();
        await http.runWithClient(() async {
          await body(await startChat(hermes));
        }, () => hermes.client);
      });
    }

    List<Message> assistantRows(StreamingChatService chat) => chat
        .currentConversation!.messages
        .where((m) => m.role == MessageRole.assistant)
        .toList();

    chatTest('loading ends within 1 s, the partial text is kept as stopped '
        'and the run is stopped', (t) async {
      expect(t.chat.isLoading, isTrue);
      expect(t.chat.canCancelRuntime, isTrue);
      t.hermes.sse('run.started', {'run_id': 'run_abc'});
      t.hermes.sse('assistant.delta',
          {'run_id': 'run_abc', 'message_id': 'm1', 'delta': 'Once upon'});
      await _until(() => t.chat.currentConversation!.messages
          .any((m) => m.content.contains('Once upon')));

      final watch = Stopwatch()..start();
      t.chat.stopGeneration();
      expect(t.chat.isLoading, isFalse);
      await t.send.timeout(const Duration(seconds: 1));
      expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
      expect(t.chat.isLoading, isFalse);

      final stopped = assistantRows(t.chat).last;
      expect(stopped.content, 'Once upon');
      expect(stopped.metadata?['stopped'], isTrue);
      expect(stopped.isStreaming, isFalse);

      await _until(() => t.hermes.stopCalls.isNotEmpty);
      expect(t.hermes.stopCalls.single.url.path, '/v1/runs/run_abc/stop');
    });

    chatTest('no further events of the stopped turn are applied', (t) async {
      t.hermes.sse('run.started', {'run_id': 'run_abc'});
      t.hermes.sse('assistant.delta',
          {'run_id': 'run_abc', 'message_id': 'm1', 'delta': 'Once'});
      await _until(() => t.chat.currentConversation!.messages
          .any((m) => m.content.contains('Once')));
      t.chat.stopGeneration();
      await t.send.timeout(const Duration(seconds: 1));
      final rows = t.chat.currentConversation!.messages.length;

      t.hermes.sse('tool.started', {'run_id': 'run_abc', 'tool_name': 'x'});
      t.hermes.sse('assistant.delta', {'run_id': 'run_abc', 'delta': ' LATE'});
      t.hermes.sse('assistant.completed',
          {'run_id': 'run_abc', 'content': 'Once LATE'});
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(t.chat.currentConversation!.messages.length, rows);
      expect(assistantRows(t.chat).last.content, 'Once');
      expect(t.chat.isLoading, isFalse);
    });

    chatTest('stopping before any text still ends loading', (t) async {
      t.chat.stopGeneration();
      await t.send.timeout(const Duration(seconds: 1));
      expect(t.chat.isLoading, isFalse);
      expect(assistantRows(t.chat).last.metadata?['stopped'], isTrue);
    });

    chatTest('does nothing when no reply is running', (t) async {
      t.chat.stopGeneration();
      await t.send;
      final rows = t.chat.currentConversation!.messages.length;
      t.chat.stopGeneration();
      expect(t.chat.currentConversation!.messages.length, rows);
    });
  });
}
