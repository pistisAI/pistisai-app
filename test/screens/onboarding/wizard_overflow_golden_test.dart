// Pixel goldens of the first-launch wizard at the exact window size that
// overflowed in #1225 (1280x692). This is the cheap, deterministic guard that
// CI runs on every PR: if the welcome step ever clips, overflows or pushes the
// local-model row off-screen again, the golden breaks.
//
// Unlike the device-level visual test in `integration_test/visual/`, these
// widget goldens render off a headless `flutter test` surface with the
// deterministic FlutterTest font, so they are byte-for-byte stable on any
// Linux runner and need no display.
//
// Regenerate after an intentional layout change with:
//   flutter test test/screens/onboarding/wizard_overflow_golden_test.dart \
//     --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

/// Sizes called out in the #1225 acceptance criteria: wizard content must
/// fit without horizontal clipping at the desktop default (1280x720), the
/// mid-tier (1024x768), and the compact (900x600) windows.
const Map<String, Size> _acceptanceSizes = <String, Size>{
  '1280x720': Size(1280, 720),
  '1024x768': Size(1024, 768),
  '900x600': Size(900, 600),
};

/// A deterministic hardware service so the local-model row always renders the
/// same "unknown, no harness" state a fresh install shows — never the real
/// (and machine-dependent) probe result.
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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  SetupWizardService newWizard() => SetupWizardService(
        ProviderDiscoveryService(),
        SetupStatusService(
          authService: _FakeAuthService(),
          storage: InMemorySetupStatusStorage(),
        ),
        ProviderConfigurationManager(),
      );

  void registerHardwareService() {
    if (di.serviceLocator.isRegistered<HardwareCapabilityService>()) {
      di.serviceLocator.unregister<HardwareCapabilityService>();
    }
    di.serviceLocator
        .registerSingleton<HardwareCapabilityService>(_DeterministicHardwareService());
  }

  void unregisterHardwareService() {
    if (di.serviceLocator.isRegistered<HardwareCapabilityService>()) {
      di.serviceLocator.unregister<HardwareCapabilityService>();
    }
  }

  Future<void> pumpWizard(
    WidgetTester tester,
    SetupWizardService wizard, {
    Size size = _window,
  }) async {
    tester.view.physicalSize = size;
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
  }

  testWidgets('welcome step 1 fits 1280x692 with no overflow (top)',
      (tester) async {
    registerHardwareService();
    addTearDown(unregisterHardwareService);

    await pumpWizard(tester, newWizard());

    // The welcome step must lay out with no overflow exceptions (#1225) and
    // its title must be reachable.
    expect(tester.takeException(), isNull);
    expect(find.text('Welcome to Pistisai'), findsOneWidget);

    await expectLater(
      find.byType(SetupWizardScreen),
      matchesGoldenFile('goldens/wizard_welcome_step1_top_1280x692.png'),
    );
  });

  testWidgets('the local-model row that overflowed fits at 1280x692 (scrolled)',
      (tester) async {
    registerHardwareService();
    addTearDown(unregisterHardwareService);

    await pumpWizard(tester, newWizard());

    // The local-model row sits at the bottom of the welcome step — exactly the
    // block that used to overflow (#1225). Scroll it into view, then snapshot
    // the whole window.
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
    );
  });

  // #1225 acceptance: wizard fits without horizontal clipping at the
  // desktop default (1280x720), the mid-tier (1024x768), and the compact
  // (900x600) windows. The action buttons live outside the wizard page, so
  // vertical scrolling inside the step never hides Back/Next.
  for (final entry in _acceptanceSizes.entries) {
    final label = entry.key;
    final size = entry.value;

    testWidgets('welcome step fits $label without horizontal clipping (top)',
        (tester) async {
      registerHardwareService();
      addTearDown(unregisterHardwareService);

      await pumpWizard(tester, newWizard(), size: size);

      // No overflow exceptions (#1225) and title reachable at this size.
      expect(tester.takeException(), isNull,
          reason: 'Welcome step must not overflow at $label');
      expect(find.text('Welcome to Pistisai'), findsOneWidget,
          reason: 'Title must be reachable at $label');

      await expectLater(
        find.byType(SetupWizardScreen),
        matchesGoldenFile(
            'goldens/wizard_welcome_top_$label.png'),
      );
    });

    testWidgets(
        'local-model row reaches the visible viewport at $label (scrolled)',
        (tester) async {
      registerHardwareService();
      addTearDown(unregisterHardwareService);

      await pumpWizard(tester, newWizard(), size: size);

      // The local-model row is the block that overflowed on first launch
      // (#1225). Scroll it into view, then snapshot the whole window. The
      // navigation row lives outside the scroll area, so Back/Next stay
      // reachable at every acceptance size.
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

      expect(tester.takeException(), isNull,
          reason: 'Welcome step must not overflow at $label');
      expect(find.byType(LocalModelCapabilityCard), findsOneWidget,
          reason: 'Local-model row must be reachable at $label');

      await expectLater(
        find.byType(SetupWizardScreen),
        matchesGoldenFile(
            'goldens/wizard_welcome_local_model_row_$label.png'),
      );
    });
  }
}
