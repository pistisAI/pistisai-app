import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:pistisai/services/hermes/hermes_install_platform_stub.dart'
    if (dart.library.io) 'package:pistisai/services/hermes/hermes_install_platform_io.dart'
    as impl;
import 'package:pistisai/services/egress_guard.dart';

/// Outcome of running one external command.
class HermesProcessResult {
  const HermesProcessResult({
    required this.exitCode,
    this.stdout = '',
    this.stderr = '',
    this.timedOut = false,
    this.cancelled = false,
  });

  final int exitCode;
  final String stdout;
  final String stderr;
  final bool timedOut;
  final bool cancelled;

  bool get succeeded => exitCode == 0 && !timedOut && !cancelled;
}

/// Lets the user stop an install that is running.
class HermesCancelToken {
  final Completer<void> _completer = Completer<void>();

  bool get isCancelled => _completer.isCompleted;

  /// Completes when [cancel] is called.
  Future<void> get whenCancelled => _completer.future;

  void cancel() {
    if (!_completer.isCompleted) {
      _completer.complete();
    }
  }
}

/// Everything the installer needs from the operating system. The app uses the
/// `dart:io` implementation on desktop; tests pass a fake, so no test starts a
/// real process or touches the network.
abstract class HermesInstallPlatform {
  /// False on web and mobile, and anywhere the app cannot install Hermes.
  bool get isSupported;

  String join(String a, String b);

  /// Folder owned by the app; the clone, private HOME and tool store live here.
  Future<String> resolveSupportDirectory();

  /// The `hermes` launcher inside a clone the app installed
  /// (`<installDir>/.hermes/bin/hermes`, `hermes.exe` on Windows).
  String installHermes(String installDir);

  /// How to run the clone's own setup script in runtime-only mode, as
  /// `(program, arguments)`. POSIX: `bash setup-hermes.sh --runtime-only`;
  /// Windows: `powershell … setup-hermes.ps1 -RuntimeOnly`.
  (String, List<String>) setupCommand(String installDir);

  Future<bool> fileExists(String path);
  Future<void> createDirectory(String path);
  Future<void> deletePath(String path);

  /// Patch the cloned Hermes repo's `setup-hermes.sh` so that
  /// `--runtime-only` no longer drags in the test toolchain
  /// (~200 MB of chromium, ffmpeg, node). The Hermes script hardcodes
  /// `--test-environment` as the default; we rewrite that default to
  /// `--without=agent-browser` (one argv token), which keeps cua-driver (J5) and drops
  /// the browser. The patch is hermes-version-specific and returns
  /// `false` when the expected line is not found, so a future Hermes
  /// release that renames the variable fails the install loudly instead
  /// of silently installing the test closure.
  Future<bool> patchRuntimeSetupScript(String installDir);

  /// A Hermes launcher the user already has, or null.
  Future<String?> findExistingHermes();

  /// Run [executable]. Must never throw: failures come back in the result.
  Future<HermesProcessResult> run(
    String executable,
    List<String> arguments, {
    required Duration timeout,
    Map<String, String>? environment,
    HermesCancelToken? cancel,
  });

  /// Start [executable] so it keeps running after this call. Returns the
  /// process id, or null when it could not be started.
  Future<int?> startDetached(
    String executable,
    List<String> arguments, {
    required Map<String, String> environment,
  });

  /// Make sure [homeDir] has an API key and return it.
  Future<String> prepareApiKey(String homeDir);
}

/// The platform for this build: `dart:io` on desktop, an unsupported stub on
/// web.
HermesInstallPlatform createHermesInstallPlatform() =>
    impl.createHermesInstallPlatform();

/// What the gateway answered on `/health`, plus the models it lists.
class HermesHealth {
  const HermesHealth({
    required this.ok,
    this.version,
    this.modelIds = const <String>[],
  });

  final bool ok;
  final String? version;
  final List<String> modelIds;
}

/// Ask the loopback gateway for its health. Returns null when nothing answers.
typedef HermesHealthProbe = Future<HermesHealth?> Function(
  String host,
  int port, {
  String? apiKey,
});

Future<HermesHealth?> probeHermesHealth(
  String host,
  int port, {
  String? apiKey,
  http.Client? client,
}) async {
  final http_ = client ?? EgressGuard.live.wrapClient();
  try {
    final response = await http_
        .get(Uri.parse('http://$host:$port/health'))
        .timeout(const Duration(seconds: 3));
    if (response.statusCode != 200) {
      return null;
    }
    final body = _decode(response.body);
    final ok = body['status'] == 'ok';
    final version = body['version'];
    var models = const <String>[];
    if (ok && apiKey != null) {
      models = await _modelIds(http_, host, port, apiKey);
    }
    return HermesHealth(
      ok: ok,
      version: version is String ? version : null,
      modelIds: models,
    );
  } catch (_) {
    return null;
  } finally {
    if (client == null) {
      http_.close();
    }
  }
}

Future<List<String>> _modelIds(
  http.Client client,
  String host,
  int port,
  String apiKey,
) async {
  try {
    final response = await client
        .get(
          Uri.parse('http://$host:$port/v1/models'),
          headers: <String, String>{'Authorization': 'Bearer $apiKey'},
        )
        .timeout(const Duration(seconds: 3));
    if (response.statusCode != 200) {
      return const <String>[];
    }
    final data = _decode(response.body)['data'];
    if (data is! List) {
      return const <String>[];
    }
    return <String>[
      for (final item in data)
        if (item is Map && item['id'] is String) item['id'] as String,
    ];
  } catch (_) {
    return const <String>[];
  }
}

Map<String, Object?> _decode(String body) {
  try {
    final decoded = jsonDecode(body);
    return decoded is Map<String, Object?>
        ? decoded
        : const <String, Object?>{};
  } catch (_) {
    return const <String, Object?>{};
  }
}
