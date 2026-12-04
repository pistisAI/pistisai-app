import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hermes/hermes_install_platform.dart';
import 'package:pistisai/services/hermes/hermes_installer.dart';
import 'package:pistisai/services/hermes/hermes_pin.dart';

import '../../helpers/fake_hermes_install_platform.dart';

final HermesPin _pin = HermesPin.fromJson(<String, Object?>{
  'package': 'hermes-agent',
  'version': '0.23.6',
  'tag': 'v0.23.6',
  'channel': 'stable',
  'python': <String, Object?>{'min': '3.11', 'maxExclusive': '3.14'},
  'extraRequirements': <String>[],
});

HermesProcessResult _ok(String out) =>
    HermesProcessResult(exitCode: 0, stdout: out);

/// Every command succeeds: the clone produces the pinned tag and the
/// installed launcher reports the pinned version.
FakeHermesInstallPlatform _happy() {
  final platform = FakeHermesInstallPlatform();
  platform.script.add(('--version', _ok('Hermes Agent v0.23.6\n')));
  return platform;
}

HermesInstaller _installer(
  FakeHermesInstallPlatform platform, {
  HermesHealthProbe? probe,
  Duration budget = const Duration(minutes: 30),
  Duration healthTimeout = const Duration(seconds: 3),
}) {
  return HermesInstaller(
    platform: platform,
    pin: _pin,
    probe:
        probe ??
        (host, port, {apiKey}) async {
          if (platform.started.isEmpty) return null;
          return HermesHealth(
            ok: true,
            version: '0.23.6',
            modelIds: apiKey == null
                ? const <String>[]
                : const <String>['hermes-agent'],
          );
        },
    installBudget: budget,
    healthTimeout: healthTimeout,
    healthInterval: const Duration(seconds: 1),
    delay: (_) async {},
  );
}

void main() {
  group('Windows install path', () {
    test('setup command uses PowerShell on Windows', () async {
      final platform = FakeHermesInstallPlatform(isWindows: true);
      final (executable, arguments) = platform.setupCommand(r'C:\fake\install\dir');
      
      expect(executable, 'powershell');
      expect(arguments, [
        '-NoProfile',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        r'C:\fake\install\dir\setup-hermes.ps1',
        '-RuntimeOnly',
      ]);
    });

    test('launcher path uses .cmd extension on Windows', () async {
      final platform = FakeHermesInstallPlatform(isWindows: true);
      final launcherPath = platform.installHermes(r'C:\fake\install\dir');
      
      expect(launcherPath, r'C:\fake\install\dir\.hermes\bin\hermes.cmd');
    });

    test('full install flow works on Windows', () async {
      final platform = _happy();
      platform.isWindows = true;
      final report = await _installer(platform).install(userConfirmed: true);

      expect(report.ready, isTrue);
      expect(report.failure, isNull);
      expect(report.installedVersion, '0.23.6');
      expect(report.runningVersion, '0.23.6');
      expect(report.healthy, isTrue);
      expect(report.executable, r'C:\Users\Test\AppData\Roaming\pistisai\hermes\hermes-agent\.hermes\bin\hermes.cmd');

      // Verify PowerShell setup command was used
      final setupCommands = platform.commands
          .where((c) => c.contains('powershell'))
          .toList();
      expect(setupCommands, isNotEmpty);
      expect(setupCommands.first, contains('-File'));
      expect(setupCommands.first, contains('setup-hermes.ps1'));
      expect(setupCommands.first, contains('-RuntimeOnly'));

      // Verify clone used correct tag
      final cloneCommand = platform.commands.firstWhere((c) => c.contains('clone'));
      expect(cloneCommand, contains('--branch v0.23.6'));
      expect(cloneCommand, contains('https://github.com/NousResearch/hermes-agent'));
    });
  });
}