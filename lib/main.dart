import 'dart:async';
import 'dart:io' show exit;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:pistisai/services/voice/voice_conversation_service.dart';
import 'package:pistisai/services/voice/local_voice_input_service.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:pistisai/services/settings_preference_service.dart';

import 'package:pistisai/bootstrap/bootstrapper.dart';
import 'package:pistisai/brand/brand.dart';
import 'package:pistisai/brand/brand_localizations.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/config/app_config.dart';
import 'package:pistisai/config/router.dart';
import 'package:pistisai/config/theme.dart';

import 'package:pistisai/di/locator.dart' as di;
import 'package:pistisai/services/app_initialization_service.dart';
import 'package:pistisai/auth/auth_provider.dart';
import 'package:pistisai/auth/providers/cloudflare_access_auth_provider.dart';
import 'package:pistisai/services/window_manager_service.dart';
import 'package:pistisai/services/auth_service.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/desktop_client_detection_service.dart';
import 'package:pistisai/services/enhanced_user_tier_service.dart';
import 'package:pistisai/services/provider_configuration_manager.dart';
import 'package:pistisai/services/provider_discovery_service.dart';
import 'package:pistisai/services/streaming_chat_service.dart';
import 'package:pistisai/services/web_download_prompt_service.dart'
    if (dart.library.io) 'package:pistisai/services/web_download_prompt_service_stub.dart';
import 'package:pistisai/services/approval_gate_service.dart';
import 'package:pistisai/widgets/approval/approval_request_panel.dart';
import 'package:pistisai/services/auto_update_service.dart';
import 'package:pistisai/services/log_buffer_service.dart';
import 'package:pistisai/services/logging/logging_manager.dart';
import 'package:pistisai/services/theme_provider.dart';
import 'package:pistisai/services/locale_provider.dart';
import 'package:pistisai/services/platform_detection_service.dart';
import 'package:camera_desktop/camera_desktop.dart'
    if (dart.library.html) 'camera_web_noop.dart';
import 'package:pistisai/services/url_scheme_registration_service.dart'
    if (dart.library.html) 'package:pistisai/services/url_scheme_registration_service_stub.dart';
import 'web_plugins_stub.dart'
    if (dart.library.html) 'package:flutter_web_plugins/url_strategy.dart';
import 'package:pistisai/widgets/tray_initializer.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'package:pistisai/widgets/window_listener_widget.dart'
    if (dart.library.html) 'package:pistisai/widgets/window_listener_widget_stub.dart';
import 'package:pistisai/config/navigator_key.dart';
import 'package:pistisai/utils/single_instance.dart';
import 'package:pistisai/utils/platform_helper.dart';
import 'package:pistisai/services/onboarding/mobile_connection_service.dart';
import 'package:pistisai/services/desktop_control/computer_use_linux_wayland.dart';
import 'package:pistisai/services/admin_center_service.dart';
import 'package:pistisai/services/admin_data_flush_service.dart';
import 'package:pistisai/services/agent_lifecycle_service.dart';
import 'package:pistisai/services/platform_adapter.dart';
import 'package:pistisai/services/setup_status_service.dart';
import 'package:pistisai/services/unified_connection_service.dart';
import 'package:pistisai/utils/platform_file_utils.dart'
    if (dart.library.html) 'package:pistisai/utils/platform_file_utils_web.dart';

// navigatorKey is now imported from config/navigator_key.dart

/// Resolve the OAuth callback URL from process arguments, if present.
///
/// Returns the first argument that uses the brand's callback scheme
/// (`<url_scheme>://` or `<app_id>://`). Returns `null` when none of the
/// arguments are a callback URL — including when conventional engine/flutter
/// flags such as `--enable-logging` or `--verbose` are passed. This prevents
/// non-callback arguments from ever triggering the early `return` in [main]
/// that would skip `runApp` and leave the window black.
String? resolveCallbackUrl(List<String> args) {
  for (final a in args) {
    if (Brand.current.isCallbackUrl(a)) {
      return a;
    }
  }
  return null;
}

