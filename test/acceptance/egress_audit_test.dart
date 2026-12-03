// The egress audit must fail when it should (issue #1347). These tests run the
// audit helper used by integration_test/acceptance/all_test.dart against a
// loopback server and the loopback recording proxy only: no test here reaches
// the internet. An unregistered host fails the audit by name.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:pistisai/services/egress_guard.dart';

import '../helpers/egress_audit.dart';

Future<void> _attempt(Future<Object?> Function() call) async {
  try {
    await call().timeout(const Duration(seconds: 5));
  } catch (_) {
    // The recording proxy refuses every tunnel; failing here is expected.
  }
}

void main() {
  late HttpServer local;
  late EgressAudit audit;

  setUp(() async {
    local = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    local.listen((request) async {
      request.response.write('ok');
      await request.response.close();
    });
  });

  tearDown(() async {
    await audit.stop();
    await local.close(force: true);
  });

  Future<void> startAudit(String profile) async {
    audit = await EgressAudit.start(profile: profile);
  }

  test('loopback traffic is recorded as local and passes', () async {
    await startAudit('personal');
    final response = await http.get(
      Uri.parse('http://127.0.0.1:${local.port}/health'),
    );
    expect(response.statusCode, 200);
    expect(audit.localHosts, contains('127.0.0.1'));
    expect(audit.nonLocalHosts, isEmpty);
    audit.verify();
    expect(audit.report(), contains('non_local_hosts=(none)'));
    expect(audit.report(), contains('result=PASS'));
  });

  test('an unregistered host fails the audit by name', () async {
    await startAudit('personal');
    const host = 'telemetry.not-in-the-register.invalid';
    // A client that bypasses the guard, as a rogue SDK would.
    final raw = HttpClient();
    addTearDown(raw.close);
    await _attempt(() => raw.getUrl(Uri.parse('https://$host/x')));

    expect(audit.proxy.hosts, contains(host), reason: 'the proxy saw it');
    expect(
      audit.verify,
      throwsA(
        predicate<Object?>(
          (e) => e.toString().contains('$host: not in the egress register'),
          'names $host',
        ),
      ),
    );
    expect(audit.report(), contains('result=FAIL'));
  });

  test('a registered host passes in personal once the guard saw it', () async {
    await startAudit('personal');
    const host = 'open.bigmodel.cn';
    final client = EgressGuard.instance.wrapClient(http.Client());
    addTearDown(client.close);
    await _attempt(() => client.get(Uri.parse('https://$host/x')));

    expect(audit.proxy.hosts, contains(host));
    audit.verify();
    // One ledger row for the one cloud call.
    expect(audit.cloudDecisions.map((d) => d.host), [host]);
  });

  test('a registered host without a guard decision fails by name', () async {
    await startAudit('personal');
    const host = 'open.bigmodel.cn';
    final raw = HttpClient();
    addTearDown(raw.close);
    await _attempt(() => raw.getUrl(Uri.parse('https://$host/x')));

    expect(
      audit.verify,
      throwsA(
        predicate<Object?>(
          (e) => e.toString().contains('$host: reached without passing'),
          'names $host',
        ),
      ),
    );
  });

  test('in sealed no cloud host passes, a registered one included', () async {
    await startAudit('sealed');
    const host = 'open.bigmodel.cn';
    final client = EgressGuard.instance.wrapClient(http.Client());
    addTearDown(client.close);
    await _attempt(() => client.get(Uri.parse('https://$host/x')));

    expect(
      audit.verify,
      throwsA(
        predicate<Object?>(
          (e) => e.toString().contains('$host: left the app in a sealed'),
          'names $host',
        ),
      ),
    );
  });

  test('a host the guard refuses fails by name and never leaves', () async {
    await startAudit('personal');
    const host = 'unlisted.example-egress.invalid';
    final client = EgressGuard.instance.wrapClient(http.Client());
    addTearDown(client.close);
    await _attempt(() => client.get(Uri.parse('https://$host/x')));

    expect(audit.proxy.hosts, isNot(contains(host)));
    expect(
      audit.verify,
      throwsA(
        predicate<Object?>(
          (e) => e.toString().contains('$host: refused by the egress guard'),
          'names $host',
        ),
      ),
    );
  });
}
