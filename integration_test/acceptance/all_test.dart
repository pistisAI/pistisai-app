// Single entry point for the acceptance job: runs every acceptance journey in
// one app launch. A second `flutter test` file launch of the Linux app on the
// CI runner did not start ("Unable to start the app on the device"), so
// scripts/run_acceptance_real_hermes.sh runs this file, not the directory.
// Add new journey files here.
import 'package:flutter_test/flutter_test.dart';

import 'j1_runtime_smoke_test.dart' as j1;
import 'j2_profile_test.dart' as j2;

void main() {
  group('j1 runtime smoke', j1.main);
  group('j2 profile', j2.main);
}