void main([List<String> args = const []]) async {
  // Flutter requires WidgetsFlutterBinding to be initialized first
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.loadVersionInfo();
  // Linux (#616): keep the AT-SPI semantics tree published for computer-use
  // clients even when no screen reader has registered on the accessibility bus
  // (common on KDE Plasma Wayland).
  if (PlatformHelper.isLinux) {
    ComputerUseLinuxWayland.ensureAtSpiSemantics();
  }
  // Start reading the crash-reporting preference now so it loads in parallel
  // with the rest of startup; it is awaited only where Sentry is decided.
  final Future<bool> crashReportingAllowedFuture = _crashReportingAllowed();
  Brand.assertCompileDefineMatches();

  // Ensure only one instance runs at a time (desktop hub only).
  // Android/iOS must not bind the desktop lock port or they will exit.
  // A sign-in callback (`pistisai://callback?...`) usually starts a second
  // instance, because sign-in begins in the running app: forward the URL to
  // that instance over the lock's loopback socket before exiting (#852).
  if (PlatformHelper.isDesktop) {
    final isFirst = await SingleInstance.acquireLock(
      onForwardedUrl: (url) => unawaited(_handleForwardedCallback(url)),
      accept: Brand.current.isCallbackUrl,
    );
    if (!isFirst) {
      final forwarded = await forwardCallbackToRunningInstance(
        args,
        SingleInstance.forwardToRunningInstance,
      );
      debugPrint(
          '[Main] Another instance is already running (callback forwarded: $forwarded). Exiting.');
      exit(0);
    }
  }

  // Register the desktop camera backend (Linux/macOS/Windows) for the
  // `camera` plugin. The official plugin has no Linux impl; camera_desktop
  // provides one via camera_platform_interface. No-op on web (stub).
  if (PlatformHelper.isDesktop) {
    CameraDesktopPlugin.registerWith();
  }

  // Immediate logging to verify Dart entry point is reached
  // Build trigger: force new release tag
  debugPrint('----- DART MAIN START ----- v1.0.0');

  // Mirror the web log-buffer wrapper for desktop: forward every
  // `debugPrint` into the rotating file via LoggingManager (#1421). The
  // wrapper is dormant until the locator finishes initialising the manager,
  // so early-startup prints are captured once the sink is live. No-op on web
  // and on mobile where the rotating service never initialises.
  _initializeDesktopDebugPrintSink();

  // Handle command-line arguments (OAuth callback URLs).
  // Only bail out early when an actual callback URL is present; ignore
  // conventional engine/flutter flags (--enable-logging, --verbose, etc.)
  // so they cannot prevent the UI from ever starting.
  // Remove the callback file older builds wrote to the temp folder.
  if (!kIsWeb) {
    await PlatformFileUtils.deleteStaleCallbackFile();
  }
  final callbackUrl = resolveCallbackUrl(args);
  if (callbackUrl != null) {
    // Never print the arguments: the callback URL carries a bearer JWT.
    await _handleCommandLineArgs(args);
    // Continue into normal startup: `_handleCommandLineArgs` persisted the
    // Access JWT, and `AuthProvider.initialize()` reads it back on boot.
  }

  // Flutter requires WidgetsFlutterBinding to be initialized first
  // Moved inside runZonedGuarded in _runAppCommon to avoid Zone mismatch
  // WidgetsFlutterBinding.ensureInitialized();

  // Initialize Sentry IMMEDIATELY after Flutter binding (before all other services)
  debugPrint('[Main] Initializing Sentry...');

  // Sentry DSN is empty by default; set via --dart-define=SENTRY_DSN=...
  // Sentry starts only when the user has turned crash reporting on: its
  // native collectors (sessions, native crashes, app hangs, watchdog
  // terminations) do not go through beforeSend, so the only way to keep
  // them silent is not to initialise the SDK. The binding is already
  // initialised above, so the preference can be read here.
  if (AppConfig.sentryDsn.isNotEmpty && await crashReportingAllowedFuture) {
    await _runAppWithSentry();
  } else {
    debugPrint('[Main] Sentry not started (no DSN or crash reporting off)');
    unawaited(_registerWindowsUrlScheme());
    _initializeClientLogBuffer();
    _runAppCommon();
  }
}

