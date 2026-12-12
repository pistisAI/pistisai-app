import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pistisai/brand/brand.dart';
import 'package:pistisai/services/admin/admin_endpoint_resolver.dart';
import 'package:pistisai/services/settings_preference_service.dart';

/// Application configuration constants
class AppConfig {
  // App Information. The visible name comes from the baked brand.
  static String get appName => Brand.current.productName;
  static String _appVersion = 'unknown';
  static String _appBuildNumber = '0';
  static String _appGitCommit = 'unknown';
  static String _appBuildDate = 'unknown';

  /// True once [loadVersionInfo] has read `assets/version.json` from the
  /// bundled asset. UIs surface this to render a "version unavailable
  /// (asset missing)" hint instead of pretending the version is `unknown`.
  static bool versionAssetAvailable = false;

  /// Version injected from assets/version.json at startup by [loadVersionInfo].
  static String get appVersion => _appVersion;
  static String get appBuildNumber => _appBuildNumber;

  /// Short git commit the build was produced from (already a 7-char hash in
  /// the asset). Defaults to `unknown` so a missing asset is visible.
  static String get appGitCommit => _appGitCommit;

  /// Build timestamp from `version.json`. ISO-8601 UTC, e.g. `2026-12-05T02:04:09Z`.
  static String get appBuildDate => _appBuildDate;

  /// Human-readable build identity (e.g. `1.6.44 (764)`) used in the
  /// window title so a screenshot is self-identifying. When the asset is
  /// unavailable, returns the same explanatory text used by the About
  /// screen so neither surface can lie about identity.
  static String get appBuildIdentifier => versionAssetAvailable
      ? '$_appVersion ($_appBuildNumber)'
      : 'version unavailable (asset missing)';

  /// Reads the real baked version so UI and download URLs never show a
  /// hard-coded placeholder that stopped matching the shipped build.
  static Future<void> loadVersionInfo() async {
    try {
      final raw = await rootBundle.loadString('assets/version.json');
      final data = jsonDecode(raw) as Map<String, dynamic>;
      _appVersion = data['version'] as String? ?? 'unknown';
      _appBuildNumber = data['build_number'] as String? ?? '0';
      _appGitCommit = data['git_commit'] as String? ?? 'unknown';
      _appBuildDate = data['build_date'] as String? ?? 'unknown';
      versionAssetAvailable = true;
    } catch (_) {
      versionAssetAvailable = false;
      // Leave the safe defaults; never fabricate a version number.
    }
  }
  static const String appDescription =
      'Local-first agent companion. Offline until you choose to connect.';

  // Public site, repository, and every backend host follow the baked brand.
  static String get homepageUrl => Brand.current.websiteUrl;
  static String get appUrl => Brand.current.appUrl;
  static String get adminCenterUrl => Brand.current.adminCenterUrl;
  static String get githubUrl => Brand.current.repositoryUrl;
  static String get githubReleasesUrl => Brand.current.releasesUrl;

  // Configured Authentication Provider
  static const AuthProviderType authProvider =
      AuthProviderType.cloudflareAccess;

  /// Cloudflare Access team host, without a scheme. Comes from the baked
  /// brand; `--dart-define=CF_ACCESS_TEAM_DOMAIN=...` overrides it.
  static String get cloudflareAccessTeamDomain {
    const define = String.fromEnvironment('CF_ACCESS_TEAM_DOMAIN');
    return define.isNotEmpty ? define : Brand.current.accessTeamDomain;
  }

  /// Cloudflare Access application audience. Comes from the baked brand;
  /// `--dart-define=CF_ACCESS_AUD=...` overrides it.
  static String get cloudflareAccessAud {
    const define = String.fromEnvironment('CF_ACCESS_AUD');
    return define.isNotEmpty ? define : Brand.current.accessAud;
  }

  // Sentry Configuration
  // Override at compile time: flutter build --dart-define=SENTRY_DSN=your_dsn
  static const String sentryDsn = String.fromEnvironment(
    'SENTRY_DSN',
    defaultValue: '',
  );
  static const String sentryEnvironment = String.fromEnvironment(
    'SENTRY_ENVIRONMENT',
    defaultValue: kReleaseMode ? 'production' : 'development',
  );

  // Development mode settings
  static const bool enableDevMode = false; // Set to false for production
  static String get devModeUser => 'dev@${Brand.current.websiteDomain}';

  // Testing mode settings
  static const bool forceSetupWizard =
      false; // Set to true only for testing new setup flow
  // Gateway Connection Options
  static const bool skipDeviceIdentity =
      false; // Use paired-device auth, reject token-only
  // API Configuration
  static String get apiBaseUrl => Brand.current.apiBaseUrl;
  static const Duration apiTimeout = Duration(seconds: 30);
  // Tunnel Configuration (SSH over WebSocket)
  static String get tunnelSshUrl => Brand.current.tunnelSshUrl;
  static String get tunnelSshUrlDev => Brand.current.tunnelSshUrl;
  // UI Configuration
  static const double maxContentWidth = 1200.0;
  static const double mobileBreakpoint = 768.0;
  static const double tabletBreakpoint = 1024.0;

