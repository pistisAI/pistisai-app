// Tests for scripts/hermes/retry_install_download.sh (#1605).
//
// scripts/hermes/install-hermes.sh fetches the pinned vendor installer
// once with `curl -fsSL` and no retry. raw.githubusercontent.com
// returns HTTP 429 (rate limit) or 5xx (transient outage) often enough
// that one failure fails the acceptance leg, indistinguishable from a
// product regression in the release-gating leg (#1523 fixed the same
// shape for the model route).
//
// The helper detects 429/5xx from the curl `-w '%{http_code}'` line,
// backs off (2s, 5s, 10s), and on persistent failure writes a
// "transport unavailable" line that names the URL and the status so CI
// reports the cause by name rather than misreading it as a product
// defect. Non-429/5xx failures (404, DNS, --max-time) fail on the
// first attempt — retrying would just hide a real misconfiguration.
//
// Each test invokes a small bash driver under test/hermes/_driver/
// that sources the real helper and stubs `curl` via PATH (the same
// shape scripts/tests/test_install_hermes_url.sh uses, so the helper
// sees a real curl exit code on the wire). The drivers exit non-zero
// on any failure so the Dart test surfaces the exact message.
//
// Reverting the retry logic turns scenarios A and B red: without the
// wrapper the first attempt's failure would propagate, curl would only
// be called once, and the log/summary would not mention a retry or
// "transport unavailable". Reverting the non-retryable guard turns
// scenario C red: every 404 would trigger a useless retry that could
// mask a regression.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _driverDir = 'test/hermes/_driver';

Future<ProcessResult> _runDriver(String script) async {
  return Process.run(
    'bash',
    [script],
    workingDirectory: Directory.current.path,
  );
}

void main() {
  // The drivers use stub curl binaries whose lifetime is bounded to the
  // driver invocation, so each test is independent and parallel-safe.
  test(
    'retry recovers on HTTP 429 and reports as transient infrastructure',
    () async {
      final r = await _runDriver(
        '$_driverDir/install_retry_success_driver.sh',
      );
      expect(
        r.exitCode,
        0,
        reason: 'driver stdout:\n${r.stdout}\ndriver stderr:\n${r.stderr}',
      );
    },
  );

  test(
    'retry exhausts on persistent HTTP 429 and reports as infrastructure',
    () async {
      final r = await _runDriver(
        '$_driverDir/install_retry_exhausted_driver.sh',
      );
      expect(
        r.exitCode,
        0,
        reason: 'driver stdout:\n${r.stdout}\ndriver stderr:\n${r.stderr}',
      );
    },
  );

  test('non-429/5xx failures (404) are NOT retried', () async {
    final r = await _runDriver(
      '$_driverDir/install_retry_no_retry_driver.sh',
    );
    expect(
      r.exitCode,
      0,
      reason: 'driver stdout:\n${r.stdout}\ndriver stderr:\n${r.stderr}',
    );
  });
}
