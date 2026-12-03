import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/brand/active_brand.g.dart';
import 'package:pistisai/services/egress_guard.dart';

void main() {
  group('EgressGuard.evaluate', () {
    final guard = EgressGuard(userHosts: () => {'Gateway.Example.org'});

    test('allows loopback and private-network hosts', () {
      for (final url in [
        'http://127.0.0.1:8642/v1',
        'http://localhost:11434/api',
        'http://192.168.1.20:1234/v1',
        'http://100.64.1.2:18789/',
      ]) {
        final d = guard.evaluate(Uri.parse(url));
        expect(d.allowed, isTrue, reason: url);
        expect(d.reason, EgressReason.local);
      }
    });

    test('allows registered hosts, case-insensitively', () {
      final d = guard.evaluate(Uri.parse('https://API.GitHub.com/repos'));
      expect(d.reason, EgressReason.registered);
    });

    test('allows a user-configured host', () {
      final d = guard.evaluate(Uri.parse('https://gateway.example.org/v1'));
      expect(d.reason, EgressReason.userConfigured);
    });

    test('refuses an unregistered host and names it', () {
      final d = guard.evaluate(Uri.parse('https://tracker.invalid/collect'));
      expect(d.allowed, isFalse);
      expect(d.host, 'tracker.invalid');
    });

    test('a throwing user-host callback means no user hosts', () {
      final g = EgressGuard(userHosts: () => throw StateError('x'));
      expect(
        g.evaluate(Uri.parse('https://gateway.example.org')).allowed,
        isFalse,
      );
    });
  });

  group('brand hosts', () {
    test('are read from the baked brand, not hardcoded', () {
      final hosts = EgressGuard.brandHosts();
      expect(hosts, contains(Uri.parse(activeBrand.apiBaseUrl).host));
      expect(hosts, contains(Uri.parse(activeBrand.appUrl).host));
      expect(hosts, contains(Uri.parse(activeBrand.streamingBaseUrl).host));
      expect(hosts, contains(Uri.parse(activeBrand.websiteUrl).host));
      if (activeBrand.accessTeamDomain.isNotEmpty) {
        expect(hosts, contains(activeBrand.accessTeamDomain));
      }
      expect(hosts.intersection(EgressGuard.thirdPartyHosts), isEmpty);
    });

    test('an overridden Access team host is registered too', () {
      final hosts = EgressGuard.defaultRegisteredHosts(
        null,
        'Team.Override.Example.org',
      );
      expect(hosts, contains('team.override.example.org'));
      final guard = EgressGuard(registeredHosts: hosts);
      expect(
        guard.evaluate(Uri.parse('https://team.override.example.org/')).reason,
        EgressReason.registered,
      );
      expect(EgressGuard.brandHosts(), isNot(contains('team.override.example.org')));
    });

    test('the default guard allows brand and third-party hosts', () {
      final guard = EgressGuard();
      final api = Uri.parse(activeBrand.apiBaseUrl);
      expect(guard.evaluate(api).reason, EgressReason.registered);
      expect(
        guard.evaluate(Uri.parse('https://api.github.com/x')).reason,
        EgressReason.registered,
      );
      expect(
        guard.evaluate(Uri.parse('https://tracker.invalid/')).allowed,
        isFalse,
      );
    });
  });

  group('GuardedHttpClient', () {
    test('forwards allowed requests and reports the decision', () async {
      final seen = <EgressDecision>[];
      final guard = EgressGuard(onDecision: seen.add);
      var sent = 0;
      final client = guard.wrapClient(
        MockClient((_) async {
          sent++;
          return http.Response('ok', 200);
        }),
      );
      final res = await client.get(Uri.parse('https://open.bigmodel.cn/x'));
      expect(res.statusCode, 200);
      expect(sent, 1);
      expect(seen.single.reason, EgressReason.registered);
    });

    test('refuses an unregistered host without sending', () async {
      final seen = <EgressDecision>[];
      final guard = EgressGuard(onDecision: seen.add);
      var sent = 0;
      final client = guard.wrapClient(
        MockClient((_) async {
          sent++;
          return http.Response('ok', 200);
        }),
      );
      await expectLater(
        client.get(Uri.parse('https://tracker.invalid/collect?q=secret')),
        throwsA(
          isA<EgressBlockedException>().having(
            (e) => e.host,
            'host',
            'tracker.invalid',
          ),
        ),
      );
      expect(sent, 0);
      expect(seen.single.allowed, isFalse);
      expect(seen.single.host, 'tracker.invalid');
    });

    test('a throwing sink does not change the outcome', () async {
      final guard = EgressGuard(onDecision: (_) => throw StateError('sink'));
      final client = guard.wrapClient(
        MockClient((_) async => http.Response('ok', 200)),
      );
      final res = await client.get(Uri.parse('http://127.0.0.1/x'));
      expect(res.statusCode, 200);
    });
  });

  group('Dio interceptor', () {
    test('rejects an unregistered host before any adapter runs', () async {
      final dio = EgressGuard().guardedDio();
      var reached = false;
      dio.httpClientAdapter = _FakeAdapter(() => reached = true);
      await expectLater(
        dio.get<void>('https://tracker.invalid/collect'),
        throwsA(
          isA<DioException>().having(
            (e) => e.error,
            'error',
            isA<EgressBlockedException>(),
          ),
        ),
      );
      expect(reached, isFalse);
    });

    test('lets a local request through', () async {
      final dio = EgressGuard().guardedDio();
      var reached = false;
      dio.httpClientAdapter = _FakeAdapter(() => reached = true);
      await dio.get<void>('http://127.0.0.1:8642/health');
      expect(reached, isTrue);
    });
  });
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.onFetch);

  final void Function() onFetch;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    onFetch();
    return ResponseBody.fromString('', 200);
  }

  @override
  void close({bool force = false}) {}
}
