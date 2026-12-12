import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/admin/admin_endpoint_resolver.dart';

void main() {
  group('AdminEndpointResolver', () {
    test('loopback 8080 wins when it answers', () async {
      final resolver = AdminEndpointResolver(
        probe: (Uri uri) async {
          if (uri.port == 8080 && uri.path == '/api/health') {
            return 200;
          }
          return null;
        },
        listServePorts: () async => const <int>[51910],
      );

      final result = await resolver.resolve(
        defaultBaseUrl: 'http://127.0.0.1:8080',
      );

      expect(result.isAvailable, isTrue);
      expect(result.url, 'http://127.0.0.1:8080');
      expect(result.kind, AdminEndpointKind.available);
    });

    test('falls back to the resolved Hermes URL when 8080 is closed',
        () async {
      final resolver = AdminEndpointResolver(
        probe: (Uri uri) async {
          if (uri.port == 8642 && uri.path == '/api/health') {
            return 401;
          }
          return null;
        },
        listServePorts: () async => const <int>[],
      );

      final result = await resolver.resolve(
        defaultBaseUrl: 'http://127.0.0.1:8080',
        hermesUrl: 'http://127.0.0.1:8642',
      );

      expect(result.isAvailable, isTrue);
      expect(result.url, 'http://127.0.0.1:8642');
      expect(result.reason, contains('8642'));
    });

    test('serves-port candidate wins when nothing else answers', () async {
      final resolver = AdminEndpointResolver(
        probe: (Uri uri) async {
          if (uri.port == 51910 && uri.path == '/api/health') {
            return 200;
          }
          return null;
        },
        listServePorts: () async => const <int>[51910],
      );

      final result = await resolver.resolve(
        defaultBaseUrl: 'http://127.0.0.1:8080',
        hermesUrl: 'http://127.0.0.1:8642',
      );

      expect(result.isAvailable, isTrue);
      expect(result.url, 'http://127.0.0.1:51910');
    });

    test('reports unavailable with a reason naming the candidates', () async {
      final resolver = AdminEndpointResolver(
        probe: (Uri uri) async => null,
        listServePorts: () async => const <int>[],
      );

      final result = await resolver.resolve(
        defaultBaseUrl: 'http://127.0.0.1:8080',
        hermesUrl: 'http://127.0.0.1:8642',
      );

      expect(result.kind, AdminEndpointKind.unavailable);
      expect(result.isAvailable, isFalse);
      expect(result.url, 'http://127.0.0.1:8080');
      expect(result.reason, contains('127.0.0.1:8080'));
      expect(result.reason, contains('127.0.0.1:8642'));
    });

    test('does not duplicate loopback 8080 and the hermes URL', () async {
      final calls = <Uri>[];
      final resolver = AdminEndpointResolver(
        probe: (Uri uri) async {
          calls.add(uri);
          return null;
        },
        listServePorts: () async => const <int>[],
      );

      await resolver.resolve(
        defaultBaseUrl: 'http://127.0.0.1:8080',
        hermesUrl: 'http://127.0.0.1:8080',
      );

      final ports = calls.map((uri) => uri.port).toSet();
      expect(ports, equals(<int>{8080}));
    });

    test('a 401 from /api/health still counts as available', () async {
      final resolver = AdminEndpointResolver(
        probe: (Uri uri) async {
          if (uri.path == '/api/health' && uri.port == 8642) return 401;
          return null;
        },
        listServePorts: () async => const <int>[],
      );

      final result = await resolver.resolve(
        defaultBaseUrl: 'http://127.0.0.1:8080',
        hermesUrl: 'http://127.0.0.1:8642',
      );

      expect(result.isAvailable, isTrue);
      expect(result.url, 'http://127.0.0.1:8642');
    });

    test('ignores hermes URL when it is empty or malformed', () async {
      final calls = <Uri>[];
      final resolver = AdminEndpointResolver(
        probe: (Uri uri) async {
          calls.add(uri);
          return null;
        },
        listServePorts: () async => const <int>[],
      );

      await resolver.resolve(
        defaultBaseUrl: 'http://127.0.0.1:8080',
        hermesUrl: '',
      );

      final ports = calls.map((uri) => uri.port).toSet();
      expect(ports, equals(<int>{8080}));
    });
  });
}
