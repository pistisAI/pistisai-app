import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';

import 'package:pistisai/config/app_config.dart';

import 'package:pistisai/services/account_deletion_service.dart';
import 'package:pistisai/services/egress_guard.dart';
import 'package:pistisai/services/egress_ledger_service.dart';
import 'package:pistisai/services/user_endpoint_hosts.dart';
import 'package:pistisai/services/admin_data_flush_service.dart';
import 'package:pistisai/services/admin_service.dart';
import 'package:pistisai/services/agent_backup_reload.dart';
import 'package:pistisai/services/app_initialization_service.dart';
import 'package:pistisai/services/auth_service.dart';
import 'package:pistisai/services/session_storage_service.dart';
import 'package:pistisai/services/connection_manager_service.dart'
    hide BackendType;
import 'package:pistisai/auth/auth_provider.dart';
import 'package:pistisai/auth/providers/cloudflare_access_auth_provider.dart';
import 'package:pistisai/services/desktop_client_detection_service.dart';
import 'package:pistisai/services/enhanced_user_tier_service.dart';
import 'package:pistisai/services/provider_discovery_service.dart';
import 'package:pistisai/services/hardware/hardware_capability_service.dart';
import 'package:pistisai/services/streaming_chat_service.dart';
import 'package:pistisai/services/streaming_proxy_service.dart';
import 'package:pistisai/services/tunnel_service.dart';
import 'package:pistisai/services/tunnel/tunnel_config_manager.dart';
import 'package:pistisai/services/unified_connection_service.dart';
import 'package:pistisai/services/cloud_connector_service.dart';
import 'package:pistisai/connectors/connector_runtime.dart';
import 'package:pistisai/connectors/connector_secure_storage.dart';
import 'package:pistisai/connectors/imap/imap_connector_adapter.dart';
import 'package:pistisai/connectors/imap/imap_connector_client.dart';
import 'package:pistisai/connectors/imap/imap_connector_controller.dart';
import 'package:pistisai/connectors/imap/imap_session_factory.dart';
import 'package:pistisai/services/web_download_prompt_service.dart'
    if (dart.library.io) 'package:pistisai/services/web_download_prompt_service_stub.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:pistisai/services/settings_import_export_service.dart';
import 'package:pistisai/services/agent_backup_service.dart';
import 'package:pistisai/services/local_agent_data_portability_service.dart';
import 'package:pistisai/services/knowledge/knowledge_base_service.dart';
import 'package:pistisai/services/knowledge/knowledge_embedding_detector.dart';
import 'package:pistisai/services/local_conversation_storage.dart';
import 'package:pistisai/services/agent_session/drift_channel_store.dart';
import 'package:pistisai/services/admin/admin_endpoint_resolver.dart';
import 'package:pistisai/models/conversation.dart' as models;
import 'package:pistisai/services/provider_configuration_manager.dart';
import 'package:pistisai/services/admin_center_service.dart';
import 'package:pistisai/services/backup_status_service.dart';
import 'package:pistisai/services/machine_info_service.dart';
import 'package:pistisai/services/locale_provider.dart';
import 'package:pistisai/services/theme_provider.dart';
import 'package:pistisai/services/platform_detection_service.dart';
import 'package:pistisai/services/platform_adapter.dart';
import 'package:pistisai/services/url_scheme_registration_service.dart';
import 'package:pistisai/services/token_storage_service.dart';
import 'package:pistisai/database/local_brain.dart';
import 'package:pistisai/services/brain_sync_service.dart';
import 'package:pistisai/services/rate_limit_manager.dart';
import 'package:pistisai/services/router_server.dart';
import 'package:pistisai/services/cloud_outbound_policy.dart';
import 'package:pistisai/services/providers/base_provider.dart' as llm;
import 'package:pistisai/services/providers/zhipu_adapter.dart';
import 'package:pistisai/services/providers/google_adapter.dart';
import 'package:pistisai/services/providers/moonshot_adapter.dart';
import 'package:pistisai/services/providers/hermes_adapter.dart';
import 'package:pistisai/services/hermes/hermes_local_agent_api.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';
import 'package:pistisai/models/provider_configuration.dart';
import 'package:pistisai/services/agent_status_service.dart';
import 'package:pistisai/services/agent_lifecycle_service.dart';
import 'package:pistisai/services/subagent_registry_service.dart';
import 'package:pistisai/services/desktop_control/clipboard_service.dart';
import 'package:pistisai/services/setup_status_service.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:pistisai/services/onboarding/mobile_connection_service.dart';
import 'package:pistisai/services/avatar/personality_engine.dart';
import 'package:pistisai/services/avatar/avatar_appearance.dart';
import 'package:pistisai/services/avatar/evolution_tracker.dart';
import 'package:pistisai/services/avatar/avatar_state_service.dart';
import 'package:pistisai/services/avatar/avatar_markdown_path.dart';
import 'package:pistisai/services/avatar/markdown_sync_service.dart';
import 'package:pistisai/services/app_temp_files.dart';
import 'package:pistisai/services/avatar/memory_service.dart';
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory;
import 'package:pistisai/services/agent_action_audit_service.dart';
import 'package:pistisai/services/desktop_control/desktop_bridge.dart';
import 'package:pistisai/services/desktop_control/desktop_bridge_token_store.dart';
import 'package:pistisai/services/desktop_control/desktop_control_backend.dart';
import 'package:pistisai/services/desktop_control/desktop_control_consent_store.dart';
import 'package:pistisai/services/desktop_control/desktop_control_service.dart';
import 'package:pistisai/services/conscience_storage_service.dart';
import 'package:pistisai/services/approval_gate_service.dart';
import 'package:pistisai/services/vision/vision_service.dart';
import 'package:pistisai/services/vision/region_capture_service.dart';
import 'package:pistisai/services/vision/camera_capture_service.dart';
import 'package:pistisai/services/vision/ocr_engine_service.dart';
import 'package:pistisai/services/vision/presence_service.dart';
import 'package:pistisai/services/voice/cloud_tts_service.dart';
import 'package:pistisai/services/voice/hermes_voice_bridge_service.dart';
import 'package:pistisai/services/voice/local_voice_input_service.dart';
import 'package:pistisai/services/voice/local_tts_service.dart';
import 'package:pistisai/services/voice/voice_conversation_service.dart';
import 'package:pistisai/services/desktop_control/window_manager_service.dart';
import 'package:pistisai/services/popout/popout_manager.dart';
import 'package:pistisai/services/auto_update_service.dart';
import 'package:pistisai/services/logging/logging_manager.dart';
import 'package:pistisai/services/logging_service.dart';
import 'package:pistisai/utils/logger.dart';
import 'package:pistisai/services/skill_service.dart';
import 'package:pistisai/services/cron_service.dart';
import 'package:pistisai/services/session_service.dart';
import 'package:pistisai/services/channel_service.dart';
import 'package:pistisai/services/hermes/hermes_install_platform.dart';
import 'package:pistisai/services/hermes/hermes_installer.dart';
import 'package:pistisai/services/hermes/hermes_pin.dart';
import 'package:pistisai/services/hermes/gui_consent_state_store.dart';
import 'package:pistisai/services/hermes/self_improvement_consent_store.dart';
import 'package:pistisai/services/agent_policy/agent_action_consent_store.dart';

final GetIt serviceLocator = GetIt.instance;

/// Port the embedded router binds. Production always uses the default
/// (1337); tests that run the real startup set 0 so concurrent test files do
/// not fight over the same port.
@visibleForTesting
int routerPortForTest = AppConfig.defaultRouterPort;

bool _coreServicesRegistered = false;
bool _authenticatedServicesRegistered = false;
bool _isRegisteringAuthenticatedServices = false;

/// Folder for the avatar Markdown files on the current platform.
/// Resolving it never creates an OpenClaw folder (#1042); see
/// [resolveAvatarMarkdownPath].
String _getOpenClawSkillsPath() {
  if (kIsWeb) {
    // Web has no dart:io environment variables or writable local filesystem.
    return 'web-skills';
  }

  String? home;
  try {
    home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
  } catch (e) {
    AppConfig.verboseLog('[ServiceLocator] Failed to read home directory: $e');
  }
  return resolveAvatarMarkdownPath(home);
}