Future<void> _registerWindowsUrlScheme() async {
  try {
    final registered = await UrlSchemeRegistrationService.registerUrlScheme();
    debugPrint('[Main] Windows URL scheme registration result: $registered');
  } catch (e) {
    debugPrint('[Main] Windows URL scheme registration failed: $e');
  }
}

/// Whether the user allowed crash reports. Read at startup and on each event
/// (cached by SharedPreferences) so turning the setting off takes effect at once.
Future<bool> _crashReportingAllowed() async {
  try {
    return await SettingsPreferenceService().isTelemetryUploadAllowed();
  } catch (_) {
    // If the setting cannot be read, send nothing.
    return false;
  }
}

/// Run the app with Sentry error tracking enabled.
/// Sentry DSN is configured via --dart-define=SENTRY_DSN=... at build time.
Future<void> _runAppWithSentry() async {
  debugPrint('[Main] Running app with Sentry');
  _initializeClientLogBuffer();
  await SentryFlutter.init(
    (options) {
      options.dsn = AppConfig.sentryDsn;
      options.environment = AppConfig.sentryEnvironment;
      // Capture full stack traces for all errors, not just catch-block exceptions.
      options.attachStacktrace = true;
      // No performance traces: they carry request URLs and timings off the
      // user's network and are not needed for crash diagnosis.
      options.tracesSampleRate = 0.0;
      // Never attach IP address, user or request bodies.
      options.sendDefaultPii = false;
      // Breadcrumbs can hold chat text, file paths and URLs.
      options.maxBreadcrumbs = 0;
      // Sentry only runs once the user has opted in (see main()). Usage
      // telemetry beyond crash reports stays off even then: release-health
      // sessions, SDK client reports and automatic performance tracing.
      // Native crash, app-hang and watchdog reports stay on for users who
      // opted in.
      options.enableAutoSessionTracking = false;
      options.sendClientReports = false;
      options.enableAutoPerformanceTracing = false;
      // If the user turns crash reporting off during a session, Dart events
      // stop at once; native collectors stop at the next launch.
      options.beforeSend =
          (event, hint) async => await _crashReportingAllowed() ? event : null;
    },
    // Start the app inside Sentry's error-tracking zone once the SDK is live.
    appRunner: _runAppCommon,
  );
}

void _runAppCommon() {
  Future<AppBootstrapData> loadApp() async {
    // Run the main bootstrap process
    try {
      debugPrint('[Main] Bootstrapper loading...');
      final bootstrapper = AppBootstrapper();
      final result = await bootstrapper.load();
      debugPrint('[Main] Bootstrapper loaded');
      return result;
    } catch (e, stack) {
      debugPrint('Bootstrap failed: $e');
      try {
        await Sentry.captureException(e, stackTrace: stack);
      } catch (_) {} // Ignore Sentry errors here
      // Return minimal bootstrap data to allow app to load error screen or retry
      return AppBootstrapData(isWeb: kIsWeb, supportsNativeShell: !kIsWeb);
    }
  }

  final appLoadFuture = loadApp();

  if (kIsWeb) {
    usePathUrlStrategy();
  }

  debugPrint('[Main] Starting runApp...');
  runApp(
    SentryWidget(
      child: PistisaiApp(bootstrapFuture: appLoadFuture),
    ),
  );
  debugPrint('[Main] runApp completed');
}

void _initializeClientLogBuffer() {
  if (!kIsWeb) {
    return;
  }

  // Logs are uploaded only while the user allows crash reports; consent is
  // checked again before each upload.
  LogBufferService.instance.uploadAllowed = _crashReportingAllowed;
  final originalDebugPrint = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null) {
      LogBufferService.instance.add(message);
    }
    originalDebugPrint(message, wrapWidth: wrapWidth);
  };
}

