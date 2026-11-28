import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/database/local_brain_key_store.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/onboarding/steps/completion_step.dart';
import 'package:pistisai/screens/settings/general_settings_screen.dart';
import 'package:pistisai/services/admin_center_service.dart';
import 'package:pistisai/services/admin_data_flush_service.dart';
import 'package:pistisai/services/admin_service.dart';
import 'package:pistisai/services/brain_sync_service.dart';
import 'package:pistisai/services/cloud_connector_service.dart';
import 'package:pistisai/services/cloud_egress.dart';
import 'package:pistisai/services/cloud_outbound_policy.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/conversation_storage_service.dart';
import 'package:pistisai/services/desktop_client_detection_service.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';
import 'package:pistisai/services/local_conversation_storage.dart';
import 'package:pistisai/services/log_buffer_service.dart';
import 'package:pistisai/services/model_tiers.dart';
import 'package:pistisai/services/payment_gateway_service.dart';
import 'package:pistisai/services/settings_preference_service.dart'
    hide BackendType;
import 'package:pistisai/services/streaming_chat_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mock_services.dart';

class _MemoryVault implements LocalBrainKeyVault {
  final Map<String, String> store = {};

  @override
  Future<String?> read(String key) async => store[key];

  @override
  Future<void> write(String key, String value) async {
    store[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    store.remove(key);
  }
}

/// Fails the test on any host that is not loopback or a private network.
class _FailRemoteAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (!CloudEgress.isLocalUri(options.uri)) {
      fail('non-local ${options.method} ${options.uri}');
    }
    return ResponseBody.fromString(
      jsonEncode(<String, Object>{}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

http.Client _localOnlyClient() {
  return MockClient((request) async {
    if (!CloudEgress.isLocalUri(request.url)) {
      fail('non-local ${request.method} ${request.url}');
    }
    return http.Response('{"object":"list","data":[]}', 200);
  });
}

Dio _localOnlyDio() {
  return Dio(BaseOptions(baseUrl: 'https://api.example.com'))
    ..httpClientAdapter = _FailRemoteAdapter();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'settings_cloud_llm_providers_enabled': true,
      'settings_microsoft_speech_enabled': true,
      'settings_crash_reporting_enabled': true,
    });
  });

  test('local and private hosts stay local; public hosts do not', () {
    expect(CloudEgress.isLocalUri(Uri.parse('http://127.0.0.1:8642/health')),
        isTrue);
    expect(CloudEgress.isLocalUri(Uri.parse('http://localhost:11434')), isTrue);
    expect(
      CloudEgress.isLocalUri(Uri.parse('http://100.64.0.5:8642/health')),
      isTrue,
    );
    expect(
      CloudEgress.isLocalUri(Uri.parse('https://api.example.com/cloud')),
      isFalse,
    );
    expect(
      CloudEgress.isLocalUri(Uri.parse('https://api.github.com/repos/x')),
      isFalse,
    );
  });

  test('sub-switches cannot send while Cloud services is off', () async {
    final settings = SettingsPreferenceService();
    expect(await settings.isCloudServicesEnabled(), isFalse);
    expect(await settings.isCloudModelApiAllowed(), isFalse);
    expect(await settings.isMicrosoftSpeechOutboundAllowed(), isFalse);
    expect(await settings.isTelemetryUploadAllowed(), isFalse);
    expect(
      CloudOutboundPolicy.selectCloudProviders(
        consentGranted: await settings.isCloudModelApiAllowed(),
        glmKey: 'glm',
        geminiKey: 'gemini',
        kimiKey: 'kimi',
      ),
      isEmpty,
    );

    final chain = ModelRegistry.getFallbackChain('gpt-4-turbo').where((id) {
      return !CloudOutboundPolicy.isCloudLlmProvider(
        ModelRegistry.get(id).provider,
      );
    });
    expect(chain, isNot(contains('gemini-2.0-flash')));
    expect(chain, isNot(contains('glm-4-flash')));
    expect(chain, isNot(contains('gemini-3-flash')));
  });

  test('startup with the switch off makes no non-local request', () async {
    final client = _localOnlyClient();
    final auth = createMockAuthService(authenticated: true);
    await auth.login();

    final connector = CloudConnectorService(
      authService: auth,
      httpClient: client,
      baseUrl: 'https://api.example.com',
      cloudAllowed: SettingsPreferenceService().isCloudServicesEnabled,
    );
    expect(await connector.registerAndStart(), isFalse);

    await http.runWithClient(() async {
      final sync = BrainSyncService.forTest(
        cloudAllowed: SettingsPreferenceService().isCloudServicesEnabled,
      );
      final result = await sync.sync();
      expect(result.success, isFalse);
    }, () => client);

    final detection = DesktopClientDetectionService(
      authService: auth,
      cloudAllowed: SettingsPreferenceService().isCloudServicesEnabled,
      dio: _localOnlyDio(),
      enabledOnThisPlatform: true,
    );
    await detection.checkConnectedClients();

    final payments = PaymentGatewayService(
      authService: auth,
      cloudAllowed: SettingsPreferenceService().isCloudServicesEnabled,
      dio: _localOnlyDio(),
    );
    expect(
      await payments.processPayment(
        userId: 'user',
        amount: 1,
        paymentMethodId: 'pm',
      ),
      isNull,
    );

    final admin = AdminService(
      authService: auth,
      cloudAllowed: SettingsPreferenceService().isCloudServicesEnabled,
      dio: _localOnlyDio(),
    );
    expect(await admin.getTransactions(), isNull);

    final center = AdminCenterService(
      authService: auth,
      cloudAllowed: SettingsPreferenceService().isCloudServicesEnabled,
      dio: _localOnlyDio(),
    );
    await expectLater(
      center.getRevenueReport(
        startDate: DateTime.utc(2026, 1, 1),
        endDate: DateTime.utc(2026, 1, 2),
      ),
      throwsA(anything),
    );

    final flush = AdminDataFlushService(
      authService: auth,
      cloudAllowed: SettingsPreferenceService().isCloudServicesEnabled,
      dio: _localOnlyDio(),
    );
    expect(await flush.getSystemStatistics(), isNull);

    final logs = LogBufferService.forTesting(
      dio: _localOnlyDio(),
      uploadAllowed: SettingsPreferenceService().isTelemetryUploadAllowed,
    );
    logs.queueForUpload(
      timestamp: '2026-01-01T00:00:00Z',
      level: 'INFO',
      message: 'startup',
      url: 'https://app.example.com/chat',
      userAgent: 'test',
    );
    await logs.flushForTesting();
    expect(logs.pendingEntriesForTesting, isEmpty);
  });

  test('chat with the switch off makes no non-local request', () async {
    final temp = await Directory.systemTemp.createTemp('pistisai-egress-chat-');
    addTearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });
    final client = _localOnlyClient();
    final auth = createMockAuthService(authenticated: true);
    await auth.login();
    final storage = ConversationStorageService(
      authService: auth,
      cloudAllowed: SettingsPreferenceService().isCloudServicesEnabled,
      dio: _localOnlyDio(),
      localStorage: LocalConversationStorage(
        documentsDirectory: () async => temp,
        keyVault: _MemoryVault(),
      ),
    );
    final hermes = HermesStreamingService(
      baseUrl: 'http://127.0.0.1:8642',
      client: client,
    );
    final connection = ConnectionManagerService(
      hermesStreamingService: hermes,
      autoDetectOnInitialize: false,
    );
    connection.switchBackend(BackendType.hermes);
    final chat = StreamingChatService(
      connection,
      auth,
      storageService: storage,
    );
    addTearDown(chat.dispose);

    final readyAt = DateTime.now().add(const Duration(seconds: 2));
    while (
        chat.currentConversation == null && DateTime.now().isBefore(readyAt)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(chat.currentConversation, isNotNull);
    await chat.sendMessage('hello from the device').timeout(
          const Duration(seconds: 5),
        );
    expect(
      chat.currentConversation!.messages
          .any((message) => message.content.contains('hello from the device')),
      isTrue,
    );
  });

  testWidgets('settings and the wizard step stay off and make no request',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final client = _localOnlyClient();
    await http.runWithClient(() async {
      final router = GoRouter(
        initialLocation: '/settings/general',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, __) => const Scaffold(body: Text('home')),
          ),
          GoRoute(
            path: '/config',
            builder: (_, __) => const Scaffold(body: Text('config')),
          ),
          GoRoute(
            path: '/settings/general',
            builder: (_, __) => const GeneralSettingsScreen(),
          ),
          GoRoute(
            path: '/settings/appearance',
            builder: (_, __) => const Scaffold(body: Text('appearance')),
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ));
      await tester.pumpAndSettle();

      expect(find.text('Cloud services'), findsWidgets);
      expect(
          find.textContaining('Nothing is sent while Cloud services is off.'),
          findsNothing);
      for (final control in tester.widgetList<Switch>(find.byType(Switch))) {
        expect(control.value, isFalse);
      }
      expect(
          await SettingsPreferenceService().isCloudServicesEnabled(), isFalse);

      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: CloudServicesQuietNote()),
      ));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Cloud services are off. You can turn them on later in Settings.',
        ),
        findsOneWidget,
      );
      expect(find.byType(Switch), findsNothing);
      expect(
          await SettingsPreferenceService().isCloudServicesEnabled(), isFalse);
    }, () => client);
  });
}
