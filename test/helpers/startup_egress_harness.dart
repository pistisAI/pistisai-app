import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/di/locator.dart';
import 'package:pistisai/services/deployment_profile.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hosts that count as this device. Everything else is a request that
/// would leave it.
const _loopbackHosts = {'127.0.0.1', 'localhost', '::1'};

/// Records every host the app tries to reach through `dart:io` (which is
/// what `package:http`, Dio, `HttpClient` and `WebSocket` all use) and
/// refuses the connection, so no real traffic is sent from the test.
class EgressRecorder extends HttpOverrides {
  final List<Uri> attempts = <Uri>[];

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _RecordingHttpClient(attempts);

  Set<String> get nonLoopbackHosts => attempts
      .map((uri) => uri.host)
      .where((host) => !_loopbackHosts.contains(host))
      .toSet();
}

class _RecordingHttpClient implements HttpClient {
  _RecordingHttpClient(this._attempts);

  final List<Uri> _attempts;

  @override
  Duration? connectionTimeout;
  @override
  Duration idleTimeout = const Duration(seconds: 15);
  @override
  int? maxConnectionsPerHost;
  @override
  bool autoUncompress = true;
  @override
  String? userAgent;

  Future<HttpClientRequest> _refuse(Uri url) {
    _attempts.add(url);
    return Future<HttpClientRequest>.error(
      SocketException('refused by the egress recorder', address: null),
    );
  }

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) => _refuse(url);

  @override
  Future<HttpClientRequest> open(
    String method,
    String host,
    int port,
    String path,
  ) =>
      _refuse(Uri(scheme: 'http', host: host, port: port, path: path));

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);
  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);
  @override
  Future<HttpClientRequest> putUrl(Uri url) => openUrl('PUT', url);
  @override
  Future<HttpClientRequest> deleteUrl(Uri url) => openUrl('DELETE', url);
  @override
  Future<HttpClientRequest> patchUrl(Uri url) => openUrl('PATCH', url);
  @override
  Future<HttpClientRequest> headUrl(Uri url) => openUrl('HEAD', url);
  @override
  Future<HttpClientRequest> get(String host, int port, String path) =>
      open('GET', host, port, path);
  @override
  Future<HttpClientRequest> post(String host, int port, String path) =>
      open('POST', host, port, path);
  @override
  Future<HttpClientRequest> put(String host, int port, String path) =>
      open('PUT', host, port, path);
  @override
  Future<HttpClientRequest> delete(String host, int port, String path) =>
      open('DELETE', host, port, path);
  @override
  Future<HttpClientRequest> patch(String host, int port, String path) =>
      open('PATCH', host, port, path);
  @override
  Future<HttpClientRequest> head(String host, int port, String path) =>
      open('HEAD', host, port, path);

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// Gives the plugins that startup touches a temp directory and a working,
/// empty secure store, so the real locator runs without a platform.
Future<Directory> _mockPlatformChannels() async {
  final dir = await Directory.systemTemp.createTemp('pistisai-egress-start-');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (call) async => dir.path,
  );
  // A real OS keystore round-trips: a value written here is readable again in
  // the same process. The local-brain key store writes a key and reads it back
  // to verify it persisted before encrypting, so the mock must behave the same
  // way or startup fails as if the keyring were broken.
  final secretStore = <String, String>{};
  messenger.setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (MethodCall call) async {
      final args = (call.arguments as Map?) ?? const {};
      switch (call.method) {
        case 'write':
          secretStore['${args['key']}'] = '${args['value']}';
          return null;
        case 'read':
          return secretStore['${args['key']}'];
        case 'containsKey':
          return secretStore.containsKey('${args['key']}');
        case 'delete':
          secretStore.remove('${args['key']}');
          return null;
        case 'deleteAll':
          secretStore.clear();
          return null;
        case 'readAll':
          return Map<String, String>.from(secretStore);
        default:
          return null;
      }
    },
  );
  return dir;
}

/// Runs the service startup the app performs (core services, then the
/// authenticated services including the cloud connector registration) with
/// the Cloud services switch off, and returns what it tried to reach.
/// The locator registers once per process, so call this once per test file.
Future<EgressRecorder> startUpWithCloudOff(DeploymentProfile profile) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final dir = await _mockPlatformChannels();
  SharedPreferences.setMockInitialValues({
    // The sub-switches are on, so only the master switch holds them back.
    'settings_cloud_llm_providers_enabled': true,
    'settings_microsoft_speech_enabled': true,
    'settings_crash_reporting_enabled': true,
    'settings_deployment_profile': profile.name,
  });
  final settings = SettingsPreferenceService();
  expect(await settings.isCloudServicesEnabled(), isFalse);
  expect(await settings.getDeploymentProfile(), profile);

  // An ephemeral port keeps concurrent test files off the router's 1337.
  routerPortForTest = 0;
  final recorder = EgressRecorder();
  try {
    await HttpOverrides.runZoned(() async {
      await setupCoreServices();
      await setupAuthenticatedServices();
      // Let the unawaited startup work (registration, heartbeat,
      // discovery) run to completion.
      await Future<void>.delayed(const Duration(seconds: 2));
    }, createHttpClient: recorder.createHttpClient);
  } finally {
    if (await dir.exists()) await dir.delete(recursive: true);
  }
  return recorder;
}
