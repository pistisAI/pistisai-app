import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/onboarding/steps/access_profile_step.dart';
import 'package:pistisai/services/access_profiles/access_profile.dart';
import 'package:pistisai/services/access_profiles/access_profile_applier.dart';
import 'package:pistisai/services/agent_runtime/agent_runtime_client.dart';
import 'package:pistisai/services/auth_service.dart';
import 'package:pistisai/services/deployment_profile.dart';
import 'package:pistisai/services/gui_automation_service.dart';
import 'package:pistisai/services/hermes/gui_consent_state_store.dart';
import 'package:pistisai/services/hermes/self_improvement_consent_store.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:pistisai/services/provider_configuration_manager.dart';
import 'package:pistisai/services/provider_discovery_service.dart';
import 'package:pistisai/services/self_improvement_consent_service.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:pistisai/services/setup_status_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory home;
  late SetupWizardService wizard;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    home = Directory.systemTemp.createTempSync('pistisai-access-step');
    wizard = SetupWizardService(
      _FakeDiscovery(),
      _FakeSetupStatus(),
      ProviderConfigurationManager(),
    );
  });

  tearDown(() {
    if (home.existsSync()) home.deleteSync(recursive: true);
  });

  File screenFile() => File(
        '${home.path}/${FileGuiConsentStateStore.directoryName}/'
        '${FileGuiConsentStateStore.fileName}',
      );
  File selfFile() => File(
        '${home.path}/${FileSelfImprovementConsentStore.directoryName}/'
        '${FileSelfImprovementConsentStore.fileName}',
      );

  AccessProfileApplier applier({bool withHome = true}) {
    String? readHome() => withHome ? home.path : null;
    return AccessProfileApplier(
      settings: SettingsPreferenceService(),
      screenControl: GuiAutomationService(
        harness: AgentRuntimeKind.hermes,
        stateStore: FileGuiConsentStateStore(readHome: readHome),
        recordAudit: (
            {required bool granted, required String harnessName}) async {},
      ),
      selfImprovement: SelfImprovementConsentService(
        stateStore: FileSelfImprovementConsentStore(readHome: readHome),
        recordAudit: ({required bool granted}) async {},
      ),
    );
  }

  Future<void> pump(
    WidgetTester tester, {
    bool withHome = true,
    List<AccessProfile>? profiles,
    Locale? locale,
  }) async {
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ChangeNotifierProvider<SetupWizardService>.value(
        value: wizard,
        child: Scaffold(
          body: AccessProfileStep(
            applier: applier(withHome: withHome),
            profiles: profiles,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> select(WidgetTester tester, String id) async {
    await tester.tap(find.byKey(Key('access_profile_$id')));
    await tester.pumpAndSettle();
  }

  Future<void> apply(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('access_profile_apply')));
    await tester.tap(find.byKey(const Key('access_profile_apply')));
    // The applier does real file I/O, which fake async cannot run.
    for (var i = 0; i < 40 && wizard.accessApplyResult == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('offers four profiles in plain language, personal selected',
      (tester) async {
    await pump(tester);
    for (final id in ['personal', 'business', 'regulated', 'operator']) {
      expect(find.byKey(Key('access_profile_$id')), findsOneWidget);
    }
    expect(wizard.accessDraft.profile.id, 'personal');
    expect(find.text('Personal'), findsWidgets);
    expect(find.textContaining('Local first'), findsOneWidget);
  });

  testWidgets('settings with no control say not available yet', (tester) async {
    await pump(tester);
    for (final id in [
      AccessSettingId.localModelRequirement,
      AccessSettingId.connectorScopes,
      AccessSettingId.layoutMode,
      AccessSettingId.backupAuditVisibility,
      AccessSettingId.cloudAttachmentSharing,
    ]) {
      final text =
          tester.widget<Text>(find.byKey(Key('access_value_${id.name}')));
      expect(text.data, startsWith('Not available yet'), reason: id.name);
      // Never a status line for them, before or after applying.
      expect(find.byKey(Key('access_status_${id.name}')), findsNothing);
    }
    expect(
      tester
          .widget<Text>(find.byKey(const Key('access_value_approvalMode')))
          .data,
      startsWith('Always on'),
    );
    await apply(tester);
    for (final id in [
      AccessSettingId.connectorScopes,
      AccessSettingId.layoutMode,
      AccessSettingId.cloudAttachmentSharing,
    ]) {
      expect(find.byKey(Key('access_status_${id.name}')), findsNothing);
    }
  });

  testWidgets('renders in French', (tester) async {
    await pump(tester, locale: const Locale('fr'));
    expect(find.textContaining('Que doit pouvoir faire'), findsOneWidget);
    expect(find.text('Opérateur'), findsOneWidget);
    expect(find.textContaining('Pas encore disponible'), findsWidgets);
  });

  testWidgets('selecting a profile shows what it sets', (tester) async {
    await pump(tester);
    await select(tester, 'regulated');
    expect(wizard.accessDraft.profile.id, 'regulated');
    expect(wizard.accessDraft.values.cloud, CloudOutboundChoice.off);
    expect(wizard.accessDraft.values.deployment, DeploymentProfile.sealed);
    expect(
        find.byKey(const Key('access_risk_deploymentProfile')), findsOneWidget);
    final chip =
        tester.widget<ChoiceChip>(find.byKey(const Key('access_cloud_off')));
    expect(chip.selected, isTrue);
  });

  testWidgets(
      'a high-risk profile shows its risk and applies nothing until '
      'confirmed', (tester) async {
    await pump(tester);
    await select(tester, 'operator');
    expect(find.byKey(const Key('access_risk_screenControl')), findsOneWidget);
    expect(
        find.byKey(const Key('access_risk_selfImprovement')), findsOneWidget);
    expect(
        find.textContaining('operate your mouse and keyboard'), findsOneWidget);

    await apply(tester);
    expect(screenFile().existsSync(), isFalse);
    expect(selfFile().existsSync(), isFalse);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('access_status_screenControl')))
          .data,
      contains('Not confirmed'),
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('access_profile_result'))).data,
      contains('Some settings were not changed'),
    );
  });

  testWidgets('confirming then applying writes the consent files',
      (tester) async {
    await pump(tester);
    await select(tester, 'operator');
    for (final key in [
      'access_consent_screenControl',
      'access_consent_selfImprovement'
    ]) {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }
    await apply(tester);
    expect(
        jsonDecode(screenFile().readAsStringSync())['screen_control'], isTrue);
    expect(
        jsonDecode(selfFile().readAsStringSync())['self_improvement'], isTrue);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('access_status_selfImprovement')))
          .data,
      'Saved',
    );
    expect(wizard.accessApplyResult!.complete, isTrue);
  });

  testWidgets('each setting can be customized before applying', (tester) async {
    await pump(tester);
    await select(tester, 'operator');
    await tester.ensureVisible(find.byKey(const Key('access_screen_control')));
    await tester.tap(find.byKey(const Key('access_screen_control')));
    await tester.pumpAndSettle();
    expect(wizard.accessDraft.values.screenControl, isFalse);
    expect(wizard.accessDraft.isCustomized, isTrue);
    expect(find.byKey(const Key('access_risk_screenControl')), findsNothing);
    expect(find.text('Customized'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('access_cloud_off')));
    await tester.tap(find.byKey(const Key('access_cloud_off')));
    await tester.pumpAndSettle();
    expect(wizard.accessDraft.values.cloud, CloudOutboundChoice.off);

    await tester
        .ensureVisible(find.byKey(const Key('access_consent_selfImprovement')));
    await tester.tap(find.byKey(const Key('access_consent_selfImprovement')));
    await tester.pumpAndSettle();
    await apply(tester);
    expect(screenFile().existsSync(), isFalse);
    expect(selfFile().existsSync(), isTrue);
    expect(await SettingsPreferenceService().isCloudServicesEnabled(), isFalse);
    expect(
        await SettingsPreferenceService().isAccessProfileCustomized(), isTrue);
  });

  testWidgets('changing a choice after applying clears the result',
      (tester) async {
    await pump(tester);
    await apply(tester);
    expect(wizard.accessApplyResult, isNotNull);
    await select(tester, 'regulated');
    expect(wizard.accessApplyResult, isNull);
    expect(find.byKey(const Key('access_profile_result')), findsNothing);
  });

  testWidgets(
      'without a local Hermes home the controls are labelled not '
      'available and nothing is written', (tester) async {
    await pump(tester, withHome: false);
    await select(tester, 'operator');
    expect(find.byKey(const Key('access_screen_control')), findsNothing);
    expect(find.byKey(const Key('access_self_improvement')), findsNothing);
    expect(find.byKey(const Key('access_risk_screenControl')), findsNothing);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('access_value_screenControl')))
          .data,
      startsWith('Not available on this setup'),
    );
    await apply(tester);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('access_status_screenControl')))
          .data,
      contains('Not available'),
    );
    expect(screenFile().existsSync(), isFalse);
  });

  testWidgets('a profile added by configuration is offered with its own text',
      (tester) async {
    final profiles = AccessProfileCatalog.withExtras(jsonEncode([
      {'id': 'brand', 'title': 'Brand profile', 'summary': 'From the brand.'},
    ]));
    await pump(tester, profiles: profiles);
    expect(find.text('Brand profile'), findsOneWidget);
    expect(find.text('From the brand.'), findsOneWidget);
  });

  test('the wizard blocks Next on the access step until it is applied',
      () async {
    wizard.selectHermesLocation(HermesLocation.local);
    // welcome, role, location, url, connection test, package, access,
    // hub credentials, completion.
    wizard.goToStep(6);
    expect(wizard.validateCurrentStep(), isNotNull);
    wizard.setAccessApplyResult(
      await applier().apply(wizard.accessDraft),
    );
    expect(wizard.validateCurrentStep(), isNull);
    wizard.setAccessDraft(
      AccessProfileDraft.fromProfile(AccessProfileCatalog.builtIn.first),
    );
    expect(wizard.validateCurrentStep(), isNotNull);
  });
}

class _FakeDiscovery extends ProviderDiscoveryService {}

class _FakeSetupStatus extends SetupStatusService {
  _FakeSetupStatus()
      : super(
          authService: _FakeAuth(),
          storage: InMemorySetupStatusStorage(),
        );
}

class _FakeAuth extends ChangeNotifier implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
