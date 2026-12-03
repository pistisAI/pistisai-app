// Single entry point for the acceptance job: runs every acceptance journey in
// one app launch. A second `flutter test` file launch of the Linux app on the
// CI runner did not start ("Unable to start the app on the device"), so
// scripts/run_acceptance_real_hermes.sh runs this file, not the directory.
// Add new journey files here.
//
// Egress audit (#1347): for the whole launch, every `dart:io` client of the
// app process goes through a recording proxy on loopback (see
// test/helpers/egress_audit.dart). Loopback destinations are allowed; any other
// host must be in the egress register for the job's profile, or the last test
// below fails and names it. The journeys make no cloud call, so the expected
// result is zero non-local hosts and zero ledger rows; the audit line is
// printed either way. The UI journey boots the real app, so what the app does
// by itself at startup is audited too.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../../test/helpers/egress_audit.dart';
import 'j1_runtime_smoke_test.dart' as j1;
import 'j2_profile_test.dart' as j2;
import 'support/acceptance_env.dart';
import 'ui_journey_test.dart' as ui;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late EgressAudit audit;

  setUpAll(() async {
    requireProfile();
    audit = await EgressAudit.start(profile: acceptanceProfile);
  });

  tearDownAll(() => audit.stop());

  group('j1 runtime smoke', j1.main);
  group('j2 profile', j2.main);
  // Starts the real app and drives its screens: onboarding, Hermes, chat,
  // settings. Its requests are audited like everything else in this launch.
  group('ui journey', ui.main);

  // Last on purpose: tests in a file run in order.
  test('egress audit: the app process reached only what the register allows', () {
    // ignore: avoid_print
    print(audit.report());
    expect(
      audit.localHosts,
      isNotEmpty,
      reason:
          'the audit saw no request at all: the proxy hook is not in the path',
    );
    audit.verify();
  });
}
