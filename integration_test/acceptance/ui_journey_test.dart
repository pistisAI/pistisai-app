// Acceptance through the app's SCREENS (issue #1347).
//
// j1 and j2 call the app's services and never build its widget tree. This
// journey starts the real app (`main()` of lib/main.dart, no test double for
// the shell, the router or the services) and drives it the way a person does,
// with finders by Key and by the app's own localized labels:
//
//   first start (the setup wizard opens) -> where Hermes runs (this device)
//   -> the loopback Hermes the job started (URL and key typed in) -> the
//   connection test passes -> access settings applied -> chat -> a message is
//   sent and the model's reply shows on screen -> Settings -> General (the
//   privacy and cloud switches; both off, the profile is the job's profile)
//   -> back to chat.
//
// It runs inside all_test.dart, after the egress audit started, so every
// request the app makes while it boots and while it is driven goes through the
// recording proxy and shows up in the EGRESS AUDIT line.
//
// The app boots once per process, so the journey is one test; each step prints
// a "UI JOURNEY step" line, and a failure names the step it stopped at.
//
// State: the wizard must open, so the journey needs a clean app data folder.
// A CI runner has one; scripts/run_acceptance_real_hermes.sh points
// XDG_DATA_HOME at a new temp directory for local runs as well.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/main.dart' as app;
import 'package:pistisai/screens/config/config_screen.dart';
import 'package:pistisai/screens/onboarding/steps/access_profile_step.dart';
import 'package:pistisai/screens/onboarding/steps/hermes_bot_step.dart';
import 'package:pistisai/screens/onboarding/steps/hermes_install_step.dart';
import 'package:pistisai/screens/settings/general_settings_screen.dart';
import 'package:pistisai/services/deployment_profile.dart';
import 'package:pistisai/services/desktop_control/computer_use_linux_wayland.dart';
import 'package:pistisai/services/settings_preference_service.dart';

import 'support/acceptance_env.dart';

const _question =
    'What is 17 plus 25? Reply with only the number, no other text.';

int _stepNumber = 0;

void _step(String name) {
  _stepNumber++;
  // ignore: avoid_print
  print('UI JOURNEY step $_stepNumber passed: $name');
}

/// Pumps real time until [finder] matches, or fails naming [what].
Future<void> _waitFor(
  WidgetTester tester,
  Finder finder,
  String what, {
  Duration timeout = const Duration(seconds: 60),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 200));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail(
    'UI journey stopped: "$what" did not show within $timeout. '
    'On screen: ${_onScreen()}',
  );
}

/// What the person would see: the texts on screen, so a failure in the log
/// says where the journey is.
String _onScreen() => find
    .byType(Text)
    .evaluate()
    .map((e) => (e.widget as Text).data)
    .whereType<String>()
    .where((t) => t.trim().isNotEmpty)
    .take(40)
    .join(' | ');

/// Scrolls the vertical list inside [within] until [finder] is built and on
/// screen (lists build their rows lazily, and a page may still be loading).
Future<void> _scrollTo(
  WidgetTester tester,
  Finder finder, {
  required Finder within,
  double dy = 300,
}) async {
  final vertical = find.descendant(
    of: within,
    matching: find.byWidgetPredicate(
      (w) => w is Scrollable && w.axis == Axis.vertical,
    ),
  );
  await _waitFor(tester, vertical, 'a scrollable page');
  // Down first; a row above the current position is found going up.
  for (final step in [dy, -dy]) {
    if (finder.evaluate().isNotEmpty) break;
    try {
      await tester.scrollUntilVisible(
        finder,
        step,
        scrollable: vertical.first,
        maxScrolls: 100,
      );
      return;
    } on StateError {
      // Not in this direction: try the other one.
    }
  }
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder.first);
    return;
  }
  fail(
    'UI journey stopped: the target ($finder) never showed while scrolling. '
    'On screen: ${_onScreen()}',
  );
}

Future<void> _tap(WidgetTester tester, Finder finder, String what) async {
  await _waitFor(tester, finder, what);
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(finder.first);
  // Long enough for a route transition (about 300 ms) to finish, so the old
  // and the new page are not both on screen when the next step looks.
  await tester.pump(const Duration(milliseconds: 800));
}

