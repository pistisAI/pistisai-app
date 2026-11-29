import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/database/local_brain_key_store.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/conversation_storage_service.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';
import 'package:pistisai/services/local_conversation_storage.dart';
import 'package:pistisai/services/settings_preference_service.dart'
    hide BackendType;
import 'package:pistisai/services/streaming_chat_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_services.dart';

/// Disposing the chat service while a shared-channel transcript read is still
/// running must not notify listeners afterwards (#1212).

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

/// A Hermes API server whose transcript read is held open until the test
/// completes it.
class _FakeHermes {
  _FakeHermes() {
    chatStream = StreamController<List<int>>();
    client = MockClient.streaming((request, body) async {
      final path = request.url.path;
      if (request.method == 'POST' && path == '/api/sessions') {
        return _json('{"session":{"id":"api_1"}}', 201);
      }
      if (request.method == 'POST' &&
          path == '/api/sessions/api_1/chat/stream') {
        return http.StreamedResponse(chatStream.stream, 200);
      }
      if (request.method == 'GET' && path == '/api/sessions/api_1/messages') {
        transcriptReads++;
        await transcript.future;
        return _json(
          '{"session_id":"api_1","data":[{"id":"api_1-1","role":"assistant",'
          '"content":"from another device","timestamp":4102444800}]}',
          200,
        );
      }
      return _json('{}', 404);
    });
  }

  late final StreamController<List<int>> chatStream;
  late final http.Client client;
  final Completer<void> transcript = Completer<void>();
  int transcriptReads = 0;
  bool streamOpened = false;

  http.StreamedResponse _json(String body, int status) =>
      http.StreamedResponse(Stream.value(utf8.encode(body)), status);

  void sse(String name, Map<String, Object?> data) {
    chatStream.add(utf8.encode('event: $name\ndata: ${jsonEncode(data)}\n\n'));
  }
}

Future<void> _until(bool Function() done) async {
  final until = DateTime.now().add(const Duration(seconds: 5));
  while (!done() && DateTime.now().isBefore(until)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('a transcript read that finishes after dispose does not notify',
      () async {
    final hermes = _FakeHermes();
    await http.runWithClient(() async {
      final temp = await Directory.systemTemp.createTemp('pistisai-dispose-');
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
      await _until(
          () => chat.currentConversation != null && chat.isStorageReady);

      // One finished turn gives the channel a runtime session; the sync that
      // follows reads the transcript, which the fake holds open.
      final send = chat.sendMessage('hello');
      await _until(() => hermes.chatStream.hasListener);
      hermes.sse('run.started', {'run_id': 'run_1'});
      hermes.sse('assistant.completed', {
        'run_id': 'run_1',
        'message_id': 'm1',
        'content': 'hi',
      });
      await hermes.chatStream.close();
      await send.timeout(const Duration(seconds: 5));
      await _until(() => hermes.transcriptReads > 0);
      expect(hermes.transcriptReads, greaterThan(0),
          reason: 'the transcript read must be in flight');

      var notifications = 0;
      chat.addListener(() => notifications++);
      chat.dispose();

      hermes.transcript.complete();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(notifications, 0);
    }, () => hermes.client);
  });
}
