import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hermes/hermes_install_platform.dart';
import 'package:pistisai/services/hermes/hermes_installer.dart';
import 'package:pistisai/services/hermes/hermes_pin.dart';

import '../../helpers/fake_hermes_install_platform.dart';

const String _sha = kFakeHermesWheelSha;

final HermesPin _pin = HermesPin.fromJson(<String, Object?>{
  'package': 'hermes-agent',
  'version': '0.19.0',
  'python': <String, Object?>{'min': '3.11', 'maxExclusive': '3.14'},
  'wheelSha256': _sha,
  'extraRequirements': <String>['aiohttp==3.14.1'],
});

HermesProcessResult _ok(String out) =>
    HermesProcessResult(exitCode: 0, stdout: out);

HermesProcessResult _fail(String err) =>
    HermesProcessResult(exitCode: 1, stderr: err);

/// A platform where every command succeeds and Python is 3.12.
FakeHermesInstallPlatform _happy() {
  final platform = FakeHermesInstallPlatform();
  platform.script
    ..add(('import sys', _ok('3.12\n')))
    ..add(('importlib.metadata', _ok('0.19.0\n')));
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
          // Nothing answers until the installer has started Hermes.
          if (platform.started.isEmpty) return null;
          return HermesHealth(
            ok: true,
            version: '0.19.0',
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
      platform.script.add((
        '--version',
        _ok('Hermes Agent v0.19.0 (2026.7.20)\n'),
      ));
      final inspection = await _installer(
        platform,
        probe: _nothingListening,
      ).inspect();
      expect(inspection.relation, HermesVersionRelation.match);
      expect(inspection.installedVersion, '0.19.0');
      expect(inspection.needsInstall, isFalse);
      expect(inspection.appManaged, isFalse);
    });

    test('installed but older than the pin: offer the install', () async {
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

    test('installed but newer than the pin is a mismatch too', () async {
      final platform = FakeHermesInstallPlatform()
        ..existingHermes = '/usr/bin/hermes';
      platform.script.add(('--version', _ok('Hermes Agent v0.20.0\n')));
      final inspection = await _installer(
        platform,
        probe: _nothingListening,
      ).inspect();
      expect(inspection.relation, HermesVersionRelation.newerThanPin);
      expect(inspection.needsInstall, isTrue);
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

    test('the app-owned venv is read through the package metadata', () async {
      final platform = _happy()..files.add('/app/hermes/venv/bin/hermes');
      final inspection = await _installer(
        platform,
        probe: _nothingListening,
      ).inspect();
      expect(inspection.appManaged, isTrue);
      expect(inspection.relation, HermesVersionRelation.match);
      expect(platform.commands.single, contains('importlib.metadata'));
    });

    test('reports a gateway already answering on loopback', () async {
      final platform = FakeHermesInstallPlatform();
      final inspection = await _installer(
        platform,
        probe: (host, port, {apiKey}) async =>
            const HermesHealth(ok: true, version: '0.19.0'),
      ).inspect();
      expect(inspection.running, isTrue);
      expect(inspection.runningVersion, '0.19.0');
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
      expect(platform.deleted, isEmpty);
    });

    test('inspect never installs or downloads', () async {
      final platform = _happy();
      await _installer(platform).inspect();
      expect(platform.commands.where((c) => c.contains('pip')), isEmpty);
      expect(platform.started, isEmpty);
    });

    test(
      'success: installs the pin, checks it, starts on loopback, ready',
      () async {
        final platform = _happy();
        final steps = <HermesStepId>[];
        final report = await _installer(platform)
            .install(userConfirmed: true, onStep: steps.add);

        expect(report.ready, isTrue);
        expect(report.failure, isNull);
        expect(report.installedVersion, '0.19.0');
        expect(report.runningVersion, '0.19.0');
        expect(report.healthy, isTrue);
        expect(report.executable, '/app/hermes/venv/bin/hermes');
        expect(report.modelIds, <String>['hermes-agent']);
        expect(report.steps.map((s) => s.id), <HermesStepId>[
          HermesStepId.python,
          HermesStepId.venv,
          HermesStepId.download,
          HermesStepId.verifyHash,
          HermesStepId.install,
          HermesStepId.verifyVersion,
          HermesStepId.start,
          HermesStepId.health,
        ]);
        expect(steps, isNotEmpty);

        final download = platform.commands.firstWhere(
          (c) => c.contains(' download '),
        );
        expect(download, contains('hermes-agent==0.19.0'));
        expect(download, contains('--no-deps'));
        final install = platform.commands.firstWhere(
          (c) => c.contains(' install '),
        );
        expect(install, contains('.whl'));
        expect(install, contains('aiohttp==3.14.1'));
        expect(install, contains('--no-input'));
        expect(platform.started.single, contains('gateway run'));
        expect(platform.started.single, contains('HOST=127.0.0.1'));
        expect(platform.started.single, contains('PORT=8642'));
      },
    );

    test('report with no model listed says none is loaded', () async {
      final platform = _happy();
      final report = await _installer(
        platform,
        probe: (host, port, {apiKey}) async => apiKey == null
            ? null
            : const HermesHealth(ok: true, version: '0.19.0'),
      ).install(userConfirmed: true);
      expect(report.ready, isTrue);
      expect(report.modelIds, isEmpty);
    });

    test(
      'Python outside the supported range fails before any download',
      () async {
        final platform = FakeHermesInstallPlatform();
        platform.script.add(('import sys', _ok('3.14\n')));
        final report = await _installer(platform).install(userConfirmed: true);
        expect(report.failure!.kind, HermesInstallFailureKind.pythonMissing);
        expect(platform.commands.where((c) => c.contains('pip')), isEmpty);
      },
    );

    test(
      'pip download failure is reported with its output, not hidden',
      () async {
        final platform = _happy();
        platform.script.insert(0, (
          ' download ',
          _fail('No matching distribution'),
        ));
        final report = await _installer(platform).install(userConfirmed: true);
        expect(report.ready, isFalse);
        expect(report.failure!.kind, HermesInstallFailureKind.downloadFailed);
        expect(report.failure!.detail, contains('No matching distribution'));
        expect(report.steps.last.status, HermesStepStatus.failed);
        expect(platform.started, isEmpty);
      },
    );

    test('pip install failure stops before starting anything', () async {
      final platform = _happy();
      platform.script.insert(0, (' install ', _fail('Could not build wheels')));
      final report = await _installer(platform).install(userConfirmed: true);
      expect(report.failure!.kind, HermesInstallFailureKind.installFailed);
      expect(report.failure!.detail, contains('Could not build wheels'));
      expect(platform.started, isEmpty);
    });

    test(
      'a wheel that is not the pinned one is rejected and removed',
      () async {
        final platform = _happy()..wheelHash = 'f' * 64;
        final report = await _installer(platform).install(userConfirmed: true);
        expect(report.failure!.kind, HermesInstallFailureKind.hashMismatch);
        expect(
          platform.commands.where((c) => c.contains(' install ')),
          isEmpty,
        );
        expect(platform.deleted, isNotEmpty);
      },
    );

    test('pip succeeding with the wrong version is a failure', () async {
      final platform = FakeHermesInstallPlatform();
      platform.script
        ..add(('import sys', _ok('3.12\n')))
        ..add(('importlib.metadata', _ok('0.18.0\n')));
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

    test(
      'a different Hermes already on the port is not taken for ours',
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
      },
    );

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
        if (line.contains(' venv ')) cancel.cancel();
      };
      final report = await _installer(platform)
          .install(userConfirmed: true, cancel: cancel);
      expect(report.failure!.kind, HermesInstallFailureKind.cancelled);
      expect(platform.commands.where((c) => c.contains('pip')), isEmpty);
      expect(platform.started, isEmpty);
    });

    test(
      'a step cut short by the timeout reports the budget, not success',
      () async {
        final platform = _happy();
        platform.script.insert(0, (
          ' download ',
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