  // Feature Flags
  static const bool enableDarkMode = true;
  static const bool enableAnalytics = false; // Disabled for privacy
  static bool get enableDebugMode => !kReleaseMode;
  static bool get showTunnelDebugInfo => !kReleaseMode;
  static bool get enableVerboseLogging => !kReleaseMode;

  /// Router, locator, and callback traces. Off unless the build passes
  /// `--dart-define=PISTISAI_VERBOSE_LOGS=true`.
  static const bool verboseDiagnostics = bool.fromEnvironment(
    'PISTISAI_VERBOSE_LOGS',
  );

  static void verboseLog(String? message, {int? wrapWidth}) {
    if (!verboseDiagnostics) return;
    debugPrint(message, wrapWidth: wrapWidth);
  }

  // Tier-based feature flags
  static const bool enableTierDetection = true;
  static const bool showTierInformation = true;
  static const bool enableDirectTunnelMode = false;
  static const bool enableLegacyTunnelServices = false;
  static const bool enableLegacyStreamingProxyServices = false;

  // ==========================================================================
  // Gateway Configuration (Runtime Configurable)
  // ==========================================================================
  //
  // Architecture:
  // 1. Defaults defined here (compile-time)
  // 2. Environment variables override at startup (container/deployment)
  // 3. SharedPreferences override at runtime (user config)
  // 4. All code reads from getters, never from constants directly
  //
  // Environment Variables:
  // - OPENCLAW_GATEWAY_HOST (e.g., "127.0.0.1", "100.64.0.10")
  // - OPENCLAW_GATEWAY_PORT (e.g., "18789")
  // - OPENCLAW_GATEWAY_URL (full URL, overrides host/port if set)

  // Default values (compile-time fallbacks)
  static const String _defaultGatewayHost = '127.0.0.1';
  static const int _defaultGatewayPort = 18789;

  // Hermes Agent API server defaults
  static const String defaultHermesHost = '127.0.0.1';
  static const int defaultHermesPort = 8642;
  static String get defaultHermesUrl =>
      'http://$defaultHermesHost:$defaultHermesPort';

  /// OpenAI-compatible router hosted by the primary desktop app hub.
  static const int defaultRouterPort = 1337;

  /// Unauthenticated discovery path advertised by the desktop hub.
  static const String hubPath = '/api/pistisai/hub';

