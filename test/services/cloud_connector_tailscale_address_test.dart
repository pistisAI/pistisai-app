import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/services/cloud_connector_service.dart';
import 'package:pistisai/services/tailscale_address.dart';

import '../helpers/mock_services.dart';

/// Device registration carries this device's own Tailscale IPv4 (follow-up to
/// #1155) and nothing else new. Only valid 100.64.0.0/10 values are sent.
void main() {
  late List<http.Request> sent;
  late MockClient client;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    final store = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (MethodCall call) async {
        final args = (call.arguments as Map?) ?? const {};
        switch (call.method) {
          case 'write':
            store['${args['key']}'] = '${args['value']}';
            return null;
          case 'read':
            return store['${args['key']}'];
          case 'containsKey':
            return store.containsKey('${args['key']}');
          default:
            return null;
        }
      },
    );
  });

  setUp(() {
    sent = [];
    client = MockClient((request) async {
      sent.add(request);
      return http.Response('{}', 201);
    });
  });

  CloudConnectorService connector({
    required Future<String?> Function() address,
    Future<bool> Function()? cloudAllowed,
  }) =>
      CloudConnectorService(
        authService: createMockAuthService(),
        httpClient: client,
        baseUrl: 'https://api.example.com',
        cloudAllowed: cloudAllowed ?? () async => true,
        tailscaleAddress: address,
      );

  Map<String, dynamic> registrationBody() {
    final request = sent.firstWhere(
      (r) => r.url.path.endsWith('/cloud/devices') && r.method == 'POST',
    );
    return jsonDecode(request.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> register(Future<String?> Function() address) async {
    final c = connector(address: address);
    final ok = await c.registerAndStart();
    expect(ok, isTrue, reason: '${c.lastError}');
    c.dispose();
    return registrationBody();
  }

  test('an address in 100.64.0.0/10 is sent in capabilities', () async {
    final body = await register(() async => '100.101.102.103');
    expect(
      body['capabilities'],
      <String, dynamic>{'tailscale_ip': '100.101.102.103'},
    );
    expect(body['runtime_location'], 'tailscale_device');
  });

  test('no address: the field is omitted', () async {
    final body = await register(() async => null);
    expect(body['capabilities'], <String, dynamic>{});
    expect(body['runtime_location'], 'local');
  });

  test('a failing lookup omits the field', () async {
    final body = await register(() async => throw StateError('no binary'));
    expect(body['capabilities'], <String, dynamic>{});
  });

  for (final value in ['192.168.1.5', '100.63.255.255', '100.128.0.1', '', 'x']) {
    test('non-Tailscale value "$value" is omitted', () async {
      final body = await register(() async => value);
      expect(body['capabilities'], <String, dynamic>{});
    });
  }

  test('switch off: no registration, no lookup result sent', () async {
    final c = connector(
      address: () async => '100.101.102.103',
      cloudAllowed: () async => false,
    );
    expect(await c.registerAndStart(), isFalse);
    expect(sent, isEmpty);
  });

  test('the first heartbeat re-registers when the address changed', () async {
    // First lookup is the registration, the second is the heartbeat's.
    final answers = <String?>['100.101.102.103', '100.101.102.104'];
    final c = connector(
      address: () async => answers.length > 1 ? answers.removeAt(0) : answers[0],
    );
    expect(await c.registerAndStart(), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    c.dispose();
    final registrations = sent
        .where((r) => r.url.path.endsWith('/cloud/devices'))
        .map((r) => (jsonDecode(r.body) as Map<String, dynamic>)['capabilities'])
        .toList();
    expect(registrations, <Object?>[
      <String, dynamic>{'tailscale_ip': '100.101.102.103'},
      <String, dynamic>{'tailscale_ip': '100.101.102.104'},
    ]);
  });

  group('isTailscaleAddress', () {
    test('accepts the CGNAT range only', () {
      expect(isTailscaleAddress('100.64.0.0'), isTrue);
      expect(isTailscaleAddress('100.127.255.255'), isTrue);
      expect(isTailscaleAddress('100.128.0.0'), isFalse);
      expect(isTailscaleAddress('10.0.0.1'), isFalse);
      expect(isTailscaleAddress('100.64.0'), isFalse);
      expect(isTailscaleAddress('100.64.0.256'), isFalse);
      expect(isTailscaleAddress(null), isFalse);
    });

    test('firstTailscaleAddress picks the first valid line', () {
      expect(firstTailscaleAddress('junk\n100.70.1.2\n100.70.1.3\n'), '100.70.1.2');
      expect(firstTailscaleAddress(''), isNull);
    });
  });
}
