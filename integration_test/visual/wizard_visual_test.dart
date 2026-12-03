// Device-level golden test for the first-launch wizard (#1225).
//
// Runs on the Linux desktop embedder (`flutter test -d linux`, under xvfb in
// CI) and pumps the real production widget tree — SetupWizardScreen ->
// WelcomeStep -> LocalModelCapabilityCard — at the exact window size that
// overflowed on first launch (1280x692). It asserts two pixel goldens:
//
//   1. the welcome step (step 1, "Welcome to Pistisai") at its resting state;
//   2. the same step scrolled to the local-model row — the block that
//      overflowed in #1225.
//
// The hardware capability service is deterministic (a fresh-install "no
// harness detected" answer) so the local-model row renders identically on
// every machine instead of probing the real host.
//
// `VmServiceProxyGoldenFileComparator.useIfRunningOnDevice()` proxies
// matchesGoldenFile over the VM service when the test runs on a mobile
// device/emulator. On Linux desktop it is a no-op (the `flutter test` runner
// injects a LocalFileComparator relative to this file), so the goldens in
// `goldens/` are compared directly and failures land in `failures/`.
//
// Regenerate after an intentional layout change with:
//   flutter test integration_test/visual/wizard_visual_test.dart \
//     -d linux --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pistisai/di/locator.dart' as di;
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/onboarding/setup_wizard_screen.dart';
import 'package:pistisai/screens/onboarding/widgets/local_model_capability_card.dart';
import 'package:pistisai/services/auth_service.dart';
import 'package:pistisai/services/hardware/hardware_capability_service.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:pistisai/services/provider_configuration_manager.dart';
import 'package:pistisai/services/provider_discovery_service.dart';
import 'package:pistisai/services/setup_status_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The window size that overflowed on first launch (#1225).
const Size _window = Size(1280, 692);

class _DeterministicHardwareService extends HardwareCapabilityService {
  _DeterministicHardwareService() : super(useDefaultProbe: false);

  @override
  Future<HardwareReport> checkReport() async {
    final result = evaluateLocalModelCapability(
      harness: LocalModelHarnessKind.unknown,
      snapshot: HardwareSnapshot(
        architecture: 'x86_64',
        totalMemoryBytes: 16 * LocalModelThresholds.bytesPerGiB,
      ),
    );
    return HardwareReport(
      appRuntime: evaluateAppRuntimeCapability(snapshot: result.snapshot),
      localInference: result,
    );
  }
}

class _FakeAuthService extends ChangeNotifier implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // No-op on Linux desktop (LocalFileComparator is injected by the runner);
  // proxies goldens over the VM service on a mobile device/emulator.
  VmServiceProxyGoldenFileComparator.useIfRunningOnDevice();

  testWidgets('first-launch wizard renders two goldens at 1280x692',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    if (di.serviceLocator.isRegistered<HardwareCapabilityService>()) {
      di.serviceLocator.unregister<HardwareCapabilityService>();
    }
    di.serviceLocator.registerSingleton<HardwareCapabilityService>(
      _DeterministicHardwareService(),
    );
    addTearDown(() {
      if (di.serviceLocator.isRegistered<HardwareCapabilityService>()) {
        di.serviceLocator.unregister<HardwareCapabilityService>();
      }
    });

    final wizard = SetupWizardService(
      ProviderDiscoveryService(),
      SetupStatusService(
        authService: _FakeAuthService(),
        storage: InMemorySetupStatusStorage(),
      ),
      ProviderConfigurationManager(),
    );

    tester.view.physicalSize = _window;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider<SetupWizardService>.value(
        value: wizard,
        child: const MaterialApp(
          locale: Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SetupWizardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Step 1 must lay out cleanly at the window that used to overflow.
    expect(tester.takeException(), isNull,
        reason: 'the welcome step must not throw a layout overflow at 1280x692');
    expect(find.text('Welcome to Pistisai'), findsOneWidget);

    await expectLater(
      find.byType(SetupWizardScreen),
      matchesGoldenFile('goldens/wizard_welcome_step1_top_1280x692.png'),
      reason: 'step 1 of the first-launch wizard changed at 1280x692 (#1225)',
    );

    // The local-model row sits at the bottom of the welcome step and is the
    // block that overflowed. Scroll it into view, then snapshot the window.
    final vertical = find
        .descendant(
          of: find.byType(SingleChildScrollView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.byType(LocalModelCapabilityCard),
      300,
      scrollable: vertical,
      maxScrolls: 50,
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(LocalModelCapabilityCard), findsOneWidget);

    await expectLater(
      find.byType(SetupWizardScreen),
      matchesGoldenFile('goldens/wizard_welcome_local_model_row_1280x692.png'),
      reason: 'the local-model row changed at 1280x692 (#1225)',
    );
  });
}
