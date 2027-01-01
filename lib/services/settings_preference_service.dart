import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../database/local_brain_key_store.dart';
import 'deployment_profile.dart';
import 'user_endpoint_hosts.dart';

enum BackendType { hermes }

/// What this computer is in a multi-device setup (#1490).
///
/// [hub] runs Hermes locally and serves other devices; [client] does not
/// install Hermes and instead joins an existing hub over Tailscale.
enum AppRole {
  hub,
  client;

  /// Reads the stored value, returning null for anything unrecognised so an
  /// unknown future role never silently becomes the hub.
  static AppRole? decode(String? raw) {
    switch (raw) {
      case 'hub':
        return AppRole.hub;
      case 'client':
        return AppRole.client;
      default:
        return null;
    }
  }
}

/// A transient keychain/key-store read failure. Distinct from "no token
/// stored" so startup never overwrites an existing hub token (#981).
class SecureVaultReadFailure implements Exception {
  const SecureVaultReadFailure();
}

class SettingsPreferenceService {
  SettingsPreferenceService({LocalBrainKeyVault? secureVault})
      : _secureVault = secureVault ?? FlutterSecureLocalBrainKeyVault();

  final LocalBrainKeyVault _secureVault;

  static const String _proModeKey = 'settings_pro_mode';
  /// Same key ThemeProvider reads at startup (#854), so a theme saved here
  /// is the theme the app shows.
  static const String _themeKey = 'theme_mode';
  static const String _languageKey = 'settings_language';

  // Privacy Settings
  static const String _analyticsKey = 'settings_analytics_enabled';
  static const String _crashReportingKey = 'settings_crash_reporting_enabled';
  static const String _usageStatsKey = 'settings_usage_stats_enabled';
  static const String _deploymentProfileKey = 'settings_deployment_profile';
  static const String _accessProfileIdKey = 'settings_access_profile_id';
  static const String _accessProfileCustomizedKey =
      'settings_access_profile_customized';
  static const String _cloudServicesKey = 'settings_cloud_services_enabled';
  static const String _cloudLlmProvidersKey =
      'settings_cloud_llm_providers_enabled';
  static const String _useDocumentsInChatKey =
      'settings_use_documents_in_chat';
  static const String _microsoftSpeechKey =
      'settings_microsoft_speech_enabled';

  // Desktop Settings
  static const String _launchOnStartupKey = 'settings_launch_on_startup';
  static const String _minimizeToTrayKey = 'settings_minimize_to_tray';
  static const String _alwaysOnTopKey = 'settings_always_on_top';
  static const String _rememberWindowPositionKey =
      'settings_remember_window_position';
  static const String _rememberWindowSizeKey = 'settings_remember_window_size';
  static const String _windowPositionXKey = 'settings_window_position_x';
  static const String _windowPositionYKey = 'settings_window_position_y';
  static const String _windowWidthKey = 'settings_window_width';
  static const String _windowHeightKey = 'settings_window_height';
  static const String _gatewayAutoRestartKey = 'settings_gateway_auto_restart';
  static const String _gatewayUrlKey = 'settings_gateway_url';

  // Active Backend
  static const String _activeBackendKey = 'settings_active_backend';

  // Runtime Settings
  static const String _supportProviderKey = 'settings_support_provider';
  static const String _rateLimitKey = 'settings_rate_limit';
  static const String _runtimeTimeoutKey = 'settings_runtime_timeout';

  // Network Settings
  static const String _useProxyKey = 'settings_use_proxy';
  static const String _proxyHostKey = 'settings_proxy_host';
  static const String _proxyPortKey = 'settings_proxy_port';
  static const String _maxRetriesKey = 'settings_max_retries';
  static const String _requestTimeoutKey = 'settings_request_timeout';

  // App Settings
  static const String _encryptLocalDataKey = 'settings_encrypt_local_data';
  static const String _sessionTimeoutMinutesKey = 'settings_session_timeout_minutes';
  static const String _rememberTokensKey = 'settings_remember_tokens';

