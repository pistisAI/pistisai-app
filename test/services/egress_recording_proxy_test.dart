// Recording-proxy egress audit (issue #1347, task "Acceptance run in a
// recording proxy namespace; any other host fails the job by name").
//
// Every outbound connection the app's guarded clients make in this file leaves
// through a real proxy listening on loopback. The proxy writes down the host of
// each connection it is asked to open and then refuses the tunnel, so nothing
// reaches the network. The recording is compared with the egress register
// (`docs/governance/legal/egress-register.json`, the data) and with the brand
// hosts the guard derives from the baked brand config: a host that is not in
// the register appears in the recording and fails this test by name.
//
// This is a service-level run of the real dart:io transport, the real guard and
// the real register. The same proxy sits in front of the acceptance run
// (integration_test/acceptance/all_test.dart, test/helpers/egress_audit.dart).
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pistisai/services/egress_guard.dart';

import '../helpers/egress_audit.dart';

/// Routes every `dart:io` client in this test through [port].
class _ProxyOverrides extends HttpOverrides {
  _ProxyOverrides(this.port);

  final int port;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.findProxy = (Uri uri) => 'PROXY 127.0.0.1:$port';
    return client;
  }
}

/// The register as data: hosts flagged `runtime_guard`, minus the brand-owned
/// ones (a white-label build carries its own brand hosts, not upstream's).
Set<String> registerHosts() {
  final file = File('docs/governance/legal/egress-register.json');
  expect(
    file.existsSync(),
    isTrue,
    reason: 'the egress register is the data this audit checks against',
  );
  final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final hosts = (decoded['hosts'] as List<dynamic>).cast<Map<String, dynamic>>();
  return hosts
      .where((entry) => entry['runtime_guard'] == true)
      .where((entry) => entry['brand_owned'] != true)
      .map((entry) => (entry['host'] as String).toLowerCase())
      .toSet();
}

/// Fails by name for every recorded host that the register does not carry.
void expectAudited(Set<String> recorded, Set<String> allowed) {
  final unregistered = recorded.where((host) => !allowed.contains(host)).toList()
    ..sort();
  expect(
    unregistered,
    isEmpty,
    reason:
        'these hosts left the app but are not in the egress register: '
        '${unregistered.join(', ')}',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late RecordingProxy proxy;
  late HttpOverrides? previous;

  setUp(() async {
    proxy = await RecordingProxy.start();
    previous = HttpOverrides.current;
    HttpOverrides.global = _ProxyOverrides(proxy.port);
  });

  tearDown(() async {
    HttpOverrides.global = previous;
    await proxy.stop();
  });

  test('the register is the data this audit reads', () {
    final registered = registerHosts();
    expect(registered, isNotEmpty);
    expect(registered, contains('open.bigmodel.cn'));
    // The runtime allow-list in the guard and the register must agree: the
    // guard mirrors the `runtime_guard` third-party entries.
    expect(EgressGuard.thirdPartyHosts, registered);
  });

  test('a guarded http client reaches only registered hosts, recorded by name', () async {
    final guard = EgressGuard();
    final client = guard.wrapClient(http.Client());
    addTearDown(client.close);

    final targets = <String>{
      ...EgressGuard.thirdPartyHosts,
      ...EgressGuard.brandHosts(),
    }.toList();

    for (final host in targets) {
      try {
        await client.get(Uri.parse('https://$host/egress-audit'));
      } catch (_) {
        // The proxy refuses the tunnel; the request is expected to fail here.
      }
    }

    await proxy.waitFor(targets.length);
    final recorded = proxy.hosts.toSet();
    expectAudited(recorded, registerHosts().union(EgressGuard.brandHosts()));
    expect(recorded, containsAll(targets));
  });

  test('a guarded dio reaches only registered hosts, recorded by name', () async {
    final dio = EgressGuard().guardedDio();
    addTearDown(dio.close);
    final host = EgressGuard.thirdPartyHosts.first;

    try {
      await dio.get<dynamic>('https://$host/egress-audit');
    } on DioException {
      // Expected: the proxy refuses the tunnel.
    }

    await proxy.waitFor(1);
    expectAudited(proxy.hosts.toSet(), registerHosts().union(EgressGuard.brandHosts()));
    expect(proxy.hosts, contains(host));
  });

  test('an unregistered host is refused before a connection is opened', () async {
    final guard = EgressGuard();
    final client = guard.wrapClient(http.Client());
    addTearDown(client.close);
    const host = 'telemetry.not-in-the-register.invalid';

    await expectLater(
      client.get(Uri.parse('https://$host/egress-audit')),
      throwsA(
        isA<EgressBlockedException>().having(
          (EgressBlockedException e) => e.host,
          'host',
          host,
        ),
      ),
    );
    await proxy.waitFor(1, timeout: const Duration(milliseconds: 300));
    expect(
      proxy.hosts,
      isNot(contains(host)),
      reason: 'the guard must refuse before any connection leaves the process',
    );
  });

  test('the audit fails by name, not by a silent pass', () {
    expect(
      () => expectAudited(
        {'open.bigmodel.cn', 'unknown.example-egress.invalid'},
        registerHosts(),
      ),
      throwsA(
        predicate<Object?>(
          (Object? error) =>
              error.toString().contains('unknown.example-egress.invalid'),
          'names the unregistered host',
        ),
      ),
    );
  });
}
