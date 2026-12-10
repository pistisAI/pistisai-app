import 'dart:async';

import 'package:pistisai/services/hermes/hermes_install_platform.dart';
import 'package:pistisai/services/hermes/hermes_pin.dart';

/// Why an install did not finish. The wizard turns each into a translated
/// message; [HermesInstallFailure.detail] keeps the technical text for the log.
enum HermesInstallFailureKind {
  /// `install` was called without the user's explicit go-ahead.
  notConfirmed,
  unsupportedPlatform,

  /// `git clone` of the pinned tag failed.
  cloneFailed,

  /// The repo's own `setup-hermes.sh` failed.
  setupFailed,

  /// Setup finished but the installed version is not the pinned one.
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

/// A failing command's exit code and the last 8 lines of its output — the
/// text [HermesInstallFailure.detail] carries into the wizard.
///
/// Escape sequences are removed first: the wizard renders this text under the
/// failure message, and pm's output carries colour (`\x1b[0;36m←\x1b[0m` at
/// the start of every step), which reached the screen verbatim (#1543).
String hermesFailureTail(HermesProcessResult r) {
  final text = '${r.stderr}\n${r.stdout}'.replaceAll(_ansiEscape, '').trim();
  final lines = text.split('\n');
  final last = lines.length > 8 ? lines.sublist(lines.length - 8) : lines;
  return 'exit ${r.exitCode}: ${last.join('\n').trim()}';
}

/// CSI sequences (`ESC [ … final byte`): colour, cursor and erase codes.
final RegExp _ansiEscape = RegExp(r'\x1B\[[0-9;?]*[ -/]*[@-~]');

enum HermesStepId {
  clone,
  setup,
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

  /// Installed by this app in its own clone.
  final bool appManaged;

  /// A gateway answers `/health` on loopback.
  final bool running;
  final String? runningVersion;

  /// Whether the wizard should offer the install button. A newer Hermes than
  /// the pin is supported, so only nothing, an older version, or an unreadable
  /// version are installable — never an ahead-of-pin install (no downgrade).
  bool get needsInstall =>
      supported &&
      relation != HermesVersionRelation.match &&
      relation != HermesVersionRelation.newerThanPin;
}

/// Detects, installs and checks the one supported Hermes version.
///
/// The install clones the pinned Git tag and runs that repo's own
/// `setup-hermes.sh` in `--runtime-only` mode into the app's private
/// directory (its own `HERMES_HOME` and tool store). [inspect] reads files and
/// asks loopback only; the network is used only when [install] runs, after
/// `userConfirmed: true`. The integrity anchor is the version read back from
/// the installed launcher; the vendor installer does not let us pin a
/// specific commit on its stable channel.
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

  static const Duration _cloneCap = Duration(minutes: 5);
  static const Duration _setupCap = Duration(minutes: 20);
  static const Duration _quickCap = Duration(seconds: 30);

  Future<String> _supportDir() => platform.resolveSupportDirectory();

  Future<String> _homeDir() async =>
      platform.join(await _supportDir(), 'home');

  Future<String> _toolsDir() async =>
      platform.join(await _supportDir(), 'tools');

  Future<String> _installDir() async =>
      platform.join(await _supportDir(), 'hermes-agent');

  Future<String> _hermesExe() async =>
      platform.installHermes(await _installDir());

  /// The environment the app-owned Hermes runs under: its own `HERMES_HOME`
  /// and tool store, so it never touches the user's `~/.hermes`.
  Future<Map<String, String>> _runtimeEnv() async => <String, String>{
    'HERMES_HOME': await _homeDir(),
    'HERMES_RUNTIME_DIR': await _toolsDir(),
  };