  // Storage Settings
  static const String _maxConversationHistoryKey = 'settings_max_conversation_history';
  static const String _enableCacheKey = 'settings_enable_cache';
  static const String _cacheSizeMBKey = 'settings_cache_size_mb';
  static const String _autoCleanupKey = 'settings_auto_cleanup';

  // Avatar Settings
  static const String _avatarFormalityKey = 'avatar_formality';
  static const String _avatarHumorKey = 'avatar_humor';
  static const String _avatarEnthusiasmKey = 'avatar_enthusiasm';
  static const String _avatarEmpathyKey = 'avatar_empathy';
  static const String _avatarColorThemeKey = 'avatar_color_theme';
  static const String _avatarAnimationStyleKey = 'avatar_animation_style';
  static const String _avatarTypeKey = 'avatar_type';
  static const String _avatarSizeKey = 'avatar_size';
  static const String _avatarGlowEnabledKey = 'avatar_glow_enabled';
  static const String _avatarColorOverrideKey = 'avatar_color_override';

  // Developer Settings
  static const String _debugModeKey = 'settings_debug_mode';
  static const String _verboseLoggingKey = 'settings_verbose_logging';
  static const String _showDevToolsKey = 'settings_show_dev_tools';

  // Hermes Settings
  static const String _hermesEnabledKey = 'settings_hermes_enabled';
  static const String _hermesUrlKey = 'settings_hermes_url';
  static const String _hermesApiKeyKey = 'settings_hermes_api_key';
  // Opt-in remote hub access for the phone (#861). The flag lives in prefs
  // (it is a visible consent choice); the bearer token lives in the keystore.
  static const String _remoteHubAccessKey =
      'settings_remote_hub_access_enabled';
  static const String _remoteHubTokenKey = 'settings_remote_hub_token';
  static const String _appRoleKey = 'settings_app_role';
  static const String _setupWizardDeferredKey =
      'settings_setup_wizard_deferred';
  // Separate LAN / Tailscale opt-ins (#1579). Each lives in prefs as a
  // visible consent choice; the bearer token is shared with the legacy
  // remote-hub-access setting (one token, two switches).
  static const String _lanAccessKey = 'settings_lan_access_enabled';
  static const String _tailscaleAccessKey =
      'settings_tailscale_access_enabled';

  // Mobile Settings
  static const String _biometricAuthKey = 'settings_biometric_auth_enabled';
  static const String _notificationsKey = 'settings_notifications_enabled';
  static const String _notificationSoundKey =
      'settings_notification_sound_enabled';
  static const String _vibrationKey = 'settings_vibration_enabled';

