import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:pistisai/database/drift_local_brain.dart' as brain;
import 'package:pistisai/services/providers/base_provider.dart' as provider;
import 'package:pistisai/services/rate_limit_manager.dart';
import 'package:pistisai/services/deployment_profile.dart';
import 'package:pistisai/services/router_server.dart';
import 'package:pistisai/services/voice/cloud_tts_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  setUpAll(() {
    HttpOverrides.global = null;
  });

  group('Hermes proxy headers (#981)', () {
    test('replaces the caller hub token with the co-resident Hermes key', () {
      final headers = RouterServer.proxyHeaders(
        {
          'authorization': '***',
          'content-type': 'application/json',
          'host': 'pc.tailnet.ts.net',
          'content-length': '12',
        },
        hermesApiKey: 'hermes-key',
      );

      expect(headers['authorization'], 'Bearer hermes-key');
      expect(headers['content-type'], 'application/json');
      expect(headers.containsKey('host'), isFalse);
      expect(headers.containsKey('content-length'), isFalse);
    });

    test('never forwards the hub token when no Hermes key is configured', () {
      final headers = RouterServer.proxyHeaders(
        const {'authorization': '***'},
        hermesApiKey: null,
      );

      expect(headers.containsKey('authorization'), isFalse);
    });

    test('fails closed when the stored hub token could not be read', () {
      expect(
        RouterServer.shouldAllowRemoteAccess(
          enabled: true,
          token: null,
        ),
        isFalse,
      );
      expect(
        RouterServer.shouldAllowRemoteAccess(
          enabled: true,
          token: 'stored-token',
        ),
        isTrue,
      );
    });
  });

  group('RouterServer local security defaults', () {
    RouterServer? server;

    tearDown(() async {
      await server?.stop();
      server = null;
    });

    test('can be constructed with default port', () async {
      server = _buildRouter(port: 0);
      expect(server, isNotNull);
    });

    // Tests 1 & 2: re-enabled — auth middleware now implemented (#422).
    test('rejects privileged local requests when no local token is available',
        () async {
      final baseUrl = await _startRouter(serverRef: (value) => server = value);

      final response = await http.post(
        baseUrl.replace(path: '/v1/chat/completions'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'model': 'glm-4-flash',
          'messages': [
            {'role': 'user', 'content': 'hello'},
          ],
        }),
      );

      expect(response.statusCode, HttpStatus.forbidden);
    });

    test('rejects privileged local requests without the configured local token',
        () async {
      final baseUrl = await _startRouter(serverRef: (value) => server = value);

      final response = await http.post(
        baseUrl.replace(path: '/v1/chat/completions'),
        headers: {
          'Authorization': 'Bearer wrong-token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'glm-4-flash',
          'messages': [
            {'role': 'user', 'content': 'hello'},
          ],
        }),
      );

      expect(response.statusCode, HttpStatus.unauthorized);
    });

    test('allows privileged local requests with the configured bearer token',
        () async {
      final baseUrl = await _startRouter(serverRef: (value) => server = value);

      final response = await http.post(
        baseUrl.replace(path: '/v1/chat/completions'),
        headers: {
          'Authorization': 'Bearer router-secret',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'glm-4-flash',
          'messages': [
            {'role': 'user', 'content': 'hello'},
          ],
        }),
      );

      expect(response.statusCode, HttpStatus.ok);
      expect(jsonDecode(response.body), containsPair('model', 'glm-4-flash'));
    });

    test('keeps health and model listing available locally without a token',
        () async {
      final baseUrl = await _startRouter(serverRef: (value) => server = value);

      final health = await http.get(baseUrl.replace(path: '/health'));
      final models = await http.get(baseUrl.replace(path: '/v1/models'));

      expect(health.statusCode, HttpStatus.ok);
      expect(health.body, 'OK');
      expect(models.statusCode, HttpStatus.ok);
      expect(jsonDecode(models.body), containsPair('object', 'list'));
    });

    group('bind address (#645)', () {
      test('defaults to loopback only', () async {
        final port = await _availableLoopbackPort();
        final server = _buildRouter(port: port);
        addTearDown(server.stop);
        await server.start();
        // Reachable on loopback.
        final ok = await http.get(Uri.parse('http://127.0.0.1:$port/health'));
        expect(ok.statusCode, HttpStatus.ok);
        // The socket is bound to loopback, not all interfaces.
        expect(server.boundAddressForTest, InternetAddress.loopbackIPv4);
      });

      // (#1579) Strengthen the default-bind test: prove the socket is not
      // listening on a non-loopback interface, so a device on the LAN or
      // tailnet cannot reach the router when neither opt-in is on.
      test('default bind is loopback and not reachable from a LAN IP (#1579)',
          () async {
        final port = await _availableLoopbackPort();
        final server = _buildRouter(port: port);
        addTearDown(server.stop);
        await server.start();

        // The bound address must be the loopback address (not anyIPv4).
        final bound = server.boundAddressForTest;
        expect(bound, isNotNull);
        expect(bound!.isLoopback, isTrue);
        expect(bound, InternetAddress.loopbackIPv4);

        // Find a non-loopback IPv4 on this machine and confirm the router
        // does not accept a connection on that interface. The test skips
        // rather than fails when the box has no LAN IP (e.g. some CI), so
        // the suite keeps working in containers.
        final interfaces = await NetworkInterface.list(
          type: InternetAddressType.IPv4,
          includeLoopback: false,
          includeLinkLocal: false,
        );
        final lan = interfaces
            .expand((i) => i.addresses)
            .where((a) => !a.isLoopback && !a.isLinkLocal)
            .firstOrNull;
        if (lan == null) {
          // No LAN interface to verify against; the loopback-only assertion
          // above is the part the requirement cares about.
          return;
        }
        final result = await Socket.connect(lan, port,
                timeout: const Duration(seconds: 2))
            .then<dynamic>((socket) {
          socket.destroy();
          return 'connected';
        }).onError((error, stack) => error.runtimeType.toString());
        expect(result, isNot('connected'),
            reason:
                'router must not be listening on $lan when LAN access is off');
      });

      // (#1579) Token guard: refuse to bind to a non-loopback address when
      // no authSecret is configured. The error names the setting so the
      // failure is actionable.
      test('non-loopback bind without a token is refused with a named error '
          'message (#1579)', () async {
        final port = await _availableLoopbackPort();
        // LAN enabled but no token: must refuse to start.
        final lanOnly = RouterServer(
          port: port,
          rateLimitManager: _TestRateLimitManager(),
          providers: {'zhipu': _EchoProvider()},
          lanAccessEnabled: true,
        );
        Object? caught;
        try {
          await lanOnly.start();
        } catch (e) {
          caught = e;
        }
        expect(caught, isA<RouterBindRequiresTokenException>(),
            reason: 'LAN-only bind without a token must throw');
        final message = caught.toString();
        expect(message, contains('token'),
            reason: 'error must name the missing token requirement');
        expect(message, contains('Remote hub access'),
            reason: 'error must name the setting that gates the bind');
        expect(lanOnly.isRunning, isFalse);

        // Tailscale-only without a token: same guard, same error shape.
        final tailscaleOnly = RouterServer(
          port: port,
          rateLimitManager: _TestRateLimitManager(),
          providers: {'zhipu': _EchoProvider()},
          tailscaleAccessEnabled: true,
        );
        caught = null;
        try {
          await tailscaleOnly.start();
        } catch (e) {
          caught = e;
        }
        expect(caught, isA<RouterBindRequiresTokenException>(),
            reason: 'Tailscale-only bind without a token must throw');

        // Loopback-only without a token: still allowed. The guard only
        // kicks in for non-loopback binds.
        final loopbackOnly = RouterServer(
          port: port,
          rateLimitManager: _TestRateLimitManager(),
          providers: {'zhipu': _EchoProvider()},
        );
        addTearDown(loopbackOnly.stop);
        await loopbackOnly.start();
        expect(loopbackOnly.boundAddressForTest,
            InternetAddress.loopbackIPv4);
      });

      test('binds all interfaces only when remote access is enabled', () async {
        final port = await _availableLoopbackPort();
        final server = RouterServer(
          port: port,
          rateLimitManager: _TestRateLimitManager(),
          providers: {'zhipu': _EchoProvider()},
          authSecret: 'router-secret',
          lanAccessEnabled: true,
        );
        addTearDown(server.stop);
        await server.start();
        expect(server.boundAddressForTest, InternetAddress.anyIPv4);
      });

      test('refuses to start silently with a non-loopback bind and no token '
          'instead of minting one in memory (#1579, replaces #804)', () async {
        // The old behaviour (#804) was to auto-mint a token so the router
        // could answer immediately. The new behaviour (#1579) is to refuse
        // to start until the caller has configured a real token — otherwise
        // Settings would display one value while the running router
        // answered with a different one.
        final port = await _availableLoopbackPort();
        final server = RouterServer(
          port: port,
          rateLimitManager: _TestRateLimitManager(),
          providers: {'zhipu': _EchoProvider()},
          lanAccessEnabled: true,
        );
        addTearDown(() async {
          // No clean shutdown — start() refused.
          await server.stop();
        });
        expect(server.authSecret, isNull);
        await expectLater(
          server.start(),
          throwsA(isA<RouterBindRequiresTokenException>()),
        );
        expect(server.isRunning, isFalse);
      });
    });

    group('error responses (#804)', () {
      test('chat completions errors do not echo exception text', () async {
        final baseUrl = await _startRouter(serverRef: (value) => server = value);

        final response = await http.post(
          baseUrl.replace(path: '/v1/chat/completions'),
          headers: {
            'Authorization': 'Bearer router-secret',
            'Content-Type': 'application/json',
          },
          body: '{not-json path=/synthetic/fixture-dir/secret.gguf',
        );

        expect(response.statusCode, HttpStatus.badRequest);
        expect(response.body, isNot(contains('/home/')));
        expect(response.body, isNot(contains('FormatException')));
        expect(response.body, isNot(contains('not-json')));
      });
    });

    group('source-IP filter for LAN vs Tailscale (#1579)', () {
      test('LAN-only admits a LAN source but refuses a Tailscale source',
          () {
        final lan = RouterServer.accessDecision(
          path: '/v1/chat/completions',
          fromLoopback: false,
          remoteAddress: '192.168.1.42',
          authorizationHeader: 'Bearer router-secret',
          authSecret: 'router-secret',
          host: 'hub.local:1337',
          method: 'POST',
          contentType: 'application/json',
          lanAccessEnabled: true,
        );
        expect(lan, isNull,
            reason: 'LAN source must reach the router when LAN is on');

        final tailscale = RouterServer.accessDecision(
          path: '/v1/chat/completions',
          fromLoopback: false,
          remoteAddress: '100.64.1.20',
          authorizationHeader: 'Bearer router-secret',
          authSecret: 'router-secret',
          host: 'pc.tailnet.ts.net',
          method: 'POST',
          contentType: 'application/json',
          lanAccessEnabled: true,
        );
        expect(tailscale, HttpStatus.forbidden,
            reason: 'Tailscale source must be refused when only LAN is on');
      });

      test('Tailscale-only admits a Tailscale source but refuses a LAN source',
          () {
        final tailscale = RouterServer.accessDecision(
          path: '/v1/chat/completions',
          fromLoopback: false,
          remoteAddress: '100.64.1.20',
          authorizationHeader: 'Bearer router-secret',
          authSecret: 'router-secret',
          host: 'pc.tailnet.ts.net',
          method: 'POST',
          contentType: 'application/json',
          tailscaleAccessEnabled: true,
        );
        expect(tailscale, isNull,
            reason: 'Tailscale source must reach the router when '
                'Tailscale is on');

        final lan = RouterServer.accessDecision(
          path: '/v1/chat/completions',
          fromLoopback: false,
          remoteAddress: '192.168.1.42',
          authorizationHeader: 'Bearer router-secret',
          authSecret: 'router-secret',
          host: 'hub.local:1337',
          method: 'POST',
          contentType: 'application/json',
          tailscaleAccessEnabled: true,
        );
        expect(lan, HttpStatus.forbidden,
            reason: 'LAN source must be refused when only Tailscale is on');
      });

      test('both opt-ins admit any non-loopback caller', () {
        for (final addr in ['192.168.1.42', '10.0.0.5', '100.64.7.8']) {
          final d = RouterServer.accessDecision(
            path: '/v1/chat/completions',
            fromLoopback: false,
            remoteAddress: addr,
            authorizationHeader: 'Bearer router-secret',
            authSecret: 'router-secret',
            host: 'hub.local:1337',
            method: 'POST',
            contentType: 'application/json',
            lanAccessEnabled: true,
            tailscaleAccessEnabled: true,
          );
          expect(d, isNull, reason: addr);
        }
      });
    });

    group('accessDecision without a configured secret', () {
      test('refuses loopback callers instead of lending them the Hermes key', () {
        // #1531: no secret means no authorized HTTP client, so a local socket
        // must not reach a private endpoint on the owner's behalf.
        expect(
          RouterServer.accessDecision(
            path: '/api/conscience/thoughts',
            fromLoopback: true,
            authorizationHeader: null,
            authSecret: null,
            host: '127.0.0.1',
            method: 'GET',
          ),
          HttpStatus.unauthorized,
        );
      });

      test('a caller-supplied header is not a credential', () {
        expect(
          RouterServer.accessDecision(
            path: '/api/sessions',
            fromLoopback: true,
            authorizationHeader: 'Bearer anything-at-all',
            authSecret: null,
            host: '127.0.0.1',
            method: 'GET',
          ),
          HttpStatus.unauthorized,
        );
      });

      test('rejects other machines on private endpoints', () {
        for (final path in [
          '/v1/chat/completions',
          '/v1/audio/speech',
          '/api/conscience/thoughts',
          '/api/channels',
          '/avatar/traits',
        ]) {
          expect(
            RouterServer.accessDecision(
              path: path,
              fromLoopback: false,
              authorizationHeader: null,
              authSecret: null,
              host: '127.0.0.1',
              method: 'GET',
            ),
            HttpStatus.forbidden,
            reason: path,
          );
        }
      });

      test('keeps public discovery paths open to other machines', () {
        for (final path in ['/health', '/v1/models', '/api/pistisai/hub']) {
          expect(
            RouterServer.accessDecision(
              path: path,
              fromLoopback: false,
              authorizationHeader: null,
              authSecret: null,
            ),
            isNull,
            reason: path,
          );
        }
      });
    });

    group('accessDecision with a configured secret', () {
      test('requires the token even from loopback', () {
        expect(
          RouterServer.accessDecision(
            path: '/v1/chat/completions',
            fromLoopback: true,
            authorizationHeader: null,
            authSecret: 'router-secret',
            host: '127.0.0.1',
            method: 'POST',
            contentType: 'application/json',
          ),
          HttpStatus.forbidden,
        );
      });

      test('accepts the right token from another machine', () {
        expect(
          RouterServer.accessDecision(
            path: '/v1/chat/completions',
            fromLoopback: false,
            authorizationHeader: 'Bearer router-secret',
            authSecret: 'router-secret',
            host: '127.0.0.1',
            method: 'POST',
            contentType: 'application/json',
            allowRemoteAccess: true,
          ),
          isNull,
        );
      });

      test('rejects a wrong token', () {
        expect(
          RouterServer.accessDecision(
            path: '/v1/chat/completions',
            fromLoopback: false,
            authorizationHeader: 'Bearer nope',
            authSecret: 'router-secret',
            host: '127.0.0.1',
            method: 'POST',
            contentType: 'application/json',
            allowRemoteAccess: true,
          ),
          HttpStatus.unauthorized,
        );
      });

      test('rejects a guess that differs only in its last character', () {
        expect(
          RouterServer.accessDecision(
            path: '/v1/chat/completions',
            fromLoopback: false,
            authorizationHeader: 'Bearer router-secreX',
            authSecret: 'router-secret',
            host: '127.0.0.1',
            method: 'POST',
            contentType: 'application/json',
            allowRemoteAccess: true,
          ),
          HttpStatus.unauthorized,
        );
      });
    });

    group('bearer comparison is constant time (#1536)', () {
      test('returns true only for the identical string', () {
        expect(RouterServer.constantTimeEquals('router-secret', 'router-secret'),
            isTrue);
        expect(RouterServer.constantTimeEquals('router-secret', 'router-secreX'),
            isFalse);
        expect(RouterServer.constantTimeEquals('router-secreX', 'router-secret'),
            isFalse);
      });

      test('does not short-circuit on a length mismatch', () {
        // A first-byte comparison would answer immediately here; the helper
        // must still fold the difference in and answer false.
        expect(RouterServer.constantTimeEquals('a', 'abcdefghijklmnop'), isFalse);
        expect(RouterServer.constantTimeEquals('abcdefghijklmnop', 'a'), isFalse);
        expect(RouterServer.constantTimeEquals('', 'router-secret'), isFalse);
        expect(RouterServer.constantTimeEquals('', ''), isTrue);
      });
    });

    group('accessDecision Host / Origin / Content-Type (#805)', () {
      test('rejects a non-loopback Host (DNS rebinding)', () {
        expect(
          RouterServer.accessDecision(
            path: '/v1/chat/completions',
            fromLoopback: true,
            authorizationHeader: null,
            authSecret: null,
            host: 'evil.example.com',
            method: 'POST',
            contentType: 'application/json',
          ),
          HttpStatus.forbidden,
        );
      });

      test('rejects a non-local Origin', () {
        expect(
          RouterServer.accessDecision(
            path: '/avatar/traits',
            fromLoopback: true,
            authorizationHeader: null,
            authSecret: null,
            host: '127.0.0.1',
            origin: 'https://evil.example.com',
            method: 'POST',
            contentType: 'application/json',
          ),
          HttpStatus.forbidden,
        );
      });

      test('rejects state-changing requests without JSON Content-Type', () {
        expect(
          RouterServer.accessDecision(
            path: '/api/conscience/thoughts',
            fromLoopback: true,
            authorizationHeader: null,
            authSecret: null,
            host: '127.0.0.1',
            method: 'POST',
            contentType: 'text/plain',
          ),
          HttpStatus.unsupportedMediaType,
        );
      });

      test('allows loopback Host, local Origin, and JSON Content-Type with a secret', () {
        expect(
          RouterServer.accessDecision(
            path: '/v1/chat/completions',
            fromLoopback: true,
            authorizationHeader: 'Bearer router-secret',
            authSecret: 'router-secret',
            host: 'localhost:1337',
            origin: 'http://127.0.0.1:8080',
            method: 'POST',
            contentType: 'application/json; charset=utf-8',
          ),
          isNull,
        );
      });

      test('skips Host check when remote access is enabled', () {
        expect(
          RouterServer.accessDecision(
            path: '/v1/chat/completions',
            fromLoopback: false,
            authorizationHeader: 'Bearer router-secret',
            authSecret: 'router-secret',
            host: '100.64.1.20:1337',
            method: 'POST',
            contentType: 'application/json',
            allowRemoteAccess: true,
          ),
          isNull,
        );
      });
    });

    group('request body size limit (#1536)', () {
      /// Posts over a raw socket so the test controls the framing: a declared
      /// Content-Length with no body, or a chunked upload that keeps going
      /// after the server has answered 413. Returns (status, body).
      Future<(int, Map<String, dynamic>)> postRaw(
        Uri baseUrl,
        String path, {
        int? declaredLength,
        int chunkedTotal = 0,
      }) async {
        final socket = await Socket.connect(baseUrl.host, baseUrl.port);
        final received = <int>[];
        final answered = Completer<void>();
        socket.listen(
          (data) {
            received.addAll(data);
            if (!answered.isCompleted && received.contains(0x7d)) {
              answered.complete();
            }
          },
          onDone: () {
            if (!answered.isCompleted) answered.complete();
          },
          onError: (Object _) {
            if (!answered.isCompleted) answered.complete();
          },
        );
        final framing = declaredLength != null
            ? 'Content-Length: $declaredLength'
            : 'Transfer-Encoding: chunked';
        socket.write('POST $path HTTP/1.1\r\n'
            'Host: 127.0.0.1:${baseUrl.port}\r\n'
            'Authorization: Bearer router-secret\r\n'
            'Content-Type: application/json\r\n'
            '$framing\r\n\r\n');
        try {
          const chunk = 64 * 1024;
          final payload = List<int>.filled(chunk, 0x20);
          var sent = 0;
          final total = declaredLength ?? chunkedTotal;
          while (sent < total) {
            final n = total - sent < chunk ? total - sent : chunk;
            final part = n == chunk ? payload : payload.sublist(0, n);
            if (declaredLength == null) {
              socket.add(utf8.encode('${n.toRadixString(16)}\r\n'));
              socket.add(part);
              socket.add(const [13, 10]);
            } else {
              socket.add(part);
            }
            sent += n;
            await socket.flush();
          }
          if (declaredLength == null) socket.write('0\r\n\r\n');
          await socket.flush();
        } catch (_) {
          // The server may answer 413 and drop the upload midway.
        }
        await answered.future.timeout(const Duration(seconds: 15));
        socket.destroy();
        final text = utf8.decode(received, allowMalformed: true);
        final status = int.parse(text.split(' ')[1]);
        final bodyText = text.substring(text.indexOf('\r\n\r\n') + 4);
        final jsonStart = bodyText.indexOf('{');
        final jsonEnd = bodyText.lastIndexOf('}');
        return (
          status,
          jsonDecode(bodyText.substring(jsonStart, jsonEnd + 1))
              as Map<String, dynamic>,
        );
      }

      test('limits are 8 MiB under /v1 and 1 MiB elsewhere', () {
        expect(RouterServer.bodyLimitForPath('/v1/chat/completions'),
            8 * 1024 * 1024);
        expect(RouterServer.bodyLimitForPath('/api/conscience/thoughts'),
            1024 * 1024);
        expect(RouterServer.bodyLimitForPath('/cache/stats'), 1024 * 1024);
        expect(RouterServer.bodyLimitForPath('/v1evil'), 1024 * 1024);
      });

      test('refuses a declared Content-Length over the cap with 413',
          () async {
        final baseUrl =
            await _startRouter(serverRef: (value) => server = value);

        final (status, body) = await postRaw(
          baseUrl,
          '/api/pistisai/messages',
          declaredLength: 2 * 1024 * 1024,
        );

        expect(status, HttpStatus.requestEntityTooLarge);
        expect(body['max_bytes'], 1024 * 1024);
      });

      test('cuts off a chunked body over the 1 MiB cap with 413', () async {
        final baseUrl =
            await _startRouter(serverRef: (value) => server = value);

        final (status, body) = await postRaw(
          baseUrl,
          '/api/pistisai/messages',
          chunkedTotal: 1024 * 1024 + 1,
        );

        expect(status, HttpStatus.requestEntityTooLarge);
        expect(body['max_bytes'], 1024 * 1024);
      });

      test('cuts off a chunked body over the 8 MiB cap under /v1', () async {
        final baseUrl =
            await _startRouter(serverRef: (value) => server = value);

        final (status, body) = await postRaw(
          baseUrl,
          '/v1/chat/completions',
          chunkedTotal: 8 * 1024 * 1024 + 1,
        );

        expect(status, HttpStatus.requestEntityTooLarge);
        expect(body['max_bytes'], 8 * 1024 * 1024);
      });

      test('a 2 MiB chat request still reaches the handler under /v1',
          () async {
        final baseUrl =
            await _startRouter(serverRef: (value) => server = value);
        final padding = 'a' * (2 * 1024 * 1024);

        final response = await http.post(
          baseUrl.replace(path: '/v1/chat/completions'),
          headers: {
            'Authorization': 'Bearer router-secret',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': 'glm-4-flash',
            'messages': [
              {'role': 'user', 'content': padding},
            ],
          }),
        );

        expect(response.statusCode, HttpStatus.ok);
      });
    });

    test('advertises the local Hermes model once its provider is registered',
        () async {
      // #1579: with no cloud consent the router served only cloud adapters,
      // so `/v1/models` answered an empty list even though the app has a
      // co-resident Hermes gateway. Registering the local provider must make
      // the catalog honest, without needing cloud consent.
      final baseUrl = await _startRouter(
        serverRef: (value) => server = value,
        providers: {'hermes': _EchoProvider()},
        cloudLlmAllowed: () async => false,
      );

      final response = await http.get(baseUrl.replace(path: '/v1/models'));
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final data = (body['data'] as List<dynamic>).cast<Map<String, dynamic>>();

      expect(response.statusCode, HttpStatus.ok);
      expect(data.map((m) => m['id']), contains('hermes-agent'));
      expect(
        data.where((m) => m['id'] == 'hermes-agent').single['owned_by'],
        'hermes',
      );
      // The filter still holds: no unregistered cloud model may appear.
      expect(data.map((m) => m['id']), isNot(contains('gpt-4-turbo')));
    });

    test('lists only models whose provider is registered', () async {
      final baseUrl = await _startRouter(serverRef: (value) => server = value);

      final response = await http.get(baseUrl.replace(path: '/v1/models'));
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final data = (body['data'] as List<dynamic>).cast<Map<String, dynamic>>();

      expect(data, isNotEmpty);
      expect(data.map((m) => m['owned_by']).toSet(), {'zhipu'});
      expect(data.map((m) => m['id']), contains('glm-4-flash'));
    });

    test('answers a client error for a model of an unregistered provider',
        () async {
      final baseUrl = await _startRouter(serverRef: (value) => server = value);

      for (final model in ['gpt-4-turbo', 'no-such-model']) {
        final response = await http.post(
          baseUrl.replace(path: '/v1/chat/completions'),
          headers: {
            'Authorization': 'Bearer router-secret',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': model,
            'messages': [
              {'role': 'user', 'content': 'hello'},
            ],
          }),
        );

        expect(response.statusCode, HttpStatus.notFound, reason: model);
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final error = body['error'] as Map<String, dynamic>;
        expect(error['code'], 'model_not_found');
      }
    });

    test('advertises an unauthenticated primary hub discovery document',
        () async {
      final baseUrl = await _startRouter(serverRef: (value) => server = value);

      final response =
          await http.get(baseUrl.replace(path: '/api/pistisai/hub'));
      expect(response.statusCode, HttpStatus.ok);
      final dynamic body = jsonDecode(response.body);
      expect(body, containsPair('role', 'primary_hub'));
      expect(body, containsPair('product', 'Pistisai'));
      expect(body, containsPair('hermesPort', 8642));
      expect(body, containsPair('clientsMustUseHub', true));
      expect(body, containsPair('routerPort', baseUrl.port));
    });

    test('refuses cloud LLM completions when consent is not granted', () async {
      final baseUrl = await _startRouter(
        serverRef: (value) => server = value,
        cloudLlmAllowed: () async => false,
      );

      final response = await http.post(
        baseUrl.replace(path: '/v1/chat/completions'),
        headers: {
          'Authorization': 'Bearer router-secret',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'glm-4-flash',
          'messages': [
            {'role': 'user', 'content': 'hello'},
          ],
        }),
      );

      expect(response.statusCode, HttpStatus.forbidden);
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final error = body['error'] as Map<String, dynamic>;
      expect(error['code'], 'cloud_llm_consent_required');
    });

    test('sealed profile refuses a cloud provider that is not DPA-backed',
        () async {
      final baseUrl = await _startRouter(
        serverRef: (value) => server = value,
        deploymentProfile: () async => DeploymentProfile.sealed,
      );

      final response = await http.post(
        baseUrl.replace(path: '/v1/chat/completions'),
        headers: {
          'Authorization': 'Bearer router-secret',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'glm-4-flash',
          'messages': [
            {'role': 'user', 'content': 'hello'},
          ],
        }),
      );

      expect(response.statusCode, HttpStatus.forbidden);
      final error = (jsonDecode(response.body)
          as Map<String, dynamic>)['error'] as Map<String, dynamic>;
      expect(error['code'], 'sealed_profile_provider_not_allowed');
    });

    test('personal profile still serves a consented cloud provider',
        () async {
      final baseUrl = await _startRouter(
        serverRef: (value) => server = value,
        deploymentProfile: () async => DeploymentProfile.personal,
      );

      final response = await http.post(
        baseUrl.replace(path: '/v1/chat/completions'),
        headers: {
          'Authorization': 'Bearer router-secret',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'glm-4-flash',
          'messages': [
            {'role': 'user', 'content': 'hello'},
          ],
        }),
      );

      expect(response.statusCode, HttpStatus.ok);
    });

    test('refuses Microsoft speech when consent is not granted', () async {
      var edgeTtsInvoked = false;
      final baseUrl = await _startRouter(
        serverRef: (value) => server = value,
        microsoftSpeechAllowed: () async => false,
        ttsService: CloudTtsService(
          isAllowed: () async => true,
          processRunner: (
            executable,
            arguments, {
            Map<String, String>? environment,
            bool runInShell = false,
          }) async {
            edgeTtsInvoked = true;
            return ProcessResult(0, 0, '', '');
          },
        ),
      );

      final response = await http.post(
        baseUrl.replace(path: '/v1/audio/speech'),
        headers: {
          'Authorization': 'Bearer router-secret',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'input': 'hello from the cloud'}),
      );

      expect(response.statusCode, HttpStatus.forbidden);
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final error = body['error'] as Map<String, dynamic>;
      expect(error['code'], 'microsoft_speech_consent_required');
      expect(edgeTtsInvoked, isFalse);
    });
  });
}

