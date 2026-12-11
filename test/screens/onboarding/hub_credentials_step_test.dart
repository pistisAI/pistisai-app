import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/brand/brand_copy.dart';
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

  testWidgets('a fresh hub enables remote access and mints a token',
      (tester) async {
    final vault = _MemoryVault();
    final settings = SettingsPreferenceService(secureVault: vault);
    expect(await settings.remoteHubAccessPreference(), isNull);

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

    expect(await settings.isRemoteHubAccessEnabled(), isTrue);
    expect(await settings.getRemoteHubToken(), isNotEmpty);
    expect(find.text('my-pc.tailnet.ts.net'), findsOneWidget);
    expect(find.byKey(const Key('hubCredentialsCopyToken')), findsOneWidget);
  });

  testWidgets('hub role with remote access turned off does not show a token',
      (tester) async {
    final settings = SettingsPreferenceService(secureVault: _MemoryVault());
    await settings.setRemoteHubAccessEnabled(false);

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

    expect(await settings.isRemoteHubAccessEnabled(), isFalse);
    expect(find.byKey(const Key('hubCredentialsCopyToken')), findsNothing);
  });

  testWidgets('hub role explains a missing MagicDNS name instead of a dash',
      (tester) async {
    final settings = SettingsPreferenceService(secureVault: _MemoryVault());
    await settings.setRemoteHubAccessEnabled(true);
    await settings.setRemoteHubToken('hub-token-abc');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HubCredentialsStep(
            settings: settings,
            magicDnsNameLoader: () async => null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('hubCredentialsDnsMissing')), findsOneWidget);
    expect(find.text(BrandCopy.hubCredentialsDnsMissing), findsOneWidget);
    expect(find.text('hub-token-abc'), findsOneWidget);
  });
}
