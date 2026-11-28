import 'package:pistisai/models/channel.dart';
import 'package:pistisai/models/provider_configuration.dart';
import 'package:pistisai/models/session.dart';
import 'package:pistisai/screens/channels/channels_screen.dart';
import 'package:pistisai/screens/instances/instances_screen.dart';
import 'package:pistisai/screens/sessions/sessions_screen.dart';
import 'package:pistisai/services/channel_service.dart';
import 'package:pistisai/services/provider_discovery_service.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:pistisai/services/session_service.dart';
import 'package:pistisai/di/locator.dart' as di;
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeChannelService implements ChannelService {
  @override
  Future<List<GatewayChannel>> listChannels() async => [];
}

class _FakeSessionService implements SessionService {
  @override
  Future<List<SessionData>> listSessions({int limit = 50}) async => [];

  @override
  Future<bool> terminate(String id) async => true;
}

class _FakeProviderDiscoveryService implements ProviderDiscoveryService {
  @override
  Future<List<ProviderInfo>> scanForAgentRuntimes() async => [];

  @override
  Future<List<ProviderInfo>> scanForSupportModelProviders() async => [];

  @override
  Future<List<ProviderInfo>> scanForProviders() async => [];

  @override
  Future<ConnectionTestResult> testConnection(String url, {String? apiKey}) async =>
      ConnectionTestResult(isConnected: false, url: url, message: 'Mock');

  @override
  void startPeriodicScanning({Duration interval = const Duration(seconds: 30)}) {}

  @override
  void stopPeriodicScanning() {}

  @override
  Future<bool> isProviderTypeAvailable(ProviderType type) async => false;

  @override
  Future<List<TailscaleDevice>> discoverTailscaleDevices() async => [];
}

class _FakeSettingsPreferenceService extends SettingsPreferenceService {
  @override
  Future<bool> getGatewayAutoRestart() async => true;

  @override
  Future<void> setGatewayAutoRestart(bool enabled) async {}

  @override
  Future<String?> getHermesUrl() async => null;

  @override
  Future<void> setHermesUrl(String? url) async {}

  @override
  Future<String?> getHermesApiKey() async => null;

  @override
  Future<void> setHermesApiKey(String? key) async {}
}

void main() {
  late _FakeChannelService channelService;
  late _FakeSessionService sessionService;
  late _FakeProviderDiscoveryService providerDiscovery;

  setUp(() {
    channelService = _FakeChannelService();
    sessionService = _FakeSessionService();
    providerDiscovery = _FakeProviderDiscoveryService();

    if (di.serviceLocator.isRegistered<ChannelService>()) {
      di.serviceLocator.unregister<ChannelService>();
    }
    di.serviceLocator.registerSingleton<ChannelService>(channelService);

    if (di.serviceLocator.isRegistered<SessionService>()) {
      di.serviceLocator.unregister<SessionService>();
    }
    di.serviceLocator.registerSingleton<SessionService>(sessionService);

    if (di.serviceLocator.isRegistered<ProviderDiscoveryService>()) {
      di.serviceLocator.unregister<ProviderDiscoveryService>();
    }
    di.serviceLocator.registerSingleton<ProviderDiscoveryService>(providerDiscovery);

    if (di.serviceLocator.isRegistered<SettingsPreferenceService>()) {
      di.serviceLocator.unregister<SettingsPreferenceService>();
    }
    di.serviceLocator.registerSingleton<SettingsPreferenceService>(_FakeSettingsPreferenceService());
  });

  tearDown(() {
    di.serviceLocator.unregister<ChannelService>();
    di.serviceLocator.unregister<SessionService>();
    di.serviceLocator.unregister<ProviderDiscoveryService>();
    di.serviceLocator.unregister<SettingsPreferenceService>();
  });

  group('Cockpit screens', () {
    testWidgets('ChannelsScreen renders without crashing', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: ChannelsScreen(),
        ),
      );
      // Allow async initState loading to complete
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byType(ChannelsScreen), findsOneWidget);
    });

    testWidgets('SessionsScreen renders without crashing', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: SessionsScreen(),
        ),
      );
      // Allow async initState loading to complete
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byType(SessionsScreen), findsOneWidget);
    });

    testWidgets('InstancesScreen renders without crashing', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: InstancesScreen(),
        ),
      );
      // Allow async initState loading to complete
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.byType(InstancesScreen), findsOneWidget);
    });
  });
}