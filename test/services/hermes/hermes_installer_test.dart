import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hermes/hermes_install_platform.dart';
import 'package:pistisai/services/hermes/hermes_installer.dart';
import 'package:pistisai/services/hermes/hermes_pin.dart';

import '../../helpers/fake_hermes_install_platform.dart';

final HermesPin _pin = HermesPin.fromJson(<String, Object?>{
  'package': 'hermes-agent',
  'version': '0.23.6',
  'tag': kFakeHermesTag,
  'channel': 'stable',
  'python': <String, Object?>{'min': '3.11', 'maxExclusive': '3.14'},
  'extraRequirements': <String>[],
});

HermesProcessResult _ok(String out) =>
    HermesProcessResult(exitCode: 0, stdout: out);

HermesProcessResult _fail(String err) =>
    HermesProcessResult(exitCode: 1, stderr: err);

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

Future<HermesHealth?> _nothingListening(
  String host,
  int port, {
  String? apiKey,
}) async => null;

void main() {
  group('inspect (detection)', () {
    test('absent: no launcher anywhere', () async {
      final platform = FakeHermesInstallPlatform();
      final inspection = await _installer(
        platform,
        probe: _nothingListening,
      ).inspect();
      expect(inspection.relation, HermesVersionRelation.absent);
      expect(inspection.needsInstall, isTrue);
      expect(inspection.executable, isNull);
      expect(platform.commands, isEmpty);
    });

    test('installed and matching the pin', () async {
      final platform = FakeHermesInstallPlatform()
        ..existingHermes = '/usr/bin/hermes';
      platform.script.add(('--version', _ok('Hermes Agent v0.23.6\n')));
      final inspection = await _installer(
        platform,
        probe: _nothingListening,
      ).inspect();
      expect(inspection.relation, HermesVersionRelation.match);
      expect(inspection.installedVersion, '0.23.6');
      expect(inspection.needsInstall, isFalse);
      expect(inspection.appManaged, isFalse);
    });

    test('installed but older than the pin: offer the update', () async {
      final platform = FakeHermesInstallPlatform()
        ..existingHermes = '/usr/bin/hermes';
      platform.script.add(('--version', _ok('Hermes Agent v0.18.2\n')));
      final inspection = await _installer(
        platform,
        probe: _nothingListening,
      ).inspect();
      expect(inspection.relation, HermesVersionRelation.olderThanPin);
      expect(inspection.needsInstall, isTrue);
    });

    test('installed but newer than the pin is supported: no install', () async {
      final platform = FakeHermesInstallPlatform()
        ..existingHermes = '/usr/bin/hermes';
      platform.script.add(('--version', _ok('Hermes Agent v0.24.0\n')));
      final inspection = await _installer(
        platform,
        probe: _nothingListening,
      ).inspect();
      expect(inspection.relation, HermesVersionRelation.newerThanPin);
      expect(inspection.needsInstall, isFalse);
    });

    test('an unreadable version is not reported as a match', () async {
      final platform = FakeHermesInstallPlatform()
        ..existingHermes = '/usr/bin/hermes';
      platform.script.add(('--version', _fail('boom')));
      final inspection = await _installer(
        platform,
        probe: _nothingListening,
      ).inspect();
      expect(inspection.relation, HermesVersionRelation.unknown);
      expect(inspection.needsInstall, isTrue);
    });

    test('the app-owned clone is read through `hermes --version`', () async {
      final platform = _happy()
        ..files.add('/app/hermes/hermes-agent/.hermes/bin/hermes');
      final inspection = await _installer(
        platform,
        probe: _nothingListening,
      ).inspect();
      expect(inspection.appManaged, isTrue);
      expect(inspection.relation, HermesVersionRelation.match);
      expect(platform.commands.single, contains('--version'));
    });

    test('reports a gateway already answering on loopback', () async {
      final platform = FakeHermesInstallPlatform();
      final inspection = await _installer(
        platform,
        probe: (host, port, {apiKey}) async =>
            const HermesHealth(ok: true, version: '0.23.6'),
      ).inspect();
      expect(inspection.running, isTrue);
      expect(inspection.runningVersion, '0.23.6');
    });

    test('unsupported platform: nothing is probed or run', () async {
      final platform = FakeHermesInstallPlatform(supported: false);
      final inspection = await _installer(platform).inspect();
      expect(inspection.supported, isFalse);
      expect(inspection.needsInstall, isFalse);
      expect(platform.commands, isEmpty);
    });
  });

  group('install', () {
    test('does nothing without the user confirming', () async {
      final platform = _happy();
      final report = await _installer(platform).install(userConfirmed: false);
      expect(report.ready, isFalse);
      expect(report.failure!.kind, HermesInstallFailureKind.notConfirmed);
      expect(platform.commands, isEmpty);
      expect(platform.started, isEmpty);
    });

    test('inspect never clones or installs', () async {
      final platform = _happy();
      await _installer(platform).inspect();
      expect(platform.commands.where((c) => c.contains('clone')), isEmpty);
      expect(platform.started, isEmpty);
    });

    test(
      'success: clones the pinned tag, runs setup, starts on loopback',
      () async {
        final platform = _happy();
        final report = await _installer(platform).install(userConfirmed: true);

        expect(report.ready, isTrue);
        expect(report.failure, isNull);
        expect(report.installedVersion, '0.23.6');
        expect(report.runningVersion, '0.23.6');
        expect(report.healthy, isTrue);
        expect(report.executable, '/app/hermes/hermes-agent/.hermes/bin/hermes');
        expect(report.modelIds, <String>['hermes-agent']);
        expect(report.steps.map((s) => s.id), <HermesStepId>[
          HermesStepId.clone,
          HermesStepId.setup,
          HermesStepId.verifyVersion,
          HermesStepId.start,
          HermesStepId.health,
        ]);

        final clone = platform.commands.firstWhere((c) => c.contains('clone'));
        expect(clone, contains('--branch v0.23.6'));
        expect(clone, contains('https://github.com/NousResearch/hermes-agent'));
        final setup = platform.commands.firstWhere(
          (c) => c.contains('setup-hermes.sh'),
        );
        expect(setup, contains('--runtime-only'));
        expect(platform.started.single, contains('gateway run'));
        expect(platform.started.single, contains('HOST=127.0.0.1'));
        expect(platform.started.single, contains('PORT=8642'));
      },
    );

    test('a git clone failure is reported with its output', () async {
      final platform = _happy();
      platform.script.insert(0, (
        'clone',
        _fail('could not read from remote repository'),
      ));
      final report = await _installer(platform).install(userConfirmed: true);
      expect(report.failure!.kind, HermesInstallFailureKind.cloneFailed);
      expect(report.failure!.detail, contains('could not read'));
      expect(platform.started, isEmpty);
    });

    test('setup-hermes.sh failure is reported, not hidden', () async {
      final platform = _happy();
      platform.script.insert(0, (
        'setup-hermes.sh',
        _fail('pm install failed'),
      ));
      final report = await _installer(platform).install(userConfirmed: true);
      expect(report.failure!.kind, HermesInstallFailureKind.setupFailed);
      expect(report.failure!.detail, contains('pm install failed'));
      expect(platform.started, isEmpty);
    });

    test('setup-hermes.sh is patched before setup runs', () async {
      final platform = _happy();
      final report = await _installer(platform).install(userConfirmed: true);
      expect(report.failure, isNull, reason: report.failure?.detail);
      expect(platform.patchedScripts, hasLength(1));
      expect(platform.patchedScripts.single, contains('setup-hermes.sh'));
      // The patch runs before setup, never after.
      final patchIdx = platform.patchedScripts.length;
      expect(platform.commands[patchIdx], contains('setup-hermes.sh'));
    });

    test('patch failure is reported as a setup failure', () async {
      final platform = _happy();
      platform.patchSucceeds = false;
      final report = await _installer(platform).install(userConfirmed: true);
      expect(report.failure!.kind, HermesInstallFailureKind.setupFailed);
      expect(
        report.failure!.detail,
        contains('Could not patch'),
      );
      expect(report.failure!.detail, contains('setup-hermes.sh'));
      // setup-hermes.sh never runs when the patch fails.
      expect(
        platform.commands.any((c) => c.contains('setup-hermes.sh')),
        isFalse,
      );
      expect(platform.started, isEmpty);
    });

    test('a different Hermes already on the port is not taken for ours',
        () async {
      final platform = _happy();
      final report = await _installer(
        platform,
        probe: (host, port, {apiKey}) async =>
            const HermesHealth(ok: true, version: '0.17.0'),
      ).install(userConfirmed: true);
      expect(report.failure!.kind, HermesInstallFailureKind.startFailed);
      expect(report.failure!.detail, contains('0.17.0'));
      expect(platform.started, isEmpty);
    });

    test('setup succeeding with the wrong version is a failure', () async {
      final platform = _happy();
      platform.script.insert(0, ('--version', _ok('Hermes Agent v0.18.0\n')));
      final report = await _installer(platform).install(userConfirmed: true);
      expect(report.failure!.kind, HermesInstallFailureKind.versionMismatch);
      expect(report.installedVersion, '0.18.0');
      expect(report.ready, isFalse);
      expect(platform.started, isEmpty);
    });

    test('health timeout is a failure, never a silent success', () async {
      final platform = _happy();
      var probes = 0;
      final report = await _installer(
        platform,
        probe: (host, port, {apiKey}) async {
          probes++;
          return null;
        },
        healthTimeout: const Duration(seconds: 5),
      ).install(userConfirmed: true);
      expect(report.failure!.kind, HermesInstallFailureKind.healthTimeout);
      expect(report.healthy, isFalse);
      expect(report.ready, isFalse);
      expect(probes, greaterThan(3));
      expect(platform.started, hasLength(1));
    });

    test('a gateway that cannot be started is reported', () async {
      final platform = _happy()..startOk = false;
      final report = await _installer(
        platform,
        probe: _nothingListening,
      ).install(userConfirmed: true);
      expect(report.failure!.kind, HermesInstallFailureKind.startFailed);
    });

    test('cancel stops the install before the next step', () async {
      final platform = _happy();
      final cancel = HermesCancelToken();
      platform.onRun = (line) {
        if (line.contains('setup-hermes.sh')) cancel.cancel();
      };
      final report = await _installer(platform)
          .install(userConfirmed: true, cancel: cancel);
      expect(report.failure!.kind, HermesInstallFailureKind.cancelled);
      expect(platform.started, isEmpty);
    });

    test(
      'a step cut short by the timeout reports the budget, not success',
      () async {
        final platform = _happy();
        platform.script.insert(0, (
          'setup-hermes.sh',
          const HermesProcessResult(exitCode: -1, timedOut: true),
        ));
        final report = await _installer(platform).install(userConfirmed: true);
        expect(report.failure!.kind, HermesInstallFailureKind.budgetExceeded);
      },
    );

    test('an exhausted install budget stops before running anything', () async {
      final platform = _happy();
      final report = await _installer(
        platform,
        budget: Duration.zero,
      ).install(userConfirmed: true);
      expect(report.failure!.kind, HermesInstallFailureKind.budgetExceeded);
      expect(platform.commands, isEmpty);
    });

    test('unsupported platform refuses to install', () async {
      final platform = FakeHermesInstallPlatform(supported: false);
      final report = await _installer(platform).install(userConfirmed: true);
      expect(
        report.failure!.kind,
        HermesInstallFailureKind.unsupportedPlatform,
      );
      expect(platform.commands, isEmpty);
    });

    test('the default budget is 30 minutes', () {
      expect(
        HermesInstaller(
          platform: FakeHermesInstallPlatform(),
          pin: _pin,
        ).installBudget,
        const Duration(minutes: 30),
      );
    });
  });
}
