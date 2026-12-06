import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';
import 'package:pistisai/services/settings_preference_service.dart'
    hide BackendType;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('client role makes zero loopback Hermes requests on startup', () async {
    final requested = <Uri>[];
    final client = MockClient((request) async {
      requested.add(request.url);
      return http.Response('OK', 200);
    });
    final hermes = HermesStreamingService(client: client);
    final settings = SettingsPreferenceService();
    await settings.setAppRole(AppRole.client);

    final service = ConnectionManagerService(
      hermesStreamingService: hermes,
      settingsPreferenceService: settings,
    );
    await service.initialize();

    expect(
      requested.where((u) => u.host == '127.0.0.1' && u.port == 8642),
      isEmpty,
      reason: 'a client machine must never probe the co-resident Hermes port',
    );

    service.dispose();
    hermes.dispose();
  });

  test('role defaults to hub when nothing is stored', () async {
    final service = ConnectionManagerService(
      hermesStreamingService: HermesStreamingService(),
      settingsPreferenceService: SettingsPreferenceService(),
      autoDetectOnInitialize: false,
    );
    await service.initialize();

    expect(service.role, AppRole.hub);

    service.dispose();
  });

  test('client role is read back from settings', () async {
    final settings = SettingsPreferenceService();
    await settings.setAppRole(AppRole.client);

    final service = ConnectionManagerService(
      hermesStreamingService: HermesStreamingService(),
      settingsPreferenceService: settings,
      autoDetectOnInitialize: false,
    );
    await service.initialize();

    expect(service.role, AppRole.client);

    service.dispose();
  });
}