RouterServer _buildRouter({
  required int port,
  Future<bool> Function()? cloudLlmAllowed,
  Future<DeploymentProfile> Function()? deploymentProfile,
  Future<bool> Function()? microsoftSpeechAllowed,
  CloudTtsService? ttsService,
  Map<String, provider.LlmProvider>? providers,
}) {
  return RouterServer(
    port: port,
    rateLimitManager: _TestRateLimitManager(),
    providers: providers ?? {'zhipu': _EchoProvider()},
    authSecret: 'router-secret',
    // Existing suite exercises registered providers with consent granted.
    cloudLlmAllowed: cloudLlmAllowed ?? () async => true,
    deploymentProfile: deploymentProfile,
    microsoftSpeechAllowed: microsoftSpeechAllowed,
    ttsService: ttsService,
  );
}

Future<Uri> _startRouter({
  required void Function(RouterServer server) serverRef,
  Future<bool> Function()? cloudLlmAllowed,
  Future<DeploymentProfile> Function()? deploymentProfile,
  Future<bool> Function()? microsoftSpeechAllowed,
  CloudTtsService? ttsService,
  Map<String, provider.LlmProvider>? providers,
}) async {
  final port = await _availableLoopbackPort();
  final server = _buildRouter(
    port: port,
    cloudLlmAllowed: cloudLlmAllowed,
    deploymentProfile: deploymentProfile,
    microsoftSpeechAllowed: microsoftSpeechAllowed,
    ttsService: ttsService,
    providers: providers,
  );
  serverRef(server);
  await server.start();
  return Uri.parse('http://127.0.0.1:$port');
}

