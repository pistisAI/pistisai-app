import 'package:pistisai/services/hermes/hermes_install_platform.dart';

/// Web builds cannot install or run Hermes on the user's computer.
HermesInstallPlatform createHermesInstallPlatform() =>
    const _UnsupportedPlatform();

class _UnsupportedPlatform implements HermesInstallPlatform {
  const _UnsupportedPlatform();

  @override
  bool get isSupported => false;

  @override
  String join(String a, String b) => '$a/$b';

  @override
  Future<String> resolveSupportDirectory() async => '';

  @override
  String installHermes(String installDir) => '';

  @override
  (String, List<String>) setupCommand(String installDir) =>
      ('', const <String>[]);

  @override
  Future<bool> fileExists(String path) async => false;

  @override
  Future<void> createDirectory(String path) async {}

  @override
  Future<void> deletePath(String path) async {}

  @override
  Future<bool> patchRuntimeSetupScript(String installDir) async => false;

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
  Future<String> prepareApiKey(String homeDir) async => '';
}
