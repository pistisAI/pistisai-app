import 'dart:async';

import 'package:pistisai/services/hermes/hermes_install_platform.dart';
import 'package:pistisai/services/hermes/hermes_pin.dart';

/// Why an install did not finish. The wizard turns each into a translated
/// message; [HermesInstallFailure.detail] keeps the technical text for the log.
enum HermesInstallFailureKind {
  /// `install` was called without the user's explicit go-ahead.
  notConfirmed,
  unsupportedPlatform,

  /// No Python in the supported range was found.
  pythonMissing,
  venvFailed,
  downloadFailed,

  /// The downloaded wheel is not the one the manifest pins.
  hashMismatch,
  installFailed,

  /// pip finished but the installed version is not the pinned one.
  versionMismatch,
  startFailed,
  healthTimeout,
  cancelled,

  /// The 30-minute install budget ran out.
  budgetExceeded,
}

class HermesInstallFailure {
  const HermesInstallFailure(this.kind, this.detail);

  final HermesInstallFailureKind kind;
  final String detail;
}

enum HermesStepId {
  python,
  venv,
  download,
  verifyHash,
  install,
  verifyVersion,
  start,
  health,
}

enum HermesStepStatus { done, skipped, failed }

class HermesStepResult {
  const HermesStepResult(this.id, this.status, this.detail);

  final HermesStepId id;
  final HermesStepStatus status;
  final String detail;
}

/// What the wizard shows once the user chose Install: what was installed,
/// which model is loaded and whether the station is ready.
class HermesReadinessReport {
  const HermesReadinessReport({
    required this.pin,
    required this.steps,
    this.failure,
    this.installedVersion,
    this.executable,
    this.healthy = false,
    this.runningVersion,
    this.modelIds = const <String>[],
  });

  final HermesPin pin;
  final List<HermesStepResult> steps;
  final HermesInstallFailure? failure;

  /// Version read from the installed package, or null when none was read.
  final String? installedVersion;
  final String? executable;

  /// `/health` answered `ok` on loopback.
  final bool healthy;

  /// Version the running gateway reported.
  final String? runningVersion;

  /// Model ids the gateway lists. Empty means none was reported.
  final List<String> modelIds;

  /// True only when the installed package and the running gateway are both
  /// the pinned version and the gateway is healthy.
  bool get ready =>
      failure == null &&
      healthy &&
      installedVersion == pin.version &&
      runningVersion == pin.version;
}

/// What is on this computer before anything is installed.
class HermesInspection {
  const HermesInspection({
    required this.pin,
    required this.relation,
    required this.supported,
    this.installedVersion,
    this.executable,
    this.appManaged = false,
    this.running = false,
    this.runningVersion,
  });

  final HermesPin pin;
  final HermesVersionRelation relation;

  /// False on web and mobile: the app cannot install Hermes there.
  final bool supported;
  final String? installedVersion;
  final String? executable;

  /// Installed by this app in its own venv.
  final bool appManaged;

  /// A gateway answers `/health` on loopback.
  final bool running;
  final String? runningVersion;

  bool get needsInstall => supported && relation != HermesVersionRelation.match;
}

/// Detects, installs and checks the one supported Hermes version.
///
/// Network use is limited to `pip` downloading the pinned package and its
/// dependencies from PyPI, and only after [install] is called with
/// `userConfirmed: true`. [inspect] reads files and asks loopback only.
class HermesInstaller {
  HermesInstaller({
    required this.platform,
    required this.pin,
    HermesHealthProbe? probe,
    this.installBudget = const Duration(minutes: 30),
    this.healthTimeout = const Duration(seconds: 60),
    this.healthInterval = const Duration(seconds: 1),
    Future<void> Function(Duration)? delay,
  }) : _probe = probe ?? probeHermesHealth,
       _delay = delay ?? Future<void>.delayed;

  final HermesInstallPlatform platform;
  final HermesPin pin;

  /// Total time one install may take (owner decision: 30 minutes).
  final Duration installBudget;
  final Duration healthTimeout;
  final Duration healthInterval;

  final HermesHealthProbe _probe;
  final Future<void> Function(Duration) _delay;

  static const Duration _venvCap = Duration(minutes: 3);
  static const Duration _pipCap = Duration(minutes: 20);
  static const Duration _quickCap = Duration(seconds: 30);

  Future<String> _venvDir() async =>
      platform.join(await platform.resolveSupportDirectory(), 'venv');