Future<int> _availableLoopbackPort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

class _TestRateLimitManager implements RateLimitManager {
  @override
  brain.LocalBrain get db => throw UnimplementedError();

  @override
  Future<void> endRequest(String modelId) async {}

  @override
  Future<String> getAvailableModel(
    String requestedModelId, {
    bool allowCloudModels = false,
  }) async {
    return requestedModelId;
  }

  @override
  Future<bool> isAvailable(String modelId) async => true;

  @override
  Future<void> startRequest(String modelId) async {}

  @override
  Future<void> syncFromHeader(String modelId, int remaining) async {}

  @override
  Stream<List<brain.ModelCapacityData>> watchCapacities() =>
      const Stream.empty();
}

class _EchoProvider implements provider.LlmProvider {
  @override
  String get baseUrl => 'http://127.0.0.1:0';

  @override
  String get name => 'test-echo';

  @override
  Future<provider.CompletionResponse> complete(
    provider.CompletionRequest request,
  ) async {
    return provider.CompletionResponse(
      id: 'chatcmpl-test',
      object: 'chat.completion',
      created: 0,
      model: request.model,
      choices: [
        provider.Choice(
          index: 0,
          message: provider.Message(role: 'assistant', content: 'hello'),
          finishReason: 'stop',
        ),
      ],
    );
  }

  @override
  Stream<provider.StreamEvent> streamCompletion(
    provider.CompletionRequest request,
  ) {
    return Stream.value(provider.StreamEvent(data: '{"done":true}'));
  }
}