/// Taps the wizard's Next button once it is enabled (it is disabled while a
/// step is working, for example the package install).
Future<void> _wizardNext(WidgetTester tester, String what) async {
  final next = find.byKey(const Key('wizard-next'));
  await _waitFor(tester, next, 'the wizard Next button ($what)');
  final deadline = DateTime.now().add(const Duration(minutes: 3));
  while (tester.widget<FilledButton>(next).onPressed == null) {
    if (DateTime.now().isAfter(deadline)) {
      fail('UI journey stopped: Next stayed disabled at "$what"');
    }
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.tap(next);
  await tester.pump(const Duration(milliseconds: 400));
}

bool _switchValue(WidgetTester tester, String key) =>
    tester.widget<SwitchListTile>(find.byKey(Key(key))).value;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'ui journey ($acceptanceProfile): onboarding, Hermes, chat, settings',
    (tester) async {
      requireRuntime();
      requireProfile();
      expect(
        modelConfigured || modelPath == 'local',
        isTrue,
        reason: 'no model route: the job must start a local or hosted model',
      );
      _stepNumber = 0;

      // The real app, started the way the desktop binary starts it. main() is
      // declared `void ... async`, so there is nothing to await: the first
      // wait below pumps until the wizard shows.
      app.main();
      await tester.pump(const Duration(milliseconds: 500));

      // 1. First start: the setup wizard opens on its first step.
      await _waitFor(
        tester,
        find.byKey(const Key('wizard-set-up-later')),
        'the setup wizard (first start); is the app data folder clean?',
        timeout: const Duration(minutes: 2),
      );
      _step('first start opens the setup wizard');

      // 2. Welcome -> role: this computer is the hub. #1492 moved the
      // hub-or-client choice to step 2; step 3 (the location step) only
      // appears after the role is selected.
      await _wizardNext(tester, 'welcome');
      await _tap(
        tester,
        find.byKey(const Key('wizard-role-hub')),
        'the "hub" role choice',
      );
      await _wizardNext(tester, 'role');
      _step('App role: hub');

      // 3. Location -> Hermes runs on this device.
      await _tap(
        tester,
        find.byKey(const Key('wizard-location-local')),
        'the "this device" choice',
      );
      await _wizardNext(tester, 'location');
      _step('Hermes location: this device');

      // 4. The install step only inspects; the job's Hermes is already there.
      final urlField = find.byKey(const Key('wizard-hermes-url'));
      final installStep = find.byType(HermesInstallStep);
      await _waitFor(
        tester,
        find.byWidgetPredicate(
          (w) =>
              w is HermesInstallStep || w.key == const Key('wizard-hermes-url'),
        ),
        'the Hermes install step or the URL step',
      );
      if (installStep.evaluate().isNotEmpty) {
        await _wizardNext(
          tester,
          'Hermes install (skipped, nothing installed)',
        );
      }

      // 5. Point the app at the loopback Hermes the job started.
      final keyField = find.byKey(const Key('wizard-hermes-api-key'));
      await _waitFor(
        tester,
        keyField,
        'the Hermes API key field (auto-detect finished)',
      );
      await tester.enterText(urlField, hermesUrl);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(keyField, hermesApiKey);
      await tester.pump(const Duration(milliseconds: 200));
      await _tap(
        tester,
        find.byKey(const Key('wizard-hermes-url-continue')),
        'Save and continue on the Hermes URL step',
      );
      _step('Hermes URL and key entered');

      // 6. The connection test must really pass.
      await _waitFor(
        tester,
        find.byKey(const Key('wizard-connection-verified')),
        'a passing connection test against the loopback Hermes',
      );
      _step('connection test verified');
      await _wizardNext(tester, 'connection test');

      // 7. The package step (local Hermes), then the access settings. The
      // package step installs into the Hermes home; Next stays disabled while
      // it works and is enabled again when it has a report (also a failed one:
      // the step never blocks the wizard).
      final apply = find.byKey(const Key('access_profile_apply'));
      await _waitFor(
        tester,
        find.byWidgetPredicate(
          (w) =>
              w is HermesBotStep || w.key == const Key('access_profile_apply'),
        ),
        'the Hermes package step or the access settings step',
      );
      if (apply.evaluate().isEmpty) {
        await tester.pump(const Duration(seconds: 1));
        await _wizardNext(tester, 'Hermes package step');
      }
      // The access settings are a long list: scroll to the Apply button.
      await _scrollTo(tester, apply, within: find.byType(AccessProfileStep));
      await _tap(tester, apply, 'Apply on the access settings step');
      // The result line is appended below the button: scroll down to it.
      await _scrollTo(
        tester,
        find.byKey(const Key('access_profile_result')),
        within: find.byType(AccessProfileStep),
      );
      await _wizardNext(tester, 'access settings');
      _step('access settings applied');

      // 8. Hub credentials (#1492): the role chosen at step 2 picked the
      // hub flow, which now inserts this step before completion. The wizard
      // exposes it via the default Next button, so we just advance.
      await _wizardNext(tester, 'hub credentials');
      _step('hub credentials step shown');

      // 9. Finish: the app opens the chat.
      await _wizardNext(tester, 'completion');
      final input = find.byKey(const Key('message-input-field'));
      await _waitFor(tester, input, 'the chat message field');
      _step('setup finished, chat is open');

      // 10. Send a message; the model's reply must show on screen. The first
      // turn of the pinned local model can take many minutes.
      await tester.enterText(input, _question);
      await tester.pump(const Duration(milliseconds: 200));
      await _tap(
        tester,
        find.byKey(const Key('message-input-send')),
        'the send button',
      );
      await _waitFor(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('message-user')),
          matching: find.textContaining('17 plus 25', findRichText: true),
        ),
        'the sent message in the conversation',
      );
      await _waitFor(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('message-assistant')),
          matching: find.textContaining('42', findRichText: true),
        ),
        'the model reply (17 + 25 = 42) on screen',
        timeout: const Duration(minutes: 25),
      );
      _step('the model reply is on screen');

      // 11. Settings -> General: the cloud switches and the profile.
      await _tap(
        tester,
        find.byKey(const Key('chat-open-settings')),
        'the Settings button in the chat',
      );
      final generalLink = find.byKey(
        const Key('config-page-/settings/general'),
      );
      await _waitFor(
        tester,
        find.byKey(const Key('nav-item-0')),
        'the Config page with its sidebar',
      );
      // The links to the settings pages are on the System tab.
      await _tap(
        tester,
        find.byKey(const Key('config-tab-system')),
        'the System tab of Config',
      );
      await _scrollTo(tester, generalLink, within: find.byType(ConfigScreen));
      await _tap(tester, generalLink, 'the General settings page link');
      final servicesSwitch = find.byKey(const Key('cloud-services-switch'));
      await _waitFor(tester, servicesSwitch, 'the cloud services switch');
      final l10n = AppLocalizations.of(tester.element(servicesSwitch));

      // The sealed run picks the Sealed profile on this page, as a person
      // would (a confirmation dialog first); the personal run keeps the
      // default. Either way the saved profile must be the job's profile.
      if (acceptanceProfile == 'sealed') {
        final selector = find.byKey(const Key('deployment_profile_selector'));
        await _scrollTo(
          tester,
          selector,
          within: find.byType(GeneralSettingsScreen),
        );
        await _tap(
          tester,
          find.descendant(
            of: selector,
            matching: find.text(l10n.deploymentProfileSealed),
          ),
          'the Sealed profile segment',
        );
        await _tap(
          tester,
          find.byKey(const Key('deployment-profile-confirm')),
          'the confirm button for the sealed profile',
        );
        await tester.pump(const Duration(seconds: 1));
      }
      expect(
        await SettingsPreferenceService().getDeploymentProfile(),
        DeploymentProfile.fromStorage(acceptanceProfile),
        reason: 'the saved deployment profile is not the job\'s profile',
      );
      _step('deployment profile is $acceptanceProfile');

      // Both cloud switches are off, in either profile. Each is scrolled into
      // view before it is read (rows off screen are not built).
      for (final (key, why) in const [
        ('cloud-services-switch', 'cloud services'),
        ('cloud-llm-providers-switch', 'cloud model providers'),
      ]) {
        final row = find.byKey(Key(key));
        await _scrollTo(
          tester,
          row,
          within: find.byType(GeneralSettingsScreen),
        );
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          _switchValue(tester, key),
          isFalse,
          reason: '$why must be off until the user turns them on',
        );
      }
      _step('cloud services and cloud model providers are off');

      // 12. Back out: General -> Settings -> chat.
      await _tap(tester, find.byType(BackButton), 'the back button');
      await _tap(
        tester,
        find.byKey(const Key('nav-item-0')),
        'Home in the sidebar',
      );
      await _waitFor(tester, input, 'the chat after leaving Settings');
      _step('back in the chat');

      // main() keeps one semantics handle open for the whole run (the tree
      // stays published for computer-use clients); the test framework fails a
      // test that ends with one open, so release it here.
      ComputerUseLinuxWayland.releaseAtSpiSemanticsForTest();
    },
    timeout: const Timeout(Duration(minutes: 45)),
  );
}
