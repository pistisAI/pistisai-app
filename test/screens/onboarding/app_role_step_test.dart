import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/brand/brand_copy.dart';
import 'package:pistisai/screens/onboarding/steps/app_role_step.dart';
import 'package:pistisai/services/auth_service.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:pistisai/services/provider_configuration_manager.dart';
import 'package:pistisai/services/provider_discovery_service.dart';
import 'package:pistisai/services/setup_status_service.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  testWidgets('role step renders both hub and client paths', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<SetupWizardService>.value(
        value: wizard,
        child: const MaterialApp(
          home: Scaffold(body: AppRoleStep()),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('wizard-role-hub')), findsOneWidget);
    expect(find.byKey(const Key('wizard-role-client')), findsOneWidget);
    expect(find.text(BrandCopy.appRoleHubTitle), findsOneWidget);
    expect(find.text(BrandCopy.appRoleClientTitle), findsOneWidget);
    expect(wizard.state.role, AppRole.hub);
  });

  testWidgets('choosing the client path flips the wizard role', (tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<SetupWizardService>.value(
        value: wizard,
        child: const MaterialApp(
          home: Scaffold(body: AppRoleStep()),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('wizard-role-client')));
    await tester.pump();

    expect(wizard.state.role, AppRole.client);
    expect(wizard.stepKinds, contains(WizardStepKind.clientHub));
    expect(wizard.stepKinds, isNot(contains(WizardStepKind.location)));
  });
}

class _FakeAuthService extends ChangeNotifier implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