  /// Look at this computer. Installs nothing, downloads nothing.
  Future<HermesInspection> inspect() async {
    if (!platform.isSupported) {
      return HermesInspection(
        pin: pin,
        relation: HermesVersionRelation.absent,
        supported: false,
      );
    }
    final venvDir = await _venvDir();
    final venvHermes = platform.venvHermes(venvDir);
    String? executable;
    String? version;
    var appManaged = false;

    if (await platform.fileExists(venvHermes)) {
      executable = venvHermes;
      appManaged = true;
      version = await _packageVersion(venvDir);
    } else {
      executable = await platform.findExistingHermes();
      if (executable != null) {
        final result = await platform.run(executable, const <String>[
          '--version',
        ], timeout: _quickCap);
        version = result.succeeded
            ? HermesVersion.findIn('${result.stdout}\n${result.stderr}')
            : null;
      }
    }

    final health = await _probe(pin.apiHost, pin.apiPort);
    return HermesInspection(
      pin: pin,
      relation: executable == null
          ? HermesVersionRelation.absent
          : version == null
          ? HermesVersionRelation.unknown
          : pin.compare(version),
      supported: true,
      installedVersion: version,
      executable: executable,
      appManaged: appManaged,
      running: health?.ok ?? false,
      runningVersion: health?.version,
    );
  }

  /// Version of the pinned package inside [venvDir], read without network.
  Future<String?> _packageVersion(String venvDir) async {
    final result = await platform.run(platform.venvPython(venvDir), <String>[
      '-I',
      '-c',
      "import importlib.metadata as m; print(m.version('${pin.package}'))",
    ], timeout: _quickCap);
    if (!result.succeeded) {
      return null;
    }
    final text = result.stdout.trim();
    return text.isEmpty ? null : text;
  }

