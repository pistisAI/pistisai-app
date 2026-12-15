import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pistisai/brand/brand.dart';
import 'package:pistisai/brand/brand_config.dart';
import 'package:pistisai/services/hermes/hermes_local_agent_api.dart';

enum HermesBotInstallStatus { installed, skipped, failed }

class HermesBotInstallStep {
  final String name;
  final HermesBotInstallStatus status;
  final String detail;

  const HermesBotInstallStep({
    required this.name,
    required this.status,
    required this.detail,
  });
}

class HermesBotInstallReport {
  final List<HermesBotInstallStep> steps;

  const HermesBotInstallReport(this.steps);

  bool get succeeded =>
      steps.every((step) => step.status != HermesBotInstallStatus.failed);

  bool get hasFailures =>
      steps.any((step) => step.status == HermesBotInstallStatus.failed);

  HermesBotInstallStep? stepNamed(String name) {
    for (final step in steps) {
      if (step.name == name) {
        return step;
      }
    }
    return null;
  }
}

class HermesCommandResult {
  final int exitCode;
  final String stdout;
  final String stderr;

  const HermesCommandResult({
    required this.exitCode,
    this.stdout = '',
    this.stderr = '',
  });
}

typedef HermesCommandRunner = Future<HermesCommandResult> Function(
  List<String> args, {
  required String hermesHome,
});

typedef HermesAssetLoader = Future<List<int>> Function(String relativePath);

typedef HermesProcessHome = Future<String?> Function(int port);

/// Outcome of running an external helper (lsof, ps, netstat, etc.).
///
/// Mirrors [ProcessResult] closely enough that production code can pass
/// [Process.run] through a thin adapter; tests can pass a fixed [HermesCommandResult]
/// to drive each branch without spawning a child process.
typedef HermesProcessRunner = Future<HermesCommandResult> Function(
  String executable,
  List<String> args,
);

/// Copies the pistisai package, one router skill, and the aigent-watch
/// profile into a Hermes home, enables the plugin, and creates the
/// profile-owned drift-scan routine once.
///
/// `pistisai-pillars` is the router skill. The four retired split pillar
/// skills (`aiman-face`, `aigent-engine`, `aidration-flow`,
/// `aimotions-heart`) are not bundled and not installed; an existing install
/// that still has them has them removed on the next run so the install is
/// idempotent and converges to one state.
///
/// The home is the Hermes the wizard connected to. A directory that merely
/// matches a Windows default install is not used in its place. [install]
/// never throws. A missing home or a missing `hermes` binary is a failed
/// step. Files whose bytes already match are left untouched, and a file that
/// differs is left in place so a local edit is not overwritten.
class HermesBotInstallService {
  HermesBotInstallService({
    this._readHome,
    HermesAssetLoader? loadAsset,
    HermesCommandRunner? runHermes,
    bool Function()? isWeb,
    this._processHome,
  })  : _loadAsset = loadAsset ?? _loadBundledAsset,
        _runHermes = runHermes ?? _runHermesProcess,
        _isWeb = isWeb ?? (() => kIsWeb);

  static String get agentStep => Brand.current.packageTitle;
  static const desktopStep = 'Desktop embed';
  static const skillsStep = 'Pillar skills';
  static const profileStep = 'aigent-watch profile';
  static const enableStep = 'Enable pistisai';
  static const routineStep = 'drift-scan routine';

  static const pluginName = 'pistisai';
  static const driftScanProfile = 'aigent-watch';
  static const driftScanCronName = 'drift-scan';
  static const driftScanSchedule = 'every 6h';
  static const driftScanDeliver = 'bot-chat';
  static const driftScanScript = 'drift_scanner.py';

  static const List<String> agentFiles = <String>[
    'plugins/pistisai/plugin.yaml',
    'plugins/pistisai/__init__.py',
  ];

