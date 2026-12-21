import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/models/provider_configuration.dart';
import 'package:pistisai/screens/onboarding/steps/completion_step.dart';
import 'package:pistisai/services/auth_service.dart';
import 'package:pistisai/services/hermes/hermes_bot_install_service.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:pistisai/services/provider_configuration_manager.dart';
import 'package:pistisai/services/provider_discovery_service.dart';
import 'package:pistisai/services/setup_status_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthService extends ChangeNotifier implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SetupWizardService _newWizard() {
  final wizard = SetupWizardService(
    ProviderDiscoveryService(),
    SetupStatusService(
      authService: _FakeAuthService(),
      storage: InMemorySetupStatusStorage(),
    ),
    ProviderConfigurationManager(),
  );
  wizard.selectProvider(
    ProviderInfo(
      id: 'hermes_local',
      type: ProviderType.hermes,
      name: 'Hermes',
      url: 'http://127.0.0.1:8642',
      isLocal: true,
      isAvailable: true,
      role: ProviderRole.agentRuntime,
    ),
  );
  wizard.selectHermesLocation(HermesLocation.local);
  wizard.recordBotInstall(
    const HermesBotInstallReport([
      HermesBotInstallStep(
        name: 'package',
        status: HermesBotInstallStatus.installed,
        detail:
            'installed the Pistisai package into the Hermes home and '
            'verified that the skills directory is readable by the gateway '
            'process under the current user',
      ),
      HermesBotInstallStep(
        name: 'skills',
        status: HermesBotInstallStatus.skipped,
        detail: 'already present, nothing to do for this release',
      ),
    ]),
  );
  return wizard;
}

/// #1637: the last setup page (CompletionStep) overflowed its column by 84px
/// on the bottom in the real-Hermes acceptance run: the page was 1280x863,
/// so the centered column measured 1216x799. The page sized the column with
/// IntrinsicHeight, which measures the wrapping install report differently
/// from how it lays it out, so the column came out taller than the viewport.
/// The page must scroll instead, whatever the report says.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpCompletion(WidgetTester tester, Size size) async {
    SharedPreferences.setMockInitialValues({});
    final wizard = _newWizard();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<SetupWizardService>.value(
        value: wizard,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: CompletionStep()),
        ),
      ),
    );
    // The quiet cloud note appears after an async preference read.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
  }

  const sizes = <String, Size>{
    '1280x863 (column 1216x799)': Size(1280, 863),
    '1280x927': Size(1280, 927),
    '1280x720': Size(1280, 720),
    '1280x1200 (tall)': Size(1280, 1200),
    '800x600': Size(800, 600),
  };

  for (final entry in sizes.entries) {
    testWidgets('completion step does not overflow at ${entry.key}', (
      tester,
    ) async {
      await pumpCompletion(tester, entry.value);
      expect(tester.takeException(), isNull);
      expect(find.text('Hermes Agent'), findsOneWidget);
    });
  }

  testWidgets('completion step scrolls at 1216x799 instead of clipping', (
    tester,
  ) async {
    await pumpCompletion(tester, const Size(1280, 863));
    expect(tester.takeException(), isNull);
    final extents = <double>[];
    for (var i = 0; i < find.byType(Scrollable).evaluate().length; i++) {
      extents.add(
        tester
            .state<ScrollableState>(find.byType(Scrollable).at(i))
            .position
            .maxScrollExtent,
      );
    }
    expect(
      extents,
      anyElement(greaterThan(0)),
      reason: 'the install report is taller than the viewport, so the page '
          'must scroll rather than overflow or clip the bottom',
    );
  });
}