  /// Install the pinned version, start it on loopback and check it.
  ///
  /// Does nothing unless [userConfirmed] is true; the wizard passes true only
  /// from the Install button. Never throws: every outcome is in the report.
  Future<HermesReadinessReport> install({
    required bool userConfirmed,
    HermesCancelToken? cancel,
    void Function(HermesStepId step)? onStep,
  }) async {
    final steps = <HermesStepResult>[];

    HermesReadinessReport fail(
      HermesInstallFailureKind kind,
      String detail, {
      HermesStepId? step,
      String? installed,
      String? executable,
    }) {
      if (step != null) {
        steps.add(HermesStepResult(step, HermesStepStatus.failed, detail));
      }
      return HermesReadinessReport(
        pin: pin,
        steps: List<HermesStepResult>.unmodifiable(steps),
        failure: HermesInstallFailure(kind, detail),
        installedVersion: installed,
        executable: executable,
      );
    }

    if (!userConfirmed) {
      return fail(
        HermesInstallFailureKind.notConfirmed,
        'Install was not confirmed by the user, so nothing was changed.',
      );
    }
    if (!platform.isSupported) {
      return fail(
        HermesInstallFailureKind.unsupportedPlatform,
        'Installing Hermes is available in the desktop app only.',
      );
    }

    final clock = Stopwatch()..start();

    /// The failure for a command that did not finish, or null when it did.
    HermesReadinessReport? interrupted(
      HermesProcessResult result,
      HermesStepId step, {
      String? installed,
    }) {
      if (result.cancelled || (cancel?.isCancelled ?? false)) {
        return fail(
          HermesInstallFailureKind.cancelled,
          'Install cancelled by the user.',
          step: step,
          installed: installed,
        );
      }
      if (result.timedOut) {
        return fail(
          HermesInstallFailureKind.budgetExceeded,
          'The step took too long and was stopped.',
          step: step,
          installed: installed,
        );
      }
      return null;
    }

    /// Step timeout: the smaller of the cap and what is left of the budget.
    Duration? stepTimeout(Duration cap) {
      final left = installBudget - clock.elapsed;
      if (left <= Duration.zero) {
        return null;
      }
      return left < cap ? left : cap;
    }

    String tail(HermesProcessResult r) {
      final text = '${r.stderr}\n${r.stdout}'.trim();
      final lines = text.split('\n');
      final last = lines.length > 8 ? lines.sublist(lines.length - 8) : lines;
      return 'exit ${r.exitCode}: ${last.join('\n').trim()}';
    }

    HermesReadinessReport? budgetOrCancel(HermesStepId step) {
      if (cancel?.isCancelled ?? false) {
        return fail(
          HermesInstallFailureKind.cancelled,
          'Install cancelled by the user.',
          step: step,
        );
      }
      if (stepTimeout(const Duration(seconds: 1)) == null) {
        return fail(
          HermesInstallFailureKind.budgetExceeded,
          'The ${installBudget.inMinutes}-minute install budget ran out.',
          step: step,
        );
      }
      return null;
    }

    // 1. Python in the supported range.
    onStep?.call(HermesStepId.python);
    var stop = budgetOrCancel(HermesStepId.python);
    if (stop != null) return stop;
    final python = await _findPython(stepTimeout(_quickCap)!, cancel);
    if (python == null) {
      return fail(
        HermesInstallFailureKind.pythonMissing,
        'Python ${pin.pythonMin} to below ${pin.pythonMaxExclusive} is '
        'required and was not found. Install it, then try again.',
        step: HermesStepId.python,
      );
    }
    steps.add(
      HermesStepResult(
        HermesStepId.python,
        HermesStepStatus.done,
        python.join(' '),
      ),
    );

    // 2. Venv owned by the app.
    final venvDir = await _venvDir();
    final venvPython = platform.venvPython(venvDir);
    final venvHermes = platform.venvHermes(venvDir);
    onStep?.call(HermesStepId.venv);
    stop = budgetOrCancel(HermesStepId.venv);
    if (stop != null) return stop;
    if (await platform.fileExists(venvPython)) {
      steps.add(
        HermesStepResult(HermesStepId.venv, HermesStepStatus.skipped, venvDir),
      );
    } else {
      await platform.createDirectory(venvDir);
      final made = await platform.run(
        python.first,
        <String>[...python.skip(1), '-m', 'venv', venvDir],
        timeout: stepTimeout(_venvCap)!,
        cancel: cancel,
      );
      stop = interrupted(made, HermesStepId.venv);
      if (stop != null) return stop;
      if (!made.succeeded) {
        return fail(
          HermesInstallFailureKind.venvFailed,
          tail(made),
          step: HermesStepId.venv,
        );
      }
      steps.add(
        HermesStepResult(HermesStepId.venv, HermesStepStatus.done, venvDir),
      );
    }

    // 3. Download the pinned wheel only. This is the one network step.
    final downloadDir = platform.join(venvDir, 'download');
    await platform.deletePath(downloadDir);
    await platform.createDirectory(downloadDir);
    onStep?.call(HermesStepId.download);
    stop = budgetOrCancel(HermesStepId.download);
    if (stop != null) return stop;
    final pipBase = <String>[
      '-m',
      'pip',
      '--disable-pip-version-check',
      '--no-input',
    ];
    final downloaded = await platform.run(
      venvPython,
      <String>[
        ...pipBase,
        'download',
        pin.requirement,
        '--no-deps',
        '--only-binary=:all:',
        '--dest',
        downloadDir,
        '--quiet',
      ],
      timeout: stepTimeout(_pipCap)!,
      cancel: cancel,
    );
    stop = interrupted(downloaded, HermesStepId.download);
    if (stop != null) return stop;
    if (!downloaded.succeeded) {
      return fail(
        HermesInstallFailureKind.downloadFailed,
        tail(downloaded),
        step: HermesStepId.download,
      );
    }
    final wheels = await platform.listFiles(downloadDir, '.whl');
    if (wheels.length != 1) {
      return fail(
        HermesInstallFailureKind.downloadFailed,
        'Expected one wheel, found ${wheels.length}.',
        step: HermesStepId.download,
      );
    }
    steps.add(
      HermesStepResult(
        HermesStepId.download,
        HermesStepStatus.done,
        pin.requirement,
      ),
    );

    // 4. The wheel must be the one the manifest pins.
    onStep?.call(HermesStepId.verifyHash);
    final actual = (await platform.sha256OfFile(wheels.single)).toLowerCase();
    if (actual != pin.wheelSha256) {
      await platform.deletePath(downloadDir);
      return fail(
        HermesInstallFailureKind.hashMismatch,
        'SHA-256 is $actual, expected ${pin.wheelSha256}. Nothing was installed.',
        step: HermesStepId.verifyHash,
      );
    }
    steps.add(
      HermesStepResult(HermesStepId.verifyHash, HermesStepStatus.done, actual),
    );

    // 5. Install the verified wheel and its dependencies.
    onStep?.call(HermesStepId.install);
    stop = budgetOrCancel(HermesStepId.install);
    if (stop != null) return stop;
    final installed = await platform.run(
      venvPython,
      <String>[
        ...pipBase,
        'install',
        '--quiet',
        wheels.single,
        ...pin.extraRequirements,
      ],
      timeout: stepTimeout(_pipCap)!,
      cancel: cancel,
    );
    stop = interrupted(installed, HermesStepId.install);
    if (stop != null) return stop;
    await platform.deletePath(downloadDir);
    if (!installed.succeeded) {
      return fail(
        HermesInstallFailureKind.installFailed,
        tail(installed),
        step: HermesStepId.install,
      );
    }
    steps.add(
      HermesStepResult(HermesStepId.install, HermesStepStatus.done, venvDir),
    );

    // 6. Read the version back; never trust that pip did what we asked.
    onStep?.call(HermesStepId.verifyVersion);
    final version = await _packageVersion(venvDir);
    if (version != pin.version) {
      return fail(
        HermesInstallFailureKind.versionMismatch,
        'Installed version is ${version ?? 'unreadable'}, '
        'supported version is ${pin.version}.',
        step: HermesStepId.verifyVersion,
        installed: version,
        executable: venvHermes,
      );
    }
    steps.add(
      HermesStepResult(
        HermesStepId.verifyVersion,
        HermesStepStatus.done,
        version!,
      ),
    );

    // 7. Start it on loopback, unless that exact version already runs.
    onStep?.call(HermesStepId.start);
    stop = budgetOrCancel(HermesStepId.start);
    if (stop != null) return stop;
    final apiKey = await platform.prepareApiKey();
    final before = await _probe(pin.apiHost, pin.apiPort);
    if (before != null && before.ok && before.version == pin.version) {
      steps.add(
        HermesStepResult(
          HermesStepId.start,
          HermesStepStatus.skipped,
          'Hermes ${pin.version} already answers on ${pin.apiHost}:${pin.apiPort}',
        ),
      );
    } else if (before != null) {
      return fail(
        HermesInstallFailureKind.startFailed,
        'Something else answers on ${pin.apiHost}:${pin.apiPort} '
        '(Hermes ${before.version ?? 'unknown version'}). '
        'Stop it, then try again.',
        step: HermesStepId.start,
        installed: version,
        executable: venvHermes,
      );
    } else {
      final pid = await platform.startDetached(
        venvHermes,
        const <String>['gateway', 'run'],
        environment: <String, String>{
          'HERMES_HOME': platform.hermesHome,
          'API_SERVER_ENABLED': 'true',
          'API_SERVER_KEY': apiKey,
          'API_SERVER_HOST': pin.apiHost,
          'API_SERVER_PORT': '${pin.apiPort}',
        },
      );
      if (pid == null) {
        return fail(
          HermesInstallFailureKind.startFailed,
          'Hermes could not be started.',
          step: HermesStepId.start,
          installed: version,
          executable: venvHermes,
        );
      }
      steps.add(
        HermesStepResult(HermesStepId.start, HermesStepStatus.done, 'pid $pid'),
      );
    }

    // 8. Health check on loopback.
    onStep?.call(HermesStepId.health);
    final attempts = healthInterval.inMilliseconds <= 0
        ? 1
        : (healthTimeout.inMilliseconds / healthInterval.inMilliseconds)
              .ceil()
              .clamp(1, 1 << 20);
    HermesHealth? health;
    for (var i = 0; i < attempts; i++) {
      if (cancel?.isCancelled ?? false) {
        return fail(
          HermesInstallFailureKind.cancelled,
          'Install cancelled by the user.',
          step: HermesStepId.health,
          installed: version,
          executable: venvHermes,
        );
      }
      health = await _probe(pin.apiHost, pin.apiPort, apiKey: apiKey);
      if (health != null && health.ok) {
        break;
      }
      health = null;
      await _delay(healthInterval);
    }
    if (health == null) {
      return fail(
        HermesInstallFailureKind.healthTimeout,
        'No healthy answer from ${pin.apiHost}:${pin.apiPort} within '
        '${healthTimeout.inSeconds} seconds.',
        step: HermesStepId.health,
        installed: version,
        executable: venvHermes,
      );
    }
    if (health.version != pin.version) {
      return fail(
        HermesInstallFailureKind.versionMismatch,
        'The running gateway reports ${health.version ?? 'no version'}, '
        'supported version is ${pin.version}.',
        step: HermesStepId.health,
        installed: version,
        executable: venvHermes,
      );
    }
    steps.add(
      HermesStepResult(
        HermesStepId.health,
        HermesStepStatus.done,
        'ok ${health.version}',
      ),
    );

    return HermesReadinessReport(
      pin: pin,
      steps: List<HermesStepResult>.unmodifiable(steps),
      installedVersion: version,
      executable: venvHermes,
      healthy: true,
      runningVersion: health.version,
      modelIds: health.modelIds,
    );
  }

  /// First launcher whose Python is inside the supported range.
  Future<List<String>?> _findPython(
    Duration timeout,
    HermesCancelToken? cancel,
  ) async {
    for (final candidate in platform.pythonCandidates()) {
      final result = await platform.run(
        candidate.first,
        <String>[
          ...candidate.skip(1),
          '-I',
          '-c',
          "import sys; print('%d.%d' % sys.version_info[:2])",
        ],
        timeout: timeout,
        cancel: cancel,
      );
      if (!result.succeeded) {
        continue;
      }
      final have = HermesVersion.tryParse(result.stdout.trim());
      final low = HermesVersion.tryParse(pin.pythonMin);
      final high = HermesVersion.tryParse(pin.pythonMaxExclusive);
      if (have != null &&
          low != null &&
          high != null &&
          have.compareTo(low) >= 0 &&
          have.compareTo(high) < 0) {
        return candidate;
      }
    }
    return null;
  }
}
