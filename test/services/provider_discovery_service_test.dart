import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/models/provider_configuration.dart';
import 'package:pistisai/services/hermes/hermes_endpoint_resolver.dart';
import 'package:pistisai/services/provider_discovery_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Hermes resolver reports agent API when /health answers', () async {
    final resolver = HermesEndpointResolver(
      probe: (uri) async {
        if (uri.path == '/health' || uri.path == '/v1/models') {
          return 200;
        }
        return null;
      },
      listServePorts: () async => <int>[],
    );

    final resolution = await resolver.resolve(
      savedUrl: 'http://127.0.0.1:18642',
    );
    expect(resolution.isAgentApi, isTrue);
    expect(resolution.url, 'http://127.0.0.1:18642');
  });

  test('graceful degradation when Hermes probes fail', () async {
    final resolver = HermesEndpointResolver(
      probe: (_) async => null,
      listServePorts: () async => <int>[],
    );
    final resolution = await resolver.resolve(
      savedUrl: 'http://127.0.0.1:9',
    );
    expect(resolution.isAgentApi, isFalse);
    expect(resolution.kind, HermesEndpointKind.unreachable);

    final discovery = ProviderDiscoveryService(hermesResolver: resolver);
    final runtimes = await discovery.scanForAgentRuntimes();
    expect(
      runtimes.where((p) => p.type == ProviderType.hermes),
      isEmpty,
    );
  });

  group('countLoadedModels', () {
    ProviderInfo provider(ProviderType type, String url) => ProviderInfo(
          id: 'p',
          name: 'p',
          type: type,
          url: url,
          isAvailable: true,
        );

    test('non-loopback provider URL makes no HTTP call and returns 0',
        () async {
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        return http.Response('{"models":[{"name":"m"}],"data":[{}]}', 200);
      });
      for (final p in [
        provider(ProviderType.ollama, 'http://192.0.2.10:11434'),
        provider(ProviderType.ollama, 'https://example.com'),
        provider(ProviderType.lmStudio, 'http://example.com:1234/v1/models'),
      ]) {
        expect(await countLoadedModels(p, client: client), 0);
      }
      expect(calls, 0);
    });

    test('loopback providers are queried and counted', () async {
      final seen = <Uri>[];
      final client = MockClient((request) async {
        seen.add(request.url);
        return http.Response(
          request.url.path == '/api/ps'
              ? '{"models":[{"name":"a"},{"name":"b"}]}'
              : '{"data":[{"id":"x"}]}',
          200,
        );
      });
      expect(
        await countLoadedModels(
          provider(ProviderType.ollama, 'http://127.0.0.1:11434'),
          client: client,
        ),
        2,
      );
      expect(
        await countLoadedModels(
          provider(ProviderType.lmStudio, 'http://localhost:1234/v1/models'),
          client: client,
        ),
        1,
      );
      expect(seen.length, 2);
    });
  });
}