  static const List<String> desktopFiles = <String>[
    'plugins/pistisai/desktop/plugin.js',
  ];

  /// One router skill. The four retired split pillar skills are no longer
  /// bundled or installed; they live in [retiredSkillDirs] and are pruned
  /// from an existing home on the next install so the result converges.
  static const List<String> skillFiles = <String>[
    'skills/pistisai-pillars/SKILL.md',
  ];

  /// Skill directories retired from the bundle. A previous install may have
  /// created them on disk; the install step removes them so an existing home
  /// converges to the current bundle instead of accumulating retired skills.
  static const List<String> retiredSkillDirs = <String>[
    'skills/aiman-face',
    'skills/aigent-engine',
    'skills/aidration-flow',
    'skills/aimotions-heart',
  ];

  static const List<String> profileFiles = <String>[
    'profiles/aigent-watch/SOUL.md',
    'profiles/aigent-watch/scripts/drift_scanner.py',
    'profiles/aigent-watch/skills/drift-scan/SKILL.md',
  ];

  final String? Function()? _readHome;
  final HermesAssetLoader _loadAsset;
  final HermesCommandRunner _runHermes;
  final bool Function() _isWeb;
  final HermesProcessHome? _processHome;

  Future<HermesBotInstallReport> install({int? agentPort}) async {
    try {
      if (_isWeb()) {
        return HermesBotInstallReport(<HermesBotInstallStep>[
          _skipped(agentStep, 'Skipped on web.'),
          _skipped(desktopStep, 'Skipped on web.'),
          _skipped(skillsStep, 'Skipped on web.'),
          _skipped(profileStep, 'Skipped on web.'),
          _skipped(enableStep, 'Skipped on web.'),
          _skipped(routineStep, 'Skipped on web.'),
        ]);
      }

      final home = (await _resolveHome(agentPort))?.trim();
      if (home == null || home.isEmpty) {
        return HermesBotInstallReport(<HermesBotInstallStep>[
          _failed(agentStep, 'Hermes home was not found.'),
          _failed(desktopStep, 'Hermes home was not found.'),
          _failed(skillsStep, 'Hermes home was not found.'),
          _failed(profileStep, 'Hermes home was not found.'),
          _failed(enableStep, 'Hermes home was not found.'),
          _failed(routineStep, 'Hermes home was not found.'),
        ]);
      }

      final steps = <HermesBotInstallStep>[
        await _copyGroup(
          name: agentStep,
          files: agentFiles,
          home: home,
          upgradeOlder: true,
        ),
        await _copyGroup(name: desktopStep, files: desktopFiles, home: home),
        await _copyGroup(
          name: skillsStep,
          files: skillFiles,
          home: home,
          pruneDirs: retiredSkillDirs,
        ),
        await _copyGroup(name: profileStep, files: profileFiles, home: home),
        await _enablePlugin(home),
        await _ensureRoutine(home),
      ];
      return HermesBotInstallReport(steps);
    } catch (error) {
      return HermesBotInstallReport(<HermesBotInstallStep>[
        _failed(agentStep, '$error'),
      ]);
    }
  }