  /// Look at this computer. Installs nothing, downloads nothing.
  Future<HermesInspection> inspect() async {
    if (!platform.isSupported) {
      return HermesInspection(
        pin: pin,
        relation: HermesVersionRelation.absent,
        supported: false,
      );
    }
    final hermesExe = await _hermesExe();
    String? executable;
    String? version;
    var appManaged = false;

    if (await platform.fileExists(hermesExe)) {
      executable = hermesExe;
      appManaged = true;
      version = await _readVersion(executable, appManaged: true);
    } else {
      executable = await platform.findExistingHermes();
      if (executable != null) {
        version = await _readVersion(executable, appManaged: false);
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

  /// Version reported by [executable], read without network.
  Future<String?> _readVersion(String executable, {required bool appManaged}) async {
    final result = await platform.run(
      executable,
      const <String>['--version'],
      environment: appManaged ? await _runtimeEnv() : null,
      timeout: _quickCap,
    );
    if (!result.succeeded) {
      return null;
    }
    return HermesVersion.findIn('${result.stdout}\n${result.stderr}');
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

    final installDir = await _installDir();
    final hermesExe = platform.installHermes(installDir);
    final setupCommand = platform.setupCommand(installDir);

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

    String tail(HermesProcessResult r) => hermesFailureTail(r);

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

    // 1. Clone the pinned release tag.
    onStep?.call(HermesStepId.clone);
    var stop = budgetOrCancel(HermesStepId.clone);
    if (stop != null) return stop;
    await platform.deletePath(installDir);
    final cloned = await platform.run(
      'git',
      <String>[
        'clone',
        '--depth',
        '1',
        '--branch',
        pin.tag,
        pin.repoUrl,
        installDir,
      ],
      timeout: stepTimeout(_cloneCap)!,
      cancel: cancel,
    );
    stop = interrupted(cloned, HermesStepId.clone);
    if (stop != null) return stop;
    if (!cloned.succeeded) {
      return fail(
        HermesInstallFailureKind.cloneFailed,
        tail(cloned),
        step: HermesStepId.clone,
      );
    }
    steps.add(
      HermesStepResult(HermesStepId.clone, HermesStepStatus.done, pin.tag),
    );

    // 2. Patch the cloned setup-hermes.sh so `--runtime-only` no longer drags
    // in the test toolchain (~200 MB of chromium, ffmpeg, node). The patch is
    // hermes-version-specific: the IO impl reads L21 of setup-hermes.sh and
    // returns false when the expected line is missing, so a future Hermes
    // rename fails the install loudly instead of silently reinstalling the
    // test closure.
    final patched = await platform.patchRuntimeSetupScript(installDir);
    if (!patched) {
      return fail(
        HermesInstallFailureKind.setupFailed,
        'Could not patch ${platform.join(installDir, 'setup-hermes.sh')} to skip the '
        'test toolchain; the Hermes setup-hermes.sh format may have changed.',
        step: HermesStepId.setup,
      );
    }

    // 3. Run the repo's own setup script, non-interactive and app-private.
    onStep?.call(HermesStepId.setup);
    stop = budgetOrCancel(HermesStepId.setup);
    if (stop != null) return stop;
    final made = await platform.run(
      setupCommand.$1,
      setupCommand.$2,
      environment: await _runtimeEnv(),
      timeout: stepTimeout(_setupCap)!,
      cancel: cancel,
    );
    stop = interrupted(made, HermesStepId.setup);
    if (stop != null) return stop;
    if (!made.succeeded) {
      return fail(
        HermesInstallFailureKind.setupFailed,
        tail(made),
        step: HermesStepId.setup,
      );
    }
    steps.add(
      HermesStepResult(HermesStepId.setup, HermesStepStatus.done, installDir),
    );

    // 3. Read the version back; never trust that setup did what we asked.
    onStep?.call(HermesStepId.verifyVersion);
    final version = await _readVersion(hermesExe, appManaged: true);
    if (version != pin.version) {
      return fail(
        HermesInstallFailureKind.versionMismatch,
        'Installed version is ${version ?? 'unreadable'}, '
        'supported version is ${pin.version}.',
        step: HermesStepId.verifyVersion,
        installed: version,
        executable: hermesExe,
      );
    }
    steps.add(
      HermesStepResult(
        HermesStepId.verifyVersion,
        HermesStepStatus.done,
        version!,
      ),
    );

    // 4. Start it on loopback, unless that exact version already runs.
    onStep?.call(HermesStepId.start);
    stop = budgetOrCancel(HermesStepId.start);
    if (stop != null) return stop;
    final env = await _runtimeEnv();
    final apiKey = await platform.prepareApiKey(env['HERMES_HOME']!);
    final before = await _probe(pin.apiHost, pin.apiPort);
    if (before != null && before.ok && before.version == pin.version) {
      steps.add(
        HermesStepResult(
          HermesStepId.start,
          HermesStepStatus.skipped,
          'Hermes ${pin.version} already answers on '
          '${pin.apiHost}:${pin.apiPort}',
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
        executable: hermesExe,
      );
    } else {
      final pid = await platform.startDetached(
        hermesExe,
        const <String>['gateway', 'run'],
        environment: <String, String>{
          ...env,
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
          executable: hermesExe,
        );
      }
      steps.add(
        HermesStepResult(HermesStepId.start, HermesStepStatus.done, 'pid $pid'),
      );
    }

    // 5. Health check on loopback.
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
          executable: hermesExe,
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
        executable: hermesExe,
      );
    }
    if (health.version != pin.version) {
      return fail(
        HermesInstallFailureKind.versionMismatch,
        'The running gateway reports ${health.version ?? 'no version'}, '
        'supported version is ${pin.version}.',
        step: HermesStepId.health,
        installed: version,
        executable: hermesExe,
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
      executable: hermesExe,
      healthy: true,
      runningVersion: health.version,
      modelIds: health.modelIds,
    );
  }
}
