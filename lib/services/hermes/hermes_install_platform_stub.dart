import 'package:pistisai/services/hermes/hermes_install_platform.dart';

/// Web builds cannot install or run Hermes on the user's computer.
HermesInstallPlatform createHermesInstallPlatform() =>
    const _UnsupportedPlatform();

class _UnsupportedPlatform implements HermesInstallPlatform {
  const _UnsupportedPlatform();

  @override
  bool get isSupported => false;

  @override
  Future<String> resolveSupportDirectory() async => '';

  @override
  String get hermesHome => '';

  @override
  String join(String a, String b) => '$a/$b';

  @override
  String venvPython(String venvDir) => '';

  @override
  String venvHermes(String venvDir) => '';

  @override
  Future<bool> fileExists(String path) async => false;

  @override
  Future<void> createDirectory(String path) async {}

  @override
  Future<void> deletePath(String path) async {}

  @override
  Future<String> sha256OfFile(String path) async => '';

  @override
  Future<List<String>> listFiles(String directory, String suffix) async =>
      const <String>[];

  @override
  List<List<String>> pythonCandidates() => const <List<String>>[];

  @override
  Future<String?> findExistingHermes() async => null;

  @override
  Future<HermesProcessResult> run(
    String executable,
    List<String> arguments, {
    required Duration timeout,
    Map<String, String>? environment,
    HermesCancelToken? cancel,
  }) async => const HermesProcessResult(
    exitCode: -1,
    stderr: 'Not supported on this platform',
  );

  @override
  Future<int?> startDetached(
    String executable,
    List<String> arguments, {
    required Map<String, String> environment,
  }) async => null;

  @override
  Future<String> prepareApiKey() async => '';
}