/// Installs the desktop `debugPrint` sink that forwards every line into the
/// rotating log file via [LoggingManager]. Mirrors [_initializeClientLogBuffer]
/// (which does the same for the web log-buffer).
///
/// The wrapper is dormant on web and on platforms where the rotating service
/// is not initialised (Android/iOS), so `debugPrint` continues to behave as
/// before. On desktop it activates as soon as the service locator finishes
/// initialising the manager during bootstrap.
void _initializeDesktopDebugPrintSink() {
  if (kIsWeb) {
    return;
  }

  final originalDebugPrint = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    originalDebugPrint(message, wrapWidth: wrapWidth);
    if (message == null) {
      return;
    }
    final manager = LoggingManager();
    if (!manager.isFileLoggingActive) {
      // Pre-bootstrap on desktop, or any time on Android/iOS: skip the
      // file branch and keep the original stdout behaviour.
      return;
    }
    // Best-effort, fire-and-forget: the rotating service flushes after every
    // write and swallows its own I/O errors, so a slow disk never blocks the
    // caller. Never await, never throw.
    unawaited(manager.log('INFO', message));
  };
}

/// Main application widget with comprehensive loading screen
class PistisaiApp extends StatefulWidget {
  final Future<AppBootstrapData>? bootstrapFuture;

  const PistisaiApp({super.key, this.bootstrapFuture});

  @override
  State<PistisaiApp> createState() => _PistisaiAppState();
}

class _PistisaiAppState extends State<PistisaiApp> {
  bool _authListenerAttached = false;
  AuthService? _attachedAuthService;

  @override
  void dispose() {
    if (_authListenerAttached && _attachedAuthService != null) {
      _attachedAuthService!.removeListener(_onAuthStateChanged);
    }
    super.dispose();
  }

