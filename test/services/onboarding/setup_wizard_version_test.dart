import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/config/app_config.dart';
import 'package:pistisai/models/provider_configuration.dart';
import 'package:pistisai/services/auth_service.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:pistisai/services/provider_configuration_manager.dart';
import 'package:pistisai/services/provider_discovery_service.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:pistisai/services/setup_status_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A new build can add setup steps or need the Hermes runtime re-checked, so
/// the wizard comes back when the version that completed setup is not the
/// version running now (#1562).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemorySetupStatusStorage storage;
  late SetupStatusService status;

  setUpAll(() async {
    await AppConfig.loadVersionInfo();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = InMemorySetupStatusStorage();
    status = SetupStatusService(
      authService: _FakeAuthService(),
      storage: storage,
    );
  });

  SetupWizardService wizardFor(SetupStatusService service) => SetupWizardService(
        _FakeProviderDiscoveryService(),
        service,
        _FakeProviderConfigurationManager(),
        settings: SettingsPreferenceService(),
      );

  test('version.json is readable, so the comparison has a real build', () {
    expect(AppConfig.appVersion, isNot('unknown'));
  });

  test('setup completed on this build does not show the wizard', () async {
    await status.markSetupComplete('local_user');
    expect(await wizardFor(status).shouldShowWizard(), isFalse);
  });

  test('setup completed on an older build shows the wizard again', () async {
    await status.markSetupComplete('local_user');

    // Rewrite the stored record as if it had been completed by a previous
    // release, without going through the service (which now stamps the
    // running version).
    final raw = await storage.read('pistisai_setup_status_local_user');
    expect(raw, isNotNull);
    final decoded = jsonDecode(raw!) as Map<String, dynamic>;
    decoded['setupVersion'] = '1.6.51';
    await storage.write(
      'pistisai_setup_status_local_user',
      jsonEncode(decoded),
    );
    await storage.write('pistisai_setup_status', jsonEncode(decoded));

    // A fresh service, so nothing from the earlier call is cached in memory.
    final fresh = SetupStatusService(
      authService: _FakeAuthService(),
      storage: storage,
    );
    expect(await wizardFor(fresh).shouldShowWizard(), isTrue);
  });

  test('a record with no version does not force the wizard', () async {
    await status.markSetupComplete('local_user');

    final raw = await storage.read('pistisai_setup_status_local_user');
    final decoded = jsonDecode(raw!) as Map<String, dynamic>;
    decoded['setupVersion'] = '';
    await storage.write(
      'pistisai_setup_status_local_user',
      jsonEncode(decoded),
    );
    await storage.write('pistisai_setup_status', jsonEncode(decoded));

    final fresh = SetupStatusService(
      authService: _FakeAuthService(),
      storage: storage,
    );
    // An empty or unreadable version is not evidence of an upgrade.
    expect(await wizardFor(fresh).shouldShowWizard(), isFalse);
  });
}

class _FakeProviderDiscoveryService extends ProviderDiscoveryService {
  @override
  Future<List<ProviderInfo>> scanForAgentRuntimes() async =>
      <ProviderInfo>[];
}

class _FakeProviderConfigurationManager extends ProviderConfigurationManager {
  @override
  Future<void> saveProvider({
    required String name,
    required ProviderType type,
    required String url,
    required bool isLocal,
    bool isDefault = false,
    ProviderRole? role,
    String? version,
  }) async {}
}

class _FakeAuthService extends ChangeNotifier implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