  /// Restore the Hermes API port when a loopback URL was saved without one.
  ///
  /// `ProviderInfo.baseUrl` strips the port, and that host-only value used to
  /// be persisted as the Hermes URL. Remote HTTPS URLs are left unchanged.
  static String normalizeHermesUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      return defaultHermesUrl;
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return trimmed;
    }
    final isLoopback = uri.host == defaultHermesHost ||
        uri.host == 'localhost' ||
        uri.host == '::1';
    if (isLoopback && uri.scheme == 'http' && !uri.hasPort) {
      return uri.replace(port: defaultHermesPort).toString();
    }
    return trimmed;
  }

  static const Duration gatewayTimeout = Duration(seconds: 60);

  // Runtime values (initialized from env vars or defaults)
  static String _runtimeGatewayHost = String.fromEnvironment(
    'OPENCLAW_GATEWAY_HOST',
    defaultValue: _defaultGatewayHost,
  );
  static int _runtimeGatewayPort = int.tryParse(
        const String.fromEnvironment('OPENCLAW_GATEWAY_PORT',
            defaultValue: '18789'),
      ) ??
      _defaultGatewayPort;
  static String? _runtimeGatewayUrl = String.fromEnvironment(
    'OPENCLAW_GATEWAY_URL',
    defaultValue: '',
  ).isNotEmpty
      ? const String.fromEnvironment('OPENCLAW_GATEWAY_URL')
      : null;

  // Getters for gateway configuration
  /// Default gateway host (compile-time constant)
  static String get defaultGatewayHost => _defaultGatewayHost;

  /// Default gateway port (compile-time constant)
  static int get defaultGatewayPort => _defaultGatewayPort;

  /// Default gateway URL (compile-time constant)
  static String get defaultGatewayUrl =>
      'http://$_defaultGatewayHost:$_defaultGatewayPort';

  /// Runtime gateway host (from env var or default)
  static String get gatewayHost => _runtimeGatewayHost;

  /// Runtime gateway port (from env var or default)
  static int get gatewayPort => _runtimeGatewayPort;

  /// Runtime gateway URL (from env var, SharedPreferences, or default)
  /// Note: For sync contexts, this returns the env/default URL.
  /// For async contexts with SharedPreferences, use getGatewayUrl() instead.
  static String get gatewayUrl =>
      _runtimeGatewayUrl ?? 'http://$_runtimeGatewayHost:$_runtimeGatewayPort';

  /// Update runtime gateway configuration (call at startup or from settings)
  static void setGatewayConfig({String? host, int? port, String? url}) {
    if (host != null) _runtimeGatewayHost = host;
    if (port != null) _runtimeGatewayPort = port;
    if (url != null) _runtimeGatewayUrl = url;
    debugPrint(
        '[AppConfig] Gateway config updated: host=\$host, port=\$port, url=\$url');
  }

  /// Reset gateway config to defaults
  static void resetGatewayConfig() {
    _runtimeGatewayHost = _defaultGatewayHost;
    _runtimeGatewayPort = _defaultGatewayPort;
    _runtimeGatewayUrl = null;
  }

  /// Get the actual gateway URL to use
  /// This reads from settings preference if configured, otherwise returns runtime URL
  /// Note: This is async and requires SettingsPreferenceService
  /// For sync contexts, use gatewayUrl getter instead
  static Future<String> getGatewayUrl() async {
    final settingsService = SettingsPreferenceService();
    final configuredUrl = await settingsService.getGatewayUrl();
    return (configuredUrl?.isNotEmpty ?? false)
        ? configuredUrl!
        : gatewayUrl; // Use runtime URL, not hardcoded default
  }

  /// Get gateway URL synchronously (for use during initialization)
  /// Returns runtime URL (env var or default)
  static String getGatewayUrlSync() => gatewayUrl;

  // Cloud Relay Configuration (via OpenClaw)
  static String get cloudGatewayUrl => '$apiBaseUrl/v1';

  // Admin Interface Configuration
  static const bool enableAdminInterface = true;
  static const int adminServerPort = 8080;

  /// Loopback port for the app UI. The embedded router stays on 1337.
  static const int pistisaiUiPort = 1338;

  /// Compile-time fallback URL when no admin service is reachable anywhere
  /// on the host (#1580). Callers must not assume it answers; it is just
  /// the URL used in unavailable-state UI and Dio configuration.
  static const String adminServerUrlFallbackDesktop = 'http://127.0.0.1:8080';

  // Platform-specific admin server URLs
  static String get adminServerUrlWeb => Brand.current.apiBaseUrl;

  /// Resolved admin URL on desktop (#1580). Returns the cache when one is
  /// present, otherwise the compile-time fallback. Use
  /// [resolveAdminEndpoint] at startup to populate the cache before the
  /// first admin call so callers never see the fallback URL by accident.
  static String get adminServerUrlDesktop {
    final cached = _adminEndpointUrlCache;
    return cached ?? adminServerUrlFallbackDesktop;
  }

  /// True when [adminServerUrlDesktop] resolved to an actual admin service
  /// on the last probe. False means the URL is the fallback only — the
  /// admin service may not be running on this deployment (#1580).
  static bool get isAdminEndpointAvailable =>
      _adminEndpointKindCache == AdminEndpointKind.available;

  /// Human-readable reason recorded during the last probe. Useful for the
  /// Admin Center "unavailable" state and for debug logs.
  static String? get adminEndpointReason => _adminEndpointReasonCache;

  /// Run the resolver and store the result in the cache. Returns the same
  /// resolution for caller convenience. Call this at startup before the
  /// first admin request to avoid an initial fallback miss.
  static Future<AdminEndpointResolution> resolveAdminEndpoint({
    String? hermesUrl,
    AdminEndpointResolver? resolver,
  }) async {
    final r = (resolver ?? _adminEndpointResolver).resolve(
      defaultBaseUrl: adminServerUrlFallbackDesktop,
      hermesUrl: hermesUrl,
    );
    final result = await r;
    _adminEndpointUrlCache = result.url;
    _adminEndpointKindCache = result.kind;
    _adminEndpointReasonCache = result.reason;
    return result;
  }

  /// Drop the cached admin resolution so the next read re-probes the host.
  /// Call this on reconnect or when the user changes the Hermes URL in
  /// settings.
  static void resetAdminEndpointCache() {
    _adminEndpointUrlCache = null;
    _adminEndpointKindCache = null;
    _adminEndpointReasonCache = null;
  }

  // Get admin server URL based on platform
  static String get adminServerUrl =>
      kIsWeb ? adminServerUrlWeb : adminServerUrlDesktop;
  static String get adminApiBaseUrl => '$adminServerUrl/api';

  static const Duration adminApiTimeout = Duration(seconds: 45);

  // Admin Interface Feature Flags
  static const bool enableAdminSystemMonitoring = true;
  static const bool enableAdminUserManagement = true;
  static const bool enableAdminConfigManagement = true;
  static const bool enableAdminContainerManagement = true;
  static const bool enableAdminDataFlush = true;

  // Admin Interface Security Settings
  static const bool requireAdminRole = true;
  static const bool enableAdminAuditLogging = true;
  static const bool enableAdminRateLimiting = true;
  static const int adminSessionTimeoutMinutes = 30;

  // Admin Interface UI Configuration
  static const int adminDashboardRefreshIntervalSeconds = 30;
  static const int adminRealtimeUpdateIntervalSeconds = 5;
  static const bool enableAdminDarkMode = true;
  static bool get showAdminDebugInfo => enableDebugMode;

  // Debug logging for configuration
  static void logConfiguration() {
    debugPrint('[DEBUG] AppConfig loaded:');
    debugPrint('[DEBUG] - Hermes Gateway: $defaultGatewayUrl');
    debugPrint('[DEBUG] - Bridge Status URL: $bridgeStatusUrl');
    debugPrint('[DEBUG] - Bridge Register URL: $bridgeRegisterUrl');
    debugPrint('[DEBUG] - Admin Server URL: $adminServerUrl');
    debugPrint('[DEBUG] - Admin API Base URL: $adminApiBaseUrl');
  }

  // Bridge Configuration
  static String get bridgePollingUrl => '$apiBaseUrl/v1/bridge-polling';
  static String get bridgeStatusUrl => '$bridgePollingUrl/:bridgeId/status';
  static String get bridgeRegisterUrl => '$bridgePollingUrl/register';

  // ---------------------------------------------------------------------------
  // Admin endpoint resolver (#1580)
  //
  // The resolver runs once per process by default and caches the URL it
  // found. Tests inject their own resolver via [debugSetAdminEndpointResolver].
  // The cache is also reset by [resetAdminEndpointCache] after the user
  // changes the Hermes URL in settings.
  // ---------------------------------------------------------------------------
  static AdminEndpointResolver _adminEndpointResolver =
      AdminEndpointResolver();

  /// Last resolved admin URL. Stores the resolved base URL even when the
  /// resolver reported `unavailable`; callers pair this with
  /// [_adminEndpointKindCache] to decide whether the URL is usable.
  static String? _adminEndpointUrlCache;

  /// Last resolver kind — `available` means the URL answered the probe,
  /// `unavailable` means the cache holds the compile-time fallback only.
  static AdminEndpointKind? _adminEndpointKindCache;

  /// Reason captured from the last probe (useful for the Admin Center
  /// "unavailable" UI and debug logs).
  static String? _adminEndpointReasonCache;

  /// Test seam: replace the resolver used by [adminServerUrlDesktop].
  @visibleForTesting
  static void debugSetAdminEndpointResolver(AdminEndpointResolver resolver) {
    _adminEndpointResolver = resolver;
    resetAdminEndpointCache();
  }
}

