import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/services/deployment_profile.dart';
import 'package:pistisai/services/hardware/hardware_capability_service.dart';
import 'package:pistisai/services/hardware/local_model_capability.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:pistisai/widgets/settings/deployment_profile_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeHardware implements HardwareCapabilityService {
  _FakeHardware(this.capability);

  final LocalModelCapability capability;

  @override
  Future<LocalModelCapabilityResult> check() async =>
      LocalModelCapabilityResult(
        capability: capability,
        reason: LocalModelCapabilityReason.meetsRecommendedMemory,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(WidgetTester tester, LocalModelCapability capability) async {
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SingleChildScrollView(
        child: DeploymentProfileTile(hardware: _FakeHardware(capability)),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<DeploymentProfile> _stored() =>
    SettingsPreferenceService().getDeploymentProfile();

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('shows personal selected by default with the explanation',
      (tester) async {
    await _pump(tester, LocalModelCapability.sufficient);

    final selector = tester.widget<SegmentedButton<DeploymentProfile>>(
        find.byKey(const Key('deployment_profile_selector')));
    expect(selector.selected, {DeploymentProfile.personal});
    expect(find.text('Deployment profile'), findsOneWidget);
    expect(find.textContaining('data processing agreement'), findsOneWidget);
    expect(await _stored(), DeploymentProfile.personal);
  });

  testWidgets('choosing sealed asks for confirmation; cancel keeps personal',
      (tester) async {
    await _pump(tester, LocalModelCapability.sufficient);

    await tester.tap(find.text('Sealed'));
    await tester.pumpAndSettle();
    expect(find.text('Switch to a sealed setup?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await _stored(), DeploymentProfile.personal);
  });

  testWidgets('confirming sealed stores it; personal needs no confirmation',
      (tester) async {
    await _pump(tester, LocalModelCapability.sufficient);

    await tester.tap(find.text('Sealed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch to sealed'));
    await tester.pumpAndSettle();
    expect(await _stored(), DeploymentProfile.sealed);

    await tester.tap(find.text('Personal'));
    await tester.pumpAndSettle();
    expect(find.text('Switch to a sealed setup?'), findsNothing);
    expect(await _stored(), DeploymentProfile.personal);
  });

  testWidgets('readiness: ready', (tester) async {
    await _pump(tester, LocalModelCapability.sufficient);
    expect(find.byKey(const Key('sealed_local_model_ready')), findsOneWidget);
  });

  testWidgets('readiness: not ready names a provided local machine',
      (tester) async {
    await _pump(tester, LocalModelCapability.insufficient);
    expect(
        find.byKey(const Key('sealed_local_model_not_ready')), findsOneWidget);
    expect(find.textContaining('A local machine we provide can host'),
        findsOneWidget);
  });

  testWidgets('readiness: unknown', (tester) async {
    await _pump(tester, LocalModelCapability.unknown);
    expect(find.byKey(const Key('sealed_local_model_unknown')), findsOneWidget);
  });
}
