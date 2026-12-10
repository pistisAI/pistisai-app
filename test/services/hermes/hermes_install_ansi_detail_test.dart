import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hermes/hermes_install_platform.dart';
import 'package:pistisai/services/hermes/hermes_installer.dart';
import 'package:pistisai/services/hermes/hermes_pin.dart';

import '../../helpers/fake_hermes_install_platform.dart';

/// pm colours every line it prints. `HermesInstallFailure.detail` is drawn in
/// the wizard under the failure message, so those escape bytes must not reach
/// the screen (#1543, acceptance bullet 2).
const String _coloured =
    '\x1b[0;36m←\x1b[0m Checking for uv...\n'
    '\x1b[0;36m←\x1b[0m Installing python + tools + dependencies\n'
    '\x1b[0;31m✗\x1b[0m pm install failed — see output above';

final HermesPin _pin = HermesPin.fromJson(<String, Object?>{
  'package': 'hermes-agent',
  'version': '0.23.6',
  'tag': kFakeHermesTag,
  'channel': 'stable',
  'python': <String, Object?>{'min': '3.11', 'maxExclusive': '3.14'},
  'extraRequirements': <String>[],
});

HermesInstaller _installer(FakeHermesInstallPlatform platform) {
  return HermesInstaller(
    platform: platform,
    pin: _pin,
    probe: (host, port, {apiKey}) async => null,
    installBudget: const Duration(minutes: 30),
    healthTimeout: const Duration(seconds: 3),
    healthInterval: const Duration(seconds: 1),
    delay: (_) async {},
  );
}

void main() {
  group('failure detail carries no escape sequences', () {
    test('hermesFailureTail strips colour codes and keeps the words', () {
      final detail = hermesFailureTail(
        const HermesProcessResult(exitCode: 1, stderr: _coloured),
      );

      expect(detail.contains('\x1b'), isFalse, reason: detail);
      expect(detail, startsWith('exit 1: '));
      expect(detail, contains('Checking for uv...'));
      expect(detail, contains('pm install failed — see output above'));
    });

    test('a setup failure reaching the wizard detail is plain text', () async {
      final platform = FakeHermesInstallPlatform();
      platform.script.add((
        'setup-hermes.sh',
        const HermesProcessResult(exitCode: 1, stderr: _coloured),
      ));

      final report = await _installer(platform).install(userConfirmed: true);

      expect(report.failure!.kind, HermesInstallFailureKind.setupFailed);
      expect(report.failure!.detail.contains('\x1b'), isFalse,
          reason: report.failure!.detail);
      expect(report.failure!.detail, contains('pm install failed'));
    });
  });
}