  void _onAuthStateChanged() {
    // Rebuild when auth state changes so authenticated services can be provided
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    debugPrint('[App] build() called with FutureBuilder');

    if (widget.bootstrapFuture == null &&
        !di.serviceLocator.isRegistered<AuthService>()) {
      return MaterialApp(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.system,
        home: Scaffold(
          body: Center(child: Text(Brand.current.productName)),
        ),
      );
    }

    return FutureBuilder<AppBootstrapData>(
      future: widget.bootstrapFuture ??
          Future.value(
              AppBootstrapData(isWeb: kIsWeb, supportsNativeShell: !kIsWeb)),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting ||
            !snapshot.hasData) {
          debugPrint('[App] Bootstrap loading, showing loading screen');
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.system,
            home: Scaffold(
              backgroundColor: AppTheme.colorsOf(context).backgroundCard,
              body: Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(
                      AppTheme.colorsOf(context).info),
                ),
              ),
            ),
          );
        }

        if (snapshot.hasError) {
          debugPrint('[App] Bootstrap error: ${snapshot.error}');
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline,
                        size: 64, color: AppTheme.colorsOf(context).danger),
                    const SizedBox(height: 16),
                    Text(AppLocalizations.of(context).commonInitializationError),
                    const SizedBox(height: 8),
                    Text(AppLocalizations.of(context).commonErrorMessage(snapshot.error.toString())),
                  ],
                ),
              ),
            ),
          );
        }

        final bootstrap = snapshot.data!;
        debugPrint('[App] Bootstrap loaded, building app');
        return _buildAppWithBootstrap(bootstrap);
      },
    );
  }

  Widget _buildAppWithBootstrap(AppBootstrapData bootstrap) {
    _ensureAuthListener();

    // Build providers list - authenticated services will be added when registered
    // This rebuilds when auth state changes
    try {
      debugPrint('[App] Creating TrayInitializer...');
      final trayInitializer = TrayInitializer(
        navigatorKey: navigatorKey,
        child: const _AppRouterHost(),
      );
      debugPrint('[App] TrayInitializer created');

      debugPrint('[App] Building MultiProvider...');

      // Add providers one by one with debug
      final providersList = <SingleChildWidget>[];

      debugPrint('[App] Adding AuthService...');
      if (di.serviceLocator.isRegistered<AuthService>()) {
        providersList.add(ChangeNotifierProvider<AuthService>.value(
          value: di.serviceLocator.get<AuthService>(),
        ));
        debugPrint('[App] AuthService added');
      } else {
        debugPrint('[App] AuthService NOT registered!');
      }

      // Add other core services needed by HomeScreen
      _addProviderIfAvailable<StreamingChatService>(
          providersList, 'StreamingChatService');
      _addProviderIfAvailable<AppInitializationService>(
          providersList, 'AppInitializationService');
      _addProviderIfAvailable<ThemeProvider>(providersList, 'ThemeProvider');
      _addProviderIfAvailable<LocaleProvider>(providersList, 'LocaleProvider');
      _addValueProviderIfAvailable<ProviderDiscoveryService>(
          providersList, 'ProviderDiscoveryService');
      _addValueProviderIfAvailable<ProviderConfigurationManager>(
          providersList, 'ProviderConfigurationManager');
      _addProviderIfAvailable<DesktopClientDetectionService>(
          providersList, 'DesktopClientDetectionService');
      _addProviderIfAvailable<WebDownloadPromptService>(
          providersList, 'WebDownloadPromptService');
      _addProviderIfAvailable<EnhancedUserTierService>(
          providersList, 'EnhancedUserTierService');
      _addProviderIfAvailable<ConnectionManagerService>(
          providersList, 'ConnectionManagerService');
      _addProviderIfAvailable<VoiceConversationService>(
          providersList, 'VoiceConversationService');
      _addProviderIfAvailable<LocalVoiceInputService>(
          providersList, 'LocalVoiceInputService');
      _addChangeNotifierProviderIfAvailable<AutoUpdateService>(
          providersList, 'AutoUpdateService');
      _addProviderIfAvailable<PlatformDetectionService>(
          providersList, 'PlatformDetectionService');

      // Add Setup Wizard Service
      _addProviderIfAvailable<SetupWizardService>(
          providersList, 'SetupWizardService');
      _addProviderIfAvailable<MobileConnectionService>(
          providersList, 'MobileConnectionService');
      _addProviderIfAvailable<ApprovalGateService>(
          providersList, 'ApprovalGateService');

      // Read from Provider by settings, admin and dashboard screens
      // (connection settings/status, daemon, callback, admin management and
      // data flush, agent detail). Without them those screens throw
      // ProviderNotFoundException on open.
      _addProviderIfAvailable<SetupStatusService>(
          providersList, 'SetupStatusService');
      _addProviderIfAvailable<UnifiedConnectionService>(
          providersList, 'UnifiedConnectionService');
      _addProviderIfAvailable<AgentLifecycleService>(
          providersList, 'AgentLifecycleService');
      _addProviderIfAvailable<AdminCenterService>(
          providersList, 'AdminCenterService');
      _addProviderIfAvailable<AdminDataFlushService>(
          providersList, 'AdminDataFlushService');
      _addValueProviderIfAvailable<PlatformAdapter>(
          providersList, 'PlatformAdapter');

      debugPrint(
          '[App] Returning MultiProvider with ${providersList.length} providers');
      return MultiProvider(
        providers: providersList,
        child: trayInitializer,
      );
    } catch (e, stack) {
      debugPrint('[App] Error building providers: $e');
      debugPrint('[App] Stack: $stack');
      Sentry.captureException(e, stackTrace: stack);
      // Return error screen instead of crashing
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline,
                    size: 64, color: AppTheme.colorsOf(context).danger),
                const SizedBox(height: 16),
                Text(AppLocalizations.of(context).commonInitializationError),
                const SizedBox(height: 8),
                Text(AppLocalizations.of(context).commonErrorMessage(e.toString())),
              ],
            ),
          ),
        ),
      );
    }
  }

  void _ensureAuthListener() {
    if (_authListenerAttached) {
      return;
    }
    if (!di.serviceLocator.isRegistered<AuthService>()) {
      debugPrint(
          '[App] AuthService not registered yet - deferring listener attachment');
      return;
    }
    final authService = di.serviceLocator.get<AuthService>();
    authService.addListener(_onAuthStateChanged);
    _attachedAuthService = authService;
    _authListenerAttached = true;

    // Listen for authenticated services to load and trigger rebuild
    authService.areAuthenticatedServicesLoaded.addListener(() {
      if (authService.areAuthenticatedServicesLoaded.value && mounted) {
        debugPrint(
            '[App] Authenticated services became loaded, triggering rebuild...');
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() {
              debugPrint(
                  '[App] Provider tree rebuilt with authenticated services');
            });
          }
        });
      }
    });

    // If authenticated services are already loaded, trigger a rebuild now
    if (authService.areAuthenticatedServicesLoaded.value) {
      debugPrint(
          '[App] Authenticated services already loaded, triggering rebuild...');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            debugPrint(
                '[App] Provider tree rebuilt with authenticated services');
          });
        }
      });
    }
  }

  void _addProviderIfAvailable<T extends ChangeNotifier>(
      List<SingleChildWidget> providers, String name) {
    try {
      if (di.serviceLocator.isRegistered<T>()) {
        final service = di.serviceLocator.get<T>();
        providers.add(ChangeNotifierProvider<T>.value(value: service));
        debugPrint('[App] $name added');
      } else {
        debugPrint('[App] $name not registered, skipping');
      }
    } catch (e) {
      debugPrint('[App] Error adding $name: $e');
    }
  }

  void _addValueProviderIfAvailable<T extends Object>(
      List<SingleChildWidget> providers, String name) {
    try {
      if (di.serviceLocator.isRegistered<T>()) {
        final service = di.serviceLocator.get<T>();
        providers.add(Provider<T>.value(value: service));
        debugPrint('[App] $name added');
      } else {
        debugPrint('[App] $name not registered, skipping');
      }
    } catch (e) {
      debugPrint('[App] Error adding $name: $e');
    }
  }

  void _addChangeNotifierProviderIfAvailable<T extends ChangeNotifier>(
      List<SingleChildWidget> providers, String name) {
    try {
      if (di.serviceLocator.isRegistered<T>()) {
        final service = di.serviceLocator.get<T>();
        providers.add(ChangeNotifierProvider<T>.value(value: service));
        debugPrint('[App] $name added');
      } else {
        debugPrint('[App] $name not registered, skipping');
      }
    } catch (e) {
      debugPrint('[App] Error adding $name: $e');
    }
  }
}

