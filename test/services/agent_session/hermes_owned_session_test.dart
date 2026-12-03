import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/models/conversation.dart';
import 'package:pistisai/services/agent_session/hermes_owned_session.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';

/// `POST /api/sessions` in [HermesOwnedSessionApi.create] (#1415).
///
/// The desktop app used to send a hard-coded title (`pistisai`), so once a
/// session with that title existed every later create was refused with HTTP
/// 400 `invalid_title` and the turn failed with "check Settings". `create`
/// now reports the runtime's explanation and the existing session id, so the
/// caller can adopt the session instead of failing the turn.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const baseUrl = 'http://127.0.0.1:8642';

  HermesOwnedSessionApi api(MockClient client) => HermesOwnedSessionApi(
        baseUrl: baseUrl,
        headers: () => const {'Content-Type': 'application/json'},
        client: client,
      );

  const invalidTitleBody =
      '{"error":{"message":"Title \'pistisai\' is already in use by '
      'session api_1795962239_c546fda7","type":"invalid_request_error",'
      '"param":null,"code":"invalid_title"}}';

  group('create() body', () {
    test('sends no title when none is given, so Hermes generates one',
        () async {
      Map<String, Object?>? sent;
      final client = MockClient((request) async {
        sent = jsonDecode(request.body) as Map<String, Object?>;
        return http.Response(
          '{"object":"hermes.session","session":{"id":"api_1"}}',
          201,
        );
      });

      final result = await api(client).create();

      expect(sent, {'source': 'api_server'});
      expect(result, isA<HermesSessionCreated>());
      expect((result as HermesSessionCreated).sessionId, 'api_1');
    });

    test('sends the title only when one is supplied', () async {
      Map<String, Object?>? sent;
      final client = MockClient((request) async {
        sent = jsonDecode(request.body) as Map<String, Object?>;
        return http.Response(
          '{"object":"hermes.session","session":{"id":"api_1"}}',
          201,
        );
      });

      await api(client).create(title: 'conv_1');

      expect(sent, {'source': 'api_server', 'title': 'conv_1'});
    });
  });

  group('create() result', () {
    test('(a) 201 returns the created session id', () async {
      final client = MockClient((request) async => http.Response(
            '{"object":"hermes.session","session":{"id":"api_new"}}',
            201,
          ));

      final result = await api(client).create();

      expect(result, isA<HermesSessionCreated>());
      expect((result as HermesSessionCreated).sessionId, 'api_new');
    });

    test('(b) 400 invalid_title carries the existing session id to adopt',
        () async {
      final client =
          MockClient((request) async => http.Response(invalidTitleBody, 400));

      final result = await api(client).create(title: 'pistisai');

      expect(result, isA<HermesSessionTitleTaken>());
      final taken = result as HermesSessionTitleTaken;
      expect(taken.sessionId, 'api_1795962239_c546fda7');
      expect(taken.message, contains('already in use'));
    });

    test('(c) 400 other error surfaces the runtime message', () async {
      const body = '{"error":{"message":"Request body could not be parsed",'
          '"type":"invalid_request_error","param":null,'
          '"code":"invalid_request"}}';
      final client =
          MockClient((request) async => http.Response(body, 400));

      final result = await api(client).create(title: 'x');

      expect(result, isA<HermesSessionCreateFailed>());
      final failed = result as HermesSessionCreateFailed;
      expect(failed.statusCode, 400);
      expect(failed.message, contains('Request body could not be parsed'));
    });

    test('a 500 does not surface a response body', () async {
      final client =
          MockClient((request) async => http.Response('nope', 500));

      final result = await api(client).create();

      expect(result, isA<HermesSessionCreateFailed>());
      final failed = result as HermesSessionCreateFailed;
      expect(failed.message, isNull);
    });
  });

  group('sessionIdFromInvalidTitle', () {
    test('reads the id out of the runtime message', () {
      expect(
        sessionIdFromInvalidTitle(
          "Title 'pistisai' is already in use by session "
          'api_1795962239_c546fda7',
        ),
        'api_1795962239_c546fda7',
      );
    });

    test('tolerates trailing punctuation', () {
      expect(
        sessionIdFromInvalidTitle(
          "Title 'x' is already in use by session api_123.",
        ),
        'api_123',
      );
    });

    test('returns null when the message names no session', () {
      expect(sessionIdFromInvalidTitle("Title 'x' is already in use"), isNull);
    });
  });

  group('ensureOwnedSession', () {
    test('adopts the existing session on invalid_title instead of failing',
        () async {
      final paths = <String>[];
      final client = MockClient((request) async {
        paths.add('${request.method} ${request.url.path}');
        return http.Response(invalidTitleBody, 400);
      });
      final service = HermesStreamingService(client: client);
      addTearDown(service.dispose);

      final id = await service.ensureOwnedSession(
        Conversation.pistisaiChannelId,
        title: 'pistisai',
      );

      expect(id, 'api_1795962239_c546fda7');
      expect(
        service.runtimeSessionIdFor(Conversation.pistisaiChannelId),
        'api_1795962239_c546fda7',
      );
      expect(service.lastSessionCreateError, isNull);

      // The mapping is now bound, so a later send reuses it without another
      // create (the DB-reset recovery creates exactly once).
      final again = await service.ensureOwnedSession(
        Conversation.pistisaiChannelId,
        title: 'pistisai',
      );
      expect(again, 'api_1795962239_c546fda7');
      expect(paths.where((p) => p == 'POST /api/sessions'), hasLength(1));
    });

    test('without a title it sends none and binds the generated session',
        () async {
      Map<String, Object?>? sent;
      final client = MockClient((request) async {
        sent = jsonDecode(request.body) as Map<String, Object?>;
        return http.Response(
          '{"object":"hermes.session","session":{"id":"api_9"}}',
          201,
        );
      });
      final service = HermesStreamingService(client: client);
      addTearDown(service.dispose);

      final id =
          await service.ensureOwnedSession(Conversation.pistisaiChannelId);

      expect(id, 'api_9');
      expect(sent, {'source': 'api_server'});
    });

    test('a refused create surfaces the runtime message, not check Settings',
        () async {
      const body = '{"error":{"message":"Request body could not be parsed",'
          '"type":"invalid_request_error","param":null,'
          '"code":"invalid_request"}}';
      final client =
          MockClient((request) async => http.Response(body, 400));
      final service = HermesStreamingService(client: client);
      addTearDown(service.dispose);

      final id =
          await service.ensureOwnedSession(Conversation.pistisaiChannelId);

      expect(id, isNull);
      expect(
        service.lastSessionCreateError,
        contains('Request body could not be parsed'),
      );
    });

    test('an unparseable invalid_title gets its own message', () async {
      const body =
          '{"error":{"message":"Title is already in use",'
          '"type":"invalid_request_error","param":null,'
          '"code":"invalid_title"}}';
      final client =
          MockClient((request) async => http.Response(body, 400));
      final service = HermesStreamingService(client: client);
      addTearDown(service.dispose);

      final id = await service.ensureOwnedSession(
        Conversation.pistisaiChannelId,
        title: 'pistisai',
      );

      expect(id, isNull);
      expect(service.lastSessionCreateError, contains('already exists'));
      expect(service.lastSessionCreateError, isNot(contains('check Settings')));
    });
  });
}