  // Pro Mode
  Future<bool> isProMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_proModeKey) ?? false;
  }

  Future<void> setProMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_proModeKey, value);
  }

  // Theme Preference
  /// Get the saved theme preference ('light', 'dark', or 'system')
  Future<String> getTheme() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_themeKey) ?? 'system';
  }

  /// Save the theme preference
  Future<void> setTheme(String theme) async {
    if (!['light', 'dark', 'system'].contains(theme)) {
      throw ArgumentError('Invalid theme: $theme');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, theme);
  }

  // Language Preference
  /// Get the saved language preference (language code like 'en', 'es', etc.)
  Future<String> getLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_languageKey) ?? 'en';
  }

  /// Save the language preference
  Future<void> setLanguage(String language) async {
    if (!['en', 'es', 'fr', 'de', 'ja', 'zh'].contains(language)) {
      throw ArgumentError('Invalid language: $language');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_languageKey, language);
  }

  // Privacy Settings
  /// Get analytics enabled preference
  Future<bool> isAnalyticsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_analyticsKey) ?? true;
  }

  /// Set analytics enabled preference
  Future<void> setAnalyticsEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_analyticsKey, value);
  }

  /// Get crash reporting enabled preference.
  ///
  /// Off unless the user turns it on: crash reports leave the user's network
  /// (Sentry), so they are opt-in.
  Future<bool> isCrashReportingEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_crashReportingKey) ?? false;
  }

  /// Set crash reporting enabled preference
  Future<void> setCrashReportingEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_crashReportingKey, value);
  }

  /// Whether the app may talk to the hosted cloud service (device registry
  /// and heartbeat, brain sync). Off unless the user chooses the cloud:
  /// nothing about the device leaves it by default.
  /// Deployment profile (#1128). Personal unless the user chose sealed.
  Future<DeploymentProfile> getDeploymentProfile() async {
    final prefs = await SharedPreferences.getInstance();
    return DeploymentProfile.fromStorage(prefs.getString(_deploymentProfileKey));
  }

  Future<void> setDeploymentProfile(DeploymentProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_deploymentProfileKey, profile.name);
  }

  /// The access profile chosen in the first-run wizard (#1205), or null when
  /// none was applied. It records the choice; the settings it covers are the
  /// source of truth for what is on.
  Future<String?> getAccessProfileId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_accessProfileIdKey);
  }

  /// True when the stored profile was changed by hand or not fully applied.
  Future<bool> isAccessProfileCustomized() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_accessProfileCustomizedKey) ?? false;
  }

  Future<void> setAccessProfile(String id, {required bool customized}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accessProfileIdKey, id);
    await prefs.setBool(_accessProfileCustomizedKey, customized);
  }

  Future<bool> isCloudServicesEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_cloudServicesKey) ?? false;
  }

  Future<void> setCloudServicesEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_cloudServicesKey, value);
  }

  /// "Use my documents": passages from the permitted knowledge folders are
  /// added to each chat turn. Off by default (#1178). It does not replace the
  /// Cloud services switch, which still decides whether the passages may
  /// reach a model that is not verified to run on this device.
  Future<bool> isUseDocumentsInChatEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_useDocumentsInChatKey) ?? false;
  }

  Future<void> setUseDocumentsInChatEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_useDocumentsInChatKey, value);
  }

  /// Cloud model APIs (Zhipu, Moonshot, Gemini). Both switches must be on.
  Future<bool> isCloudModelApiAllowed() async {
    if (!await isCloudServicesEnabled()) return false;
    return isCloudLlmProvidersEnabled();
  }

  /// Microsoft online speech. Both switches must be on.
  Future<bool> isMicrosoftSpeechOutboundAllowed() async {
    if (!await isCloudServicesEnabled()) return false;
    return isMicrosoftSpeechEnabled();
  }

  /// Crash reports and the web diagnostic-log upload. Both switches must be on.
  Future<bool> isTelemetryUploadAllowed() async {
    if (!await isCloudServicesEnabled()) return false;
    return isCrashReportingEnabled();
  }

  /// Whether optional cloud LLM providers (Zhipu, Moonshot, Gemini) may run.
  ///
  /// Off unless the user turns it on: prompts leave the device only after
  /// explicit consent. Compile-time API keys alone are not enough.
  Future<bool> isCloudLlmProvidersEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_cloudLlmProvidersKey) ?? false;
  }

  /// Set cloud LLM providers enabled preference.
  Future<void> setCloudLlmProvidersEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_cloudLlmProvidersKey, value);
  }

  /// Whether Microsoft online speech (edge-tts) may leave the device.
  ///
  /// Off unless the user turns it on. Local TTS remains available either way.
  Future<bool> isMicrosoftSpeechEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_microsoftSpeechKey) ?? false;
  }

  /// Set Microsoft speech enabled preference.
  Future<void> setMicrosoftSpeechEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_microsoftSpeechKey, value);
  }

  /// Get usage statistics enabled preference
  Future<bool> isUsageStatsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_usageStatsKey) ?? true;
  }

  /// Set usage statistics enabled preference
  Future<void> setUsageStatsEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_usageStatsKey, value);
  }

  /// Clear all stored preferences.
  ///
  /// WARNING: this deletes every SharedPreferences key including credentials.
  /// Prefer [clearRuntimePreferences] for the in-app "Reset to Defaults" flow.
  Future<void> clearAllData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    try {
      await _secureVault.delete(_hermesApiKeyKey);
    } catch (e) {
      debugPrint('[SettingsPreference] Failed to clear secure Hermes API key: $e');
    }
  }

  /// Clear only the runtime / display preferences that belong to the
  /// Config screen's "Reset to Defaults" action. Does NOT touch gateway URLs,
  /// Hermes API key, Discord bot token, user-tier, or avatar settings — those
  /// are credentials or user-customised data that a settings reset must not
  /// delete silently.
  Future<void> clearRuntimePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final runtimeKeys = [
      _themeKey,
      _languageKey,
      _supportProviderKey,
      _rateLimitKey,
      _runtimeTimeoutKey,
      _useProxyKey,
      _proxyHostKey,
      _proxyPortKey,
      _maxRetriesKey,
      _requestTimeoutKey,
      _encryptLocalDataKey,
      _sessionTimeoutMinutesKey,
      _rememberTokensKey,
      _maxConversationHistoryKey,
      _enableCacheKey,
      _cacheSizeMBKey,
      _autoCleanupKey,
      _debugModeKey,
      _verboseLoggingKey,
      _showDevToolsKey,
      _notificationsKey,
      _notificationSoundKey,
      _launchOnStartupKey,
      _minimizeToTrayKey,
      _alwaysOnTopKey,
      _gatewayAutoRestartKey,
    ];
    await Future.wait(runtimeKeys.map(prefs.remove));
  }

  // Desktop Settings

  /// Get launch on startup preference
  Future<bool> isLaunchOnStartupEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_launchOnStartupKey) ?? false;
  }

  /// Set launch on startup preference
  Future<void> setLaunchOnStartupEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_launchOnStartupKey, value);
  }

  /// Whether closing the window keeps the app running in the tray.
  /// Read by WindowManagerService.handleWindowClose. Defaults to true, which
  /// is how closing behaved before the setting was read (#854).
  Future<bool> isMinimizeToTrayEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_minimizeToTrayKey) ?? true;
  }

  /// Set minimize to tray preference
  Future<void> setMinimizeToTrayEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_minimizeToTrayKey, value);
  }

  /// Get always on top preference
  Future<bool> isAlwaysOnTopEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_alwaysOnTopKey) ?? false;
  }

  /// Set always on top preference
  Future<void> setAlwaysOnTopEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_alwaysOnTopKey, value);
  }

  /// Get remember window position preference
  Future<bool> isRememberWindowPositionEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_rememberWindowPositionKey) ?? true;
  }

  /// Set remember window position preference
  Future<void> setRememberWindowPositionEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_rememberWindowPositionKey, value);
  }

  /// Get remember window size preference
  Future<bool> isRememberWindowSizeEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_rememberWindowSizeKey) ?? true;
  }

  /// Set remember window size preference
  Future<void> setRememberWindowSizeEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_rememberWindowSizeKey, value);
  }

  /// Get saved window position
  Future<Map<String, double>> getWindowPosition() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'x': prefs.getDouble(_windowPositionXKey) ?? 0.0,
      'y': prefs.getDouble(_windowPositionYKey) ?? 0.0,
    };
  }

  /// Save window position
  Future<void> setWindowPosition(double x, double y) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_windowPositionXKey, x);
    await prefs.setDouble(_windowPositionYKey, y);
  }

  /// Get saved window size
  Future<Map<String, double>> getWindowSize() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'width': prefs.getDouble(_windowWidthKey) ?? 1280.0,
      'height': prefs.getDouble(_windowHeightKey) ?? 720.0,
    };
  }

  /// Save window size
  Future<void> setWindowSize(double width, double height) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_windowWidthKey, width);
    await prefs.setDouble(_windowHeightKey, height);
  }

  // Mobile Settings

  /// Get biometric authentication enabled preference
  Future<bool> isBiometricAuthEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_biometricAuthKey) ?? false;
  }

  /// Set biometric authentication enabled preference
  Future<void> setBiometricAuthEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_biometricAuthKey, value);
  }

  /// Get notifications enabled preference
  Future<bool> isNotificationsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_notificationsKey) ?? true;
  }

  /// Set notifications enabled preference
  Future<void> setNotificationsEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_notificationsKey, value);
  }

  /// Get notification sound enabled preference
  Future<bool> isNotificationSoundEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_notificationSoundKey) ?? true;
  }

  /// Set notification sound enabled preference
  Future<void> setNotificationSoundEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_notificationSoundKey, value);
  }

  /// Get vibration enabled preference
  Future<bool> isVibrationEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_vibrationKey) ?? true;
  }

  /// Set vibration enabled preference
  Future<void> setVibrationEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_vibrationKey, value);
  }

  // Gateway Settings

  /// Get gateway auto-restart enabled preference
  Future<bool?> getGatewayAutoRestart() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_gatewayAutoRestartKey);
  }

  /// Set gateway auto-restart enabled preference
  Future<void> setGatewayAutoRestart(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_gatewayAutoRestartKey, value);
  }

  /// Get configured gateway URL (returns null if using default)
  Future<String?> getGatewayUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_gatewayUrlKey);
  }

  /// Set gateway URL (set to empty string to use default)
  Future<void> setGatewayUrl(String? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null || value.isEmpty) {
      await prefs.remove(_gatewayUrlKey);
    } else {
      await prefs.setString(_gatewayUrlKey, value);
      UserEndpointHosts.instance.remember(value);
    }
  }

  // ==========================================================================
  // Active Backend Selection
  // ==========================================================================

  /// Get the active backend type. Returns null if no backend is selected.
  Future<BackendType?> getActiveBackend() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_activeBackendKey);
    if (value == null) return null;
    return BackendType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => BackendType.hermes,
    );
  }

  /// Set the active backend type. Pass null to clear (no backend selected).
  Future<void> setActiveBackend(BackendType? type) async {
    final prefs = await SharedPreferences.getInstance();
    if (type == null) {
      await prefs.remove(_activeBackendKey);
    } else {
      await prefs.setString(_activeBackendKey, type.name);
    }
  }

  // ==========================================================================
  // Hermes Agent Settings
  // ==========================================================================

  /// Whether Hermes Agent backend is enabled
  Future<bool> isHermesEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_hermesEnabledKey) ?? false;
  }

  Future<void> setHermesEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_hermesEnabledKey, value);
  }

  /// Hermes API server URL (default: http://127.0.0.1:8642)
  Future<String?> getHermesUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_hermesUrlKey);
    if (stored == null || stored.isEmpty) {
      return stored;
    }
    return AppConfig.normalizeHermesUrl(stored);
  }

  Future<void> setHermesUrl(String? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null || value.isEmpty) {
      await prefs.remove(_hermesUrlKey);
    } else {
      await prefs.setString(_hermesUrlKey, AppConfig.normalizeHermesUrl(value));
      UserEndpointHosts.instance.remember(value);
    }
  }

  /// Hermes API key (optional — Hermes doesn't require auth by default).
  ///
  /// Stored in the OS keystore, not SharedPreferences.
  Future<String?> getHermesApiKey() async {
    try {
      final secure = await _secureVault.read(_hermesApiKeyKey);
      if (secure != null && secure.isNotEmpty) {
        return secure;
      }
    } catch (e) {
      debugPrint('[SettingsPreference] Secure Hermes API key read failed: $e');
    }

    // Migrate legacy SharedPreferences value into the keystore.
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(_hermesApiKeyKey);
    if (legacy != null && legacy.isNotEmpty) {
      await setHermesApiKey(legacy);
      return legacy;
    }

    // Fallback: auto-discover the key from the Hermes .env file so the
    // wizard "just works" without manual configuration.
    return await _discoverHermesApiKeyFromEnv();
  }

  /// Auto-discover the Hermes API_SERVER_KEY from the Hermes .env file.
  /// On Windows: %HERMES_HOME%\.env or %LOCALAPPDATA%\hermes\.env
  /// On Linux:   $HERMES_HOME/.env or ~/.hermes/.env
  Future<String?> _discoverHermesApiKeyFromEnv() async {
    if (kIsWeb) return null;
    try {
      final envPaths = <String>[
        // HERMES_HOME env var (highest priority)
        if (Platform.environment.containsKey('HERMES_HOME'))
          '${Platform.environment['HERMES_HOME']}/.env',
        // Windows default
        if (Platform.environment.containsKey('LOCALAPPDATA'))
          '${Platform.environment['LOCALAPPDATA']}/hermes/.env',
        // Linux/macOS default
        if (Platform.environment.containsKey('HOME'))
          '${Platform.environment['HOME']}/.hermes/.env',
        if (Platform.environment.containsKey('USERPROFILE'))
          '${Platform.environment['USERPROFILE']}/.hermes/.env',
      ];

      for (final envPath in envPaths) {
        final file = File(envPath);
        if (!await file.exists()) continue;
        final content = await file.readAsString();
        for (final line in content.split('\n')) {
          final trimmed = line.trim();
          if (trimmed.startsWith('API_SERVER_KEY=')) {
            final value = trimmed.substring('API_SERVER_KEY='.length).trim();
            if (value.isNotEmpty) {
              debugPrint(
                  '[SettingsPreference] Auto-discovered Hermes API key from $envPath');
              await setHermesApiKey(value);
              return value;
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[SettingsPreference] Hermes .env discovery error: $e');
    }
    return null;
  }

  Future<void> setHermesApiKey(String? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value == null || value.isEmpty) {
      await _secureVault.delete(_hermesApiKeyKey);
      await prefs.remove(_hermesApiKeyKey);
    } else {
      // Persist to the keystore first, then drop any plaintext prefs copy.
      await _secureVault.write(_hermesApiKeyKey, value);
      await prefs.remove(_hermesApiKeyKey);
    }
  }

  /// Opt-in remote hub access (#861, #805). Off by default: the embedded
  /// router stays on loopback until the user explicitly allows other devices.
  /// Changing it takes effect on the next app restart, when the router binds.
  Future<bool> isRemoteHubAccessEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_remoteHubAccessKey) ?? false;
  }

  /// The raw preference: null when no choice has ever been made, so a hub
  /// setup can default it on without overriding a user who turned it off.
  Future<bool?> remoteHubAccessPreference() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_remoteHubAccessKey);
  }

  Future<void> setRemoteHubAccessEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_remoteHubAccessKey, value);
  }

  /// LAN opt-in for the embedded router (#1579). Off by default: the
  /// embedded router stays on loopback until the user explicitly allows
  /// other devices on the LAN. Takes effect on the next app restart.
  Future<bool> isLanAccessEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_lanAccessKey) ?? false;
  }

  Future<void> setLanAccessEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_lanAccessKey, value);
  }

  /// Tailscale opt-in for the embedded router (#1579). Off by default:
  /// enabling LAN does not also expose the router on the tailnet, and
  /// enabling Tailscale does not also expose it on the LAN. Takes effect
  /// on the next app restart.
  Future<bool> isTailscaleAccessEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_tailscaleAccessKey) ?? false;
  }

  Future<void> setTailscaleAccessEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_tailscaleAccessKey, value);
  }

  /// Stable bearer token for the router when remote access is enabled.
  /// Stored in the OS keystore, never in plaintext SharedPreferences.
  Future<String?> getRemoteHubToken({bool throwOnReadError = false}) async {
    try {
      final secure = await _secureVault.read(_remoteHubTokenKey);
      if (secure != null && secure.isNotEmpty) return secure;
    } catch (e) {
      debugPrint('[SettingsPreference] Secure router token read failed: $e');
      if (throwOnReadError) throw const SecureVaultReadFailure();
    }
    return null;
  }

  /// Returns the stable hub token, minting it only when the keystore confirms
  /// there is no token. A transient keychain read failure returns null
  /// without writing, so paired phones are not silently dropped by a new
  /// secret (#981).
  Future<String?> ensureRemoteHubToken({
    required String Function() generate,
  }) async {
    String? existing;
    try {
      existing = await getRemoteHubToken(throwOnReadError: true);
    } on SecureVaultReadFailure {
      return null;
    }
    if (existing != null && existing.isNotEmpty) return existing;
    final token = generate();
    await setRemoteHubToken(token);
    return token;
  }

  Future<void> setRemoteHubToken(String value) async {
    await _secureVault.write(_remoteHubTokenKey, value);
  }

  /// The persisted hub/client role, or null when the user has not chosen yet.
  Future<AppRole?> getAppRole() async {
    final prefs = await SharedPreferences.getInstance();
    return AppRole.decode(prefs.getString(_appRoleKey));
  }

  Future<void> setAppRole(AppRole role) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_appRoleKey, role.name);
  }

  Future<bool> isSetupWizardDeferred() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_setupWizardDeferredKey) ?? false;
  }

  Future<void> setSetupWizardDeferred(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value) {
      await prefs.setBool(_setupWizardDeferredKey, true);
    } else {
      await prefs.remove(_setupWizardDeferredKey);
    }
  }

  // ==========================================================================
  // Runtime Settings
  // ==========================================================================

  /// Get the preferred support model provider
  Future<String> getSupportProvider() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_supportProviderKey) ?? 'Auto';
  }

  /// Set the preferred support model provider
  Future<void> setSupportProvider(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_supportProviderKey, value);
  }

  /// Get the rate limit (max concurrent requests)
  Future<int> getRateLimit() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_rateLimitKey) ?? 1;
  }

  /// Set the rate limit (max concurrent requests)
  Future<void> setRateLimit(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_rateLimitKey, value);
  }

  /// Get the runtime timeout in seconds
  Future<int> getRuntimeTimeout() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_runtimeTimeoutKey) ?? 30;
  }

  /// Set the runtime timeout in seconds
  Future<void> setRuntimeTimeout(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_runtimeTimeoutKey, value);
  }

  // ==========================================================================
  // Network Settings
  // ==========================================================================

  /// Get whether proxy is enabled
  Future<bool> isProxyEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_useProxyKey) ?? false;
  }

  /// Set whether proxy is enabled
  Future<void> setProxyEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_useProxyKey, value);
  }

  /// Get the proxy host
  Future<String> getProxyHost() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_proxyHostKey) ?? '';
  }

  /// Set the proxy host
  Future<void> setProxyHost(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_proxyHostKey, value);
  }

  /// Get the proxy port
  Future<int> getProxyPort() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_proxyPortKey) ?? 8080;
  }

  /// Set the proxy port
  Future<void> setProxyPort(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_proxyPortKey, value);
  }

  /// Get max retries
  Future<int> getMaxRetries() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_maxRetriesKey) ?? 3;
  }

  /// Set max retries
  Future<void> setMaxRetries(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_maxRetriesKey, value);
  }

  /// Get request timeout in seconds
  Future<int> getRequestTimeout() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_requestTimeoutKey) ?? 60;
  }

  /// Set request timeout in seconds
  Future<void> setRequestTimeout(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_requestTimeoutKey, value);
  }

  // ==========================================================================
  // App Settings (additional)
  // ==========================================================================

  /// Get encrypt local data preference
  Future<bool> isEncryptLocalDataEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_encryptLocalDataKey) ?? true;
  }

  /// Set encrypt local data preference
  Future<void> setEncryptLocalDataEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_encryptLocalDataKey, value);
  }

  /// Get session timeout in minutes
  Future<int> getSessionTimeoutMinutes() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_sessionTimeoutMinutesKey) ?? 30;
  }

  /// Set session timeout in minutes
  Future<void> setSessionTimeoutMinutes(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_sessionTimeoutMinutesKey, value);
  }

  /// Get remember tokens preference
  Future<bool> isRememberTokensEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_rememberTokensKey) ?? true;
  }

  /// Set remember tokens preference
  Future<void> setRememberTokensEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_rememberTokensKey, value);
  }

  // ==========================================================================
  // Storage Settings
  // ==========================================================================

  /// Get max conversation history limit
  Future<int> getMaxConversationHistory() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_maxConversationHistoryKey) ?? 1000;
  }

  /// Set max conversation history limit
  Future<void> setMaxConversationHistory(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_maxConversationHistoryKey, value);
  }

  /// Get enable cache preference
  Future<bool> isCacheEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_enableCacheKey) ?? true;
  }

  /// Set enable cache preference
  Future<void> setCacheEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enableCacheKey, value);
  }

  /// Get cache size limit in MB
  Future<int> getCacheSizeMB() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_cacheSizeMBKey) ?? 500;
  }

  /// Set cache size limit in MB
  Future<void> setCacheSizeMB(int value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_cacheSizeMBKey, value);
  }

  /// Get auto cleanup preference
  Future<bool> isAutoCleanupEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoCleanupKey) ?? true;
  }

  /// Set auto cleanup preference
  Future<void> setAutoCleanupEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoCleanupKey, value);
  }

  // ==========================================================================
  // Avatar Settings
  // ==========================================================================

  /// Get avatar formality trait
  Future<double> getAvatarFormality() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_avatarFormalityKey) ?? 0.5;
  }

  /// Set avatar formality trait
  Future<void> setAvatarFormality(double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_avatarFormalityKey, value);
  }

  /// Get avatar humor trait
  Future<double> getAvatarHumor() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_avatarHumorKey) ?? 0.5;
  }

  /// Set avatar humor trait
  Future<void> setAvatarHumor(double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_avatarHumorKey, value);
  }

  /// Get avatar enthusiasm trait
  Future<double> getAvatarEnthusiasm() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_avatarEnthusiasmKey) ?? 0.5;
  }

  /// Set avatar enthusiasm trait
  Future<void> setAvatarEnthusiasm(double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_avatarEnthusiasmKey, value);
  }

  /// Get avatar empathy trait
  Future<double> getAvatarEmpathy() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_avatarEmpathyKey) ?? 0.5;
  }

  /// Set avatar empathy trait
  Future<void> setAvatarEmpathy(double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_avatarEmpathyKey, value);
  }

  /// Get avatar color theme
  Future<String> getAvatarColorTheme() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_avatarColorThemeKey) ?? 'personality';
  }

  /// Set avatar color theme
  Future<void> setAvatarColorTheme(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_avatarColorThemeKey, value);
  }

  /// Get avatar animation style
  Future<String> getAvatarAnimationStyle() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_avatarAnimationStyleKey) ?? 'bounce';
  }

  /// Set avatar animation style
  Future<void> setAvatarAnimationStyle(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_avatarAnimationStyleKey, value);
  }

  /// Get avatar type
  Future<String> getAvatarType() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_avatarTypeKey) ?? 'emoji';
  }

  /// Set avatar type
  Future<void> setAvatarType(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_avatarTypeKey, value);
  }

  /// Get avatar size
  Future<String> getAvatarSize() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_avatarSizeKey) ?? 'medium';
  }

  /// Set avatar size
  Future<void> setAvatarSize(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_avatarSizeKey, value);
  }

  /// Get avatar glow enabled
  Future<bool> isAvatarGlowEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_avatarGlowEnabledKey) ?? true;
  }

  /// Set avatar glow enabled
  Future<void> setAvatarGlowEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_avatarGlowEnabledKey, value);
  }

  /// Get avatar color override (null = use personality-derived)
  Future<Color?> getAvatarColorOverride() async {
    final prefs = await SharedPreferences.getInstance();
    final colorHex = prefs.getString(_avatarColorOverrideKey);
    if (colorHex == null) return null;
    return Color(int.parse(colorHex.substring(2), radix: 16));
  }

  /// Set avatar color override (null = use personality-derived)
  Future<void> setAvatarColorOverride(Color? color) async {
    final prefs = await SharedPreferences.getInstance();
    if (color == null) {
      await prefs.remove(_avatarColorOverrideKey);
    } else {
      final colorHex = '#${color.toARGB32().toRadixString(16).substring(2)}';
      await prefs.setString(_avatarColorOverrideKey, colorHex);
    }
  }

  // ==========================================================================
  // Developer Settings
  // ==========================================================================

  /// Get debug mode preference
  Future<bool> isDebugModeEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_debugModeKey) ?? false;
  }

  /// Set debug mode preference
  Future<void> setDebugModeEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_debugModeKey, value);
  }

  /// Get verbose logging preference
  Future<bool> isVerboseLoggingEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_verboseLoggingKey) ?? false;
  }

  /// Set verbose logging preference
  Future<void> setVerboseLoggingEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_verboseLoggingKey, value);
  }

  /// Get show dev tools preference
  Future<bool> isShowDevToolsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_showDevToolsKey) ?? false;
  }

  /// Set show dev tools preference
  Future<void> setShowDevToolsEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_showDevToolsKey, value);
  }
}
