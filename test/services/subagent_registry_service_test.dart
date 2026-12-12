import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/config/app_config.dart';
import 'package:pistisai/services/admin/admin_endpoint_resolver.dart';
import 'package:pistisai/services/subagent_registry_service.dart';

void main() {
  const base = 'http://api.example.com';

  test('every request carries the bearer token', () async {
    final seen = <String, String?>{};
    final client = MockClient((request) async {
      seen['${request.method} ${request.url.path}'] =
          request.headers['Authorization'];
      if (request.method == 'GET' &&
          request.url.path == '/api/admin/subagents') {
        return http.Response(
          jsonEncode({'success': true, 'subagents': <dynamic>[]}),
          200,
        );
      }
      return http.Response(jsonEncode({'success': false}), 200);
    });
    final service = SubagentRegistryService(
      apiBaseUrl: base,
      client: client,
      accessToken: () async => 'tok',
    );

    await service.listSubagents();
    await service.registerSubagent(subagentId: 'a', agentId: 'main');
    await service.getSubagent('a');
    await service.updateMetadata('a', label: 'x');
    await service.markRunning('a');
    await service.deleteSubagent('a');

    expect(seen, hasLength(greaterThanOrEqualTo(5)));
    for (final entry in seen.entries) {
      expect(entry.value, 'Bearer tok', reason: entry.key);
    }
  });

  test('sends no Authorization header when there is no token', () async {
    String? header = 'unset';
    final client = MockClient((request) async {
      header = request.headers['Authorization'];
      return http.Response(
        jsonEncode({'success': true, 'subagents': <dynamic>[]}),
        200,
      );
    });
    await SubagentRegistryService(
      apiBaseUrl: base,
      client: client,
      accessToken: () async => null,
    ).listSubagents();
    expect(header, isNull);
  });

  test('listSubagents throws with the status when the API refuses', () async {
    final service = SubagentRegistryService(
      apiBaseUrl: base,
      client: MockClient((_) async => http.Response('{}', 401)),
    );
    await expectLater(
      service.listSubagents(),
      throwsA(isA<SubagentRegistryException>()
          .having((e) => e.statusCode, 'statusCode', 401)),
    );
  });

  test('listSubagents throws when the API cannot be reached', () async {
    final service = SubagentRegistryService(
      apiBaseUrl: base,
      client: MockClient((_) async => throw http.ClientException('down')),
    );
    await expectLater(
      service.listSubagents(),
      throwsA(isA<SubagentRegistryException>()
          .having((e) => e.statusCode, 'statusCode', isNull)),
    );
  });

  // ---- #1580 ----

  setUp(() {
    AppConfig.resetAdminEndpointCache();
    AppConfig.debugSetAdminEndpointResolver(AdminEndpointResolver(
      probe: (Uri uri) async => null,
      listServePorts: () async => const <int>[],
    ));
  });

  tearDown(() {
    AppConfig.resetAdminEndpointCache();
    AppConfig.debugSetAdminEndpointResolver(AdminEndpointResolver());
  });

  test(
      'listSubagents short-circuits with Unavailable when the cached probe '
      'reports no admin service (#1580)', () async {
    // Make the probe report unavailable.
    await AppConfig.resolveAdminEndpoint();

    final client = MockClient((_) async {
      fail('no network call should be made when the probe is unavailable');
    });
    final service = SubagentRegistryService(client: client);

    expect(service.isUnavailable, isTrue);
    await expectLater(
      service.listSubagents(),
      throwsA(isA<SubagentRegistryUnavailableException>()
          .having((e) => e.reason, 'reason', isNotEmpty)),
    );
  });

  test(
      'listSubagents hits the network when an explicit apiBaseUrl was passed',
      () async {
    // Override apiBaseUrl to a test URL; the cached probe state must not
    // short-circuit the call.
    var calls = 0;
    final service = SubagentRegistryService(
      apiBaseUrl: base,
      client: MockClient((request) async {
        calls += 1;
        return http.Response(
          jsonEncode({'success': true, 'subagents': <dynamic>[]}),
          200,
        );
      }),
    );

    await AppConfig.resolveAdminEndpoint();
    final result = await service.listSubagents();

    expect(calls, 1);
    expect(result, isEmpty);
  });

  test(
      'listSubagents uses the resolved URL when the probe reported '
      'available (#1580)', () async {
    AppConfig.debugSetAdminEndpointResolver(AdminEndpointResolver(
      probe: (Uri uri) async {
        if (uri.path == '/api/health') return 200;
        return null;
      },
      listServePorts: () async => const <int>[],
    ));

    final resolved = await AppConfig.resolveAdminEndpoint();
    expect(resolved.kind, AdminEndpointKind.available);

    Uri? seenUri;
    final service = SubagentRegistryService(
      client: MockClient((request) async {
        seenUri = request.url;
        return http.Response(
          jsonEncode({'success': true, 'subagents': <dynamic>[]}),
          200,
        );
      }),
    );

    await service.listSubagents();
    expect(seenUri, isNotNull);
    expect(seenUri!.host, equals(resolved.url.substring(
        resolved.url.indexOf('://') + 3,
        resolved.url.lastIndexOf(':'))));
    expect(seenUri!.path, equals('/api/admin/subagents'));
  });
}
