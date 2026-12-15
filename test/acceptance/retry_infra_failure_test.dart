// Tests for scripts/acceptance/retry_with_infra_check.sh (#1523).
//
// The acceptance runner's "personal" leg calls a hosted model through
// Hermes. Free-tier providers rate-limit (HTTP 429) or refuse on credit
// (HTTP 402), and both look identical to a product defect in the test log
// (an empty model answer). The wrapper in retry_with_infra_check.sh
// detects 402/429 patterns in the log, prints a "model route unavailable"
// line, and retries the flutter test once. A product failure (no 402/429
// signal) is NOT retried; retrying would just hide a real defect.
//
// Each test invokes a small bash driver under test/acceptance/_driver/
// that sources the real helper, defines a fake run_flutter with
// controlled behaviour, calls retry_run_flutter, and asserts the outcome
// (return code, call count, summary content). The drivers exit non-zero
// on any failure so the Dart test surfaces the exact message.
//
// Reverting the retry logic turns scenarios A and B red: without the
// wrapper, run_flutter is called only once and the summary never mentions
// "model route unavailable" or "recovered on retry". Reverting the
// is_infra_failure guard turns scenario C red: every product failure
// would trigger a useless retry.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _driverDir = 'test/acceptance/_driver';

Future<ProcessResult> _runDriver(String script) async {
  return Process.run(
    'bash',
    [script],
    workingDirectory: Directory.current.path,
  );
}

void main() {
  // Locating the helper from Dart avoids any hard-coded absolute path; the
  // driver scripts resolve their own ROOT, but we use cwd so callers can
  // run `flutter test test/acceptance/retry_infra_failure_test.dart`
  // directly without a special -r flag.
  test(
    'retry recovers on HTTP 429 and reports as transient infrastructure',
    () async {
      final r = await _runDriver('$_driverDir/retry_infra_success_driver.sh');
      expect(
        r.exitCode,
        0,
        reason: 'driver stdout:\n${r.stdout}\ndriver stderr:\n${r.stderr}',
      );
    },
  );

  test(
    'retry exhausts on persistent HTTP 402 and reports as infrastructure',
    () async {
      final r = await _runDriver(
        '$_driverDir/retry_infra_exhausted_driver.sh',
      );
      expect(
        r.exitCode,
        0,
        reason: 'driver stdout:\n${r.stdout}\ndriver stderr:\n${r.stderr}',
      );
    },
  );

  test('product failures are NOT retried', () async {
    final r = await _runDriver('$_driverDir/retry_no_infra_driver.sh');
    expect(
      r.exitCode,
      0,
      reason: 'driver stdout:\n${r.stdout}\ndriver stderr:\n${r.stderr}',
    );
  });

  // #1523 acceptance criterion 1: the helper must include the model id
  // (read from ACCEPTANCE_MODEL_ID) in the retry summary line. Scenario D
  // pins the backward-compat path: when ACCEPTANCE_MODEL_ID is unset
  // (local model leg, fork PR without the secret) the original
  // "HTTP <code> — …" format must be preserved, with no "(model:"
  // suffix.
  test(
    'retry omits the model suffix when ACCEPTANCE_MODEL_ID is unset',
    () async {
      final r = await _runDriver(
        '$_driverDir/retry_no_model_id_driver.sh',
      );
      expect(
        r.exitCode,
        0,
        reason: 'driver stdout:\n${r.stdout}\ndriver stderr:\n${r.stderr}',
      );
    },
  );
}
