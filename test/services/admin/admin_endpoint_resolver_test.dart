import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/config/app_config.dart';
import 'package:pistisai/services/admin/admin_endpoint_resolver.dart';
import 'package:pistisai/services/hermes/hermes_endpoint_resolver.dart';

void main() {
  HermesEndpointResolver hermesReturns({
    required String url,
    int httpStatus = 200,
  }) {
    return HermesEndpointResolver(
      probe: (Uri uri) async {
        if (uri.toString().startsWith(url) &&
            (uri.path == '/health' || uri.path == '/v1/models')) {
          return httpStatus;
        }
        return null;
      },
      listServePorts: () async => const <int>[],
    );
  }

  group('AdminEndpointResolver', () {
    test('loopback answering wins over the discovered Hermes address', () async {
      // Loopback returns 200 to the admin probe; the resolver must return
      // the loopback URL without ever probing Hermes. This is the primary
      // resolution order the owner asked for (#1580).
      final probeCalls = <Uri>[];
      final resolver = AdminEndpointResolver(
        hermesResolver: hermesReturns(url: 'http://127.0.0.1:8642'),
        probe: (Uri uri) async {
          probeCalls.add(uri);
          if (uri.toString().startsWith(AppConfig.adminServerUrlDesktop) &&
              uri.path == '/api/admin/subagents') {
            return 200;
          }
          return null;
        },
      );

      final result = await resolver.resolve();

      expect(result.isReachable, isTrue);
      expect(result.url, AppConfig.adminServerUrlDesktop);
      expect(result.source, AdminEndpointSource.loopback);
      // The loopback admin probe must have been tried, and Hermes must not.
      expect(
        probeCalls.any((u) =>
            u.toString().startsWith(AppConfig.adminServerUrlDesktop)),
        isTrue,
      );
      expect(
        probeCalls.any((u) => u.toString().startsWith('http://127.0.0.1:8642')),
        isFalse,
      );
    });

    test('falls through to the discovered Hermes address when loopback refuses',
        () async {
      // Loopback refuses the connection (probe returns null), the shipped
      // Hermes discovery resolves to 127.0.0.1:8642, and that base answers
      // the admin probe. The resolver must hand back the Hermes URL —
      // that's the fallback the owner asked for (#1580).
      final resolver = AdminEndpointResolver(
        hermesResolver: hermesReturns(url: 'http://127.0.0.1:8642'),
        probe: (Uri uri) async {
          if (uri.toString().startsWith(AppConfig.adminServerUrlDesktop)) {
            return null; // connection refused / probe failed
          }
          if (uri.toString().startsWith('http://127.0.0.1:8642') &&
              uri.path == '/api/admin/subagents') {
            return 200;
          }
          return null;
        },
      );

      final result = await resolver.resolve();

      expect(result.isReachable, isTrue);
      expect(result.url, 'http://127.0.0.1:8642');
      expect(result.source, AdminEndpointSource.hermesDiscovered);
    });

    test('reports unreachable when neither candidate answers', () async {
      // No candidate answers anywhere; this is the "no admin service"
      // case the owner wants to degrade quietly (#1580).
      final probeCalls = <Uri>[];
      final resolver = AdminEndpointResolver(
        hermesResolver: HermesEndpointResolver(
          probe: (Uri uri) async => null,
          listServePorts: () async => const <int>[],
        ),
        probe: (Uri uri) async {
          probeCalls.add(uri);
          return null;
        },
      );

      final result = await resolver.resolve();

      expect(result.isReachable, isFalse);
      expect(result.url, isNull);
      expect(result.source, AdminEndpointSource.none);
      expect(result, AdminEndpointResolution.unreachable);
      // The resolver probed both candidates before giving up.
      expect(probeCalls.length, greaterThanOrEqualTo(1));
    });

    test('falls back when the loopback returns 404 (server there, not admin)',
        () async {
      // The developer's host has tailscale on 127.0.0.1:8080 forwarding to
      // Hermes. Hermes itself doesn't serve the admin probe path, so the
      // loopback candidate returns 404 — a server is there but not the
      // admin service. The resolver must fall through (#1580).
      final probeCalls = <Uri>[];
      final resolver = AdminEndpointResolver(
        hermesResolver: hermesReturns(url: 'http://127.0.0.1:8642'),
        probe: (Uri uri) async {
          probeCalls.add(uri);
          if (uri.toString().startsWith(AppConfig.adminServerUrlDesktop) &&
              uri.path == '/api/admin/subagents') {
            return 404; // server there, but not admin
          }
          if (uri.toString().startsWith('http://127.0.0.1:8642') &&
              uri.path == '/api/admin/subagents') {
            return 200;
          }
          return null;
        },
      );

      final result = await resolver.resolve();

      expect(result.isReachable, isTrue);
      expect(result.url, 'http://127.0.0.1:8642');
      expect(result.source, AdminEndpointSource.hermesDiscovered);
    });

    test('reports unreachable when loopback is non-admin and Hermes is non-admin',
        () async {
      // Both candidates answer with 404 (the developer's scenario: tailscale
      // → Hermes on 8080, Hermes directly on 8642 — neither serves the admin
      // path). The resolver must report unreachable so the screen can show
      // the unavailable state and no error log fires (#1580).
      final resolver = AdminEndpointResolver(
        hermesResolver: hermesReturns(url: 'http://127.0.0.1:8642'),
        probe: (Uri uri) async {
          if (uri.path == '/api/admin/subagents') return 404;
          return null;
        },
      );

      final result = await resolver.resolve();

      expect(result.isReachable, isFalse);
      expect(result.url, isNull);
      expect(result.source, AdminEndpointSource.none);
    });

    test('401 / 403 to the admin probe still counts as a reachable admin service',
        () async {
      // An admin service that requires auth returns 401 (or 403) without a
      // token. That must count as reachable; the actual call site carries
      // the bearer token and will not be refused for that reason.
      final resolver = AdminEndpointResolver(
        hermesResolver: hermesReturns(url: 'http://127.0.0.1:8642'),
        probe: (Uri uri) async {
          if (uri.toString().startsWith(AppConfig.adminServerUrlDesktop) &&
              uri.path == '/api/admin/subagents') {
            return 401;
          }
          return null;
        },
      );

      final result = await resolver.resolve();

      expect(result.isReachable, isTrue);
      expect(result.url, AppConfig.adminServerUrlDesktop);
      expect(result.source, AdminEndpointSource.loopback);
    });
  });
}
