import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:pistisai/services/hermes/hermes_install_platform.dart';
import 'package:pistisai/services/hermes/hermes_local_agent_api.dart';

HermesInstallPlatform createHermesInstallPlatform() =>
    _IoHermesInstallPlatform();

/// Desktop implementation. Mobile builds also compile `dart:io`, so the
/// platform check is at run time. Linux and macOS install with the vendor's
/// shell script; on Windows the app runs `setup-hermes.ps1 -RuntimeOnly`, which
/// publishes `hermes.exe` under `.hermes\bin` (there is no `.cmd` shim).
class _IoHermesInstallPlatform implements HermesInstallPlatform {
  @override
  bool get isSupported =>
      Platform.isLinux || Platform.isMacOS || Platform.isWindows;

  @override
  String join(String a, String b) => '$a${Platform.pathSeparator}$b';

  @override
  Future<String> resolveSupportDirectory() async {
    final base = await getApplicationSupportDirectory();
    return base.path;
  }

  @override
  String installHermes(String installDir) => Platform.isWindows
      ? join(join(join(installDir, '.hermes'), 'bin'), 'hermes.exe')
      : join(join(join(installDir, '.hermes'), 'bin'), 'hermes');

  @override
  (String, List<String>) setupCommand(String installDir) => Platform.isWindows
      ? (
          'powershell',
          <String>[
            '-NoProfile',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            join(installDir, 'setup-hermes.ps1'),
            '-RuntimeOnly',
          ],
        )
      : ('bash', <String>[join(installDir, 'setup-hermes.sh'), '--runtime-only']);

  @override
  Future<bool> fileExists(String path) => File(path).exists();

  @override
  Future<void> createDirectory(String path) async {
    await Directory(path).create(recursive: true);
  }

  @override
  Future<void> deletePath(String path) async {
    final type = await FileSystemEntity.type(path);
    if (type == FileSystemEntityType.directory) {
      await Directory(path).delete(recursive: true);
    } else if (type != FileSystemEntityType.notFound) {
      await File(path).delete();
    }
  }

  @override
  Future<bool> patchRuntimeSetupScript(String installDir) async {
    final scriptPath = join(installDir, 'setup-hermes.sh');
    final file = File(scriptPath);
    if (!await file.exists()) return false;
    final original = await file.readAsString();
    // Hermes setup-hermes.sh hardcodes this default on a single line.
    // Pinned to that line so a future Hermes rename fails loudly here instead
    // of silently reinstalling the test closure.
    const fromPattern = 'test_environment="--test-environment"';
    // The script quotes this value into ONE argv element (`pm_args=("$x")`),
    // so it must be a single token: `--without=agent-browser`. The spaced
    // form reached pm as a positional name and `--trust-recorded` rejected
    // it (#1543).
    const toPattern = 'test_environment="--without=agent-browser"';
    if (!original.contains(fromPattern)) return false;
    final patched = original.replaceFirst(fromPattern, toPattern);
    if (patched == original) return false;
    await file.writeAsString(patched);
    return true;
  }

  @override
  Future<String?> findExistingHermes() async =>
      findHermesExecutable(hermesHomeDirectory() ?? _defaultHome);

  String get _defaultHome {
    final existing = hermesHomeDirectory();
    if (existing != null && existing.isNotEmpty) return existing;
    final profile =
        Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    return join(profile ?? Directory.systemTemp.path, '.hermes');
  }

  @override
  Future<HermesProcessResult> run(
    String executable,
    List<String> arguments, {
    required Duration timeout,
    Map<String, String>? environment,
    HermesCancelToken? cancel,
  }) async {
    Process process;
    try {
      process = await Process.start(
        executable,
        arguments,
        environment: environment == null
            ? null
            : <String, String>{...Platform.environment, ...environment},
      );
    } catch (error) {
      return HermesProcessResult(exitCode: -1, stderr: '$error');
    }

    final out = StringBuffer();
    final err = StringBuffer();
    final outDone = process.stdout
        .transform(const SystemEncoding().decoder)
        .forEach(out.write);
    final errDone = process.stderr
        .transform(const SystemEncoding().decoder)
        .forEach(err.write);

    var timedOut = false;
    var cancelled = false;
    final exit = process.exitCode;
    final timer = Timer(timeout, () {
      timedOut = true;
      process.kill();
    });
    unawaited(
      cancel?.whenCancelled.then((_) {
        cancelled = true;
        process.kill();
      }),
    );

    final code = await exit;
    timer.cancel();
    await Future.wait(<Future<void>>[outDone, errDone])
        .catchError((Object _) => const <void>[]);
    return HermesProcessResult(
      exitCode: code,
      stdout: out.toString(),
      stderr: err.toString(),
      timedOut: timedOut,
      cancelled: cancelled,
    );
  }

  @override
  Future<int?> startDetached(
    String executable,
    List<String> arguments, {
    required Map<String, String> environment,
  }) async {
    try {
      final process = await Process.start(
        executable,
        arguments,
        environment: <String, String>{...Platform.environment, ...environment},
        mode: ProcessStartMode.detached,
      );
      return process.pid;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String> prepareApiKey(String homeDir) async {
    await Directory(homeDir).create(recursive: true);
    return writeHermesApiServerKey(homeDir);
  }
}
