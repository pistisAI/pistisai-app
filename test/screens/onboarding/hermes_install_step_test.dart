import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/onboarding/steps/hermes_install_step.dart';
import 'package:pistisai/services/auth_service.dart';
import 'package:pistisai/services/hermes/hermes_install_platform.dart';
import 'package:pistisai/services/hermes/hermes_installer.dart';
import 'package:pistisai/services/hermes/hermes_pin.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:pistisai/services/provider_configuration_manager.dart';
import 'package:pistisai/services/provider_discovery_service.dart';
import 'package:pistisai/services/setup_status_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_hermes_install_platform.dart';

final HermesPin _pin = HermesPin.fromJson(<String, Object?>{
  'package': 'hermes-agent',
  'version': '0.23.6',
  'commit': kFakeHermesCommit,
  'python': <String, Object?>{'min': '3.11', 'maxExclusive': '3.14'},
  'extraRequirements': <String>[],
});

HermesInstaller _installer(
  FakeHermesInstallPlatform platform, {
  bool gatewayAnswers = true,
}) {
  return HermesInstaller(
    platform: platform,
    pin: _pin,
    probe: (host, port, {apiKey}) async {
      // Nothing answers until the app has started Hermes.
      if (!gatewayAnswers || platform.started.isEmpty) {
        return null;
      }
      return const HermesHealth(ok: true, version: '0.23.6');
    },
    healthTimeout: const Duration(seconds: 2),
    delay: (_) async {},
  );
}

FakeHermesInstallPlatform _platform() {
  final platform = FakeHermesInstallPlatform();
  platform.script
    ..add((
      'import sys',
      const HermesProcessResult(exitCode: 0, stdout: '3.12\n'),
    ))
    ..add((
      '--version',
      const HermesProcessResult(exitCode: 0, stdout: 'Hermes Agent v0.23.6\n'),
    ));
  return platform;
}

Future<void> _pump(WidgetTester tester, HermesInstaller installer) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: HermesInstallStep(installer: installer)),
    ),
  );
  await tester.pumpAndSettle();
}

class _FakeAuthService extends ChangeNotifier implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('HermesInstallStep', () {
    testWidgets('opening the step downloads and installs nothing', (
      tester,
    ) async {
      final platform = _platform();
      await _pump(tester, _installer(platform));

      expect(
        find.text('Hermes is not installed on this computer.'),
        findsOneWidget,
      );
      expect(find.text('Install Hermes 0.23.6'), findsOneWidget);
      expect(platform.commands.where((c) => c.contains('pip')), isEmpty);
      expect(platform.started, isEmpty);
    });

    testWidgets('an installed matching Hermes offers no install', (
      tester,
    ) async {
      final platform = _platform()
        ..existingHermes = '/usr/bin/hermes'
        ..script.insert(0, (
          '--version',
          const HermesProcessResult(
            exitCode: 0,
            stdout: 'Hermes Agent v0.23.6\n',
          ),
        ));
      await _pump(tester, _installer(platform));

      expect(find.textContaining('Hermes 0.23.6 is installed'), findsOneWidget);
      expect(find.text('Install Hermes 0.23.6'), findsNothing);
    });

    testWidgets('a newer installed Hermes shows no warning and no install', (
      tester,
    ) async {
      final platform = _platform()
        ..existingHermes = '/usr/bin/hermes'
        ..script.insert(0, (
          '--version',
          const HermesProcessResult(
            exitCode: 0,
            stdout: 'Hermes Agent v0.24.0\n',
          ),
        ));
      await _pump(tester, _installer(platform));

      // Supported: newer Hermes is fine, so no risk message and no button.
      expect(find.textContaining('newer versions work too'), findsOneWidget);
      expect(find.textContaining('may not work'), findsNothing);
      expect(find.text('Install Hermes 0.23.6'), findsNothing);
    });

    testWidgets('an older installed Hermes offers an update, never a downgrade',
        (tester) async {
      final platform = _platform()
        ..existingHermes = '/usr/bin/hermes'
        ..script.insert(0, (
          '--version',
          const HermesProcessResult(
            exitCode: 0,
            stdout: 'Hermes Agent v0.18.2\n',
          ),
        ));
      await _pump(tester, _installer(platform));

      // The button installs the pinned (newer) version — an upgrade.
      expect(find.textContaining('You can update to that version'),
          findsOneWidget);
      expect(find.text('Install Hermes 0.23.6'), findsOneWidget);
      expect(find.text('Install Hermes 0.18.2'), findsNothing);
    });

    testWidgets('the Install button runs the install and shows the report', (
      tester,
    ) async {
      final platform = _platform();
      await _pump(tester, _installer(platform));

      await tester.tap(find.text('Install Hermes 0.23.6'));
      await tester.pumpAndSettle();

      expect(platform.commands.any((c) => c.contains(' install ')), isTrue);
      expect(platform.started, hasLength(1));
      expect(find.text('Installed: Hermes 0.23.6'), findsOneWidget);
      expect(find.textContaining('Model: none loaded'), findsOneWidget);
      expect(
        find.textContaining('Ready. Hermes 0.23.6 is running'),
        findsOneWidget,
      );
    });

    testWidgets('a failed install says not ready and offers Retry', (
      tester,
    ) async {
      final platform = _platform();
      platform.script.insert(0, (
        ' install ',
        const HermesProcessResult(exitCode: 1, stderr: 'network down'),
      ));
      await _pump(tester, _installer(platform));

      await tester.tap(find.text('Install Hermes 0.23.6'));
      await tester.pumpAndSettle();

      expect(find.text('Not ready.'), findsOneWidget);
      expect(find.textContaining('could not be installed'), findsOneWidget);
      expect(find.textContaining('network down'), findsOneWidget);
      expect(find.textContaining('Ready. Hermes'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('wizard step list', () {
    late FakeHermesInstallPlatform platform;

    SetupWizardService wizard({HermesInstaller? installer}) {
      SharedPreferences.setMockInitialValues({});
      return SetupWizardService(
        ProviderDiscoveryService(),
        SetupStatusService(
          authService: _FakeAuthService(),
          storage: InMemorySetupStatusStorage(),
        ),
        ProviderConfigurationManager(),
        hermesInstaller: installer,
      );
    }

    setUp(() => platform = _platform());

    test('a local Hermes gets the install step right after the location', () {
      final service = wizard(installer: _installer(platform));
      service.selectHermesLocation(HermesLocation.local);
      final kinds = service.stepKinds;
      expect(
        kinds.indexOf(WizardStepKind.hermesInstall),
        kinds.indexOf(WizardStepKind.location) + 1,
      );
    });

    test('a Tailscale Hermes does not', () {
      final service = wizard(installer: _installer(platform));
      service.selectHermesLocation(HermesLocation.tailscale);
      expect(service.stepKinds, isNot(contains(WizardStepKind.hermesInstall)));
    });

    test('with no installer (web, mobile) there is no install step', () {
      final service = wizard();
      service.selectHermesLocation(HermesLocation.local);
      expect(service.stepKinds, isNot(contains(WizardStepKind.hermesInstall)));
    });

    test('moving through the wizard never runs an install', () {
      final service = wizard(installer: _installer(platform));
      service.selectHermesLocation(HermesLocation.local);
      service.nextStep();
      service.nextStep();
      expect(platform.commands, isEmpty);
      expect(platform.started, isEmpty);
    });
  });
}
