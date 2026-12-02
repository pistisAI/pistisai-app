import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/models/provider_configuration.dart';
import 'package:pistisai/services/egress_guard.dart';
import 'package:pistisai/services/hermes/hermes_endpoint_resolver.dart';
import 'package:pistisai/services/provider_configuration_manager.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:pistisai/services/user_endpoint_hosts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late EgressGuard savedInstance;
  late List<EgressDecision> seen;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    UserEndpointHosts.instance.clearForTest();
    savedInstance = EgressGuard.instance;
    seen = <EgressDecision>[];
    EgressGuard.instance = EgressGuard(
      userHosts: UserEndpointHosts.instance.call,
      onDecision: seen.add,
    );
  });

  tearDown(() {
    EgressGuard.instance = savedInstance;
    UserEndpointHosts.instance.clearForTest();
  });

  group('UserEndpointHosts', () {
    test('hostOf handles URLs, host:port, bare hosts and junk', () {
      expect(
        UserEndpointHosts.hostOf('https://Hub.Example.org:8642/v1'),
        'hub.example.org',
      );
      expect(
        UserEndpointHosts.hostOf('hub.example.org:8642'),
        'hub.example.org',
      );
      expect(UserEndpointHosts.hostOf('hub.example.org'), 'hub.example.org');
      expect(UserEndpointHosts.hostOf(''), isNull);
      expect(UserEndpointHosts.hostOf(null), isNull);
    });

    test('starts empty and is read-only', () {
      final hosts = UserEndpointHosts();
      expect(hosts(), isEmpty);
      expect(() => hosts().add('x.example.org'), throwsUnsupportedError);
    });

    test('remember adds and replacePersisted rebuilds the saved part', () {
      final hosts = UserEndpointHosts()
        ..remember('https://a.example.org')
        ..replacePersisted(['http://b.example.org:1', null, '']);
      expect(hosts(), {'a.example.org', 'b.example.org'});
      hosts.replacePersisted(['c.example.org']);
      expect(hosts(), {'a.example.org', 'c.example.org'});
    });

    test('a saved Hermes URL is allowed by the guard', () async {
      const url = 'https://hub.example.org:8642';
      expect(
        EgressGuard.instance.evaluate(Uri.parse('$url/health')).allowed,
        isFalse,
      );
      await SettingsPreferenceService().setHermesUrl(url);
      final decision = EgressGuard.instance.evaluate(Uri.parse('$url/health'));
      expect(decision.reason, EgressReason.userConfigured);
    });

    test('a saved gateway URL is allowed by the guard', () async {
      await SettingsPreferenceService()
          .setGatewayUrl('wss://gateway.example.org:18789');
      expect(
        EgressGuard.instance
            .evaluate(Uri.parse('https://gateway.example.org/x'))
            .reason,
        EgressReason.userConfigured,
      );
    });

    test('a custom provider base URL is allowed by the guard', () async {
      await ProviderConfigurationManager().setConfiguration(
        OpenAICompatibleProviderConfiguration(
          providerId: 'custom_one',
          baseUrl: 'https://models.example.org/v1',
          port: 443,
          requiresAuth: true,
          customSettings: const <String, dynamic>{},
        ),
      );
      expect(
        EgressGuard.instance
            .evaluate(Uri.parse('https://models.example.org/v1/chat'))
            .reason,
        EgressReason.userConfigured,
      );
      expect(
        EgressGuard.instance
            .evaluate(Uri.parse('https://other.example.org/v1'))
            .allowed,
        isFalse,
      );
    });
  });

  group('guarded client sites follow EgressGuard.instance', () {
    test('probeHermesEndpoint refuses an unknown host without a request',
        () async {
      final status =
          await probeHermesEndpoint(Uri.parse('https://tracker.invalid/'));
      expect(status, isNull);
      expect(seen.single.reason, EgressReason.unregistered);
      expect(seen.single.host, 'tracker.invalid');
    });

    test('live guard reports loopback as local', () async {
      await probeHermesEndpoint(Uri.parse('http://127.0.0.1:9/health'));
      expect(seen.single.reason, EgressReason.local);
    });

    test('ensureAllowed throws for a refused host only', () {
      expect(
        () => EgressGuard.live.ensureAllowed(Uri.parse('https://x.invalid')),
        throwsA(isA<EgressBlockedException>()),
      );
      EgressGuard.live.ensureAllowed(Uri.parse('http://localhost:1234'));
    });
  });
}
