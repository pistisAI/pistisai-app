import 'package:pistisai/services/hermes/hermes_install_platform.dart';
import 'package:pistisai/services/hermes/hermes_local_agent_api.dart';

const String kFakeHermesTag = 'v0.23.6';

/// Runs nothing on the machine: every command is answered by [script].
class FakeHermesInstallPlatform implements HermesInstallPlatform {
  FakeHermesInstallPlatform({this.supported = true, bool isWindows = false}) : _isWindows = isWindows;

  final bool supported;
  bool _isWindows;
  
  @override
  bool get isSupported => supported;
  
  bool get isWindows => _isWindows;
  set isWindows(bool value) => _isWindows = value;
  
  @override
  String join(String a, String b) => '$a${isWindows ? '\\' : '/'}$b';
  
  @override
  Future<String> resolveSupportDirectory() async => isWindows ? r'C:\Users\Test\AppData\Roaming\pistisai\hermes' : '/app/hermes';
  
  @override
  String installHermes(String installDir) => isWindows
      ? '$installDir\\.hermes\\bin\\hermes.cmd'
      : '$installDir/.hermes/bin/hermes';
      
  @override
  (String, List<String>) setupCommand(String installDir) => isWindows
      ? (
          'powershell',
          <String>[
            '-NoProfile',
            '-ExecutionPolicy',
            'Bypass',
            '-File',
            '$installDir\\setup-hermes.ps1',
            '-RuntimeOnly',
          ],
        )
      : ('bash', <String>['$installDir/setup-hermes.sh', '--runtime-only']);

  final List<String> commands = <String>[];
  final List<String> started = <String>[];
  final Set<String> files = <String>{};
  final Set<String> deleted = <String>{};

  /// Answers by substring of the full command line, first match wins.
  final List<(String, HermesProcessResult)> script =
      <(String, HermesProcessResult)>[];
  String? existingHermes;
  bool startOk = true;
  void Function(String commandLine)? onRun;

  @override
  Future<bool> fileExists(String path) async => files.contains(path);
  
  @override
  Future<void> createDirectory(String path) async {}
  
  @override
  Future<void> deletePath(String path) async => deleted.add(path);
  
  @override
  Future<String?> findExistingHermes() async => existingHermes;
  
  @override
  Future<String> prepareApiKey(String homeDir) async =>
      'psk_test_key_0123456789';

  @override
  Future<HermesProcessResult> run(
    String executable,
    List<String> arguments, {
    required Duration timeout,
    Map<String, String>? environment,
    HermesCancelToken? cancel,
  }) async {
    final line = '$executable ${arguments.join(' ')}';
    commands.add(line);
    onRun?.call(line);
    for (final (needle, result) in script) {
      if (line.contains(needle)) {
        return result;
      }
    }
    return const HermesProcessResult(exitCode: 0);
  }

  @override
  Future<int?> startDetached(
    String executable,
    List<String> arguments, {
    required Map<String, String> environment,
  }) async {
    started.add(
      '$executable ${arguments.join(' ')} '
      'HOST=${environment['API_SERVER_HOST']} '
      'PORT=${environment['API_SERVER_PORT']}',
    );
    return startOk ? 4242 : null;
  }
}

  final List<String> commands = <String>[];
  final List<String> started = <String>[];
  final Set<String> files = <String>{};
  final Set<String> deleted = <String>{};

  /// Answers by substring of the full command line, first match wins.
  final List<(String, HermesProcessResult)> script =
      <(String, HermesProcessResult)>[];
  String? existingHermes;
  bool startOk = true;
  void Function(String commandLine)? onRun;

  @override
  Future<bool> fileExists(String path) async => files.contains(path);
  
  @override
  Future<void> createDirectory(String path) async {}
  
  @override
  Future<void> deletePath(String path) async => deleted.add(path);
  
  @override
  Future<String?> findExistingHermes() async => existingHermes;
  
  @override
  Future<String> prepareApiKey(String homeDir) async =>
      'psk_test_key_0123456789';

  @override
  Future<HermesProcessResult> run(
    String executable,
    List<String> arguments, {
    required Duration timeout,
    Map<String, String>? environment,
    HermesCancelToken? cancel,
  }) async {
    final line = '$executable ${arguments.join(' ')}';
    commands.add(line);
    onRun?.call(line);
    for (final (needle, result) in script) {
      if (line.contains(needle)) {
        return result;
      }
    }
    return const HermesProcessResult(exitCode: 0);
  }

  @override
  Future<int?> startDetached(
    String executable,
    List<String> arguments, {
    required Map<String, String> environment,
  }) async {
    started.add(
      '$executable ${arguments.join(' ')} '
      'HOST=${environment['API_SERVER_HOST']} '
      'PORT=${environment['API_SERVER_PORT']}',
    );
    return startOk ? 4242 : null;
  }
}