  Future<String?> _resolveHome(int? agentPort) async {
    final override = _readHome;
    if (override != null) {
      return override();
    }
    if (agentPort != null && agentPort > 0) {
      final fromProcess =
          await (_processHome ?? listeningHermesHome)(agentPort);
      if (fromProcess != null && fromProcess.trim().isNotEmpty) {
        return fromProcess.trim();
      }
    }
    final explicit = Platform.environment['HERMES_HOME']?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      return explicit;
    }
    return null;
  }

  Future<HermesBotInstallStep> _copyGroup({
    required String name,
    required List<String> files,
    required String home,
    bool upgradeOlder = false,
    List<String> pruneDirs = const <String>[],
  }) async {
    int wrote = 0;
    final notes = <String>[];
    // The plugin carries the tool gate (screen-control consent, approval of
    // critical actions). An install that predates it must not keep the old
    // code, so a plugin whose `plugin.yaml` declares an older version is
    // replaced, the old file kept as `.bak`. Same version, no version, or a
    // newer one is left in place as before.
    final replaceOlder = upgradeOlder && await _installedPluginIsOlder(home);
    for (final relative in files) {
      try {
        final bytes = _brandInstallBytes(relative, await _loadAsset(relative));
        final dest = File(_join(home, relative));
        if (await dest.exists()) {
          final existing = await dest.readAsBytes();
          if (_bytesEqual(existing, bytes)) {
            notes.add('$relative unchanged');
            continue;
          }
          if (!replaceOlder) {
            notes.add('$relative left in place');
            continue;
          }
          await File('${dest.path}.bak').writeAsBytes(existing, flush: true);
          await dest.writeAsBytes(bytes, flush: true);
          notes.add('$relative upgraded (old copy kept as .bak)');
          wrote++;
          continue;
        }
        await dest.parent.create(recursive: true);
        await dest.writeAsBytes(bytes, flush: true);
        wrote++;
      } catch (error) {
        return _failed(name, '$relative: $error');
      }
    }
    int pruned = 0;
    for (final relative in pruneDirs) {
      try {
        final dir = Directory(_join(home, relative));
        if (!await dir.exists()) {
          continue;
        }
        await dir.delete(recursive: true);
        notes.add('$relative pruned');
        pruned++;
      } catch (error) {
        return _failed(name, '$relative: $error');
      }
    }
    if (wrote > 0 || pruned > 0) {
      final summary = <String>[
        if (wrote > 0) 'Wrote $wrote file(s)',
        if (pruned > 0) 'pruned $pruned retired dir(s)',
      ].join('; ');
      final detail =
          notes.isEmpty ? '$summary.' : '$summary. ${notes.join('; ')}';
      return HermesBotInstallStep(
        name: name,
        status: HermesBotInstallStatus.installed,
        detail: detail,
      );
    }
    return HermesBotInstallStep(
      name: name,
      status: HermesBotInstallStatus.skipped,
      detail: notes.join('; '),
    );
  }

  Future<HermesBotInstallStep> _enablePlugin(String home) async {
    try {
      final result = await _runHermes(
        <String>[
          'plugins',
          'enable',
          pluginName,
          '--no-allow-tool-override',
        ],
        hermesHome: home,
      );
      if (result.exitCode != 0) {
        return _failed(enableStep, _commandDetail(result));
      }
      return const HermesBotInstallStep(
        name: enableStep,
        status: HermesBotInstallStatus.installed,
        detail: 'hermes plugins enable pistisai --no-allow-tool-override',
      );
    } catch (error) {
      return _failed(enableStep, '$error');
    }
  }

  Future<HermesBotInstallStep> _ensureRoutine(String home) async {
    try {
      final listed = await _runHermes(
        <String>['--profile', driftScanProfile, 'cron', 'list'],
        hermesHome: home,
      );
      if (listed.exitCode != 0) {
        return _failed(routineStep, _commandDetail(listed));
      }
      if (listed.stdout.contains(driftScanCronName) ||
          listed.stderr.contains(driftScanCronName)) {
        return const HermesBotInstallStep(
          name: routineStep,
          status: HermesBotInstallStatus.skipped,
          detail: 'Routine already exists.',
        );
      }
      final created = await _runHermes(
        <String>[
          '--profile',
          driftScanProfile,
          'cron',
          'create',
          '--name',
          driftScanCronName,
          '--deliver',
          driftScanDeliver,
          '--no-agent',
          '--script',
          driftScanScript,
          driftScanSchedule,
        ],
        hermesHome: home,
      );
      if (created.exitCode != 0) {
        return _failed(routineStep, _commandDetail(created));
      }
      return const HermesBotInstallStep(
        name: routineStep,
        status: HermesBotInstallStatus.installed,
        detail: 'Created drift-scan every 6h on the aigent-watch profile.',
      );
    } catch (error) {
      return _failed(routineStep, '$error');
    }
  }

  static HermesBotInstallStep _skipped(String name, String detail) {
    return HermesBotInstallStep(
      name: name,
      status: HermesBotInstallStatus.skipped,
      detail: detail,
    );
  }

  static HermesBotInstallStep _failed(String name, String detail) {
    return HermesBotInstallStep(
      name: name,
      status: HermesBotInstallStatus.failed,
      detail: detail,
    );
  }

  static String _commandDetail(HermesCommandResult result) {
    final text = '${result.stderr} ${result.stdout}'.trim();
    if (text.isEmpty) {
      return 'hermes exited ${result.exitCode}';
    }
    return text;
  }

  static String _join(String home, String relative) {
    final parts = relative.split('/');
    return <String>[home, ...parts].join(Platform.pathSeparator);
  }

  /// True when the installed `plugin.yaml` declares a lower version than the
  /// bundled one.
  Future<bool> _installedPluginIsOlder(String home) async {
    const manifest = 'plugins/pistisai/plugin.yaml';
    try {
      final installed = File(_join(home, manifest));
      if (!await installed.exists()) return false;
      final have = _manifestVersion(await installed.readAsString());
      final bundled = _manifestVersion(
        utf8.decode(_brandInstallBytes(manifest, await _loadAsset(manifest))),
      );
      if (have == null || bundled == null) return false;
      for (var i = 0; i < 3; i++) {
        if (have[i] != bundled[i]) return have[i] < bundled[i];
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  static List<int>? _manifestVersion(String yaml) {
    final match =
        RegExp(r'^version:\s*"?(\d+)\.(\d+)\.(\d+)', multiLine: true)
            .firstMatch(yaml);
    if (match == null) return null;
    return [for (var i = 1; i <= 3; i++) int.parse(match.group(i)!)];
  }

  static bool _bytesEqual(List<int> left, List<int> right) {
    if (left.length != right.length) {
      return false;
    }
    for (int i = 0; i < left.length; i++) {
      if (left[i] != right[i]) {
        return false;
      }
    }
    return true;
  }

  static Future<List<int>> _loadBundledAsset(String relativePath) async {
    final data = await rootBundle.load('assets/pistisai/hermes/$relativePath');
    final bytes =
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    return _brandInstallBytes(relativePath, bytes);
  }

  /// Fills `{{product_name}}` and `{{app_url}}` in bundled plugin and skill text.
  ///
  /// JavaScript sources escape the values for a single-quoted string. Skill
  /// markdown does not, so a pistisai install still receives the canonical
  /// wording while a white-label build does not ship the upstream name.
  @visibleForTesting
  static List<int> brandInstallBytes(String relativePath, List<int> bytes) {
    return _brandInstallBytes(relativePath, bytes);
  }

  static List<int> _brandInstallBytes(String relativePath, List<int> bytes) {
    final javascript = relativePath.endsWith('.js');
    final skill = relativePath.endsWith('SKILL.md');
    if (!javascript && !skill) {
      return bytes;
    }
    final source = utf8.decode(bytes);
    if (!source.contains('{{')) {
      return bytes;
    }
    return utf8.encode(
      brandPluginSource(source, Brand.current, escapeForJavascript: javascript),
    );
  }

  /// Fills the brand tokens in the bundled desktop plugin source.
  @visibleForTesting
  static String brandPluginSource(
    String source,
    BrandConfig brand, {
    bool escapeForJavascript = true,
  }) {
    String fill(String value) {
      if (!escapeForJavascript) {
        return value;
      }
      return value.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
    }

    return source
        .replaceAll('{{app_url}}', fill(brand.appUrl))
        .replaceAll('{{product_name}}', fill(brand.productName));
  }

  static Future<HermesCommandResult> _runHermesProcess(
    List<String> args, {
    required String hermesHome,
  }) async {
    final executable = findHermesExecutable(hermesHome);
    if (executable == null) {
      throw StateError('No hermes executable found for $hermesHome');
    }
    final result = await Process.run(
      executable,
      args,
      workingDirectory: hermesHome,
      environment: <String, String>{
        ...Platform.environment,
        'HERMES_HOME': hermesHome,
      },
    );
    return HermesCommandResult(
      exitCode: result.exitCode,
      stdout: result.stdout.toString(),
      stderr: result.stderr.toString(),
    );
  }
}

/// Home directory of a Hermes process, taken from its executable or command line.
///
/// Prefers the parent of a `hermes-agent` directory (Windows-style layouts).
/// Also accepts a path whose home *is* `.hermes` (typical macOS/Linux install
/// at `~/.hermes/bin/hermes`). Does not invent a home from a folder that merely
/// exists on disk.
String? hermesHomeFromProcessText(String text) {
  final windowsAgent = RegExp(
    r'''([A-Za-z]:\\(?:[^\\\r\n"]+\\)*?)hermes-agent(?:\\|"|\s|$|\)|')''',
  ).firstMatch(text);
  if (windowsAgent != null) {
    return _trimHome(windowsAgent.group(1));
  }
  final posixAgent = RegExp(
    r'''((?:/[^/\s"]+)+)/hermes-agent(?:/|"|\s|$|\)|')''',
  ).firstMatch(text);
  if (posixAgent != null) {
    return _trimHome(posixAgent.group(1));
  }
  final windowsDot = RegExp(
    r'''([A-Za-z]:\\(?:[^\\\r\n"]+\\)*?\.hermes)(?:\\|"|\s|$|\)|')''',
  ).firstMatch(text);
  if (windowsDot != null) {
    return _trimHome(windowsDot.group(1));
  }
  final posixDot = RegExp(
    r'''((?:/[^/\s"]+)+/\.hermes)(?:/|"|\s|$|\)|')''',
  ).firstMatch(text);
  return _trimHome(posixDot?.group(1));
}

String? _trimHome(String? raw) {
  if (raw == null) {
    return null;
  }
  String home = raw.trim();
  while (home.endsWith('\\') || home.endsWith('/')) {
    home = home.substring(0, home.length - 1);
  }
  if (home.isEmpty || home.endsWith(':')) {
    return null;
  }
  return home;
}

/// Home of the Hermes process listening on [port], or null when it cannot be seen.
///
/// On Linux, the listening PID is resolved with `lsof` when present and falls
/// back to `/proc/net/tcp` (and `tcp6`) → `/proc/<pid>/fd` socket-inode scan
/// when `lsof` is absent (a stock ubuntu 24.04 container has no `lsof`).
/// The home directory is then read from `/proc/<pid>/environ` (the canonical
/// `HERMES_HOME` the gateway was launched with), with the existing
/// `hermesHomeFromProcessText` parse of `ps` output kept as a fallback for
/// installs where `HERMES_HOME` is not propagated into the environment.
///
/// On Windows, behaviour is unchanged: netstat + WMI. The WMI path is not
/// updated because no Windows machine is wired into the rig this fix was
/// verified on.
Future<String?> listeningHermesHome(
  int port, {
  HermesProcessRunner? runner,
  String procRoot = '/proc',
}) async {
  final r = runner ?? _defaultProcessRunner;
  try {
    if (Platform.isWindows) {
      final net = await r('netstat', <String>['-ano', '-p', 'tcp']);
      final pidString = listeningPidFromNetstat(net.stdout, port);
      if (pidString == null) {
        return null;
      }
      final info = await r('powershell', <String>[
        '-NoProfile',
        '-Command',
        '\$p = Get-CimInstance Win32_Process -Filter "ProcessId=$pidString"; '
            'Write-Output \$p.ExecutablePath; Write-Output \$p.CommandLine',
      ]);
      return hermesHomeFromProcessText('${info.stdout}\n${info.stderr}');
    }
    // Linux: prefer `lsof`, then /proc fallback when it is missing or fails.
    int? pid;
    try {
      final lsof = await r('lsof', <String>['-nP', '-iTCP:$port', '-sTCP:LISTEN', '-Fn']);
      if (lsof.exitCode == 0) {
        pid = int.tryParse(_lsofPid(lsof.stdout) ?? '');
      }
    } catch (_) {
      // `lsof` is not installed (or cannot be executed). Fall through.
      pid = null;
    }
    pid ??= _pidFromProc(port, procRoot: procRoot);
    if (pid == null) {
      return null;
    }
    return await homeFromLinuxPid(pid, runner: r, procRoot: procRoot);
  } catch (_) {
    return null;
  }
}

/// Default [HermesProcessRunner] that shells out to `Process.run`.
///
/// Wraps [Process.run] so an absent executable (e.g. `lsof`) surfaces as a
/// [HermesCommandResult] with a negative exit code rather than a thrown
/// [ProcessException]; the lookup helpers catch the non-zero exit and fall
/// back to the next strategy.
Future<HermesCommandResult> _defaultProcessRunner(
  String executable,
  List<String> args,
) async {
  try {
    final result = await Process.run(executable, args);
    return HermesCommandResult(
      exitCode: result.exitCode,
      stdout: result.stdout.toString(),
      stderr: result.stderr.toString(),
    );
  } on ProcessException catch (error) {
    return HermesCommandResult(
      exitCode: -1,
      stdout: '',
      stderr: error.message,
    );
  }
}

/// Resolves the home directory of a Linux PID from `/proc/<pid>/environ`.
///
/// Reads the null-separated environment, picks `HERMES_HOME`, and trims
/// surrounding whitespace. Falls back to the command-line parse (via `ps`)
/// when the env var is absent so the regex-based heuristic still works on
/// installs that drop the var. Returns null when neither path yields a home.
@visibleForTesting
Future<String?> homeFromLinuxPid(
  int pid, {
  HermesProcessRunner? runner,
  String procRoot = '/proc',
}) async {
  final r = runner ?? _defaultProcessRunner;
  final environFile = File('$procRoot/$pid/environ');
  if (environFile.existsSync()) {
    final bytes = environFile.readAsBytesSync();
    int start = 0;
    while (start <= bytes.length) {
      int end = bytes.indexOf(0, start);
      if (end < 0) {
        end = bytes.length;
      }
      if (end > start) {
        final entry = bytes.sublist(start, end);
        final text = utf8.decode(entry, allowMalformed: true);
        final eq = text.indexOf('=');
        if (eq > 0 && text.substring(0, eq) == 'HERMES_HOME') {
          final value = text.substring(eq + 1).trim();
          if (value.isNotEmpty) {
            return value;
          }
        }
      }
      start = end + 1;
      if (end == bytes.length) {
        break;
      }
    }
  }
  // Fallback: parse `ps` output through the regex helper.
  try {
    final ps = await r('ps', <String>['-p', '$pid', '-o', 'command=']);
    if (ps.exitCode != 0) {
      return null;
    }
    return hermesHomeFromProcessText(ps.stdout);
  } catch (_) {
    return null;
  }
}

/// Inodes (in /proc/net/tcp and tcp6) of sockets in LISTEN state on [port].
@visibleForTesting
List<String> listeningInodes(int port, {String procRoot = '/proc'}) {
  final hex = port.toRadixString(16).toUpperCase().padLeft(4, '0');
  const files = <String>['net/tcp', 'net/tcp6'];
  final inodes = <String>[];
  for (final name in files) {
    final file = File('$procRoot/$name');
    if (!file.existsSync()) {
      continue;
    }
    for (final line in file.readAsLinesSync()) {
      // Header line is "  sl  local_address ..."; the columns start at index 0.
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 10) {
        continue;
      }
      final local = parts[1];
      final colon = local.lastIndexOf(':');
      if (colon < 0) {
        continue;
      }
      if (local.substring(colon + 1).toUpperCase() != hex) {
        continue;
      }
      // State 0A = LISTEN.
      if (parts[3] != '0A') {
        continue;
      }
      final inode = parts[9];
      if (inode.isNotEmpty) {
        inodes.add(inode);
      }
    }
  }
  return inodes;
}

/// PIDs that own any of [targetInodes] per `/proc/<pid>/fd` symlinks.
///
/// Walks every numeric subdirectory of [procRoot], reads each `fd` link, and
/// matches against `socket:[N]` targets. Symlinks the process is not allowed
/// to read (e.g. another user's pid) are skipped silently.
@visibleForTesting
List<int> pidsOwningInodes(
  Iterable<String> targetInodes, {
  String procRoot = '/proc',
}) {
  final targets = targetInodes.toSet();
  if (targets.isEmpty) {
    return const <int>[];
  }
  final root = Directory(procRoot);
  if (!root.existsSync()) {
    return const <int>[];
  }
  final pids = <int>[];
  // /proc/<pid>/fd symlinks for sockets resolve to `socket:[N]` (the
  // anonymous-inode label); the inode is the bracketed integer at the end.
  final socketRe = RegExp(r'\[(\d+)\]$');
  for (final entry in root.listSync(followLinks: false)) {
    if (entry is! Directory) {
      continue;
    }
    // entry.uri.pathSegments drops the trailing element for a directory URI
    // (it ends with '/'); use the on-disk path's basename instead.
    final name = entry.path.split('/').where((part) => part.isNotEmpty).last;
    final pid = int.tryParse(name);
    if (pid == null) {
      continue;
    }
    final fdDir = Directory('${entry.path}/fd');
    if (!fdDir.existsSync()) {
      continue;
    }
    try {
      for (final fd in fdDir.listSync(followLinks: false)) {
        if (fd is! Link) {
          continue;
        }
        String target;
        try {
          target = fd.targetSync();
        } on FileSystemException {
          continue;
        }
        final match = socketRe.firstMatch(target);
        if (match == null) {
          continue;
        }
        if (targets.contains(match.group(1))) {
          pids.add(pid);
          break;
        }
      }
    } on FileSystemException {
      // /proc/<pid>/fd may vanish while we are reading; skip the pid.
      continue;
    }
  }
  return pids;
}

int? _pidFromProc(int port, {required String procRoot}) {
  final inodes = listeningInodes(port, procRoot: procRoot);
  if (inodes.isEmpty) {
    return null;
  }
  final pids = pidsOwningInodes(inodes, procRoot: procRoot);
  return pids.isEmpty ? null : pids.first;
}

/// PID of the process listening on exactly [port] in `netstat -ano` output.
String? listeningPidFromNetstat(String netstat, int port) {
  final expected = '$port';
  for (final line in netstat.split(RegExp(r'\r?\n'))) {
    final trimmed = line.trim();
    if (!trimmed.toUpperCase().contains('LISTEN')) {
      continue;
    }
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length < 5) {
      continue;
    }
    final local = parts[1];
    final colon = local.lastIndexOf(':');
    if (colon < 0) {
      continue;
    }
    if (local.substring(colon + 1) != expected) {
      continue;
    }
    final pid = parts.last;
    if (int.tryParse(pid) == null) {
      continue;
    }
    return pid;
  }
  return null;
}

String? _lsofPid(String output) {
  for (final line in output.split(RegExp(r'\r?\n'))) {
    if (line.startsWith('p') && int.tryParse(line.substring(1)) != null) {
      return line.substring(1);
    }
  }
  return null;
}