/// Registers the local-model hardware check (#1077) as one lazy singleton,
/// so onboarding and later setup logic share its cached answer. It needs no
/// authentication and makes no cloud call: it reads this computer's hardware
/// and scans loopback for Ollama / LM Studio through the registered
/// [ProviderDiscoveryService], when there is one. Safe to call twice.
void registerHardwareCapabilityService() {
  if (serviceLocator.isRegistered<HardwareCapabilityService>()) return;
  serviceLocator.registerLazySingleton<HardwareCapabilityService>(
    HardwareCapabilityService.new,
  );
}

/// Registers core services that are needed before authentication.
/// These services don't require authentication tokens and can be safely
/// initialized during app bootstrap.
Future<void> setupCoreServices() async {
  if (_coreServicesRegistered) {
    AppConfig.verboseLog(
        '[ServiceLocator] Core services already registered, skipping');
    return;
  }

  AppConfig.verboseLog(
      '[ServiceLocator] ===== REGISTERING CORE SERVICES START =====');
  AppConfig.verboseLog('[ServiceLocator] Registering core services...');

  try {
    // Settings preference service - manages user preferences
    // Register this early as other services (like AuthProvider) may need it
    final settingsPreferenceService = SettingsPreferenceService();
    serviceLocator.registerSingleton<SettingsPreferenceService>(
      settingsPreferenceService,
    );

    // Session storage service for PostgreSQL session management
    final sessionStorageService = SessionStorageService();
    serviceLocator
        .registerSingleton<SessionStorageService>(sessionStorageService);

    // Token storage service for encrypted local persistence.
    try {
      final tokenStorageService = TokenStorageService();
      try {
        await tokenStorageService.init();
      } catch (e, stack) {
        AppConfig.verboseLog(
            '[ServiceLocator] TokenStorageService init failed: $e');
        AppConfig.verboseLog(
            '[ServiceLocator] TokenStorageService stack: $stack');
        AppConfig.verboseLog(
          '[ServiceLocator] Continuing with degraded token storage initialization',
        );
      }
      serviceLocator
          .registerSingleton<TokenStorageService>(tokenStorageService);
    } catch (e, stack) {
      AppConfig.verboseLog(
          '[ServiceLocator] TokenStorageService unavailable: $e');
      AppConfig.verboseLog(
          '[ServiceLocator] TokenStorageService ctor stack: $stack');
      AppConfig.verboseLog(
        '[ServiceLocator] Continuing without TokenStorageService registration',
      );
    }

    // LocalBrain is registered on all platforms (web uses WASM/IndexedDB, native uses SQLite)
    final localBrain = LocalBrain();
    serviceLocator.registerSingleton<LocalBrain>(localBrain);

    // Client-visible agent-action audit journal stays local (#643).
    final agentActionAuditService = AgentActionAuditService(
      database: localBrain,
    );
    serviceLocator.registerSingleton<AgentActionAuditService>(
      agentActionAuditService,
    );

    _registerEgressLedger(localBrain);

    // App-owned desktop control (#1240): desktop only. The backend reports
    // every capability as unsupported until the OS backends land, so no
    // control claims to work. Nothing calls this service on its own.
    if (!kIsWeb &&
        (Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
      serviceLocator.registerLazySingleton<DesktopControlService>(
        () => DesktopControlService(
          backend: const UnsupportedDesktopBackend(),
          consentStore: FileDesktopControlConsentStore(
            supportDir: () async =>
                (await getApplicationSupportDirectory()).path,
          ),
          audit: agentActionAuditService,
          // Resolved on first use; the gate is registered further down.
          approvalGate: serviceLocator.get<ApprovalGateService>(),
        ),
      );
    }

    // Local IMAP connector (#1124): desktop only. Lazy, so no storage is read
    // and no network is used until the person opens Connector Center and
    // connects a mailbox. Credentials stay in secure storage on this device.
    if (!kIsWeb &&
        (Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
      serviceLocator.registerLazySingleton<ImapConnectorController>(() {
        final vault = SecureConnectorCredentialVault();
        final client = ImapConnectorClient(
          sessionFactory: createPlatformImapSession,
        );
        return ImapConnectorController(
          service: ConnectorService(
            adapter: const ImapConnectorAdapter(),
            client: client,
            vault: vault,
            store: SecureConnectorAccountStore(),
            // Resolved on first use; the gate is registered further down.
            // The IMAP adapter has no send tool, so the gate is never asked.
            gate: serviceLocator.get<ApprovalGateService>(),
          ),
          client: client,
          vault: vault,
          index: SecureImapAccountIndex(),
        );
      });
    }

    if (!kIsWeb) {
      // Desktop-only core graph: avatar persistence and embedded router.
      // On web these services rely on native filesystem/runtime assumptions and can
      // fail bootstrap before auth services are registered.

      final personalityEngine = PersonalityEngine(
        database: localBrain,
      );
      serviceLocator
          .registerLazySingleton<PersonalityEngine>(() => personalityEngine);

      final evolutionTracker = EvolutionTracker(database: localBrain);
      serviceLocator
          .registerLazySingleton<EvolutionTracker>(() => evolutionTracker);

      final memoryService = MemoryService(database: localBrain);
      serviceLocator.registerLazySingleton<MemoryService>(() => memoryService);

      final markdownSyncService = MarkdownSyncService(
        database: localBrain,
        markdownPath: _getOpenClawSkillsPath(),
      );
      serviceLocator.registerLazySingleton<MarkdownSyncService>(
          () => markdownSyncService);

      final avatarStateService = AvatarStateService(
        database: localBrain,
        personalityEngine: personalityEngine,
        evolutionTracker: evolutionTracker,
        markdownSyncService: markdownSyncService,
      );
      serviceLocator
          .registerLazySingleton<AvatarStateService>(() => avatarStateService);
      try {
        await avatarStateService.loadProfile();
      } catch (e) {
        AppConfig.verboseLog(
            '[ServiceLocator] Avatar profile load skipped: $e');
      }

      // Saved avatar size, glow and colour, used by the chat avatar.
      unawaited(reloadAvatarAppearance());

      final brainSyncService = BrainSyncService(
        localBrain,
        cloudAllowed: settingsPreferenceService.isCloudServicesEnabled,
      );
      serviceLocator.registerSingleton<BrainSyncService>(brainSyncService);
      brainSyncService.startSync();

      final rateLimitManager = RateLimitManager(localBrain);
      serviceLocator.registerSingleton<RateLimitManager>(rateLimitManager);

      final conscienceStorageService = ConscienceStorageService(
        database: localBrain,
        audit: agentActionAuditService,
      );
      serviceLocator.registerSingleton<ConscienceStorageService>(
        conscienceStorageService,
      );

      // Cloud model providers stay in the tree but register only when the
      // user has opted in (#647) AND the build supplies their key. Without a
      // key the router would still forward the prompt before refusal; without
      // consent, keys alone must not create an outbound path.
      const glmKey = String.fromEnvironment('GLM_API_KEY');
      const geminiKey = String.fromEnvironment('GEMINI_API_KEY');
      const kimiKey = String.fromEnvironment('KIMI_API_KEY');
      final cloudLlmConsent =
          await settingsPreferenceService.isCloudModelApiAllowed();
      final deploymentProfile =
          await settingsPreferenceService.getDeploymentProfile();
      final cloudKeys = CloudOutboundPolicy.selectCloudProviders(
        consentGranted: cloudLlmConsent,
        profile: deploymentProfile,
        glmKey: glmKey,
        geminiKey: geminiKey,
        kimiKey: kimiKey,
      );
      // Discover the local gateway key before building the router: the hub
      // proxy must send Hermes its own API_SERVER_KEY, never the caller's
      // remote-access token (#981).
      final hermesUrl = await settingsPreferenceService.getHermesUrl();
      final hermesApiKey = await settingsPreferenceService.getHermesApiKey();
      // The co-resident Hermes gateway is a local provider, so it registers
      // without cloud consent: the router really serves it, and
      // `/v1/models` must advertise what it can serve rather than an empty
      // list (#1579). The cloud adapters below stay opt-in (#647).
      final routerProviders = <String, llm.LlmProvider>{
        if (hermesUrl != null && hermesUrl.isNotEmpty)
          'hermes': HermesProviderAdapter(
            baseUrl: AppConfig.normalizeHermesUrl(hermesUrl),
            apiKey: hermesApiKey,
          ),

        if (cloudKeys.containsKey('zhipu'))
          'zhipu': ZhipuAdapter(apiKey: cloudKeys['zhipu']!),
        if (cloudKeys.containsKey('google'))
          'google': GoogleAdapter(apiKey: cloudKeys['google']!),
        if (cloudKeys.containsKey('moonshot'))
          'moonshot': MoonshotAdapter(apiKey: cloudKeys['moonshot']!),
      };
      // Remote hub access is opt-in (#861, #805). The build-time flag stays
      // for custom builds; normal desktop users get visible settings. Both
      // paths are token-protected by RouterServer; a toggle needs a restart
      // because the router binds at service setup.
      //
      // The single remote-hub-access flag is preserved for backward
      // compatibility; new code reads the two opt-ins directly (#1579).
      // Toggling the legacy flag on enables both, so the previous behavior
      // (bind on every interface, accept any non-loopback caller) keeps
      // working until the settings UI migrates to two switches.
      final legacyRemoteOn = await settingsPreferenceService
          .isRemoteHubAccessEnabled();
      final lanAccessEnabled =
          const bool.fromEnvironment('ROUTER_ALLOW_REMOTE_ACCESS') ||
              legacyRemoteOn ||
              await settingsPreferenceService.isLanAccessEnabled();
      final tailscaleAccessEnabled =
          const bool.fromEnvironment('ROUTER_ALLOW_REMOTE_ACCESS') ||
              legacyRemoteOn ||
              await settingsPreferenceService.isTailscaleAccessEnabled();
      String? remoteHubToken;
      if (lanAccessEnabled || tailscaleAccessEnabled) {
        remoteHubToken = await settingsPreferenceService.ensureRemoteHubToken(
          generate: RouterServer.generateAuthSecret,
        );
      }
      final routerServer = RouterServer(
        port: routerPortForTest,
        rateLimitManager: rateLimitManager,
        providers: routerProviders,
        personalityEngine: personalityEngine,
        evolutionTracker: evolutionTracker,
        conscienceStorage: conscienceStorageService,
        // Microsoft speech stays available but refuses work until opted in.
        ttsService: kIsWeb
            ? null
            : CloudTtsService(
                isAllowed: settingsPreferenceService
                    .isMicrosoftSpeechOutboundAllowed,
              ),
        cloudLlmAllowed: settingsPreferenceService.isCloudModelApiAllowed,
        deploymentProfile: settingsPreferenceService.getDeploymentProfile,
        microsoftSpeechAllowed:
            settingsPreferenceService.isMicrosoftSpeechOutboundAllowed,
        // Remote access (LAN/Tailscale mobile) is opt-in; default is loopback (#645, #1579).
        // RouterServer.generateAuthSecret is used only when the keystore
        // returned a token (#804). If the keystore could not be read, fail
        // closed: no remote bind and no in-memory secret that disagrees with
        // Settings (#981).
        lanAccessEnabled: RouterServer.hasRemoteAccessWithToken(
          lanAccessEnabled: lanAccessEnabled,
          tailscaleAccessEnabled: tailscaleAccessEnabled,
          token: remoteHubToken,
        )
            ? lanAccessEnabled
            : false,
        tailscaleAccessEnabled:
            RouterServer.hasRemoteAccessWithToken(
          lanAccessEnabled: lanAccessEnabled,
          tailscaleAccessEnabled: tailscaleAccessEnabled,
          token: remoteHubToken,
        )
                ? tailscaleAccessEnabled
                : false,
        authSecret: remoteHubToken,
        hermesApiKey: hermesApiKey,
        channelStore: DriftChannelStore(localBrain),
        // Harness bridge for desktop control (#1289): desktop only, loopback
        // only, its own token. No local Hermes home means no token file, so
        // a remote Hermes cannot drive desktop control.
        desktopBridge:
            (Platform.isLinux || Platform.isMacOS || Platform.isWindows)
                ? DesktopBridge(
                    service: () => serviceLocator.get<DesktopControlService>(),
                    tokens: FileDesktopBridgeTokenStore(),
                    // Consent is answered from the app's own stores, never from
                    // a file the agent can write (audit pass 1, #1532).
                    consent: _agentConsentResolver(),
                  )
                : null,
      );
      serviceLocator.registerSingleton<RouterServer>(routerServer);

      // Hermes streaming service for direct Hermes API integration.
      final hermesStreamingService = HermesStreamingService(
        baseUrl: (hermesUrl != null && hermesUrl.isNotEmpty)
            ? AppConfig.normalizeHermesUrl(hermesUrl)
            : AppConfig.defaultHermesUrl,
        apiKey: hermesApiKey,
      );
      serviceLocator
          .registerSingleton<HermesStreamingService>(hermesStreamingService);

      // The avatar's personality (name, traits, stage) is applied by the
      // user's own Hermes: send it at start and whenever it changes.
      if (serviceLocator.isRegistered<AvatarStateService>()) {
        final avatarState = serviceLocator.get<AvatarStateService>();
        avatarState.onPersonalityChanged = (profile) => unawaited(
              hermesStreamingService.reportPersonality(
                agentName: profile.agentName,
                traits: profile.traits.toMap(),
                evolutionStage: profile.evolutionStage,
              ),
            );
        avatarState.republishPersonality();
      }

      final voiceConversationService = VoiceConversationService();
      serviceLocator.registerLazySingleton<VoiceConversationService>(
        () => voiceConversationService,
      );

      final hermesVoiceBridgeService = HermesVoiceBridgeService(
        voiceConversationService: voiceConversationService,
      );
      serviceLocator.registerSingleton<HermesVoiceBridgeService>(
        hermesVoiceBridgeService,
      );
      hermesVoiceBridgeService.start();

      // Local microphone capture → STT → voice conversation service
      final localVoiceInputService = LocalVoiceInputService(
        voiceConversationService: voiceConversationService,
        sttUrl: 'http://127.0.0.1:8646/v1/audio/transcriptions',
      );
      serviceLocator.registerSingleton<LocalVoiceInputService>(
        localVoiceInputService,
      );

      // Local Piper TTS service
      final localTtsService = LocalTtsService();
      serviceLocator.registerSingleton<LocalTtsService>(
        localTtsService,
      );

      // Start the router server in the background.
      unawaited(routerServer.start());
    } else {
      AppConfig.verboseLog(
        '[ServiceLocator] Skipping desktop-only LocalBrain/router core services on web',
      );
    }

    // Human approval gate for critical agent/workflow actions (#644).
    // Available on all platforms; persists via conscience storage when present.
    ApprovalAuditLogger? approvalAuditLogger;
    if (serviceLocator.isRegistered<ConscienceStorageService>()) {
      final conscienceStorageService =
          serviceLocator.get<ConscienceStorageService>();
      // In-process path: HTTP callers cannot write reviewer 'user'.
      approvalAuditLogger =
          conscienceApprovalAuditLogger(conscienceStorageService);
    }
    serviceLocator.registerSingleton<ApprovalGateService>(
      ApprovalGateService(auditLogger: approvalAuditLogger),
    );

    // Authentication Provider - Using platform-specific provider
    late AuthProvider authProvider;

    try {
      AppConfig.verboseLog('[Locator] Detecting platform...');

      // Check if we're on web first
      if (kIsWeb) {
        AppConfig.verboseLog(
            '[Locator] ✓ Web platform detected, using CloudflareAccessAuthProvider');
        authProvider = CloudflareAccessAuthProvider();
      } else {
        // Use CloudflareAccessAuthProvider for all desktop platforms
        AppConfig.verboseLog(
            '[Locator] Using CloudflareAccessAuthProvider for desktop');
        authProvider = CloudflareAccessAuthProvider();
      }
    } catch (e, stack) {
      AppConfig.verboseLog('[Locator] ERROR during platform detection: $e');
      AppConfig.verboseLog('[Locator] Stack trace: $stack');
      // Fallback if platform detection fails
      AppConfig.verboseLog(
          '[Locator] Falling back to CloudflareAccessAuthProvider');
      authProvider = CloudflareAccessAuthProvider();
    }

    AppConfig.verboseLog(
        '[Locator] Selected auth provider: ${authProvider.runtimeType}');

    // Register strictly as AuthProvider interface to enforce abstraction
    try {
      AppConfig.verboseLog('[Locator] Registering AuthProvider...');
      serviceLocator.registerSingleton<AuthProvider>(authProvider);
      AppConfig.verboseLog('[Locator] ✓ AuthProvider registered successfully');
    } catch (e, stack) {
      AppConfig.verboseLog(
          '[Locator] ❌ CRITICAL ERROR registering AuthProvider: $e');
      AppConfig.verboseLog('[Locator] Stack trace: $stack');
      rethrow;
    }

    late final AuthService authService;
    try {
      AppConfig.verboseLog('[Locator] Registering AuthService...');
      authService = AuthService(authProvider);
      serviceLocator.registerSingleton<AuthService>(authService);
      AppConfig.verboseLog('[Locator] ✓ AuthService registered successfully');
    } catch (e, stack) {
      AppConfig.verboseLog(
          '[Locator] ❌ CRITICAL ERROR registering AuthService: $e');
      AppConfig.verboseLog('[Locator] Stack trace: $stack');
      rethrow;
    }

    // Provider discovery - create but don't initialize until auth
    final providerDiscoveryService = ProviderDiscoveryService();
    serviceLocator.registerSingleton<ProviderDiscoveryService>(
      providerDiscoveryService,
    );

    // Local-model hardware check for onboarding - local only, no auth
    registerHardwareCapabilityService();

    // Desktop client detection - can check client type without auth
    final desktopClientDetectionService = DesktopClientDetectionService(
      authService: authService,
      cloudAllowed: settingsPreferenceService.isCloudServicesEnabled,
    );
    serviceLocator.registerSingleton<DesktopClientDetectionService>(
      desktopClientDetectionService,
    );

    // App initialization service - manages initialization order
    final appInitializationService = AppInitializationService(
      authService: authService,
    );
    serviceLocator.registerSingleton<AppInitializationService>(
      appInitializationService,
    );

    // Settings import/export service - handles settings backup/restore
    final settingsImportExportService = SettingsImportExportService(
      preferencesService: settingsPreferenceService,
    );
    serviceLocator.registerSingleton<SettingsImportExportService>(
      settingsImportExportService,
    );

    // Local agent data export/deletion (client-facing, on-device only)
    if (serviceLocator.isRegistered<LocalBrain>()) {
      final portabilityBrain = serviceLocator.get<LocalBrain>();
      Future<Map<String, dynamic>> Function()? exportConversations;
      Future<void> Function()? clearConversations;
      Future<List<String>> Function()? listRemainingConversationFiles;
      Future<void> Function()? resetChatState;
      final clearPlainFiles = <Future<void> Function()>[];
      final listRemainingPlainFiles = <Future<List<String>> Function()>[];
      if (!kIsWeb) {
        if (serviceLocator.isRegistered<MarkdownSyncService>()) {
          final markdownSync = serviceLocator.get<MarkdownSyncService>();
          clearPlainFiles.add(markdownSync.clearMarkdownFiles);
          listRemainingPlainFiles.add(markdownSync.listExistingMarkdownFiles);
        }
        clearPlainFiles.add(AppTempFiles.deleteAll);
        listRemainingPlainFiles.add(AppTempFiles.listRemaining);
        final localConversations = LocalConversationStorage();
        final channelStore = DriftChannelStore(portabilityBrain);
        exportConversations = () async {
          final stored = await channelStore.loadAll();
          final conversations = stored.isNotEmpty
              ? stored
              : await localConversations.loadConversations();
          return <String, dynamic>{
            'export_date': DateTime.now().toIso8601String(),
            'total_conversations': conversations.length,
            'conversations': conversations
                .map((models.Conversation c) => c.toJson())
                .toList(),
          };
        };
        clearConversations = () async {
          await channelStore.clear();
          await localConversations.clearAll();
        };
        listRemainingConversationFiles =
            localConversations.listExistingConversationDataPaths;
        resetChatState = () async {
          if (serviceLocator.isRegistered<StreamingChatService>()) {
            await serviceLocator
                .get<StreamingChatService>()
                .resetAfterLocalDataWipe();
          }
        };
      }
      // Permissioned local business knowledge (#1178). Search is keyword
      // search unless an embedding model is found on this machine (Ollama or
      // LM Studio, loopback only; #1290). The look-up runs in the background
      // and again when the settings screen opens; no cloud provider exists.
      final knowledgeBase = KnowledgeBaseService(
        brain: portabilityBrain,
        embeddingDetector: detectLoopbackEmbedding,
      );
      serviceLocator.registerSingleton<KnowledgeBaseService>(knowledgeBase);
      unawaited(knowledgeBase.refreshEmbeddingSource());
      serviceLocator.registerSingleton<AgentBackupService>(
        AgentBackupService(
          brain: portabilityBrain,
          reloadSteps: buildAgentBackupReloadSteps(serviceLocator),
          beforeRestore: () async {
            if (serviceLocator.isRegistered<StreamingChatService>()) {
              await serviceLocator<StreamingChatService>().prepareForRestore();
            }
          },
          onRestoreFailed: () {
            if (serviceLocator.isRegistered<StreamingChatService>()) {
              serviceLocator<StreamingChatService>().cancelRestore();
            }
          },
        ),
      );
      serviceLocator.registerSingleton<LocalAgentDataPortabilityService>(
        LocalAgentDataPortabilityService(
          brain: portabilityBrain,
          exportConversations: exportConversations,
          clearConversations: clearConversations,
          listRemainingConversationFiles: listRemainingConversationFiles,
          resetChatState: resetChatState,
          clearPlainFiles: clearPlainFiles,
          listRemainingPlainFiles: listRemainingPlainFiles,
          audit: serviceLocator.isRegistered<AgentActionAuditService>()
              ? serviceLocator.get<AgentActionAuditService>()
              : null,
        ),
      );
    }

    // Platform detection service - detects current platform and provides platform info
    final platformDetectionService = PlatformDetectionService();
    serviceLocator.registerSingleton<PlatformDetectionService>(
      platformDetectionService,
    );
    AppConfig.verboseLog(
        '[ServiceLocator] ✓ PlatformDetectionService registered');

    // Platform adapter - provides platform-appropriate UI components
    final platformAdapter = PlatformAdapter(platformDetectionService);
    serviceLocator.registerSingleton<PlatformAdapter>(platformAdapter);

    // Logging service — reads local Hermes log files
    AppConfig.verboseLog('[ServiceLocator] Initializing LoggingService...');
    final loggingService = LoggingService();
    serviceLocator.registerSingleton<LoggingService>(loggingService);

    // Initialize Logging Manager for desktop platforms
    if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      AppConfig.verboseLog('[ServiceLocator] Initializing LoggingManager...');
      final loggingManager = LoggingManager();
      await loggingManager.init();
      serviceLocator.registerSingleton<LoggingManager>(loggingManager);

      // Route the app-wide appLogger into the rotating file so every
      // existing `appLogger.*` call site (#1421) actually reaches disk.
      appLogger.attachLoggingManager(loggingManager);
    }

    // Skill service — reads local Hermes skill files
    AppConfig.verboseLog('[ServiceLocator] Initializing SkillService...');
    final skillService = SkillService();
    serviceLocator.registerSingleton<SkillService>(skillService);

    // Cron service — shells out to `hermes cron list`
    AppConfig.verboseLog('[ServiceLocator] Initializing CronService...');
    final cronService = CronService();
    serviceLocator.registerSingleton<CronService>(cronService);

    // Session service — shells out to `hermes sessions list`
    AppConfig.verboseLog('[ServiceLocator] Initializing SessionService...');
    final sessionService = SessionService();
    serviceLocator.registerSingleton<SessionService>(sessionService);

    // Channel service — shells out to `hermes gateway list`
    AppConfig.verboseLog('[ServiceLocator] Initializing ChannelService...');
    final channelService = ChannelService();
    serviceLocator.registerSingleton<ChannelService>(channelService);

    // Theme provider - manages application theme mode
    final themeProvider = ThemeProvider();
    serviceLocator.registerSingleton<ThemeProvider>(themeProvider);

    // Locale provider - manages user-chosen app language on unlocked brands.
    // A locked brand (`lock_locale: true`) bypasses this; see lib/main.dart.
    final localeProvider = LocaleProvider();
    serviceLocator.registerSingleton<LocaleProvider>(localeProvider);

    // Provider configuration manager - manages local LLM provider configurations
    final providerConfigurationManager = ProviderConfigurationManager();
    serviceLocator.registerSingleton<ProviderConfigurationManager>(
      providerConfigurationManager,
    );

    // URL scheme registration service - registers custom URL schemes for OAuth callbacks (Windows)
    serviceLocator.registerSingleton<UrlSchemeRegistrationService>(
      UrlSchemeRegistrationService(),
    );

    // OpenClaw CLI control is not part of the app. Hermes is the primary
    // harness, and no OpenClaw runtime can be saved (#1042).

    // Setup status service - tracks first-run and setup completion
    final setupStatusService = SetupStatusService(
      authService: authService,
      clientDetectionService: desktopClientDetectionService,
    );
    serviceLocator.registerSingleton<SetupStatusService>(setupStatusService);
    await setupStatusService.initialize();

    // Setup wizard service - manages the onboarding wizard flow
    final setupWizardService = SetupWizardService(
      serviceLocator.get<ProviderDiscoveryService>(),
      setupStatusService,
      providerConfigurationManager,
      settings: settingsPreferenceService,
      localAgentApi: HermesLocalAgentApi(),
      hermesInstaller: await _createHermesInstaller(),
    );
    serviceLocator.registerSingleton<SetupWizardService>(setupWizardService);

    // Required by AppRouter on desktop and mobile. Hermes may be absent on
    // degraded/web startup paths — the service accepts a null streamer.
    final mobileConnectionService = MobileConnectionService(
      settings: settingsPreferenceService,
      hermesStreamingService:
          serviceLocator.isRegistered<HermesStreamingService>()
              ? serviceLocator.get<HermesStreamingService>()
              : null,
    );
    serviceLocator
        .registerSingleton<MobileConnectionService>(mobileConnectionService);

    // Web download prompt service - can be created but won't do heavy work until auth
    final webDownloadPromptService = WebDownloadPromptService(
      authService: authService,
      clientDetectionService: desktopClientDetectionService,
    );
    // Don't initialize yet - wait for auth
    serviceLocator.registerSingleton<WebDownloadPromptService>(
      webDownloadPromptService,
    );

    // Enhanced user tier service - can be created but won't initialize until auth
    final enhancedUserTierService = EnhancedUserTierService();
    serviceLocator.registerSingleton<EnhancedUserTierService>(
      enhancedUserTierService,
    );

    // Don't initialize yet - wait for auth token

    // Auto Update Service - manages application auto-updates for Linux.
    // Must be an eager singleton so ChangeNotifierProvider in main.dart always
    // finds it — a lazy singleton registered after the widget tree builds causes
    // the System tab Consumer to throw "Provider not found".
    final autoUpdateService = AutoUpdateService();
    serviceLocator.registerSingleton<AutoUpdateService>(autoUpdateService);

    AppConfig.verboseLog(
        '[ServiceLocator] Core services registered successfully');

    // Initialize AuthService last, after all dependencies are registered
    try {
      AppConfig.verboseLog('[Locator] Initializing AuthService...');
      final authService = serviceLocator.get<AuthService>();
      await authService.init();
      AppConfig.verboseLog('[Locator] ✓ AuthService initialized successfully');

      // On Desktop, auto-bootstrap authenticated services immediately
      // This allows local use without mandatory login
      if (!kIsWeb) {
        AppConfig.verboseLog(
            '[Locator] Desktop detected, auto-bootstrapping services for local use...');
        // Wait for authenticated services to complete initialization
        // with timeout to prevent blocking forever
        try {
          await setupAuthenticatedServices().timeout(
            const Duration(seconds: 30),
            onTimeout: () {
              AppConfig.verboseLog(
                  '[Locator] ⚠ Authenticated services initialization timed out after 30s');
              // Don't throw - allow app to continue with core services
            },
          );
          AppConfig.verboseLog(
              '[Locator] ✓ Authenticated services initialized');
        } catch (e, stack) {
          AppConfig.verboseLog(
              '[Locator] ⚠ Authenticated services initialization failed: $e');
          AppConfig.verboseLog('[Locator] Stack trace: $stack');
          // Don't rethrow - allow app to continue with core services
        }
      }
    } catch (e, stack) {
      AppConfig.verboseLog(
          '[Locator] ❌ CRITICAL ERROR initializing AuthService: $e');
      AppConfig.verboseLog('[Locator] Stack trace: $stack');
      rethrow;
    }

    AppConfig.verboseLog(
        '[ServiceLocator] ===== REGISTERING CORE SERVICES END =====');

    // Verify all core services are registered
    _verifyCoreServicesRegistered();
    await _refreshUserEndpointHosts();

    // Only mark as registered if we got this far without exceptions
    _coreServicesRegistered = true;
    AppConfig.verboseLog(
        '[ServiceLocator] Core services registration completed successfully');
  } catch (e, stack) {
    AppConfig.verboseLog(
        '[ServiceLocator] Core services registration failed: $e');
    AppConfig.verboseLog('[ServiceLocator] Stack trace: $stack');

    if (kIsWeb) {
      AppConfig.verboseLog(
        '[ServiceLocator] Attempting web-safe fallback core registration',
      );
      await _registerWebFallbackCoreServices();
      _coreServicesRegistered = true;
      AppConfig.verboseLog(
          '[ServiceLocator] Web-safe fallback core registration complete');
      return;
    }

    rethrow;
  }
}

/// Registers the on-device egress ledger once and makes the process-wide
/// [EgressGuard] report to it (#1347). Refusals are still logged.
void _registerEgressLedger(LocalBrain brain) {
  if (serviceLocator.isRegistered<EgressLedgerService>()) return;
  final ledger = EgressLedgerService(database: brain);
  serviceLocator.registerSingleton<EgressLedgerService>(ledger);
  EgressGuard.instance = EgressGuard(
    userHosts: UserEndpointHosts.instance.call,
    onDecision: (decision) {
      if (!decision.allowed) {
        debugPrint('[EgressGuard] refused host ${decision.host}');
      }
      ledger.record(decision);
    },
  );
}

Future<void> _registerWebFallbackCoreServices() async {
  if (!serviceLocator.isRegistered<LocalBrain>()) {
    serviceLocator.registerSingleton<LocalBrain>(LocalBrain());
  }
  _registerEgressLedger(serviceLocator.get<LocalBrain>());
  await _refreshUserEndpointHosts();

  if (!serviceLocator.isRegistered<TokenStorageService>()) {
    final tokenStorageService = TokenStorageService();
    try {
      await tokenStorageService.init();
    } catch (_) {
      // TokenStorageService.init may fail on first run; handled by lazy init later
    }
    serviceLocator.registerSingleton<TokenStorageService>(tokenStorageService);
  }

  if (!serviceLocator.isRegistered<SettingsPreferenceService>()) {
    serviceLocator.registerSingleton<SettingsPreferenceService>(
      SettingsPreferenceService(),
    );
  }

  if (!serviceLocator.isRegistered<SessionStorageService>()) {
    serviceLocator.registerSingleton<SessionStorageService>(
      SessionStorageService(),
    );
  }

  if (!serviceLocator.isRegistered<AuthProvider>()) {
    serviceLocator
        .registerSingleton<AuthProvider>(CloudflareAccessAuthProvider());
  }

  if (!serviceLocator.isRegistered<AuthService>()) {
    final authProvider = serviceLocator.get<AuthProvider>();
    serviceLocator.registerSingleton<AuthService>(AuthService(authProvider));
  }

  if (!serviceLocator.isRegistered<ThemeProvider>()) {
    serviceLocator.registerSingleton<ThemeProvider>(ThemeProvider());
  }

  if (!serviceLocator.isRegistered<LocaleProvider>()) {
    serviceLocator.registerSingleton<LocaleProvider>(LocaleProvider());
  }

  if (!serviceLocator.isRegistered<ProviderConfigurationManager>()) {
    serviceLocator.registerSingleton<ProviderConfigurationManager>(
      ProviderConfigurationManager(),
    );
  }

  if (!serviceLocator.isRegistered<DesktopClientDetectionService>()) {
    serviceLocator.registerSingleton<DesktopClientDetectionService>(
      DesktopClientDetectionService(
        authService: serviceLocator.get<AuthService>(),
        cloudAllowed: serviceLocator
            .get<SettingsPreferenceService>()
            .isCloudServicesEnabled,
      ),
    );
  }

  if (!serviceLocator.isRegistered<AppInitializationService>()) {
    serviceLocator.registerSingleton<AppInitializationService>(
      AppInitializationService(
        authService: serviceLocator.get<AuthService>(),
      ),
    );
  }

  registerHardwareCapabilityService();

  try {
    await serviceLocator.get<AuthService>().init();
  } catch (e) {
    AppConfig.verboseLog(
        '[ServiceLocator] Web fallback AuthService init failed: $e');
  }
}

/// Verify that all critical core services are registered
void _verifyCoreServicesRegistered() {
  final criticalServices = [
    'AuthService',
    'ThemeProvider',
    'ProviderConfigurationManager',
    'DesktopClientDetectionService',
    'AppInitializationService',
  ];

  AppConfig.verboseLog(
      '[ServiceLocator] Verifying core services registration...');
  bool allServicesRegistered = true;

  for (final serviceName in criticalServices) {
    try {
      bool isRegistered = false;
      switch (serviceName) {
        case 'AuthService':
          isRegistered = serviceLocator.isRegistered<AuthService>();
          break;
        case 'ThemeProvider':
          isRegistered = serviceLocator.isRegistered<ThemeProvider>();
          break;
        case 'ProviderConfigurationManager':
          isRegistered =
              serviceLocator.isRegistered<ProviderConfigurationManager>();
          break;
        case 'DesktopClientDetectionService':
          isRegistered =
              serviceLocator.isRegistered<DesktopClientDetectionService>();
          break;
        case 'AppInitializationService':
          isRegistered =
              serviceLocator.isRegistered<AppInitializationService>();
          break;
      }

      if (isRegistered) {
        AppConfig.verboseLog('[ServiceLocator] ✓ $serviceName registered');
      } else {
        AppConfig.verboseLog('[ServiceLocator] ✗ $serviceName NOT registered');
        allServicesRegistered = false;
      }
    } catch (e) {
      AppConfig.verboseLog('[ServiceLocator] Error checking $serviceName: $e');
      allServicesRegistered = false;
    }
  }

  if (!allServicesRegistered) {
    throw Exception('Critical core services failed to register properly');
  }
}

/// Registers authenticated services that require authentication tokens.
/// These services should only be registered after the user has authenticated.
/// This prevents unnecessary initialization and improves security.
Future<void> setupAuthenticatedServices() async {
  if (_authenticatedServicesRegistered) {
    AppConfig.verboseLog(
        '[ServiceLocator] Authenticated services already registered (Early Exit)');
    // Services are already registered, so we're done
    return;
  }

  if (_isRegisteringAuthenticatedServices) {
    AppConfig.verboseLog(
        '[ServiceLocator] Authenticated services registration already in progress (Race Condition Avoided)');
    return;
  }

  _isRegisteringAuthenticatedServices = true;

  try {
    AppConfig.verboseLog(
        '[ServiceLocator] ===== REGISTERING AUTHENTICATED SERVICES START =====');
    AppConfig.verboseLog(
        '[Locator] setupAuthenticatedServices called (Entry Point)');

    // Verify authentication before proceeding
    AppConfig.verboseLog(
        '[Locator] Getting AuthService from serviceLocator...');
    final authService = serviceLocator.get<AuthService>();
    AppConfig.verboseLog('[Locator] Got AuthService instance');

    AppConfig.verboseLog(
        '[ServiceLocator] Registering authenticated services...');
    _authenticatedServicesRegistered = true;

    final providerDiscoveryService =
        serviceLocator.get<ProviderDiscoveryService>();
    final enhancedUserTierService =
        serviceLocator.get<EnhancedUserTierService>();
    final webDownloadPromptService =
        serviceLocator.get<WebDownloadPromptService>();

    // Initialize enhanced user tier service now that we have auth
    AppConfig.verboseLog(
        '[ServiceLocator] Initializing EnhancedUserTierService...');
    unawaited(enhancedUserTierService.initialize());

    // Initialize web download prompt service
    AppConfig.verboseLog(
        '[ServiceLocator] Initializing WebDownloadPromptService...');
    await webDownloadPromptService.initialize();

    // Initialize Provider Discovery Service and auto-configure discovered providers
    // Skip if forcing setup wizard for testing
    if (!AppConfig.forceSetupWizard) {
      AppConfig.verboseLog(
          '[ServiceLocator] Initializing ProviderDiscoveryService...');
      await _initializeProviderDiscoveryAndAutoConfig(
        providerDiscoveryService,
        serviceLocator.get<ProviderConfigurationManager>(),
      );
    } else {
      AppConfig.verboseLog(
          '[ServiceLocator] Skipping provider discovery (force setup wizard mode)');
    }

    if (AppConfig.enableLegacyTunnelServices) {
      // Legacy tunnel configuration manager - disabled in the default runtime
      // path while Tailscale-first connectivity replaces it.
      AppConfig.verboseLog(
          '[ServiceLocator] Initializing legacy TunnelConfigManager...');
      final tunnelConfigManager = TunnelConfigManager();
      await tunnelConfigManager.initialize();
      serviceLocator
          .registerSingleton<TunnelConfigManager>(tunnelConfigManager);

      // Legacy tunnel service - requires authentication token
      final tunnelService = TunnelService(authService: authService);
      serviceLocator.registerSingleton<TunnelService>(tunnelService);
    } else {
      AppConfig.verboseLog('[ServiceLocator] Legacy tunnel services disabled');
    }

    if (AppConfig.enableLegacyStreamingProxyServices) {
      // Legacy streaming proxy service - requires authentication token
      final streamingProxyService =
          StreamingProxyService(authService: authService);
      serviceLocator.registerSingleton<StreamingProxyService>(
        streamingProxyService,
      );
    } else {
      AppConfig.verboseLog(
          '[ServiceLocator] Legacy streaming proxy service disabled');
    }

    // Cloud connector - device registry + presence for the secure device mesh
    final cloudConnectorService = CloudConnectorService(
      authService: authService,
      cloudAllowed: SettingsPreferenceService().isCloudServicesEnabled,
    );
    serviceLocator.registerSingleton<CloudConnectorService>(
      cloudConnectorService,
    );
    unawaited(
      cloudConnectorService.registerAndStart().then((registered) {
        AppConfig.verboseLog(
            '[Locator] Cloud connector registered: $registered');
      }).catchError((Object error) {
        AppConfig.verboseLog(
            '[Locator] Cloud connector registration failed: $error');
      }),
    );

    // Resolve the admin endpoint once at startup, before any admin service
    // is constructed (#1580). Loopback is the first candidate; the shipped
    // Hermes discovery is the fallback. When nothing answered anywhere the
    // admin services start with `isAvailable = false` so the screens can
    // show an unavailable state without ever firing the noisy
    // "Connection refused" log.
    final adminEndpointResolver = AdminEndpointResolver();
    AdminEndpointResolution adminResolution;
    try {
      adminResolution = await adminEndpointResolver
          .resolve()
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      AppConfig.verboseLog(
          '[ServiceLocator] AdminEndpointResolver failed: $e');
      adminResolution = AdminEndpointResolution.unreachable;
    }
    AppConfig.verboseLog(
        '[ServiceLocator] Admin endpoint resolved: '
        'isReachable=${adminResolution.isReachable} '
        'url=${adminResolution.url} '
        'source=${adminResolution.source.name}');
    serviceLocator
        .registerSingleton<AdminEndpointResolver>(adminEndpointResolver);

    // Connection Manager - requires authentication for tunnel/cloud connections.
    // The admin endpoint resolver is injected so loadGatewayToken shares the
    // same loopback-first / Hermes-fallback probe as the Admin Center (#1580).
    final hermesStreamingService = serviceLocator.get<HermesStreamingService>();
    final connectionManager = ConnectionManagerService(
      hermesStreamingService: hermesStreamingService,
      settingsPreferenceService:
          serviceLocator.get<SettingsPreferenceService>(),
    );
    connectionManager.setAdminEndpointResolver(adminEndpointResolver);
    try {
      await connectionManager.initialize().timeout(const Duration(seconds: 10));
      final providerConfigurations = await serviceLocator
          .get<ProviderConfigurationManager>()
          .getAllAgentRuntimes();
      final discoveredModels = <String>[];
      for (final providerConfiguration in providerConfigurations) {
        final models = providerConfiguration.customSettings['models'];
        if (models is List) {
          discoveredModels.addAll(models.whereType<String>());
        }
      }
      if (discoveredModels.isNotEmpty) {
        connectionManager.setAvailableModels(discoveredModels);
        AppConfig.verboseLog(
            '[ServiceLocator] ✓ Loaded ${discoveredModels.length} runtime models into ConnectionManagerService');
      }
    } catch (e) {
      AppConfig.verboseLog(
          '[ServiceLocator] Warning: ConnectionManagerService initialization failed: $e');
    }
    serviceLocator
        .registerSingleton<ConnectionManagerService>(connectionManager);

    // Streaming chat service - requires connection manager
    final streamingChatService = StreamingChatService(
      connectionManager,
      authService,
    );
    serviceLocator
        .registerSingleton<StreamingChatService>(streamingChatService);

    // Avatar progress (conversation count, depth, achievements) advances
    // after each completed exchange.
    if (serviceLocator.isRegistered<AvatarStateService>()) {
      final avatarState = serviceLocator.get<AvatarStateService>();
      streamingChatService.onConversationSaved =
          (conversation) => unawaited(avatarState.recordExchange(conversation));
    }

    // Unified connection service - requires connection manager
    AppConfig.verboseLog(
        '[ServiceLocator] Initializing UnifiedConnectionService...');
    final unifiedConnectionService = UnifiedConnectionService();
    unifiedConnectionService.setConnectionManager(connectionManager);
    try {
      await unifiedConnectionService
          .initialize()
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      AppConfig.verboseLog(
          '[ServiceLocator] Warning: UnifiedConnectionService initialization failed: $e');
    }
    serviceLocator.registerSingleton<UnifiedConnectionService>(
      unifiedConnectionService,
    );

    // Agent status polling. The session list is a stub until a Hermes session
    // source is wired (#1042).
    AppConfig.verboseLog('[ServiceLocator] Initializing AgentStatusService...');
    final localBrain = serviceLocator.get<LocalBrain>();
    final agentStatusService = AgentStatusService(
      connectionManager: connectionManager,
      db: localBrain,
    );
    serviceLocator.registerSingleton<AgentStatusService>(agentStatusService);

    // Agent Lifecycle Service - manages agent start/stop/restart operations
    AppConfig.verboseLog(
        '[ServiceLocator] Initializing AgentLifecycleService...');
    final agentLifecycleService = AgentLifecycleService(
      connectionManager: connectionManager,
    );
    serviceLocator
        .registerSingleton<AgentLifecycleService>(agentLifecycleService);

    // Subagent Registry Service - manages subagent lifecycle via API.
    // The admin endpoint was resolved once at startup before the
    // Connection Manager was constructed (above). When the resolver said
    // nothing answered anywhere the registry short-circuits instead of
    // firing the noisy "Error listing subagents: Connection refused" log
    // (#1580).
    AppConfig.verboseLog(
        '[ServiceLocator] Initializing SubagentRegistryService...');
    final subagentRegistryService = SubagentRegistryService(
      accessToken: authService.getAccessToken,
      apiBaseUrl: adminResolution.url,
      isAvailable: adminResolution.isReachable,
    );
    serviceLocator
        .registerSingleton<SubagentRegistryService>(subagentRegistryService);

    // Clipboard Service - Desktop clipboard operations and history
    AppConfig.verboseLog('[ServiceLocator] Initializing ClipboardService...');
    final clipboardService = ClipboardService();
    try {
      await clipboardService.initialize(localBrain);
    } catch (e) {
      AppConfig.verboseLog(
          '[ServiceLocator] Warning: ClipboardService initialization failed: $e');
    }
    serviceLocator.registerSingleton<ClipboardService>(clipboardService);

    // Admin services - require authentication and admin privileges
    final cloudAllowed = serviceLocator
        .get<SettingsPreferenceService>()
        .isCloudServicesEnabled;
    final adminService = AdminService(
      authService: authService,
      cloudAllowed: cloudAllowed,
    );
    serviceLocator.registerSingleton<AdminService>(adminService);

    final adminDataFlushService = AdminDataFlushService(
      authService: authService,
      cloudAllowed: cloudAllowed,
    );
    serviceLocator.registerSingleton<AdminDataFlushService>(
      adminDataFlushService,
    );

    // Self-service account deletion (gated by the Cloud services switch)
    serviceLocator.registerSingleton<AccountDeletionService>(
      AccountDeletionService(
        authService: authService,
        cloudAllowed: cloudAllowed,
      ),
    );

    // Admin center service - requires authentication
    final adminCenterService = AdminCenterService(
      authService: authService,
      cloudAllowed: cloudAllowed,
      isAvailable: adminResolution.isReachable,
    );
    serviceLocator.registerSingleton<AdminCenterService>(adminCenterService);

    // Read-only backup status for the Admin Center (#1122)
    serviceLocator.registerSingleton<BackupStatusService>(
      BackupStatusService(authService: authService, cloudAllowed: cloudAllowed),
    );

    // This-machine facts for the IT section (#1122): label, role, health.
    serviceLocator.registerSingleton<MachineInfoService>(
      MachineInfoService(
        routerRunning: () async => serviceLocator.isRegistered<RouterServer>()
            ? serviceLocator.get<RouterServer>().isRunning
            : null,
      ),
    );

    // Vision services - screen capture, camera input, and OCR
    AppConfig.verboseLog('[ServiceLocator] Initializing Vision services...');
    final mainVisionService = MainVisionService();
    serviceLocator
        .registerLazySingleton<MainVisionService>(() => mainVisionService);

    final regionCaptureService = RegionCaptureService();
    serviceLocator.registerLazySingleton<RegionCaptureService>(
        () => regionCaptureService);

    final cameraCaptureService = CameraCaptureService();
    serviceLocator.registerLazySingleton<CameraCaptureService>(
        () => cameraCaptureService);

    final ocrEngineService = OcrEngineService();
    serviceLocator
        .registerLazySingleton<OcrEngineService>(() => ocrEngineService);

    final presenceService = PresenceService(
      cameraCaptureService: cameraCaptureService,
    );
    serviceLocator
        .registerLazySingleton<PresenceService>(() => presenceService);

    // Desktop control services - window management
    AppConfig.verboseLog(
        '[ServiceLocator] Initializing Desktop Control services...');
    final windowManagerService = WindowManagerService();
    serviceLocator.registerLazySingleton<WindowManagerService>(
        () => windowManagerService);

    // Pop-out window manager - manages pop-out window state for Gateway sections
    AppConfig.verboseLog('[ServiceLocator] Initializing PopOutManager...');
    final popOutManager = PopOutManager();
    serviceLocator.registerSingleton<PopOutManager>(popOutManager);

    AppConfig.verboseLog(
        '[ServiceLocator] Authenticated services registered successfully');
    AppConfig.verboseLog(
        '[ServiceLocator] ===== REGISTERING AUTHENTICATED SERVICES END =====');
  } finally {
    _isRegisteringAuthenticatedServices = false;
  }
}

/// Initialize provider discovery and auto-configure discovered providers
Future<void> _initializeProviderDiscoveryAndAutoConfig(
  ProviderDiscoveryService discoveryService,
  ProviderConfigurationManager configManager,
) async {
  try {
    AppConfig.verboseLog(
        '[ServiceLocator] Starting provider discovery scan...');

    // Scan for available providers
    final discoveredProviders = await discoveryService.scanForProviders();
    AppConfig.verboseLog(
        '[ServiceLocator] Found ${discoveredProviders.length} providers');

    // Auto-configure discovered providers if not already configured
    for (final providerInfo in discoveredProviders) {
      final providerId = 'auto_${providerInfo.id}';

      // Skip if already configured
      if (configManager.isProviderConfigured(providerId)) {
        AppConfig.verboseLog(
            '[ServiceLocator] Provider ${providerInfo.name} already configured, skipping');
        continue;
      }

      AppConfig.verboseLog(
          '[ServiceLocator] Auto-configuring ${providerInfo.name}...');

      try {
        ProviderConfiguration? config;

        switch (providerInfo.type) {
          case ProviderType.hermes:
            config = HermesProviderConfiguration(
              providerId: providerId,
              baseUrl: providerInfo.url,
              timeout: const Duration(seconds: 60),
              enableStreaming: true,
              customSettings: {
                'auto_configured': true,
                'discovered_at': DateTime.now().toIso8601String(),
                'role': ProviderRole.agentRuntime.name,
                'type': providerInfo.type.name,
                'models': providerInfo.availableModels,
              },
            );

            // Auto-activate Hermes as the default runtime so the user
            // doesn't have to manually configure the wizard.  This is
            // the "just works" path: Hermes detected on localhost →
            // immediately selected as the active agent runtime.
            try {
              final settings = SettingsPreferenceService();
              await settings.setHermesEnabled(true);
              // Use the full URL (with port). ProviderInfo.baseUrl strips
              // the port and breaks chat against :8642.
              await settings.setHermesUrl(providerInfo.url);
              await settings.setActiveBackend(BackendType.hermes);
              AppConfig.verboseLog(
                  '[ServiceLocator] ✓ Auto-activated Hermes as default runtime');
            } catch (e) {
              AppConfig.verboseLog(
                  '[ServiceLocator] Could not auto-activate Hermes: $e');
            }
            break;

          case ProviderType.ollama:
            config = OllamaProviderConfiguration(
              providerId: providerId,
              baseUrl: providerInfo.baseUrl,
              port: providerInfo.port,
              timeout: const Duration(seconds: 60),
              enableStreaming: true,
              enableEmbeddings: true,
              customSettings: {
                'auto_configured': true,
                'discovered_at': DateTime.now().toIso8601String(),
                'role': ProviderRole.supportModelProvider.name,
                'type': providerInfo.type.name,
                'version': providerInfo.version,
                'models': providerInfo.availableModels,
              },
            );
            break;

          case ProviderType.lmStudio:
            config = LMStudioProviderConfiguration(
              providerId: providerId,
              baseUrl: providerInfo.baseUrl,
              port: providerInfo.port,
              timeout: const Duration(seconds: 120),
              enableStreaming: true,
              customSettings: {
                'auto_configured': true,
                'discovered_at': DateTime.now().toIso8601String(),
                'role': ProviderRole.supportModelProvider.name,
                'type': providerInfo.type.name,
                'models': providerInfo.availableModels,
              },
            );
            break;

          case ProviderType.openAICompatible:
            config = OpenAICompatibleProviderConfiguration(
              providerId: providerId,
              baseUrl: providerInfo.baseUrl,
              port: providerInfo.port,
              timeout: const Duration(seconds: 90),
              requiresAuth: false,
              enableStreaming: true,
              customSettings: {
                'auto_configured': true,
                'discovered_at': DateTime.now().toIso8601String(),
                'role': ProviderRole.supportModelProvider.name,
                'type': providerInfo.type.name,
                'models': providerInfo.availableModels,
              },
            );
            break;

          case ProviderType.custom:
            // Skip custom providers for auto-configuration
            AppConfig.verboseLog(
                '[ServiceLocator] Skipping custom provider ${providerInfo.name}');
            continue;
        }

        await configManager.setConfiguration(config);
        AppConfig.verboseLog(
            '[ServiceLocator] ✓ Auto-configured ${providerInfo.name} as $providerId');

        // Support model providers are intentionally not selected as the main
        // runtime. The setup wizard or explicit settings choose the runtime.
      } catch (e) {
        AppConfig.verboseLog(
            '[ServiceLocator] Failed to auto-configure ${providerInfo.name}: $e');
      }
    }

    AppConfig.verboseLog(
        '[ServiceLocator] Provider discovery completed (periodic scan disabled)');
  } catch (e) {
    AppConfig.verboseLog(
        '[ServiceLocator] Error during provider discovery initialization: $e');
  }
}

/// Legacy function for backward compatibility.
/// Now delegates to setupCoreServices() to maintain existing code.
Future<void> setupServiceLocator() async {
  await setupCoreServices();
}


/// The Hermes installer for the setup wizard. Null on web and mobile, and when
/// the bundled version manifest cannot be read, so the wizard then shows no
/// install step instead of one that cannot work.
Future<HermesInstaller?> _createHermesInstaller() async {
  final platform = createHermesInstallPlatform();
  if (!platform.isSupported) {
    return null;
  }
  try {
    return HermesInstaller(platform: platform, pin: await HermesPin.load());
  } catch (error) {
    debugPrint('[Locator] Hermes installer unavailable: $error');
    return null;
  }
}

/// Reads the saved endpoint settings into [UserEndpointHosts] so the egress
/// guard allows the gateway, Hermes and provider URLs the user configured.
/// Reads settings only; best effort, never throws.
Future<void> _refreshUserEndpointHosts() async {
  try {
    final urls = <String?>[AppConfig.gatewayUrl];
    if (serviceLocator.isRegistered<SettingsPreferenceService>()) {
      final settings = serviceLocator.get<SettingsPreferenceService>();
      urls
        ..add(await settings.getGatewayUrl())
        ..add(await settings.getHermesUrl());
    }
    if (serviceLocator.isRegistered<ProviderConfigurationManager>()) {
      final providers = await serviceLocator
          .get<ProviderConfigurationManager>()
          .getAllProviders();
      for (final provider in providers) {
        if (provider is ProviderConfiguration) urls.add(provider.baseUrl);
      }
    }
    UserEndpointHosts.instance.replacePersisted(urls);
  } catch (e) {
    debugPrint('[ServiceLocator] user endpoint hosts not refreshed: $e');
  }
}

/// Answers the agent's consent questions from the app's own stores.
///
/// The plugin asks over the loopback bridge with the bridge token; it no longer
/// reads a file the agent could write itself (#1532). Desktop/screen and
/// self-improvement keep their existing stores; the irreversible action
/// categories live in the app support directory and are off unless the person
/// turned them on (#1533). Anything unknown is false.
Future<bool> Function(String key) _agentConsentResolver() {
  final screen = FileGuiConsentStateStore();
  final selfImprovement = FileSelfImprovementConsentStore();
  final actions = FileAgentActionConsentStore(
    supportDir: () async =>
        (await getApplicationSupportDirectory()).path,
  );
  return (String key) async {
    try {
      switch (key) {
        case 'screen_control':
          return await screen.readAllowed();
        case 'self_improvement':
          return await selfImprovement.readAllowed();
        case AgentActionConsent.emailSendKey:
        case AgentActionConsent.paymentKey:
        case AgentActionConsent.deleteKey:
          return (await actions.read()).allows(key);
        default:
          return false;
      }
    } catch (_) {
      return false;
    }
  };
}
