import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pistisai/services/hermes/hermes_install_platform.dart';
import 'package:pistisai/services/hermes/hermes_local_agent_api.dart';

HermesInstallPlatform createHermesInstallPlatform() =>
    _IoHermesInstallPlatform();

/// Desktop implementation. Mobile builds also compile `dart:io`, so the
/// platform check is at run time.
class _IoHermesInstallPlatform implements HermesInstallPlatform {
  @override
  bool get isSupported =>
      Platform.isLinux || Platform.isMacOS || Platform.isWindows;

  @override
  Future<String> resolveSupportDirectory() async {
    final base = await getApplicationSupportDirectory();
    return join(base.path, 'hermes');
  }

  @override
  String get hermesHome {
    final existing = hermesHomeDirectory();
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final profile =
        Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
    return join(profile ?? Directory.systemTemp.path, '.hermes');
  }

  @override
  String join(String a, String b) => '$a${Platform.pathSeparator}$b';

  @override
  String venvPython(String venvDir) => Platform.isWindows
      ? join(join(venvDir, 'Scripts'), 'python.exe')
      : join(join(venvDir, 'bin'), 'python');

  @override
  String venvHermes(String venvDir) => Platform.isWindows
      ? join(join(venvDir, 'Scripts'), 'hermes.exe')
      : join(join(venvDir, 'bin'), 'hermes');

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
  Future<String> sha256OfFile(String path) async {
    final digest = await sha256.bind(File(path).openRead()).first;
    return digest.toString();
  }

  @override
  Future<List<String>> listFiles(String directory, String suffix) async {
    final dir = Directory(directory);
    if (!await dir.exists()) {
      return const <String>[];
    }
    return <String>[
      await for (final entity in dir.list())
        if (entity is File && entity.path.endsWith(suffix)) entity.path,
    ];
  }

  @override
  List<List<String>> pythonCandidates() {
    if (Platform.isWindows) {
      return const <List<String>>[
        <String>['py', '-3.13'],
        <String>['py', '-3.12'],
        <String>['py', '-3.11'],
        <String>['python'],
      ];
    }
    return const <List<String>>[
      <String>['python3.13'],
      <String>['python3.12'],
      <String>['python3.11'],
      <String>['python3'],
    ];
  }

  @override
  Future<String?> findExistingHermes() async {
    final home = hermesHomeDirectory();
    return findHermesExecutable(home ?? hermesHome);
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
        environment: environment,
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
        environment: environment,
        mode: ProcessStartMode.detached,
      );
      return process.pid;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String> prepareApiKey() async {
    final home = hermesHome;
    await Directory(home).create(recursive: true);
    return writeHermesApiServerKey(home);
  }
}
