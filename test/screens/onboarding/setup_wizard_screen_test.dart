import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/onboarding/setup_wizard_screen.dart';
import 'package:pistisai/services/auth_service.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:pistisai/services/provider_configuration_manager.dart';
import 'package:pistisai/services/provider_discovery_service.dart';
import 'package:pistisai/services/setup_status_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The "Step X of Y" counter must come from the same list as the pages (#1228).
void main() {
  late SetupWizardService wizard;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    wizard = SetupWizardService(
      ProviderDiscoveryService(),
      SetupStatusService(
        authService: _FakeAuthService(),
        storage: InMemorySetupStatusStorage(),
      ),
      ProviderConfigurationManager(),
    );
  });

  Future<void> pumpWizard(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<SetupWizardService>.value(
        value: wizard,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SetupWizardScreen(),
        ),
      ),
    );
    await tester.pump();
  }

  int pageCount(WidgetTester tester) {
    final pageView = tester.widget<PageView>(find.byType(PageView));
    return pageView.childrenDelegate.estimatedChildCount!;
  }

  void expectCounterMatchesSteps(WidgetTester tester) {
    final total = wizard.stepKinds.length;
    expect(wizard.totalSteps, total);
    expect(pageCount(tester), total,
        reason: 'one page per entry in the step list');
    expect(find.text('Step 1 of $total'), findsOneWidget);
    expect(wizard.stepKinds, contains(WizardStepKind.accessProfile));
    expect(wizard.stepKinds.last, WizardStepKind.completion);
  }

  testWidgets('counter total equals the number of steps before a location',
      (tester) async {
    await pumpWizard(tester);
    expectCounterMatchesSteps(tester);
  });

  testWidgets('counter total equals the number of steps for a local Hermes',
      (tester) async {
    wizard.selectHermesLocation(HermesLocation.local);
    await pumpWizard(tester);
    expectCounterMatchesSteps(tester);
    expect(wizard.stepKinds, contains(WizardStepKind.hermesBot));
    expect(
        wizard.stepKinds, isNot(contains(WizardStepKind.tailscaleDiscovery)));
  });

  testWidgets('counter total equals the number of steps over Tailscale',
      (tester) async {
    wizard.selectHermesLocation(HermesLocation.tailscale);
    await pumpWizard(tester);
    expectCounterMatchesSteps(tester);
    expect(wizard.stepKinds, contains(WizardStepKind.tailscaleDiscovery));
    expect(wizard.stepKinds, isNot(contains(WizardStepKind.hermesBot)));
  });

  testWidgets('counter follows the step list when the location changes',
      (tester) async {
    await pumpWizard(tester);
    final before = wizard.totalSteps;
    wizard.selectHermesLocation(HermesLocation.local);
    await tester.pump();
    expect(wizard.totalSteps, isNot(before));
    expectCounterMatchesSteps(tester);
  });
}

class _FakeAuthService extends ChangeNotifier implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
