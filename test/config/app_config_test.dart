import 'package:pistisai/config/app_config.dart';
import 'package:pistisai/services/admin/admin_endpoint_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('paired-device transport remains enabled', () {
    expect(AppConfig.skipDeviceIdentity, isFalse);
  });

  test('desktop hub discovery constants stay aligned with the router', () {
    expect(AppConfig.defaultRouterPort, 1337);
    expect(AppConfig.hubPath, '/api/pistisai/hub');
  });

  group('normalizeHermesUrl', () {
    test('adds the default port to loopback URLs that stripped it', () {
      expect(
        AppConfig.normalizeHermesUrl('http://127.0.0.1'),
        'http://127.0.0.1:8642',
      );
      expect(
        AppConfig.normalizeHermesUrl('http://localhost'),
        'http://localhost:8642',
      );
    });

    test('keeps an explicit Hermes port and remote HTTPS URLs', () {
      expect(
        AppConfig.normalizeHermesUrl('http://127.0.0.1:8642'),
        'http://127.0.0.1:8642',
      );
      expect(
        AppConfig.normalizeHermesUrl('http://127.0.0.1:51910'),
        'http://127.0.0.1:51910',
      );
      expect(
        AppConfig.normalizeHermesUrl('https://app.pistisai.app/hermes'),
        'https://app.pistisai.app/hermes',
      );
    });

    test('empty input falls back to the default Hermes URL', () {
      expect(AppConfig.normalizeHermesUrl(''), AppConfig.defaultHermesUrl);
      expect(AppConfig.normalizeHermesUrl('   '), AppConfig.defaultHermesUrl);
    });
  });

  // ---- #1580 ----

  group('admin endpoint resolution', () {
    setUp(AppConfig.resetAdminEndpointCache);
    tearDown(() {
      AppConfig.resetAdminEndpointCache();
      AppConfig.debugSetAdminEndpointResolver(AdminEndpointResolver());
    });

    test('falls back to the compile-time default when nothing answered',
        () async {
      AppConfig.debugSetAdminEndpointResolver(AdminEndpointResolver(
        probe: (_) async => null,
        listServePorts: () async => const <int>[],
      ));

      final resolution = await AppConfig.resolveAdminEndpoint(
        hermesUrl: 'http://127.0.0.1:8642',
      );

      expect(resolution.kind, AdminEndpointKind.unavailable);
      expect(AppConfig.isAdminEndpointAvailable, isFalse);
      expect(AppConfig.adminServerUrlDesktop,
          AppConfig.adminServerUrlFallbackDesktop);
      expect(AppConfig.adminEndpointReason, contains('127.0.0.1:8080'));
    });

    test('exposes a resolved URL when the probe finds one', () async {
      AppConfig.debugSetAdminEndpointResolver(AdminEndpointResolver(
        probe: (uri) async =>
            uri.path == '/api/health' && uri.port == 8642 ? 200 : null,
        listServePorts: () async => const <int>[],
      ));

      await AppConfig.resolveAdminEndpoint(hermesUrl: 'http://127.0.0.1:8642');

      expect(AppConfig.isAdminEndpointAvailable, isTrue);
      expect(AppConfig.adminServerUrlDesktop, 'http://127.0.0.1:8642');
    });

    test('resetAdminEndpointCache drops the cached probe result', () async {
      AppConfig.debugSetAdminEndpointResolver(AdminEndpointResolver(
        probe: (_) async => null,
        listServePorts: () async => const <int>[],
      ));

      await AppConfig.resolveAdminEndpoint();
      expect(AppConfig.adminEndpointReason, isNotNull);

      AppConfig.resetAdminEndpointCache();
      expect(AppConfig.adminEndpointReason, isNull);
      expect(AppConfig.adminServerUrlDesktop,
          AppConfig.adminServerUrlFallbackDesktop);
    });
  });
}