enum AuthProviderType {
  cloudflareAccess,
  none,
}

/// Subscription tier pricing configuration
class SubscriptionTierConfig {
  /// Sentinel returned when a price ID is not configured.
  ///
  /// The admin UI checks for this exact string before allowing a checkout,
  /// but it must NEVER reach Stripe. Use [_getRequiredPriceId] for any call
  /// path that actually talks to Stripe.
  static const String unconfiguredPriceId = 'price_unconfigured';

  /// Get Stripe price ID for a tier name.
  ///
  /// Returns [unconfiguredPriceId] if the corresponding `--dart-define` was
  /// not provided. Callers must check for this value before sending to Stripe.
  static String getPriceId(String tierName) {
    switch (tierName) {
      case 'premium':
        return const String.fromEnvironment(
          'STRIPE_PRICE_PREMIUM',
          defaultValue: unconfiguredPriceId,
        );
      case 'enterprise':
        return const String.fromEnvironment(
          'STRIPE_PRICE_ENTERPRISE',
          defaultValue: unconfiguredPriceId,
        );
      case 'free':
      default:
        return '';
    }
  }

  /// True if [priceId] is the unconfigured sentinel.
  static bool isUnconfigured(String priceId) =>
      priceId.isEmpty || priceId == unconfiguredPriceId;

  /// Get a Stripe price ID and assert it is configured. Use this from any
  /// call site that actually calls the Stripe API.
  static String requirePriceId(String tierName) {
    final id = getPriceId(tierName);
    if (isUnconfigured(id)) {
      throw StateError(
        'Stripe price ID for tier "$tierName" is not configured. '
        'Set --dart-define=STRIPE_PRICE_${tierName.toUpperCase()}=price_xxx '
        'at build time.',
      );
    }
    return id;
  }

  /// Check if a tier requires a Stripe price ID
  static bool requiresStripePriceId(String tierName) {
    return tierName != 'free';
  }
}
