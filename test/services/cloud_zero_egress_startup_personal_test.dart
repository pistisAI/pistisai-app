import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/deployment_profile.dart';

import '../helpers/startup_egress_harness.dart';

/// With Cloud services off, the service startup the locator performs
/// reaches no host other than this device (personal profile).
void main() {
  test(
    'service startup with Cloud services off reaches only loopback hosts',
    () async {
      final recorder = await startUpWithCloudOff(DeploymentProfile.personal);
      expect(
        recorder.nonLoopbackHosts,
        isEmpty,
        reason: 'startup contacted: ${recorder.attempts.join(', ')}',
      );
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );
}
