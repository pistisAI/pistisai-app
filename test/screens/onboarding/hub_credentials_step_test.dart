import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/local_brain_key_store.dart';
import 'package:pistisai/screens/onboarding/steps/hub_credentials_step.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryVault implements LocalBrainKeyVault {
  final Map<String, String> store = {};

  @override
  Future<String?> read(String key) async => store[key];

  @override
  Future<void> write(String key, String value) async {
    store[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    store.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('hub role surfaces the hub token and MagicDNS name',
      (tester) async {
    final settings = SettingsPreferenceService(secureVault: _MemoryVault());
    await settings.setRemoteHubAccessEnabled(true);
    await settings.setRemoteHubToken('hub-token-abc');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HubCredentialsStep(
            settings: settings,
            magicDnsNameLoader: () async => 'my-pc.tailnet.ts.net',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('my-pc.tailnet.ts.net'), findsOneWidget);
    expect(find.text('hub-token-abc'), findsOneWidget);
    expect(find.byKey(const Key('hubCredentialsCopyToken')), findsOneWidget);
  });

  testWidgets('hub role with remote access off does not show a token',
      (tester) async {
    final settings = SettingsPreferenceService(secureVault: _MemoryVault());

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HubCredentialsStep(
            settings: settings,
            magicDnsNameLoader: () async => 'my-pc.tailnet.ts.net',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('hubCredentialsCopyToken')), findsNothing);
  });
}