/// In a second instance, send the callback URL among [args] (if any) to the
/// running instance with [send]. Returns true when a URL was sent; false when
/// there is none or sending failed. The URL is never logged.
Future<bool> forwardCallbackToRunningInstance(
  List<String> args,
  Future<bool> Function(String url) send,
) async {
  final url = resolveCallbackUrl(args);
  if (url == null) {
    return false;
  }
  return send(url);
}

/// Handles a callback URL forwarded by a second instance: completes sign-in
/// through the auth provider, brings the window to the front and shows an
/// error when the callback is rejected.
Future<void> _handleForwardedCallback(String url) async {
  // The forward normally arrives long after startup; wait briefly if not.
  for (var i = 0;
      i < 60 && !di.serviceLocator.isRegistered<AuthService>();
      i++) {
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  if (!di.serviceLocator.isRegistered<AuthService>()) {
    debugPrint('[Main] Forwarded callback ignored: auth not ready');
    return;
  }
  final ok = await di.serviceLocator
      .get<AuthService>()
      .handleCallback(callbackUrl: url);
  debugPrint('[Main] Forwarded callback handled: $ok');
  unawaited(WindowManagerService().showWindow());
  if (ok) {
    return;
  }
  AccessCallbackOutcome? outcome;
  if (di.serviceLocator.isRegistered<AuthProvider>()) {
    final provider = di.serviceLocator.get<AuthProvider>();
    if (provider is CloudflareAccessAuthProvider) {
      outcome = provider.lastCallbackOutcome;
    }
  }
  final context = navigatorKey.currentContext;
  if (context == null || !context.mounted) {
    return;
  }
  final l10n = AppLocalizations.of(context);
  final message = outcome == AccessCallbackOutcome.differentAccount
      ? l10n.authCallbackDifferentAccount
      : l10n.authCallbackRejected;
  ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(SnackBar(content: Text(message)));
}

/// Handles a desktop deep-link callback passed as a command-line argument.
///
/// The callback arrives on a cold start (no running instance held the
/// single-instance lock). Persist the Access JWT here, after the checks in
/// [CloudflareAccessAuthProvider.processCallback], and let startup continue,
/// so `AuthProvider.initialize()` restores the session (#852). Returns true
/// when a token was stored. The arguments are never logged.
Future<bool> _handleCommandLineArgs(List<String> args) async {
  final callbackUrl = resolveCallbackUrl(args);

  if (callbackUrl == null) {
    return false;
  }

  // Never write the raw callback URL (it contains the JWT) to a temp file.
  debugPrint('[Main] Found OAuth callback URL');
  final stored =
      await CloudflareAccessAuthProvider.persistTokenFromCallback(callbackUrl);
  debugPrint('[Main] Callback token persisted: $stored');
  return stored;
}

class _AppRouterHost extends StatefulWidget {
  const _AppRouterHost();

  @override
  State<_AppRouterHost> createState() => _AppRouterHostState();
}

class _AppRouterHostState extends State<_AppRouterHost> {
  GoRouter? _router;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _initialized) return;
      _initialized = true;
      _initializeRouterWhenReady();
    });
  }

  void _initializeRouterWhenReady() async {
    final authService = context.read<AuthService>();

    // Skip waiting for bootstrap - initialize router immediately
    debugPrint('[Router] Initializing without waiting for bootstrap');

    if (!mounted) return;
    _initializeRouter(authService);
  }

  @override
  Widget build(BuildContext context) {
    final router = _router;
    if (router == null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.system,
        home: Scaffold(
          backgroundColor: AppTheme.colorsOf(context).backgroundCard,
          body: Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(
                  AppTheme.colorsOf(context).info),
            ),
          ),
        ),
      );
    }

    ThemeProvider? themeProvider;
    try {
      themeProvider = context.watch<ThemeProvider>();
    } catch (_) {
      // ThemeProvider may not be registered yet; handled by fallback below
    }

    LocaleProvider? localeProvider;
    try {
      localeProvider = context.watch<LocaleProvider>();
    } catch (_) {
      // LocaleProvider may not be registered yet; handled by fallback below
    }

    final brandLocale = Brand.current.materialLocale;
    Widget routerBuilder(BuildContext context, Widget? child) {
      if (child == null) {
        return const Scaffold(
          body: Center(
            child: Text('Loading...', style: TextStyle(fontSize: 18)),
          ),
        );
      }
      final mediaQuery = MediaQuery.of(context);
      // ApprovalGateHost must wrap all routes (not only AppNavigationShell) so
      // prompts appear on /settings/device-mesh and /admin-center as well.
      return ApprovalGateHost(
        child: MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: TextScaler.linear(
              mediaQuery.textScaler.scale(1.0).clamp(0.8, 1.2),
            ),
          ),
          child: child,
        ),
      );
    }

    // Unlocked brands honour the user's `LocaleProvider` choice when one is
    // set; otherwise the platform picks the locale, which is what the app
    // did before the brand layer existed. A locked brand still pins its own
    // locale and includes French and English so Material widgets can load.
    final MaterialApp app = brandLocale == null
        ? MaterialApp.router(
            title: AppConfig.appName,
            locale: localeProvider?.locale,
            localizationsDelegates: brandLocalizationsDelegates,
            supportedLocales: kSupportedAppLocales,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeProvider?.themeMode ?? ThemeMode.system,
            routerConfig: router,
            builder: routerBuilder,
          )
        : MaterialApp.router(
            title: AppConfig.appName,
            locale: brandLocale,
            localizationsDelegates: brandLocalizationsDelegates,
            supportedLocales: lockedBrandLocales(Brand.current),
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeProvider?.themeMode ?? ThemeMode.system,
            routerConfig: router,
            builder: routerBuilder,
          );
    return WindowListenerWidget(child: app);
  }

  void _initializeRouter(AuthService authService) {
    try {
      final setupWizardService = di.serviceLocator.get<SetupWizardService>();
      if (!di.serviceLocator.isRegistered<MobileConnectionService>()) {
        debugPrint(
          '[Router] MobileConnectionService missing — registering fallback',
        );
        di.serviceLocator.registerSingleton<MobileConnectionService>(
          MobileConnectionService(),
        );
      }
      final mobileConnectionService =
          di.serviceLocator.get<MobileConnectionService>();
      setState(() {
        _router = AppRouter.createRouter(
          navigatorKey: navigatorKey,
          authService: authService,
          setupWizardService: setupWizardService,
          mobileConnectionService: mobileConnectionService,
        );
      });
    } catch (e, st) {
      debugPrint('[Router] Failed to initialize router: $e');
      debugPrint('[Router] $st');
    }
  }
}
// Deployment trigger 1770824833
