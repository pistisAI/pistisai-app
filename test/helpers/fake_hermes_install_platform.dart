import 'package:pistisai/services/hermes/hermes_install_platform.dart';

const String kFakeHermesWheelSha =
    'bd0bac012aee38a60894781f4597dc29ee7bedb3448540249921f10d3bef327f';

/// Runs nothing on the machine: every command is answered by [script].
class FakeHermesInstallPlatform implements HermesInstallPlatform {
  FakeHermesInstallPlatform({this.supported = true});

  final bool supported;
  final List<String> commands = <String>[];
  final List<String> started = <String>[];
  final Set<String> files = <String>{};
  final Set<String> deleted = <String>{};

  /// Answers by substring of the full command line, first match wins.
  final List<(String, HermesProcessResult)> script =
      <(String, HermesProcessResult)>[];
  String wheelHash = kFakeHermesWheelSha;
  String? existingHermes;
  bool startOk = true;
  void Function(String commandLine)? onRun;

  @override
  bool get isSupported => supported;
  @override
  Future<String> resolveSupportDirectory() async => '/app/hermes';
  @override
  String get hermesHome => '/home/.hermes';
  @override
  String join(String a, String b) => '$a/$b';
  @override
  String venvPython(String venvDir) => '$venvDir/bin/python';
  @override
  String venvHermes(String venvDir) => '$venvDir/bin/hermes';
  @override
  Future<bool> fileExists(String path) async => files.contains(path);
  @override
  Future<void> createDirectory(String path) async {}
  @override
  Future<void> deletePath(String path) async => deleted.add(path);
  @override
  Future<String> sha256OfFile(String path) async => wheelHash;
  @override
  Future<List<String>> listFiles(String directory, String suffix) async =>
      <String>['$directory/hermes_agent-0.19.0-py3-none-any.whl'];
  @override
  List<List<String>> pythonCandidates() => const <List<String>>[
    <String>['python3.12'],
  ];
  @override
  Future<String?> findExistingHermes() async => existingHermes;
  @override
  Future<String> prepareApiKey() async => 'psk_test_key_0123456789';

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
