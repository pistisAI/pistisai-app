import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fr'),
  ];

  /// Title of the general settings screen.
  ///
  /// In en, this message translates to:
  /// **'General Settings'**
  String get settingsGeneralTitle;

  /// Intro sentence on the general settings screen.
  ///
  /// In en, this message translates to:
  /// **'Application preferences and configuration.'**
  String get settingsGeneralDescription;

  /// Entry to the appearance settings, and heading of that screen.
  ///
  /// In en, this message translates to:
  /// **'Appearance Settings'**
  String get settingsAppearanceTitle;

  /// Subtitle of the appearance settings entry.
  ///
  /// In en, this message translates to:
  /// **'Customize the look and feel'**
  String get settingsAppearanceSubtitle;

  /// App bar title of the appearance settings screen.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearanceScreenTitle;

  /// Intro sentence on the appearance settings screen.
  ///
  /// In en, this message translates to:
  /// **'Customize the look and feel of the application.'**
  String get appearanceDescription;

  /// Label of the light/dark/system theme choice.
  ///
  /// In en, this message translates to:
  /// **'Theme Mode'**
  String get appearanceThemeMode;

  /// Light theme option.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// Dark theme option.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// Theme that follows the operating system.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// Label of the accent color preview tile on the appearance settings screen.
  ///
  /// In en, this message translates to:
  /// **'Accent Color'**
  String get appearanceAccentColor;

  /// Label of the app language picker on the appearance settings screen. Independent of the brand lock: a brand that does not lock its locale respects this choice.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get appearanceLanguage;

  /// Option in the language picker meaning 'use the operating system locale'.
  ///
  /// In en, this message translates to:
  /// **'Follow device'**
  String get appearanceLanguageSystem;

  /// Explicit option to choose English in the language picker.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get appearanceLanguageEnglish;

  /// Explicit option to choose French in the language picker.
  ///
  /// In en, this message translates to:
  /// **'Français'**
  String get appearanceLanguageFrench;

  /// No description provided for @commonBackToSettings.
  ///
  /// In en, this message translates to:
  /// **'Back to Settings'**
  String get commonBackToSettings;

  /// No description provided for @commonCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get commonCancel;

  /// No description provided for @commonRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get commonRetry;

  /// No description provided for @desktopSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Desktop Settings'**
  String get desktopSettingsTitle;

  /// No description provided for @desktopHeading.
  ///
  /// In en, this message translates to:
  /// **'Desktop'**
  String get desktopHeading;

  /// No description provided for @desktopDescription.
  ///
  /// In en, this message translates to:
  /// **'Desktop-specific settings and file operations.'**
  String get desktopDescription;

  /// No description provided for @desktopFileOperations.
  ///
  /// In en, this message translates to:
  /// **'File Operations'**
  String get desktopFileOperations;

  /// No description provided for @desktopFileOperationsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage file operations and permissions'**
  String get desktopFileOperationsSubtitle;

  /// No description provided for @desktopGuiAutomation.
  ///
  /// In en, this message translates to:
  /// **'GUI Automation'**
  String get desktopGuiAutomation;

  /// No description provided for @desktopGuiAutomationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Runtime plugin. Off unless that runtime provides it.'**
  String get desktopGuiAutomationSubtitle;

  /// No description provided for @llmProviderSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'LLM Provider Settings'**
  String get llmProviderSettingsTitle;

  /// No description provided for @llmProviderHermesDescription.
  ///
  /// In en, this message translates to:
  /// **'This application uses Hermes Agent as the primary runtime. Chat and related features go through your local Hermes install.'**
  String get llmProviderHermesDescription;

  /// No description provided for @llmProviderOpenConfig.
  ///
  /// In en, this message translates to:
  /// **'Open Config'**
  String get llmProviderOpenConfig;

  /// No description provided for @llmProviderSystemStatus.
  ///
  /// In en, this message translates to:
  /// **'System Status'**
  String get llmProviderSystemStatus;

  /// No description provided for @llmProviderPrimaryRuntime.
  ///
  /// In en, this message translates to:
  /// **'Primary agent runtime'**
  String get llmProviderPrimaryRuntime;

  /// No description provided for @llmProviderSupportProviders.
  ///
  /// In en, this message translates to:
  /// **'Support model providers'**
  String get llmProviderSupportProviders;

  /// No description provided for @llmProviderSupportProvidersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Optional helpers such as Ollama or LM Studio'**
  String get llmProviderSupportProvidersSubtitle;

  /// No description provided for @visionSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Vision Settings'**
  String get visionSettingsTitle;

  /// No description provided for @visionServiceStatus.
  ///
  /// In en, this message translates to:
  /// **'Service Status'**
  String get visionServiceStatus;

  /// No description provided for @visionMainService.
  ///
  /// In en, this message translates to:
  /// **'Main Vision Service'**
  String get visionMainService;

  /// No description provided for @visionRegionCaptureService.
  ///
  /// In en, this message translates to:
  /// **'Region Capture Service'**
  String get visionRegionCaptureService;

  /// No description provided for @visionCameraCaptureService.
  ///
  /// In en, this message translates to:
  /// **'Camera Capture Service'**
  String get visionCameraCaptureService;

  /// No description provided for @visionOcrService.
  ///
  /// In en, this message translates to:
  /// **'OCR Engine Service'**
  String get visionOcrService;

  /// No description provided for @visionInitialized.
  ///
  /// In en, this message translates to:
  /// **'Initialized'**
  String get visionInitialized;

  /// No description provided for @visionNotInitialized.
  ///
  /// In en, this message translates to:
  /// **'Not initialized'**
  String get visionNotInitialized;

  /// No description provided for @visionCameraPreview.
  ///
  /// In en, this message translates to:
  /// **'Camera Preview'**
  String get visionCameraPreview;

  /// No description provided for @visionCameraPreviewNote.
  ///
  /// In en, this message translates to:
  /// **'Local-only preview (v4l2/ffmpeg). Frames are not saved or sent.'**
  String get visionCameraPreviewNote;

  /// No description provided for @visionTestResults.
  ///
  /// In en, this message translates to:
  /// **'Test Results'**
  String get visionTestResults;

  /// No description provided for @visionInitializeAll.
  ///
  /// In en, this message translates to:
  /// **'Initialize All Services'**
  String get visionInitializeAll;

  /// No description provided for @visionInitializing.
  ///
  /// In en, this message translates to:
  /// **'Initializing services...'**
  String get visionInitializing;

  /// No description provided for @visionInitComplete.
  ///
  /// In en, this message translates to:
  /// **'Initialization complete'**
  String get visionInitComplete;

  /// No description provided for @visionInitIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Some services did not start. See the results below.'**
  String get visionInitIncomplete;

  /// No description provided for @visionInitFailed.
  ///
  /// In en, this message translates to:
  /// **'Initialization failed: {error}'**
  String visionInitFailed(String error);

  /// No description provided for @visionResultInitialized.
  ///
  /// In en, this message translates to:
  /// **'✅ {service} initialized'**
  String visionResultInitialized(String service);

  /// No description provided for @visionResultError.
  ///
  /// In en, this message translates to:
  /// **'❌ {service}: {error}'**
  String visionResultError(String service, String error);

  /// No description provided for @visionLinuxCameraStarted.
  ///
  /// In en, this message translates to:
  /// **'✅ Linux camera capture started ({device})'**
  String visionLinuxCameraStarted(String device);

  /// No description provided for @visionLinuxCameraError.
  ///
  /// In en, this message translates to:
  /// **'❌ Linux camera: {error}'**
  String visionLinuxCameraError(String error);

  /// No description provided for @visionFatalError.
  ///
  /// In en, this message translates to:
  /// **'❌ Fatal error: {error}'**
  String visionFatalError(String error);

  /// No description provided for @meshTitle.
  ///
  /// In en, this message translates to:
  /// **'Device Mesh'**
  String get meshTitle;

  /// No description provided for @meshRevokeTitle.
  ///
  /// In en, this message translates to:
  /// **'Revoke device?'**
  String get meshRevokeTitle;

  /// No description provided for @meshRevokeBody.
  ///
  /// In en, this message translates to:
  /// **'Revoke {device}? The device will need to re-register to reconnect.'**
  String meshRevokeBody(String device);

  /// No description provided for @meshRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get meshRevoke;

  /// No description provided for @meshRevoked.
  ///
  /// In en, this message translates to:
  /// **'Device revoked'**
  String get meshRevoked;

  /// No description provided for @meshRevokeFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to revoke device'**
  String get meshRevokeFailed;

  /// No description provided for @meshThisDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get meshThisDevice;

  /// No description provided for @meshRegisteredDevices.
  ///
  /// In en, this message translates to:
  /// **'Registered devices'**
  String get meshRegisteredDevices;

  /// No description provided for @meshLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load devices'**
  String get meshLoadFailed;

  /// No description provided for @meshNoDevices.
  ///
  /// In en, this message translates to:
  /// **'No other devices registered.'**
  String get meshNoDevices;

  /// No description provided for @meshStatusConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected to cloud connector'**
  String get meshStatusConnected;

  /// No description provided for @meshStatusConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get meshStatusConnecting;

  /// No description provided for @meshStatusError.
  ///
  /// In en, this message translates to:
  /// **'Connection error'**
  String get meshStatusError;

  /// No description provided for @meshStatusDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get meshStatusDisconnected;

  /// No description provided for @meshUnknownPlatform.
  ///
  /// In en, this message translates to:
  /// **'unknown platform'**
  String get meshUnknownPlatform;

  /// No description provided for @meshNever.
  ///
  /// In en, this message translates to:
  /// **'never'**
  String get meshNever;

  /// No description provided for @meshOnline.
  ///
  /// In en, this message translates to:
  /// **'online'**
  String get meshOnline;

  /// No description provided for @meshLastSeen.
  ///
  /// In en, this message translates to:
  /// **'last seen {time}'**
  String meshLastSeen(String time);

  /// No description provided for @meshRuntimeAvailable.
  ///
  /// In en, this message translates to:
  /// **'runtime available'**
  String get meshRuntimeAvailable;

  /// No description provided for @commonConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get commonConnected;

  /// No description provided for @commonDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get commonDisconnected;

  /// No description provided for @connectionSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Connection Settings'**
  String get connectionSettingsTitle;

  /// No description provided for @connectionHeading.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get connectionHeading;

  /// No description provided for @connectionDescription.
  ///
  /// In en, this message translates to:
  /// **'Manage tunnel and daemon connections.'**
  String get connectionDescription;

  /// No description provided for @connectionDaemonSettings.
  ///
  /// In en, this message translates to:
  /// **'Daemon Settings'**
  String get connectionDaemonSettings;

  /// No description provided for @connectionDaemonSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Configure system tray daemon'**
  String get connectionDaemonSubtitle;

  /// No description provided for @connectionDeviceMeshSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Registered devices and cloud presence'**
  String get connectionDeviceMeshSubtitle;

  /// No description provided for @connectionStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Connection Status'**
  String get connectionStatusTitle;

  /// No description provided for @connectionStatusSubtitle.
  ///
  /// In en, this message translates to:
  /// **'View current connection status'**
  String get connectionStatusSubtitle;

  /// No description provided for @connectionRemoteHubTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote hub access'**
  String get connectionRemoteHubTitle;

  /// No description provided for @connectionRemoteHubSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Off by default. When on, the hub listens beyond this computer and every private endpoint requires a token. Applies after a restart.'**
  String get connectionRemoteHubSubtitle;

  /// No description provided for @connectionRemoteHubRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart the app to apply this change.'**
  String get connectionRemoteHubRestart;

  /// No description provided for @connectionRemoteHubTokenLabel.
  ///
  /// In en, this message translates to:
  /// **'Hub token (enter this on your phone)'**
  String get connectionRemoteHubTokenLabel;

  /// No description provided for @connectionRemoteHubTokenPending.
  ///
  /// In en, this message translates to:
  /// **'A token will be created when the app restarts.'**
  String get connectionRemoteHubTokenPending;

  /// No description provided for @connectionRemoteHubCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy token'**
  String get connectionRemoteHubCopy;

  /// No description provided for @connectionRemoteHubCopied.
  ///
  /// In en, this message translates to:
  /// **'Hub token copied.'**
  String get connectionRemoteHubCopied;

  /// No description provided for @connectionRerunWizard.
  ///
  /// In en, this message translates to:
  /// **'Re-run Setup Wizard'**
  String get connectionRerunWizard;

  /// No description provided for @connectionRerunWizardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Configure gateway connection again'**
  String get connectionRerunWizardSubtitle;

  /// No description provided for @connectionRerunWizardBody.
  ///
  /// In en, this message translates to:
  /// **'This will clear your saved setup configuration and restart the setup wizard. You will need to reconfigure your gateway connection.\n\nContinue?'**
  String get connectionRerunWizardBody;

  /// No description provided for @connectionClearAndRerun.
  ///
  /// In en, this message translates to:
  /// **'Clear & Re-run'**
  String get connectionClearAndRerun;

  /// No description provided for @connectionClearFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to clear setup data: {error}'**
  String connectionClearFailed(String error);

  /// No description provided for @daemonSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'System Tray Daemon Settings'**
  String get daemonSettingsTitle;

  /// No description provided for @daemonHeading.
  ///
  /// In en, this message translates to:
  /// **'System Tray Configuration'**
  String get daemonHeading;

  /// No description provided for @daemonDescription.
  ///
  /// In en, this message translates to:
  /// **'Configure the system tray daemon behavior and appearance'**
  String get daemonDescription;

  /// No description provided for @daemonNotAvailableYet.
  ///
  /// In en, this message translates to:
  /// **'Not available yet: the tray and connection settings below are not saved or applied. The values shown are defaults.'**
  String get daemonNotAvailableYet;

  /// No description provided for @daemonRealtimeStatus.
  ///
  /// In en, this message translates to:
  /// **'Real-time Connection Status'**
  String get daemonRealtimeStatus;

  /// No description provided for @daemonConnectionType.
  ///
  /// In en, this message translates to:
  /// **'Connection Type'**
  String get daemonConnectionType;

  /// No description provided for @daemonVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get daemonVersion;

  /// No description provided for @daemonAvailableModels.
  ///
  /// In en, this message translates to:
  /// **'Available Models'**
  String get daemonAvailableModels;

  /// No description provided for @daemonModelCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 model} other{{count} models}}'**
  String daemonModelCount(int count);

  /// No description provided for @daemonError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get daemonError;

  /// No description provided for @daemonLastUpdated.
  ///
  /// In en, this message translates to:
  /// **'Last updated: {time}'**
  String daemonLastUpdated(String time);

  /// No description provided for @daemonLoadingStatus.
  ///
  /// In en, this message translates to:
  /// **'Loading connection status...'**
  String get daemonLoadingStatus;

  /// No description provided for @daemonEnableTray.
  ///
  /// In en, this message translates to:
  /// **'Enable System Tray'**
  String get daemonEnableTray;

  /// No description provided for @daemonStartMinimized.
  ///
  /// In en, this message translates to:
  /// **'Start Minimized'**
  String get daemonStartMinimized;

  /// No description provided for @daemonStartMinimizedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Start application minimized to system tray'**
  String get daemonStartMinimizedSubtitle;

  /// No description provided for @daemonEnableNotifications.
  ///
  /// In en, this message translates to:
  /// **'Enable Notifications'**
  String get daemonEnableNotifications;

  /// No description provided for @daemonEnableNotificationsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show system notifications for important events'**
  String get daemonEnableNotificationsSubtitle;

  /// No description provided for @daemonAutoStart.
  ///
  /// In en, this message translates to:
  /// **'Auto-start Daemon'**
  String get daemonAutoStart;

  /// No description provided for @daemonAutoStartSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Automatically start tray daemon with system'**
  String get daemonAutoStartSubtitle;

  /// No description provided for @daemonTrayIconTheme.
  ///
  /// In en, this message translates to:
  /// **'Tray Icon Theme'**
  String get daemonTrayIconTheme;

  /// No description provided for @daemonTrayIconThemeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose icon style for system tray'**
  String get daemonTrayIconThemeSubtitle;

  /// No description provided for @themeMonochrome.
  ///
  /// In en, this message translates to:
  /// **'Monochrome'**
  String get themeMonochrome;

  /// No description provided for @daemonConnectionTimeout.
  ///
  /// In en, this message translates to:
  /// **'Connection Timeout'**
  String get daemonConnectionTimeout;

  /// No description provided for @daemonConnectionTimeoutSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Timeout for daemon connections (seconds)'**
  String get daemonConnectionTimeoutSubtitle;

  /// No description provided for @daemonHealthCheckInterval.
  ///
  /// In en, this message translates to:
  /// **'Health Check Interval'**
  String get daemonHealthCheckInterval;

  /// No description provided for @daemonHealthCheckIntervalSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Interval for daemon health checks (seconds)'**
  String get daemonHealthCheckIntervalSubtitle;

  /// No description provided for @commonRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get commonRefresh;

  /// No description provided for @commonClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get commonClose;

  /// No description provided for @commonClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get commonClear;

  /// No description provided for @commonErrorDetails.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String commonErrorDetails(String error);

  /// No description provided for @nodesTitle.
  ///
  /// In en, this message translates to:
  /// **'Nodes'**
  String get nodesTitle;

  /// No description provided for @nodesAgentRuntimes.
  ///
  /// In en, this message translates to:
  /// **'Agent Runtimes'**
  String get nodesAgentRuntimes;

  /// No description provided for @nodesNoAgentRuntimes.
  ///
  /// In en, this message translates to:
  /// **'No agent runtimes discovered'**
  String get nodesNoAgentRuntimes;

  /// No description provided for @nodesSupportProviders.
  ///
  /// In en, this message translates to:
  /// **'Support Providers'**
  String get nodesSupportProviders;

  /// No description provided for @nodesNoSupportProviders.
  ///
  /// In en, this message translates to:
  /// **'No support providers discovered'**
  String get nodesNoSupportProviders;

  /// No description provided for @nodesTailscaleDevices.
  ///
  /// In en, this message translates to:
  /// **'Tailscale Devices'**
  String get nodesTailscaleDevices;

  /// No description provided for @nodesNoTailscaleDevices.
  ///
  /// In en, this message translates to:
  /// **'No Tailscale devices discovered'**
  String get nodesNoTailscaleDevices;

  /// No description provided for @nodesLoadError.
  ///
  /// In en, this message translates to:
  /// **'Failed to load discovery data: {error}'**
  String nodesLoadError(String error);

  /// No description provided for @nodesRuntimeSwitchNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Discovered runtimes are listed for information. Switching the agent runtime from this screen is not available yet.'**
  String get nodesRuntimeSwitchNotAvailable;

  /// No description provided for @channelDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Channel Details'**
  String get channelDetailsTitle;

  /// No description provided for @channelNotFound.
  ///
  /// In en, this message translates to:
  /// **'Channel not found'**
  String get channelNotFound;

  /// No description provided for @channelBadgeNew.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get channelBadgeNew;

  /// No description provided for @channelBadgeRead.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get channelBadgeRead;

  /// No description provided for @channelStatistics.
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get channelStatistics;

  /// No description provided for @channelMessages.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get channelMessages;

  /// No description provided for @channelPlatform.
  ///
  /// In en, this message translates to:
  /// **'Platform'**
  String get channelPlatform;

  /// No description provided for @channelPlatformUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get channelPlatformUnknown;

  /// No description provided for @channelLastActivity.
  ///
  /// In en, this message translates to:
  /// **'Last Activity'**
  String get channelLastActivity;

  /// No description provided for @channelNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get channelNever;

  /// No description provided for @channelControls.
  ///
  /// In en, this message translates to:
  /// **'Controls'**
  String get channelControls;

  /// No description provided for @channelStart.
  ///
  /// In en, this message translates to:
  /// **'Start Channel'**
  String get channelStart;

  /// No description provided for @channelStop.
  ///
  /// In en, this message translates to:
  /// **'Stop Channel'**
  String get channelStop;

  /// No description provided for @channelReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get channelReconnect;

  /// No description provided for @channelViewLogs.
  ///
  /// In en, this message translates to:
  /// **'View Logs'**
  String get channelViewLogs;

  /// Subtitle on a channel control that is not wired to the gateway yet
  ///
  /// In en, this message translates to:
  /// **'Not available yet'**
  String get channelActionNotAvailable;

  /// No description provided for @channelControlsNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Per-channel controls are not available yet. Manage the gateway from the Instances screen.'**
  String get channelControlsNotAvailable;

  /// No description provided for @channelGatewayProfileCurrent.
  ///
  /// In en, this message translates to:
  /// **'Active gateway profile (current)'**
  String get channelGatewayProfileCurrent;

  /// No description provided for @channelGatewayProfile.
  ///
  /// In en, this message translates to:
  /// **'Gateway profile'**
  String get channelGatewayProfile;

  /// No description provided for @channelJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get channelJustNow;

  /// No description provided for @channelMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m ago'**
  String channelMinutesAgo(int minutes);

  /// No description provided for @channelHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{hours}h ago'**
  String channelHoursAgo(int hours);

  /// No description provided for @channelDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{days}d ago'**
  String channelDaysAgo(int days);

  /// No description provided for @usageTitle.
  ///
  /// In en, this message translates to:
  /// **'Usage'**
  String get usageTitle;

  /// No description provided for @usageActiveConcurrency.
  ///
  /// In en, this message translates to:
  /// **'Active Concurrency'**
  String get usageActiveConcurrency;

  /// No description provided for @usageOfLimit.
  ///
  /// In en, this message translates to:
  /// **'of {limit}'**
  String usageOfLimit(int limit);

  /// No description provided for @usageConcurrencySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Concurrent requests in flight'**
  String get usageConcurrencySubtitle;

  /// No description provided for @usageConcurrencyUtilization.
  ///
  /// In en, this message translates to:
  /// **'Concurrency utilization'**
  String get usageConcurrencyUtilization;

  /// No description provided for @usageDefaultLimitsNote.
  ///
  /// In en, this message translates to:
  /// **'Limits are built-in defaults per model, not your provider\'s actual limits.'**
  String get usageDefaultLimitsNote;

  /// No description provided for @usageNotAvailableYet.
  ///
  /// In en, this message translates to:
  /// **'Request rate, token rate and usage history are not available yet.'**
  String get usageNotAvailableYet;

  /// No description provided for @usageNoActiveModels.
  ///
  /// In en, this message translates to:
  /// **'No active models'**
  String get usageNoActiveModels;

  /// No description provided for @usagePerModelConcurrency.
  ///
  /// In en, this message translates to:
  /// **'Per-model concurrency'**
  String get usagePerModelConcurrency;

  /// No description provided for @logsTitle.
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get logsTitle;

  /// No description provided for @logsExport.
  ///
  /// In en, this message translates to:
  /// **'Export Logs'**
  String get logsExport;

  /// No description provided for @logsServiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Log service unavailable'**
  String get logsServiceUnavailable;

  /// No description provided for @logsExportedTo.
  ///
  /// In en, this message translates to:
  /// **'Logs exported to {path}'**
  String logsExportedTo(String path);

  /// No description provided for @logsCopied.
  ///
  /// In en, this message translates to:
  /// **'Logs copied to clipboard'**
  String get logsCopied;

  /// No description provided for @logsNoneFound.
  ///
  /// In en, this message translates to:
  /// **'No logs found'**
  String get logsNoneFound;

  /// No description provided for @logsAdjustFilters.
  ///
  /// In en, this message translates to:
  /// **'Try adjusting your filters'**
  String get logsAdjustFilters;

  /// No description provided for @logsNoneAvailable.
  ///
  /// In en, this message translates to:
  /// **'No logs available'**
  String get logsNoneAvailable;

  /// No description provided for @logsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load logs: {error}'**
  String logsLoadFailed(String error);

  /// No description provided for @logsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search logs...'**
  String get logsSearchHint;

  /// No description provided for @logsSeverity.
  ///
  /// In en, this message translates to:
  /// **'Severity'**
  String get logsSeverity;

  /// No description provided for @logsSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get logsSource;

  /// No description provided for @logsClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear All'**
  String get logsClearAll;

  /// No description provided for @logsViewDetails.
  ///
  /// In en, this message translates to:
  /// **'View details'**
  String get logsViewDetails;

  /// No description provided for @logsDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Log Details'**
  String get logsDetailsTitle;

  /// No description provided for @logsTimestamp.
  ///
  /// In en, this message translates to:
  /// **'Timestamp'**
  String get logsTimestamp;

  /// No description provided for @logsMessage.
  ///
  /// In en, this message translates to:
  /// **'Message'**
  String get logsMessage;

  /// No description provided for @logsError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get logsError;

  /// No description provided for @logsStackTrace.
  ///
  /// In en, this message translates to:
  /// **'Stack Trace'**
  String get logsStackTrace;

  /// No description provided for @logsFilterBySource.
  ///
  /// In en, this message translates to:
  /// **'Filter by Source'**
  String get logsFilterBySource;

  /// No description provided for @logsDetailLabel.
  ///
  /// In en, this message translates to:
  /// **'{label}:'**
  String logsDetailLabel(String label);

  /// No description provided for @commonRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get commonRemove;

  /// No description provided for @commonSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get commonSave;

  /// No description provided for @commonUnknownError.
  ///
  /// In en, this message translates to:
  /// **'Unknown error'**
  String get commonUnknownError;

  /// No description provided for @commonFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'{label}:'**
  String commonFieldLabel(String label);

  /// No description provided for @commonStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get commonStatus;

  /// No description provided for @commonError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get commonError;

  /// No description provided for @commonActions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get commonActions;

  /// No description provided for @commonName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get commonName;

  /// No description provided for @commonType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get commonType;

  /// No description provided for @commonMessages.
  ///
  /// In en, this message translates to:
  /// **'Messages'**
  String get commonMessages;

  /// No description provided for @commonNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get commonNever;

  /// No description provided for @timeJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get timeJustNow;

  /// No description provided for @timeSecondsAgo.
  ///
  /// In en, this message translates to:
  /// **'{seconds}s ago'**
  String timeSecondsAgo(int seconds);

  /// No description provided for @timeMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m ago'**
  String timeMinutesAgo(int minutes);

  /// No description provided for @timeHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{hours}h ago'**
  String timeHoursAgo(int hours);

  /// No description provided for @timeDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{days}d ago'**
  String timeDaysAgo(int days);

  /// No description provided for @agentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Agents'**
  String get agentsTitle;

  /// No description provided for @agentsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add Agent'**
  String get agentsAdd;

  /// No description provided for @agentsTabRegistry.
  ///
  /// In en, this message translates to:
  /// **'Registry'**
  String get agentsTabRegistry;

  /// No description provided for @agentsTabMonitor.
  ///
  /// In en, this message translates to:
  /// **'Monitor'**
  String get agentsTabMonitor;

  /// No description provided for @agentsTabAudit.
  ///
  /// In en, this message translates to:
  /// **'Audit'**
  String get agentsTabAudit;

  /// No description provided for @agentsAuditTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent action audit'**
  String get agentsAuditTitle;

  /// No description provided for @agentsAuditUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Local audit journal is unavailable on this platform'**
  String get agentsAuditUnavailable;

  /// No description provided for @agentsAuditEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No agent actions logged yet'**
  String get agentsAuditEmptyTitle;

  /// No description provided for @agentsAuditEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Reads, writes, and tool calls by agents will appear here and stay on this device until you export them.'**
  String get agentsAuditEmptyMessage;

  /// No description provided for @agentsAuditShowing.
  ///
  /// In en, this message translates to:
  /// **'Showing {count} local audit entries'**
  String agentsAuditShowing(int count);

  /// No description provided for @agentsAuditExportJson.
  ///
  /// In en, this message translates to:
  /// **'Export JSON'**
  String get agentsAuditExportJson;

  /// No description provided for @agentsAuditExportCsv.
  ///
  /// In en, this message translates to:
  /// **'Export CSV'**
  String get agentsAuditExportCsv;

  /// No description provided for @agentsAuditExported.
  ///
  /// In en, this message translates to:
  /// **'Audit trail saved as {filename}'**
  String agentsAuditExported(String filename);

  /// No description provided for @agentsAuditExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not export audit trail: {error}'**
  String agentsAuditExportFailed(String error);

  /// No description provided for @agentsAuditDataTouched.
  ///
  /// In en, this message translates to:
  /// **'Data touched'**
  String get agentsAuditDataTouched;

  /// No description provided for @agentsAuditAuthorizedBy.
  ///
  /// In en, this message translates to:
  /// **'Authorized by'**
  String get agentsAuditAuthorizedBy;

  /// No description provided for @agentsAuditAgent.
  ///
  /// In en, this message translates to:
  /// **'Agent'**
  String get agentsAuditAgent;

  /// No description provided for @agentsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Agents Registered'**
  String get agentsEmptyTitle;

  /// No description provided for @agentsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Agents will appear here when registered'**
  String get agentsEmptyMessage;

  /// No description provided for @agentsNoTask.
  ///
  /// In en, this message translates to:
  /// **'No task assigned'**
  String get agentsNoTask;

  /// No description provided for @agentsActivityCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed: {task}'**
  String agentsActivityCompleted(String task);

  /// No description provided for @agentsActivityFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed: {error}'**
  String agentsActivityFailed(String error);

  /// No description provided for @agentsActivityStarted.
  ///
  /// In en, this message translates to:
  /// **'Started: {task}'**
  String agentsActivityStarted(String task);

  /// No description provided for @agentsActivityTaskFallback.
  ///
  /// In en, this message translates to:
  /// **'task'**
  String get agentsActivityTaskFallback;

  /// No description provided for @agentsActivityErrorFallback.
  ///
  /// In en, this message translates to:
  /// **'unknown error'**
  String get agentsActivityErrorFallback;

  /// No description provided for @agentsRegistryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Agent registry is unavailable until the API backend is connected'**
  String get agentsRegistryUnavailable;

  /// No description provided for @agentsRegisterFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to register agent'**
  String get agentsRegisterFailed;

  /// No description provided for @agentsRegistered.
  ///
  /// In en, this message translates to:
  /// **'Registered {name}'**
  String agentsRegistered(String name);

  /// No description provided for @agentsEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit {name}'**
  String agentsEditTitle(String name);

  /// No description provided for @agentsUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to update {name}'**
  String agentsUpdateFailed(String name);

  /// No description provided for @agentsUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated {name}'**
  String agentsUpdated(String name);

  /// No description provided for @agentsRemoveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to remove {name}'**
  String agentsRemoveFailed(String name);

  /// No description provided for @agentsRemoved.
  ///
  /// In en, this message translates to:
  /// **'{name} removed'**
  String agentsRemoved(String name);

  /// No description provided for @agentsStatLastActive.
  ///
  /// In en, this message translates to:
  /// **'Last Active'**
  String get agentsStatLastActive;

  /// No description provided for @agentsStatusOnline.
  ///
  /// In en, this message translates to:
  /// **'ONLINE'**
  String get agentsStatusOnline;

  /// No description provided for @agentsStatusBusy.
  ///
  /// In en, this message translates to:
  /// **'BUSY'**
  String get agentsStatusBusy;

  /// No description provided for @agentsStatusOffline.
  ///
  /// In en, this message translates to:
  /// **'OFFLINE'**
  String get agentsStatusOffline;

  /// No description provided for @agentsStatusError.
  ///
  /// In en, this message translates to:
  /// **'ERROR'**
  String get agentsStatusError;

  /// No description provided for @agentsTotal.
  ///
  /// In en, this message translates to:
  /// **'Total Agents'**
  String get agentsTotal;

  /// No description provided for @agentsErrors.
  ///
  /// In en, this message translates to:
  /// **'Errors'**
  String get agentsErrors;

  /// No description provided for @agentsNoActivityTitle.
  ///
  /// In en, this message translates to:
  /// **'No Recent Activity'**
  String get agentsNoActivityTitle;

  /// No description provided for @agentsNoActivityMessage.
  ///
  /// In en, this message translates to:
  /// **'Agent activity will appear here'**
  String get agentsNoActivityMessage;

  /// No description provided for @agentsPause.
  ///
  /// In en, this message translates to:
  /// **'Pause Agent'**
  String get agentsPause;

  /// No description provided for @agentsResume.
  ///
  /// In en, this message translates to:
  /// **'Resume Agent'**
  String get agentsResume;

  /// No description provided for @agentsRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart Agent'**
  String get agentsRestart;

  /// No description provided for @agentsEditConfig.
  ///
  /// In en, this message translates to:
  /// **'Edit Configuration'**
  String get agentsEditConfig;

  /// No description provided for @agentsRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove Agent'**
  String get agentsRemove;

  /// No description provided for @agentsRemoveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to remove {name}?'**
  String agentsRemoveConfirm(String name);

  /// No description provided for @agentsRegisterTitle.
  ///
  /// In en, this message translates to:
  /// **'Register Agent'**
  String get agentsRegisterTitle;

  /// No description provided for @agentsRegister.
  ///
  /// In en, this message translates to:
  /// **'Register'**
  String get agentsRegister;

  /// No description provided for @agentsIdsRequired.
  ///
  /// In en, this message translates to:
  /// **'Subagent ID and parent agent ID are required'**
  String get agentsIdsRequired;

  /// No description provided for @agentsSubagentId.
  ///
  /// In en, this message translates to:
  /// **'Subagent ID'**
  String get agentsSubagentId;

  /// No description provided for @agentsParentId.
  ///
  /// In en, this message translates to:
  /// **'Parent Agent ID'**
  String get agentsParentId;

  /// No description provided for @agentsDisplayLabel.
  ///
  /// In en, this message translates to:
  /// **'Display Label'**
  String get agentsDisplayLabel;

  /// No description provided for @agentsTaskDescription.
  ///
  /// In en, this message translates to:
  /// **'Task Description'**
  String get agentsTaskDescription;

  /// No description provided for @agentDetailTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent Details'**
  String get agentDetailTitle;

  /// No description provided for @agentDetailNotFound.
  ///
  /// In en, this message translates to:
  /// **'Agent not found'**
  String get agentDetailNotFound;

  /// No description provided for @agentDetailIdValue.
  ///
  /// In en, this message translates to:
  /// **'ID: {id}'**
  String agentDetailIdValue(String id);

  /// No description provided for @agentDetailActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get agentDetailActivity;

  /// No description provided for @agentDetailLastUpdate.
  ///
  /// In en, this message translates to:
  /// **'Last Update'**
  String get agentDetailLastUpdate;

  /// No description provided for @agentDetailStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get agentDetailStart;

  /// No description provided for @agentDetailStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get agentDetailStop;

  /// No description provided for @agentDetailRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get agentDetailRestart;

  /// No description provided for @agentDetailInformation.
  ///
  /// In en, this message translates to:
  /// **'Information'**
  String get agentDetailInformation;

  /// Shown instead of Start/Stop/Restart when the active agent runtime (for example Hermes) cannot start or stop agents
  ///
  /// In en, this message translates to:
  /// **'Agent control is not available for this runtime yet'**
  String get agentControlNotAvailable;

  /// No description provided for @agentDetailId.
  ///
  /// In en, this message translates to:
  /// **'ID'**
  String get agentDetailId;

  /// No description provided for @agentStateIdle.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get agentStateIdle;

  /// No description provided for @agentStateStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting...'**
  String get agentStateStarting;

  /// No description provided for @agentStateRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get agentStateRunning;

  /// No description provided for @agentStateStopping.
  ///
  /// In en, this message translates to:
  /// **'Stopping...'**
  String get agentStateStopping;

  /// No description provided for @agentStateError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get agentStateError;

  /// No description provided for @agentStateOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get agentStateOffline;

  /// No description provided for @sessionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get sessionsTitle;

  /// No description provided for @sessionsRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh sessions'**
  String get sessionsRefresh;

  /// No description provided for @sessionsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Sessions'**
  String get sessionsEmptyTitle;

  /// No description provided for @sessionsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'No active sessions for this category.'**
  String get sessionsEmptyMessage;

  /// No description provided for @sessionsDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Session Details'**
  String get sessionsDetailsTitle;

  /// No description provided for @sessionsId.
  ///
  /// In en, this message translates to:
  /// **'Session ID'**
  String get sessionsId;

  /// No description provided for @sessionsUserOrAgent.
  ///
  /// In en, this message translates to:
  /// **'User/Agent'**
  String get sessionsUserOrAgent;

  /// No description provided for @sessionsDurationHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String sessionsDurationHoursMinutes(int hours, int minutes);

  /// No description provided for @sessionsDurationMinutesSeconds.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m {seconds}s'**
  String sessionsDurationMinutesSeconds(int minutes, int seconds);

  /// No description provided for @sessionsDurationSeconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds}s'**
  String sessionsDurationSeconds(int seconds);

  /// No description provided for @sessionsTerminateTitle.
  ///
  /// In en, this message translates to:
  /// **'Terminate Session'**
  String get sessionsTerminateTitle;

  /// No description provided for @sessionsTerminateConfirm.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to terminate session {id}?\n\nThis will disconnect {who} and cannot be undone.'**
  String sessionsTerminateConfirm(String id, String who);

  /// No description provided for @sessionsServiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Session service unavailable'**
  String get sessionsServiceUnavailable;

  /// No description provided for @sessionsTerminated.
  ///
  /// In en, this message translates to:
  /// **'Session {id} terminated'**
  String sessionsTerminated(String id);

  /// No description provided for @sessionsTerminateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to terminate session {id}'**
  String sessionsTerminateFailed(String id);

  /// No description provided for @sessionsTerminate.
  ///
  /// In en, this message translates to:
  /// **'Terminate'**
  String get sessionsTerminate;

  /// No description provided for @sessionsViewDetails.
  ///
  /// In en, this message translates to:
  /// **'View details'**
  String get sessionsViewDetails;

  /// No description provided for @sessionsTerminateTooltip.
  ///
  /// In en, this message translates to:
  /// **'Terminate session'**
  String get sessionsTerminateTooltip;

  /// No description provided for @channelsTitle.
  ///
  /// In en, this message translates to:
  /// **'Channels'**
  String get channelsTitle;

  /// No description provided for @channelsRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh channels'**
  String get channelsRefresh;

  /// No description provided for @channelsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Failed to load channels: {error}'**
  String channelsLoadError(String error);

  /// No description provided for @channelsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Channels'**
  String get channelsEmptyTitle;

  /// No description provided for @channelsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'No communication channels are currently available.'**
  String get channelsEmptyMessage;

  /// No description provided for @channelsMessageCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 message} other{{count} messages}}'**
  String channelsMessageCount(int count);

  /// No description provided for @homeSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get homeSettings;

  /// No description provided for @homeNoAgentTitle.
  ///
  /// In en, this message translates to:
  /// **'No Agent Connected'**
  String get homeNoAgentTitle;

  /// No description provided for @homeNoAgentBanner.
  ///
  /// In en, this message translates to:
  /// **'Configure an agent runtime in Settings to enable AI responses and desktop control.'**
  String get homeNoAgentBanner;

  /// No description provided for @homeStatusConfigured.
  ///
  /// In en, this message translates to:
  /// **'Configured'**
  String get homeStatusConfigured;

  /// No description provided for @homeStatusOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get homeStatusOffline;

  /// No description provided for @homeNoAgentStandalone.
  ///
  /// In en, this message translates to:
  /// **'Configure an agent runtime in Settings to get started, or use the avatar and local features while offline.'**
  String get homeNoAgentStandalone;

  /// No description provided for @homeOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get homeOpenSettings;

  /// No description provided for @homeConfigureManually.
  ///
  /// In en, this message translates to:
  /// **'Configure connection manually'**
  String get homeConfigureManually;

  /// No description provided for @homeMessagePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Message {name}...'**
  String homeMessagePlaceholder(String name);

  /// No description provided for @homePillarAvatar.
  ///
  /// In en, this message translates to:
  /// **'Avatar'**
  String get homePillarAvatar;

  /// No description provided for @homePillarTools.
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get homePillarTools;

  /// No description provided for @homePillarMood.
  ///
  /// In en, this message translates to:
  /// **'Mood'**
  String get homePillarMood;

  /// No description provided for @homeMoodTitle.
  ///
  /// In en, this message translates to:
  /// **'{possessive} Mood'**
  String homeMoodTitle(String possessive, String name);

  /// No description provided for @homeMoodNotReady.
  ///
  /// In en, this message translates to:
  /// **'Personality engine not ready yet.'**
  String get homeMoodNotReady;

  /// No description provided for @homeMoodAgent.
  ///
  /// In en, this message translates to:
  /// **'Agent: {name}'**
  String homeMoodAgent(String name);

  /// No description provided for @homeTraitFormality.
  ///
  /// In en, this message translates to:
  /// **'Formality'**
  String get homeTraitFormality;

  /// No description provided for @homeTraitHumor.
  ///
  /// In en, this message translates to:
  /// **'Humor'**
  String get homeTraitHumor;

  /// No description provided for @homeTraitEnthusiasm.
  ///
  /// In en, this message translates to:
  /// **'Enthusiasm'**
  String get homeTraitEnthusiasm;

  /// No description provided for @homeTraitEmpathy.
  ///
  /// In en, this message translates to:
  /// **'Empathy'**
  String get homeTraitEmpathy;

  /// No description provided for @homeMoodEvolution.
  ///
  /// In en, this message translates to:
  /// **'Evolution: {stage}'**
  String homeMoodEvolution(String stage);

  /// No description provided for @homeToolsTitle.
  ///
  /// In en, this message translates to:
  /// **'What {name} Can Do'**
  String homeToolsTitle(String name);

  /// No description provided for @homeToolsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'As reported by your connected agent runtime'**
  String get homeToolsSubtitle;

  /// No description provided for @homeToolDesktop.
  ///
  /// In en, this message translates to:
  /// **'Desktop Control'**
  String get homeToolDesktop;

  /// No description provided for @homeToolDesktopDescription.
  ///
  /// In en, this message translates to:
  /// **'Click, type, scroll, drag on your PC'**
  String get homeToolDesktopDescription;

  /// No description provided for @homeToolVision.
  ///
  /// In en, this message translates to:
  /// **'Vision'**
  String get homeToolVision;

  /// No description provided for @homeToolVisionDescription.
  ///
  /// In en, this message translates to:
  /// **'See and analyze your screen'**
  String get homeToolVisionDescription;

  /// No description provided for @homeToolVoice.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get homeToolVoice;

  /// No description provided for @homeToolVoiceDescription.
  ///
  /// In en, this message translates to:
  /// **'Speak and listen'**
  String get homeToolVoiceDescription;

  /// No description provided for @homeToolWebSearch.
  ///
  /// In en, this message translates to:
  /// **'Web Search'**
  String get homeToolWebSearch;

  /// No description provided for @homeToolWebSearchDescription.
  ///
  /// In en, this message translates to:
  /// **'Search and extract web content'**
  String get homeToolWebSearchDescription;

  /// No description provided for @homeToolRequiresAgent.
  ///
  /// In en, this message translates to:
  /// **'Requires agent connection'**
  String get homeToolRequiresAgent;

  /// No description provided for @homeToolCode.
  ///
  /// In en, this message translates to:
  /// **'Code Execution'**
  String get homeToolCode;

  /// No description provided for @homeToolCodeDescription.
  ///
  /// In en, this message translates to:
  /// **'Run Python, shell, and Dart scripts'**
  String get homeToolCodeDescription;

  /// No description provided for @homeToolAvailable.
  ///
  /// In en, this message translates to:
  /// **'available'**
  String get homeToolAvailable;

  /// No description provided for @homeToolUnavailable.
  ///
  /// In en, this message translates to:
  /// **'unavailable'**
  String get homeToolUnavailable;

  /// No description provided for @homeToolNotReported.
  ///
  /// In en, this message translates to:
  /// **'Your agent runtime does not report this tool'**
  String get homeToolNotReported;

  /// No description provided for @brainInsightsTitle.
  ///
  /// In en, this message translates to:
  /// **'Brain Insights'**
  String get brainInsightsTitle;

  /// No description provided for @brainInsightsJournalTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent activity journal'**
  String get brainInsightsJournalTitle;

  /// No description provided for @brainInsightsJournalSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Actions your agent took, recorded on this device.'**
  String get brainInsightsJournalSubtitle;

  /// No description provided for @brainInsightsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No agent actions recorded yet. Tool use in chat appears here.'**
  String get brainInsightsEmpty;

  /// No description provided for @brainInsightsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not read the activity journal.'**
  String get brainInsightsLoadError;

  /// No description provided for @brainInsightsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The activity journal is not available on this device.'**
  String get brainInsightsUnavailable;

  /// No description provided for @constructionLinkOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open {url}'**
  String constructionLinkOpenFailed(String url);

  /// No description provided for @mobileConnectTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect this phone'**
  String get mobileConnectTitle;

  /// No description provided for @mobileConnectIntro.
  ///
  /// In en, this message translates to:
  /// **'Your desktop app is the hub. This phone does not install Hermes — it joins that hub.'**
  String get mobileConnectIntro;

  /// No description provided for @mobileTailscaleTitle.
  ///
  /// In en, this message translates to:
  /// **'Self-Hosted via Tailscale'**
  String get mobileTailscaleTitle;

  /// No description provided for @mobileTailscaleDescription.
  ///
  /// In en, this message translates to:
  /// **'Reach the desktop hub on your tailnet. Install Tailscale on this phone first.'**
  String get mobileTailscaleDescription;

  /// No description provided for @mobileHubHostLabel.
  ///
  /// In en, this message translates to:
  /// **'Desktop Tailscale MagicDNS name'**
  String get mobileHubHostLabel;

  /// No description provided for @mobileHubHostHelper.
  ///
  /// In en, this message translates to:
  /// **'Same tailnet as the PC. Android allows cleartext only to *.ts.net.'**
  String get mobileHubHostHelper;

  /// No description provided for @mobileHubConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect to desktop hub'**
  String get mobileHubConnect;

  /// No description provided for @mobileHubTokenLabel.
  ///
  /// In en, this message translates to:
  /// **'Hub token'**
  String get mobileHubTokenLabel;

  /// No description provided for @mobileHubTokenHelper.
  ///
  /// In en, this message translates to:
  /// **'Copy this from desktop Settings → Connections → Remote hub access. Needed for chat through a remote hub.'**
  String get mobileHubTokenHelper;

  /// No description provided for @mobileHubRemoteAccessNote.
  ///
  /// In en, this message translates to:
  /// **'By default the desktop hub only accepts this computer. On the PC, open Settings → Connections and turn on Remote hub access, then restart the desktop app and enter its hub token here.'**
  String get mobileHubRemoteAccessNote;

  /// No description provided for @welcomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your agent companion.\nFully offline until you choose to connect.'**
  String get welcomeSubtitle;

  /// No description provided for @welcomeHint.
  ///
  /// In en, this message translates to:
  /// **'Type a message below or tap /new to start fresh. Connect an agent runtime in Settings for AI responses and agent features.'**
  String get welcomeHint;

  /// No description provided for @messageInputPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Type your message...'**
  String get messageInputPlaceholder;

  /// No description provided for @messageInputNewChat.
  ///
  /// In en, this message translates to:
  /// **'New Chat'**
  String get messageInputNewChat;

  /// No description provided for @messageInputNoModels.
  ///
  /// In en, this message translates to:
  /// **'No models available'**
  String get messageInputNoModels;

  /// No description provided for @messageInputSelectModel.
  ///
  /// In en, this message translates to:
  /// **'Select model'**
  String get messageInputSelectModel;

  /// No description provided for @messageCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get messageCopied;

  /// No description provided for @commonStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get commonStart;

  /// No description provided for @commonStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get commonStop;

  /// No description provided for @commonRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get commonRestart;

  /// No description provided for @commonDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get commonDelete;

  /// No description provided for @commonEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get commonEdit;

  /// No description provided for @commonCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get commonCreate;

  /// No description provided for @commonEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get commonEnable;

  /// No description provided for @commonDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable'**
  String get commonDisable;

  /// No description provided for @commonDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get commonDescription;

  /// No description provided for @commonCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get commonCategory;

  /// No description provided for @commonApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get commonApply;

  /// No description provided for @cronTitle.
  ///
  /// In en, this message translates to:
  /// **'Cron Jobs'**
  String get cronTitle;

  /// No description provided for @cronAddJob.
  ///
  /// In en, this message translates to:
  /// **'Add Job'**
  String get cronAddJob;

  /// No description provided for @cronEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Cron Jobs'**
  String get cronEmptyTitle;

  /// No description provided for @cronEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Create scheduled tasks to automate maintenance'**
  String get cronEmptyMessage;

  /// No description provided for @cronTriggered.
  ///
  /// In en, this message translates to:
  /// **'Triggered: {name}'**
  String cronTriggered(String name);

  /// Snackbar when running a cron job now fails.
  ///
  /// In en, this message translates to:
  /// **'Could not run: {name}'**
  String cronRunFailed(String name);

  /// No description provided for @cronDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete Scheduled Job'**
  String get cronDeleteTitle;

  /// No description provided for @cronDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete \"{name}\"? This action cannot be undone.'**
  String cronDeleteConfirm(String name);

  /// No description provided for @cronDeleted.
  ///
  /// In en, this message translates to:
  /// **'Job deleted successfully'**
  String get cronDeleted;

  /// No description provided for @cronDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete job'**
  String get cronDeleteFailed;

  /// No description provided for @cronEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Scheduled Job'**
  String get cronEditTitle;

  /// No description provided for @cronCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Scheduled Job'**
  String get cronCreateTitle;

  /// No description provided for @cronJobName.
  ///
  /// In en, this message translates to:
  /// **'Job Name'**
  String get cronJobName;

  /// No description provided for @cronJobNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Daily Briefing'**
  String get cronJobNameHint;

  /// No description provided for @cronJobNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter a job name'**
  String get cronJobNameRequired;

  /// No description provided for @cronSchedule.
  ///
  /// In en, this message translates to:
  /// **'Schedule Expression / Interval'**
  String get cronSchedule;

  /// No description provided for @cronScheduleHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 30m, every 2h, or 0 9 * * *'**
  String get cronScheduleHint;

  /// No description provided for @cronScheduleRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter a schedule'**
  String get cronScheduleRequired;

  /// No description provided for @cronExecutionMode.
  ///
  /// In en, this message translates to:
  /// **'Execution Mode'**
  String get cronExecutionMode;

  /// No description provided for @cronModeAgent.
  ///
  /// In en, this message translates to:
  /// **'LLM Agent'**
  String get cronModeAgent;

  /// No description provided for @cronModeScript.
  ///
  /// In en, this message translates to:
  /// **'Script Only (Watchdog)'**
  String get cronModeScript;

  /// No description provided for @cronPrompt.
  ///
  /// In en, this message translates to:
  /// **'Agent Instruction / Prompt'**
  String get cronPrompt;

  /// No description provided for @cronPromptHint.
  ///
  /// In en, this message translates to:
  /// **'Describe the task the agent should perform periodically...'**
  String get cronPromptHint;

  /// No description provided for @cronPromptRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter instructions or attach a script'**
  String get cronPromptRequired;

  /// No description provided for @cronScriptRequiredLabel.
  ///
  /// In en, this message translates to:
  /// **'Script File (Required)'**
  String get cronScriptRequiredLabel;

  /// No description provided for @cronScriptOptionalLabel.
  ///
  /// In en, this message translates to:
  /// **'Script File (Optional)'**
  String get cronScriptOptionalLabel;

  /// No description provided for @cronScriptHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. backup-vault.sh'**
  String get cronScriptHint;

  /// No description provided for @cronScriptHelper.
  ///
  /// In en, this message translates to:
  /// **'Scripts must live under ~/.hermes/scripts/'**
  String get cronScriptHelper;

  /// No description provided for @cronScriptRequired.
  ///
  /// In en, this message translates to:
  /// **'Script file is required in Watchdog mode'**
  String get cronScriptRequired;

  /// No description provided for @cronWorkdir.
  ///
  /// In en, this message translates to:
  /// **'Workspace Directory (Optional)'**
  String get cronWorkdir;

  /// No description provided for @cronWorkdirHint.
  ///
  /// In en, this message translates to:
  /// **'Absolute path to project directory'**
  String get cronWorkdirHint;

  /// No description provided for @cronWorkdirHelper.
  ///
  /// In en, this message translates to:
  /// **'Injects project-level AGENTS.md/CLAUDE.md context'**
  String get cronWorkdirHelper;

  /// No description provided for @cronUpdated.
  ///
  /// In en, this message translates to:
  /// **'Job updated successfully'**
  String get cronUpdated;

  /// No description provided for @cronCreated.
  ///
  /// In en, this message translates to:
  /// **'Job created successfully'**
  String get cronCreated;

  /// No description provided for @cronSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save scheduled job'**
  String get cronSaveFailed;

  /// No description provided for @cronScheduleLabel.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get cronScheduleLabel;

  /// No description provided for @cronNextRun.
  ///
  /// In en, this message translates to:
  /// **'Next run'**
  String get cronNextRun;

  /// No description provided for @cronLastRun.
  ///
  /// In en, this message translates to:
  /// **'Last run'**
  String get cronLastRun;

  /// No description provided for @cronMode.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get cronMode;

  /// No description provided for @cronModeWatchdog.
  ///
  /// In en, this message translates to:
  /// **'Watchdog (No Agent)'**
  String get cronModeWatchdog;

  /// No description provided for @cronWorkdirLabel.
  ///
  /// In en, this message translates to:
  /// **'Workdir'**
  String get cronWorkdirLabel;

  /// No description provided for @cronRunNow.
  ///
  /// In en, this message translates to:
  /// **'Run Now'**
  String get cronRunNow;

  /// No description provided for @skillsTitle.
  ///
  /// In en, this message translates to:
  /// **'Skills'**
  String get skillsTitle;

  /// No description provided for @skillsRegisterTitle.
  ///
  /// In en, this message translates to:
  /// **'Register Skill'**
  String get skillsRegisterTitle;

  /// No description provided for @skillsTabRegistry.
  ///
  /// In en, this message translates to:
  /// **'Registry'**
  String get skillsTabRegistry;

  /// No description provided for @skillsTabCategories.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get skillsTabCategories;

  /// No description provided for @skillsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Skills Registered'**
  String get skillsEmptyTitle;

  /// No description provided for @skillsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Skills will appear here when registered'**
  String get skillsEmptyMessage;

  /// No description provided for @skillsServiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Skill service is unavailable on this platform'**
  String get skillsServiceUnavailable;

  /// No description provided for @skillsRegistered.
  ///
  /// In en, this message translates to:
  /// **'Registered skill {name}'**
  String skillsRegistered(String name);

  /// No description provided for @skillsRegisterFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to register skill: {error}'**
  String skillsRegisterFailed(String error);

  /// No description provided for @skillsByCategory.
  ///
  /// In en, this message translates to:
  /// **'Skills by category'**
  String get skillsByCategory;

  /// No description provided for @skillsCountInCategory.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 skill} other{{count} skills}}'**
  String skillsCountInCategory(int count);

  /// No description provided for @skillsFileCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file} other{{count} files}}'**
  String skillsFileCount(int count);

  /// No description provided for @skillsModified.
  ///
  /// In en, this message translates to:
  /// **'Modified {when}'**
  String skillsModified(String when);

  /// No description provided for @skillsNameDescriptionRequired.
  ///
  /// In en, this message translates to:
  /// **'Name and description are required'**
  String get skillsNameDescriptionRequired;

  /// No description provided for @skillsCreatesUnder.
  ///
  /// In en, this message translates to:
  /// **'Creates SKILL.md under {directory}'**
  String skillsCreatesUnder(String directory);

  /// No description provided for @instancesTitle.
  ///
  /// In en, this message translates to:
  /// **'Instances'**
  String get instancesTitle;

  /// No description provided for @instancesRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh instances'**
  String get instancesRefresh;

  /// No description provided for @instancesNotStarted.
  ///
  /// In en, this message translates to:
  /// **'Not started'**
  String get instancesNotStarted;

  /// No description provided for @instancesUptimeDaysHours.
  ///
  /// In en, this message translates to:
  /// **'{days}d {hours}h'**
  String instancesUptimeDaysHours(int days, int hours);

  /// No description provided for @instancesStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to start gateway'**
  String get instancesStartFailed;

  /// No description provided for @instancesStopFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to stop gateway'**
  String get instancesStopFailed;

  /// No description provided for @instancesRestartFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to restart gateway'**
  String get instancesRestartFailed;

  /// No description provided for @instancesNoGatewayState.
  ///
  /// In en, this message translates to:
  /// **'No gateway state available'**
  String get instancesNoGatewayState;

  /// No description provided for @instancesGatewayProcess.
  ///
  /// In en, this message translates to:
  /// **'Gateway Process'**
  String get instancesGatewayProcess;

  /// No description provided for @instancesModelInstances.
  ///
  /// In en, this message translates to:
  /// **'Model Instances'**
  String get instancesModelInstances;

  /// No description provided for @instancesPort.
  ///
  /// In en, this message translates to:
  /// **'Port {port}'**
  String instancesPort(String port);

  /// No description provided for @instancesUptime.
  ///
  /// In en, this message translates to:
  /// **'Uptime: {uptime}'**
  String instancesUptime(String uptime);

  /// No description provided for @instancesRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get instancesRequests;

  /// No description provided for @instancesUtilized.
  ///
  /// In en, this message translates to:
  /// **'{percent}% utilized'**
  String instancesUtilized(int percent);

  /// No description provided for @instancesHermesEnabledSnack.
  ///
  /// In en, this message translates to:
  /// **'Hermes Agent enabled — chat will use Hermes'**
  String get instancesHermesEnabledSnack;

  /// No description provided for @instancesHermesDisabledSnack.
  ///
  /// In en, this message translates to:
  /// **'Switched back to default gateway'**
  String get instancesHermesDisabledSnack;

  /// No description provided for @instancesHermesApplyFailed.
  ///
  /// In en, this message translates to:
  /// **'Hermes settings saved, but the connection could not be switched: {error}'**
  String instancesHermesApplyFailed(String error);

  /// No description provided for @instancesHermesSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the Hermes settings: {error}'**
  String instancesHermesSaveFailed(String error);

  /// No description provided for @instancesHermesTitle.
  ///
  /// In en, this message translates to:
  /// **'Hermes Agent'**
  String get instancesHermesTitle;

  /// No description provided for @instancesHermesActive.
  ///
  /// In en, this message translates to:
  /// **'Active — routing chat through Hermes API server'**
  String get instancesHermesActive;

  /// No description provided for @instancesHermesInactive.
  ///
  /// In en, this message translates to:
  /// **'Disabled — using the default Hermes gateway'**
  String get instancesHermesInactive;

  /// No description provided for @instancesHermesEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable Hermes Agent'**
  String get instancesHermesEnable;

  /// No description provided for @instancesHermesEnableSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Route chat through Hermes for tool use, file ops, web search, and code execution'**
  String get instancesHermesEnableSubtitle;

  /// No description provided for @instancesHermesUrl.
  ///
  /// In en, this message translates to:
  /// **'Hermes API URL'**
  String get instancesHermesUrl;

  /// No description provided for @instancesApiKeyOptional.
  ///
  /// In en, this message translates to:
  /// **'API Key (optional)'**
  String get instancesApiKeyOptional;

  /// No description provided for @instancesApiKeyHint.
  ///
  /// In en, this message translates to:
  /// **'Leave empty for local-only use'**
  String get instancesApiKeyHint;

  /// No description provided for @instancesTestConnection.
  ///
  /// In en, this message translates to:
  /// **'Test Connection'**
  String get instancesTestConnection;

  /// No description provided for @instancesRuntimeSection.
  ///
  /// In en, this message translates to:
  /// **'Agent Runtime'**
  String get instancesRuntimeSection;

  /// No description provided for @instancesRuntimeEndpoint.
  ///
  /// In en, this message translates to:
  /// **'Endpoint: {url}'**
  String instancesRuntimeEndpoint(String url);

  /// No description provided for @instancesRuntimeNoRuntime.
  ///
  /// In en, this message translates to:
  /// **'No agent runtime is selected. Enable Hermes Agent below to connect.'**
  String get instancesRuntimeNoRuntime;

  /// No description provided for @instancesRuntimeControlUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Starting and stopping the agent runtime from the app is not available yet. Start it on its host, then refresh.'**
  String get instancesRuntimeControlUnavailable;

  /// No description provided for @instancesNoModels.
  ///
  /// In en, this message translates to:
  /// **'No model providers found on this device.'**
  String get instancesNoModels;

  /// No description provided for @instancesModelsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not scan model providers: {error}'**
  String instancesModelsLoadFailed(String error);

  /// No description provided for @runtimeStatusConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get runtimeStatusConnected;

  /// No description provided for @runtimeStatusUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Not reachable'**
  String get runtimeStatusUnreachable;

  /// No description provided for @runtimeStatusNotConfigured.
  ///
  /// In en, this message translates to:
  /// **'Not configured'**
  String get runtimeStatusNotConfigured;

  /// No description provided for @overviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get overviewTitle;

  /// No description provided for @overviewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Agent runtime status, where the app connects, and a fast health read.'**
  String get overviewSubtitle;

  /// No description provided for @overviewVoiceTitle.
  ///
  /// In en, this message translates to:
  /// **'Voice Companion'**
  String get overviewVoiceTitle;

  /// No description provided for @overviewVoiceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Voice conversation service is only wired on desktop builds right now.'**
  String get overviewVoiceUnavailable;

  /// No description provided for @overviewAccessTitle.
  ///
  /// In en, this message translates to:
  /// **'Runtime Access'**
  String get overviewAccessTitle;

  /// No description provided for @overviewAccessDescription.
  ///
  /// In en, this message translates to:
  /// **'Where the app connects and whether it sends an API key.'**
  String get overviewAccessDescription;

  /// No description provided for @overviewRuntime.
  ///
  /// In en, this message translates to:
  /// **'Runtime'**
  String get overviewRuntime;

  /// No description provided for @overviewNoRuntime.
  ///
  /// In en, this message translates to:
  /// **'No agent runtime selected'**
  String get overviewNoRuntime;

  /// No description provided for @overviewRuntimeUrl.
  ///
  /// In en, this message translates to:
  /// **'Runtime URL'**
  String get overviewRuntimeUrl;

  /// No description provided for @overviewApiKey.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get overviewApiKey;

  /// No description provided for @overviewApiKeySet.
  ///
  /// In en, this message translates to:
  /// **'Set'**
  String get overviewApiKeySet;

  /// No description provided for @overviewApiKeyNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get overviewApiKeyNotSet;

  /// No description provided for @overviewCheckConnection.
  ///
  /// In en, this message translates to:
  /// **'Check connection'**
  String get overviewCheckConnection;

  /// No description provided for @overviewSnapshotTitle.
  ///
  /// In en, this message translates to:
  /// **'Snapshot'**
  String get overviewSnapshotTitle;

  /// No description provided for @overviewSnapshotDescription.
  ///
  /// In en, this message translates to:
  /// **'Result of the latest health check from this screen.'**
  String get overviewSnapshotDescription;

  /// No description provided for @overviewStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get overviewStatus;

  /// No description provided for @overviewLastChecked.
  ///
  /// In en, this message translates to:
  /// **'Last checked'**
  String get overviewLastChecked;

  /// No description provided for @overviewNotCheckedYet.
  ///
  /// In en, this message translates to:
  /// **'Not checked yet'**
  String get overviewNotCheckedYet;

  /// No description provided for @overviewModelsReported.
  ///
  /// In en, this message translates to:
  /// **'Models reported'**
  String get overviewModelsReported;

  /// No description provided for @overviewLastError.
  ///
  /// In en, this message translates to:
  /// **'Last error'**
  String get overviewLastError;

  /// No description provided for @commonBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get commonBack;

  /// No description provided for @commonReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get commonReset;

  /// No description provided for @commonSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get commonSelect;

  /// No description provided for @avatarStateIdle.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get avatarStateIdle;

  /// No description provided for @avatarStateThinking.
  ///
  /// In en, this message translates to:
  /// **'Thinking'**
  String get avatarStateThinking;

  /// No description provided for @avatarStateWorking.
  ///
  /// In en, this message translates to:
  /// **'Working'**
  String get avatarStateWorking;

  /// No description provided for @avatarStateHappy.
  ///
  /// In en, this message translates to:
  /// **'Happy'**
  String get avatarStateHappy;

  /// No description provided for @avatarSizeSmall.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get avatarSizeSmall;

  /// No description provided for @avatarSizeMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get avatarSizeMedium;

  /// No description provided for @avatarSizeLarge.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get avatarSizeLarge;

  /// No description provided for @avatarGlowEffect.
  ///
  /// In en, this message translates to:
  /// **'Glow Effect'**
  String get avatarGlowEffect;

  /// No description provided for @avatarGlowSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Enable pulsing glow effect around avatar'**
  String get avatarGlowSubtitle;

  /// No description provided for @avatarStageCuriousExplorer.
  ///
  /// In en, this message translates to:
  /// **'Curious Explorer'**
  String get avatarStageCuriousExplorer;

  /// No description provided for @avatarStageCuriousExplorerInitial.
  ///
  /// In en, this message translates to:
  /// **'Curious Explorer (Initial)'**
  String get avatarStageCuriousExplorerInitial;

  /// No description provided for @avatarStageKnowledgeSeeker.
  ///
  /// In en, this message translates to:
  /// **'Knowledge Seeker'**
  String get avatarStageKnowledgeSeeker;

  /// No description provided for @avatarStageWiseCompanion.
  ///
  /// In en, this message translates to:
  /// **'Wise Companion'**
  String get avatarStageWiseCompanion;

  /// No description provided for @avatarStageEnlightenedGuide.
  ///
  /// In en, this message translates to:
  /// **'Enlightened Guide'**
  String get avatarStageEnlightenedGuide;

  /// No description provided for @avatarSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Avatar Settings'**
  String get avatarSettingsTitle;

  /// No description provided for @avatarInitFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to initialize avatar service: {error}'**
  String avatarInitFailed(String error);

  /// No description provided for @avatarSaved.
  ///
  /// In en, this message translates to:
  /// **'Avatar settings saved successfully'**
  String get avatarSaved;

  /// No description provided for @avatarSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save settings: {error}'**
  String avatarSaveFailed(String error);

  /// No description provided for @avatarEvolutionReasonMissing.
  ///
  /// In en, this message translates to:
  /// **'Please provide a reason for evolution'**
  String get avatarEvolutionReasonMissing;

  /// No description provided for @avatarEvolutionApproved.
  ///
  /// In en, this message translates to:
  /// **'Evolution to {stage} approved! Your avatar has evolved.'**
  String avatarEvolutionApproved(String stage);

  /// No description provided for @avatarEvolutionDenied.
  ///
  /// In en, this message translates to:
  /// **'Evolution request denied: {reason}'**
  String avatarEvolutionDenied(String reason);

  /// No description provided for @avatarEvolutionFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to request evolution: {error}'**
  String avatarEvolutionFailed(String error);

  /// No description provided for @avatarSaveSettings.
  ///
  /// In en, this message translates to:
  /// **'Save Settings'**
  String get avatarSaveSettings;

  /// No description provided for @avatarLivePreview.
  ///
  /// In en, this message translates to:
  /// **'Live Preview'**
  String get avatarLivePreview;

  /// No description provided for @avatarStageValue.
  ///
  /// In en, this message translates to:
  /// **'Stage: {stage}'**
  String avatarStageValue(String stage);

  /// No description provided for @avatarConversations.
  ///
  /// In en, this message translates to:
  /// **'Conversations'**
  String get avatarConversations;

  /// No description provided for @avatarDepthScore.
  ///
  /// In en, this message translates to:
  /// **'Depth Score'**
  String get avatarDepthScore;

  /// No description provided for @avatarAgentName.
  ///
  /// In en, this message translates to:
  /// **'Agent Name'**
  String get avatarAgentName;

  /// No description provided for @avatarAgentNameHint.
  ///
  /// In en, this message translates to:
  /// **'Enter agent name'**
  String get avatarAgentNameHint;

  /// No description provided for @avatarAgentNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter an agent name'**
  String get avatarAgentNameRequired;

  /// No description provided for @avatarAgentNameTooShort.
  ///
  /// In en, this message translates to:
  /// **'Name must be at least 2 characters'**
  String get avatarAgentNameTooShort;

  /// No description provided for @avatarAgentNameTooLong.
  ///
  /// In en, this message translates to:
  /// **'Name must be less than 50 characters'**
  String get avatarAgentNameTooLong;

  /// No description provided for @avatarAgentNameHelp.
  ///
  /// In en, this message translates to:
  /// **'This name will be used to address your avatar in conversations.'**
  String get avatarAgentNameHelp;

  /// No description provided for @avatarPersonalityTraits.
  ///
  /// In en, this message translates to:
  /// **'Personality Traits'**
  String get avatarPersonalityTraits;

  /// No description provided for @avatarPersonalityHelp.
  ///
  /// In en, this message translates to:
  /// **'Adjust these sliders to customize your avatar\'s personality. Changes are reflected in the live preview above.'**
  String get avatarPersonalityHelp;

  /// No description provided for @avatarFormalityDescription.
  ///
  /// In en, this message translates to:
  /// **'How formal the avatar communicates'**
  String get avatarFormalityDescription;

  /// No description provided for @avatarHumorDescription.
  ///
  /// In en, this message translates to:
  /// **'Frequency and intensity of humor'**
  String get avatarHumorDescription;

  /// No description provided for @avatarEnthusiasmDescription.
  ///
  /// In en, this message translates to:
  /// **'Energy and excitement levels'**
  String get avatarEnthusiasmDescription;

  /// No description provided for @avatarEmpathyDescription.
  ///
  /// In en, this message translates to:
  /// **'Emotional understanding and support'**
  String get avatarEmpathyDescription;

  /// No description provided for @avatarAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get avatarAppearance;

  /// No description provided for @avatarAppearanceHelp.
  ///
  /// In en, this message translates to:
  /// **'Customize your avatar\'s visual style and animation.'**
  String get avatarAppearanceHelp;

  /// No description provided for @avatarAppearanceNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Not available yet: the color theme and animation style are not applied to the avatar.'**
  String get avatarAppearanceNotAvailable;

  /// No description provided for @avatarColorTheme.
  ///
  /// In en, this message translates to:
  /// **'Color Theme'**
  String get avatarColorTheme;

  /// No description provided for @avatarColorPersonality.
  ///
  /// In en, this message translates to:
  /// **'Personality-Derived'**
  String get avatarColorPersonality;

  /// No description provided for @avatarColorOceanBlue.
  ///
  /// In en, this message translates to:
  /// **'Ocean Blue'**
  String get avatarColorOceanBlue;

  /// No description provided for @avatarColorForestGreen.
  ///
  /// In en, this message translates to:
  /// **'Forest Green'**
  String get avatarColorForestGreen;

  /// No description provided for @avatarColorSunsetOrange.
  ///
  /// In en, this message translates to:
  /// **'Sunset Orange'**
  String get avatarColorSunsetOrange;

  /// No description provided for @avatarColorRoyalPurple.
  ///
  /// In en, this message translates to:
  /// **'Royal Purple'**
  String get avatarColorRoyalPurple;

  /// No description provided for @avatarColorMonochrome.
  ///
  /// In en, this message translates to:
  /// **'Monochrome'**
  String get avatarColorMonochrome;

  /// No description provided for @avatarAnimationStyle.
  ///
  /// In en, this message translates to:
  /// **'Animation Style'**
  String get avatarAnimationStyle;

  /// No description provided for @avatarAnimationBounce.
  ///
  /// In en, this message translates to:
  /// **'Bounce'**
  String get avatarAnimationBounce;

  /// No description provided for @avatarAnimationPulse.
  ///
  /// In en, this message translates to:
  /// **'Pulse'**
  String get avatarAnimationPulse;

  /// No description provided for @avatarAnimationFloat.
  ///
  /// In en, this message translates to:
  /// **'Float'**
  String get avatarAnimationFloat;

  /// No description provided for @avatarAnimationShake.
  ///
  /// In en, this message translates to:
  /// **'Shake'**
  String get avatarAnimationShake;

  /// No description provided for @avatarAnimationNone.
  ///
  /// In en, this message translates to:
  /// **'None (Static)'**
  String get avatarAnimationNone;

  /// No description provided for @avatarSize.
  ///
  /// In en, this message translates to:
  /// **'Avatar Size'**
  String get avatarSize;

  /// No description provided for @avatarAdvancedTitle.
  ///
  /// In en, this message translates to:
  /// **'Advanced Visual Customization'**
  String get avatarAdvancedTitle;

  /// No description provided for @avatarAdvancedHelp.
  ///
  /// In en, this message translates to:
  /// **'Fine-tune your avatar\'s color, type, and effects in the dedicated customization screen.'**
  String get avatarAdvancedHelp;

  /// No description provided for @avatarOpenAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Open Advanced Customization'**
  String get avatarOpenAdvanced;

  /// No description provided for @avatarAchievements.
  ///
  /// In en, this message translates to:
  /// **'Achievements'**
  String get avatarAchievements;

  /// No description provided for @avatarAchievementsHelp.
  ///
  /// In en, this message translates to:
  /// **'View your unlocked achievements and track your progress.'**
  String get avatarAchievementsHelp;

  /// No description provided for @avatarViewAchievements.
  ///
  /// In en, this message translates to:
  /// **'View Achievements'**
  String get avatarViewAchievements;

  /// No description provided for @avatarEvolution.
  ///
  /// In en, this message translates to:
  /// **'Evolution'**
  String get avatarEvolution;

  /// No description provided for @avatarEvolutionHelp.
  ///
  /// In en, this message translates to:
  /// **'Evolve your avatar to unlock new personality capabilities.'**
  String get avatarEvolutionHelp;

  /// No description provided for @avatarCurrentStage.
  ///
  /// In en, this message translates to:
  /// **'Current Stage:'**
  String get avatarCurrentStage;

  /// No description provided for @avatarEvolveTo.
  ///
  /// In en, this message translates to:
  /// **'Evolve to Stage'**
  String get avatarEvolveTo;

  /// No description provided for @avatarEvolutionReason.
  ///
  /// In en, this message translates to:
  /// **'Reason for Evolution'**
  String get avatarEvolutionReason;

  /// No description provided for @avatarEvolutionReasonHint.
  ///
  /// In en, this message translates to:
  /// **'Explain why you want to evolve your avatar...'**
  String get avatarEvolutionReasonHint;

  /// No description provided for @avatarRequesting.
  ///
  /// In en, this message translates to:
  /// **'Requesting...'**
  String get avatarRequesting;

  /// No description provided for @avatarRequestEvolution.
  ///
  /// In en, this message translates to:
  /// **'Request Evolution'**
  String get avatarRequestEvolution;

  /// No description provided for @avatarReadyToEvolve.
  ///
  /// In en, this message translates to:
  /// **'Ready to Evolve!'**
  String get avatarReadyToEvolve;

  /// No description provided for @avatarEvolutionRequirements.
  ///
  /// In en, this message translates to:
  /// **'Evolution Requirements'**
  String get avatarEvolutionRequirements;

  /// No description provided for @avatarDeepConversations.
  ///
  /// In en, this message translates to:
  /// **'Deep Conversations'**
  String get avatarDeepConversations;

  /// No description provided for @avatarAverageNovelty.
  ///
  /// In en, this message translates to:
  /// **'Average Novelty'**
  String get avatarAverageNovelty;

  /// No description provided for @avatarRequirementPercent.
  ///
  /// In en, this message translates to:
  /// **'{current}% / {required}%'**
  String avatarRequirementPercent(int current, int required);

  /// No description provided for @avatarCustomizationTitle.
  ///
  /// In en, this message translates to:
  /// **'Avatar Customization'**
  String get avatarCustomizationTitle;

  /// No description provided for @avatarCustomizationSaved.
  ///
  /// In en, this message translates to:
  /// **'Avatar customization saved successfully'**
  String get avatarCustomizationSaved;

  /// No description provided for @avatarResetTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset to Defaults'**
  String get avatarResetTitle;

  /// No description provided for @avatarResetConfirm.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to reset all avatar settings to defaults?'**
  String get avatarResetConfirm;

  /// No description provided for @avatarResetDone.
  ///
  /// In en, this message translates to:
  /// **'Avatar settings reset to defaults'**
  String get avatarResetDone;

  /// No description provided for @avatarResetTooltip.
  ///
  /// In en, this message translates to:
  /// **'Reset to defaults'**
  String get avatarResetTooltip;

  /// No description provided for @avatarSaveCustomization.
  ///
  /// In en, this message translates to:
  /// **'Save Customization'**
  String get avatarSaveCustomization;

  /// No description provided for @avatarPreview.
  ///
  /// In en, this message translates to:
  /// **'Avatar Preview'**
  String get avatarPreview;

  /// No description provided for @avatarType.
  ///
  /// In en, this message translates to:
  /// **'Avatar Type'**
  String get avatarType;

  /// No description provided for @avatarTypeEmoji.
  ///
  /// In en, this message translates to:
  /// **'Emoji'**
  String get avatarTypeEmoji;

  /// No description provided for @avatarColor.
  ///
  /// In en, this message translates to:
  /// **'Avatar Color'**
  String get avatarColor;

  /// No description provided for @avatarCustomColorSelected.
  ///
  /// In en, this message translates to:
  /// **'Custom color selected'**
  String get avatarCustomColorSelected;

  /// No description provided for @avatarUsingPersonalityColors.
  ///
  /// In en, this message translates to:
  /// **'Using personality-derived colors'**
  String get avatarUsingPersonalityColors;

  /// No description provided for @avatarPickColor.
  ///
  /// In en, this message translates to:
  /// **'Pick Color'**
  String get avatarPickColor;

  /// No description provided for @avatarUsePersonalityColors.
  ///
  /// In en, this message translates to:
  /// **'Use personality colors'**
  String get avatarUsePersonalityColors;

  /// No description provided for @avatarPickColorTitle.
  ///
  /// In en, this message translates to:
  /// **'Pick Avatar Color'**
  String get avatarPickColorTitle;

  /// No description provided for @achievementsTitle.
  ///
  /// In en, this message translates to:
  /// **'Achievements'**
  String get achievementsTitle;

  /// No description provided for @achievementsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load achievements: {error}'**
  String achievementsLoadFailed(String error);

  /// No description provided for @achievementsUnlockedSection.
  ///
  /// In en, this message translates to:
  /// **'Unlocked'**
  String get achievementsUnlockedSection;

  /// No description provided for @achievementsLockedSection.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get achievementsLockedSection;

  /// No description provided for @achievementsNoneUnlocked.
  ///
  /// In en, this message translates to:
  /// **'No achievements unlocked yet. Start conversing!'**
  String get achievementsNoneUnlocked;

  /// No description provided for @achievementsProgress.
  ///
  /// In en, this message translates to:
  /// **'Achievement Progress'**
  String get achievementsProgress;

  /// No description provided for @achievementsUnlockedCount.
  ///
  /// In en, this message translates to:
  /// **'{unlocked} of {total} unlocked'**
  String achievementsUnlockedCount(int unlocked, int total);

  /// No description provided for @achievementsPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String achievementsPercent(int percent);

  /// No description provided for @achievementsUnlockedWhen.
  ///
  /// In en, this message translates to:
  /// **'Unlocked {when}'**
  String achievementsUnlockedWhen(String when);

  /// No description provided for @achievementsToday.
  ///
  /// In en, this message translates to:
  /// **'today'**
  String get achievementsToday;

  /// No description provided for @achievementsYesterday.
  ///
  /// In en, this message translates to:
  /// **'yesterday'**
  String get achievementsYesterday;

  /// No description provided for @achievementFirstChat.
  ///
  /// In en, this message translates to:
  /// **'First Conversation'**
  String get achievementFirstChat;

  /// No description provided for @achievementFirstChatDescription.
  ///
  /// In en, this message translates to:
  /// **'Complete your first conversation with the avatar'**
  String get achievementFirstChatDescription;

  /// No description provided for @achievementGettingToKnow.
  ///
  /// In en, this message translates to:
  /// **'Getting to Know You'**
  String get achievementGettingToKnow;

  /// No description provided for @achievementDeepThinker.
  ///
  /// In en, this message translates to:
  /// **'Deep Thinker'**
  String get achievementDeepThinker;

  /// No description provided for @achievementConversationalMaster.
  ///
  /// In en, this message translates to:
  /// **'Conversational Master'**
  String get achievementConversationalMaster;

  /// No description provided for @achievementDeepConversationsDescription.
  ///
  /// In en, this message translates to:
  /// **'Have {count} deep conversations'**
  String achievementDeepConversationsDescription(int count);

  /// No description provided for @achievementNoveltySeeker.
  ///
  /// In en, this message translates to:
  /// **'Novelty Seeker'**
  String get achievementNoveltySeeker;

  /// No description provided for @achievementNoveltySeekerDescription.
  ///
  /// In en, this message translates to:
  /// **'Maintain high novelty in conversations (60%+)'**
  String get achievementNoveltySeekerDescription;

  /// No description provided for @achievementEvolveDescription.
  ///
  /// In en, this message translates to:
  /// **'Evolve your avatar to the {stage} stage'**
  String achievementEvolveDescription(String stage);

  /// No description provided for @configPageGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get configPageGeneral;

  /// No description provided for @configPageGeneralSubtitle.
  ///
  /// In en, this message translates to:
  /// **'App preferences'**
  String get configPageGeneralSubtitle;

  /// No description provided for @configPageAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get configPageAppearance;

  /// No description provided for @configPageAppearanceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Theme and look'**
  String get configPageAppearanceSubtitle;

  /// No description provided for @configPageConnection.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get configPageConnection;

  /// No description provided for @configPageConnectionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Daemon, mesh, and account'**
  String get configPageConnectionSubtitle;

  /// No description provided for @configPageLlm.
  ///
  /// In en, this message translates to:
  /// **'LLM providers'**
  String get configPageLlm;

  /// No description provided for @configPageLlmSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Model provider settings'**
  String get configPageLlmSubtitle;

  /// No description provided for @configPageVision.
  ///
  /// In en, this message translates to:
  /// **'Vision'**
  String get configPageVision;

  /// No description provided for @configPageVisionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Screen and vision tools'**
  String get configPageVisionSubtitle;

  /// No description provided for @configPageAvatar.
  ///
  /// In en, this message translates to:
  /// **'Avatar'**
  String get configPageAvatar;

  /// No description provided for @configPageAvatarSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Companion appearance'**
  String get configPageAvatarSubtitle;

  /// No description provided for @configPageAchievements.
  ///
  /// In en, this message translates to:
  /// **'Achievements'**
  String get configPageAchievements;

  /// No description provided for @configPageAchievementsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Avatar milestones'**
  String get configPageAchievementsSubtitle;

  /// No description provided for @configPageDesktop.
  ///
  /// In en, this message translates to:
  /// **'Desktop'**
  String get configPageDesktop;

  /// No description provided for @configPageDesktopSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Local desktop tools'**
  String get configPageDesktopSubtitle;

  /// No description provided for @configPageAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get configPageAbout;

  /// No description provided for @configPagePlans.
  ///
  /// In en, this message translates to:
  /// **'Plans'**
  String get configPagePlans;

  /// No description provided for @configPagePlansSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Subscription options'**
  String get configPagePlansSubtitle;

  /// No description provided for @configPageBrain.
  ///
  /// In en, this message translates to:
  /// **'Brain insights'**
  String get configPageBrain;

  /// No description provided for @configPageBrainSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Local brain activity'**
  String get configPageBrainSubtitle;

  /// No description provided for @configPageRoadmap.
  ///
  /// In en, this message translates to:
  /// **'Roadmap'**
  String get configPageRoadmap;

  /// No description provided for @configPageRoadmapSubtitle.
  ///
  /// In en, this message translates to:
  /// **'What is in progress'**
  String get configPageRoadmapSubtitle;

  /// No description provided for @configTitle.
  ///
  /// In en, this message translates to:
  /// **'Runtime Settings'**
  String get configTitle;

  /// No description provided for @configBackToChannel.
  ///
  /// In en, this message translates to:
  /// **'Back to runtime channel'**
  String get configBackToChannel;

  /// No description provided for @configTabRuntime.
  ///
  /// In en, this message translates to:
  /// **'Runtime'**
  String get configTabRuntime;

  /// No description provided for @configTabApp.
  ///
  /// In en, this message translates to:
  /// **'App'**
  String get configTabApp;

  /// No description provided for @configTabStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get configTabStorage;

  /// No description provided for @configTabSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get configTabSystem;

  /// No description provided for @configLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load config: {error}'**
  String configLoadFailed(String error);

  /// No description provided for @configSaved.
  ///
  /// In en, this message translates to:
  /// **'Configuration saved'**
  String get configSaved;

  /// No description provided for @configSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save configuration: {error}'**
  String configSaveFailed(String error);

  /// No description provided for @configResetTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset to Defaults'**
  String get configResetTitle;

  /// No description provided for @configResetBody.
  ///
  /// In en, this message translates to:
  /// **'This resets runtime preferences (theme, language, timeouts, proxy, developer flags) to their defaults.\n\nGateway URLs, API keys, and avatar settings are not affected.'**
  String get configResetBody;

  /// No description provided for @configResetDone.
  ///
  /// In en, this message translates to:
  /// **'Configuration reset to defaults'**
  String get configResetDone;

  /// No description provided for @configResetFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to reset configuration: {error}'**
  String configResetFailed(String error);

  /// No description provided for @configExported.
  ///
  /// In en, this message translates to:
  /// **'Settings exported to {filename}'**
  String configExported(String filename);

  /// No description provided for @configExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Export failed: {error}'**
  String configExportFailed(String error);

  /// No description provided for @configImported.
  ///
  /// In en, this message translates to:
  /// **'Settings imported successfully'**
  String get configImported;

  /// No description provided for @configImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed: {error}'**
  String configImportFailed(String error);

  /// No description provided for @configRuntimeNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get configRuntimeNone;

  /// No description provided for @configActiveRuntime.
  ///
  /// In en, this message translates to:
  /// **'Active Agent Runtime'**
  String get configActiveRuntime;

  /// No description provided for @configSecureChannelRuntime.
  ///
  /// In en, this message translates to:
  /// **'Secure channel runtime: {runtime}'**
  String configSecureChannelRuntime(String runtime);

  /// No description provided for @configNoRuntime.
  ///
  /// In en, this message translates to:
  /// **'No runtime selected - choose one below'**
  String get configNoRuntime;

  /// No description provided for @configAgentRuntime.
  ///
  /// In en, this message translates to:
  /// **'Agent Runtime'**
  String get configAgentRuntime;

  /// No description provided for @configAgentRuntimeHelper.
  ///
  /// In en, this message translates to:
  /// **'Select the runtime used by the secure channel'**
  String get configAgentRuntimeHelper;

  /// No description provided for @configRuntimeSet.
  ///
  /// In en, this message translates to:
  /// **'Active runtime set to {runtime}'**
  String configRuntimeSet(String runtime);

  /// No description provided for @configRuntimeCleared.
  ///
  /// In en, this message translates to:
  /// **'Runtime cleared'**
  String get configRuntimeCleared;

  /// No description provided for @configSupportProviders.
  ///
  /// In en, this message translates to:
  /// **'Support Model Providers'**
  String get configSupportProviders;

  /// No description provided for @configSupportProvidersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Optional helpers for memory, summaries, OCR cleanup, and background tasks'**
  String get configSupportProvidersSubtitle;

  /// No description provided for @configSupportProvidersNote.
  ///
  /// In en, this message translates to:
  /// **'Support providers cannot complete setup or receive desktop-control authority unless wrapped by an agent runtime.'**
  String get configSupportProvidersNote;

  /// No description provided for @configWindow.
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get configWindow;

  /// No description provided for @configCloseToTray.
  ///
  /// In en, this message translates to:
  /// **'Keep running in the tray when closed'**
  String get configCloseToTray;

  /// No description provided for @configCloseToTraySubtitle.
  ///
  /// In en, this message translates to:
  /// **'When off, closing the window quits the app.'**
  String get configCloseToTraySubtitle;

  /// No description provided for @configNotAvailableYetNote.
  ///
  /// In en, this message translates to:
  /// **'Not available yet: language, notifications, proxy, request timeouts, security, history and developer settings. The app does not offer these controls until it can apply them.'**
  String get configNotAvailableYetNote;

  /// No description provided for @configAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get configAppearance;

  /// No description provided for @configTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get configTheme;

  /// No description provided for @configCacheManagement.
  ///
  /// In en, this message translates to:
  /// **'Cache Management'**
  String get configCacheManagement;

  /// No description provided for @configClearCacheNow.
  ///
  /// In en, this message translates to:
  /// **'Clear Cache Now'**
  String get configClearCacheNow;

  /// No description provided for @configApplication.
  ///
  /// In en, this message translates to:
  /// **'Application'**
  String get configApplication;

  /// No description provided for @configVersion.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get configVersion;

  /// No description provided for @configVersionValue.
  ///
  /// In en, this message translates to:
  /// **'{version} (build {build})'**
  String configVersionValue(String version, String build);

  /// No description provided for @configPlatform.
  ///
  /// In en, this message translates to:
  /// **'Platform'**
  String get configPlatform;

  /// No description provided for @configDartVersion.
  ///
  /// In en, this message translates to:
  /// **'Dart Version'**
  String get configDartVersion;

  /// No description provided for @configSettingsPages.
  ///
  /// In en, this message translates to:
  /// **'Settings pages'**
  String get configSettingsPages;

  /// No description provided for @configPaths.
  ///
  /// In en, this message translates to:
  /// **'Paths'**
  String get configPaths;

  /// No description provided for @configAppPath.
  ///
  /// In en, this message translates to:
  /// **'App Path'**
  String get configAppPath;

  /// No description provided for @configConfigPath.
  ///
  /// In en, this message translates to:
  /// **'Config Path'**
  String get configConfigPath;

  /// No description provided for @configDataPath.
  ///
  /// In en, this message translates to:
  /// **'Data Path'**
  String get configDataPath;

  /// No description provided for @configWorkingDirectory.
  ///
  /// In en, this message translates to:
  /// **'Working Directory'**
  String get configWorkingDirectory;

  /// No description provided for @configSoftwareUpdates.
  ///
  /// In en, this message translates to:
  /// **'Software Updates'**
  String get configSoftwareUpdates;

  /// No description provided for @configCheckingUpdates.
  ///
  /// In en, this message translates to:
  /// **'Checking for updates...'**
  String get configCheckingUpdates;

  /// No description provided for @configDownloadingUpdate.
  ///
  /// In en, this message translates to:
  /// **'Downloading update...'**
  String get configDownloadingUpdate;

  /// No description provided for @configInstallingUpdate.
  ///
  /// In en, this message translates to:
  /// **'Installing update...'**
  String get configInstallingUpdate;

  /// No description provided for @configUpdateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Update Available: {version}'**
  String configUpdateAvailable(String version);

  /// No description provided for @configCurrentVersion.
  ///
  /// In en, this message translates to:
  /// **'Current version: {version}'**
  String configCurrentVersion(String version);

  /// No description provided for @configDownloadUpdate.
  ///
  /// In en, this message translates to:
  /// **'Download Update'**
  String get configDownloadUpdate;

  /// No description provided for @configViewChangelog.
  ///
  /// In en, this message translates to:
  /// **'View Changelog'**
  String get configViewChangelog;

  /// No description provided for @configUpdateReady.
  ///
  /// In en, this message translates to:
  /// **'Update Ready to Install'**
  String get configUpdateReady;

  /// No description provided for @configInstallRestart.
  ///
  /// In en, this message translates to:
  /// **'Install & Restart'**
  String get configInstallRestart;

  /// No description provided for @configUpToDate.
  ///
  /// In en, this message translates to:
  /// **'Up to date'**
  String get configUpToDate;

  /// No description provided for @configCheckNow.
  ///
  /// In en, this message translates to:
  /// **'Check Now'**
  String get configCheckNow;

  /// No description provided for @configExport.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get configExport;

  /// No description provided for @configImport.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get configImport;

  /// No description provided for @configClearCacheTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear Cache'**
  String get configClearCacheTitle;

  /// No description provided for @configCacheUnit.
  ///
  /// In en, this message translates to:
  /// **'MB'**
  String get configCacheUnit;

  /// No description provided for @configClearCacheConfirmMeasured.
  ///
  /// In en, this message translates to:
  /// **'Delete generated speech audio and cached images? ({size} on disk)'**
  String configClearCacheConfirmMeasured(String size);

  /// No description provided for @configCacheClearedFreed.
  ///
  /// In en, this message translates to:
  /// **'Cache cleared ({size} freed)'**
  String configCacheClearedFreed(String size);

  /// No description provided for @configCacheClearFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not clear the cache: {error}'**
  String configCacheClearFailed(String error);

  /// No description provided for @configLocalAgentData.
  ///
  /// In en, this message translates to:
  /// **'Local agent data'**
  String get configLocalAgentData;

  /// No description provided for @configLocalAgentDataSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Export or permanently delete on-device agent data (conversations, memories, logs). The export is a plain, unencrypted JSON file: keep it private, or use the encrypted Agent backup above. Local wipe finishes in seconds; cloud account deletion is separate.'**
  String get configLocalAgentDataSubtitle;

  /// No description provided for @configExportLocalAgentData.
  ///
  /// In en, this message translates to:
  /// **'Export all local data (unencrypted JSON)'**
  String get configExportLocalAgentData;

  /// No description provided for @configDeleteLocalAgentData.
  ///
  /// In en, this message translates to:
  /// **'Delete all local data'**
  String get configDeleteLocalAgentData;

  /// No description provided for @configDeleteLocalAgentDataTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete all local agent data?'**
  String get configDeleteLocalAgentDataTitle;

  /// No description provided for @configDeleteLocalAgentDataConfirm.
  ///
  /// In en, this message translates to:
  /// **'This permanently deletes on-device agent data: the local database, the encrypted conversation store, the avatar Markdown files in the agent skill folder and the app\'s temporary captures. Your agent runtime keeps its own copy of the chat; this app will not import messages from before the wipe again, but it cannot delete them from the runtime. Cloud account data is not removed. This cannot be undone.'**
  String get configDeleteLocalAgentDataConfirm;

  /// No description provided for @configDeleteLocalAgentDataAction.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get configDeleteLocalAgentDataAction;

  /// No description provided for @configLocalAgentDataExported.
  ///
  /// In en, this message translates to:
  /// **'Local agent data exported to {filename}'**
  String configLocalAgentDataExported(String filename);

  /// No description provided for @configLocalAgentDataExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Local data export failed: {error}'**
  String configLocalAgentDataExportFailed(String error);

  /// No description provided for @configLocalAgentDataDeleted.
  ///
  /// In en, this message translates to:
  /// **'Local agent data deleted and verified empty ({durationMs} ms)'**
  String configLocalAgentDataDeleted(int durationMs);

  /// No description provided for @configLocalAgentDataDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Local data deletion failed: {error}'**
  String configLocalAgentDataDeleteFailed(String error);

  /// No description provided for @configLocalAgentDataDeleteIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Deletion finished but verification found remaining rows. Check Storage diagnostics.'**
  String get configLocalAgentDataDeleteIncomplete;

  /// No description provided for @configAgentBackup.
  ///
  /// In en, this message translates to:
  /// **'Agent backup'**
  String get configAgentBackup;

  /// No description provided for @configAgentBackupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Saves the agent\'s own state to one encrypted file so it can be recovered after a reinstall or machine change: conversations, memories, personality and identity, the action log, and Hermes reconnect settings (URL only). The file is encrypted with a passphrase you choose; if you lose the passphrase, the backup cannot be restored. It never includes API keys, tokens or passwords, and it does not include business data or documents.'**
  String get configAgentBackupSubtitle;

  /// No description provided for @configAgentBackupPassphraseTitle.
  ///
  /// In en, this message translates to:
  /// **'Protect this backup with a passphrase'**
  String get configAgentBackupPassphraseTitle;

  /// No description provided for @configAgentBackupPassphraseIntro.
  ///
  /// In en, this message translates to:
  /// **'The backup file is encrypted with a key made from your passphrase. The passphrase is not saved anywhere and is not written in the file.'**
  String get configAgentBackupPassphraseIntro;

  /// No description provided for @configAgentBackupPassphraseWarning.
  ///
  /// In en, this message translates to:
  /// **'If you lose this passphrase, this backup cannot be restored. It cannot be recovered or reset, by you or by anyone else.'**
  String get configAgentBackupPassphraseWarning;

  /// No description provided for @configAgentBackupPassphraseLabel.
  ///
  /// In en, this message translates to:
  /// **'Passphrase'**
  String get configAgentBackupPassphraseLabel;

  /// No description provided for @configAgentBackupPassphraseConfirmLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirm passphrase'**
  String get configAgentBackupPassphraseConfirmLabel;

  /// No description provided for @configAgentBackupPassphraseTooShort.
  ///
  /// In en, this message translates to:
  /// **'Use at least {min} characters.'**
  String configAgentBackupPassphraseTooShort(int min);

  /// No description provided for @configAgentBackupPassphraseMismatch.
  ///
  /// In en, this message translates to:
  /// **'The two passphrases do not match.'**
  String get configAgentBackupPassphraseMismatch;

  /// No description provided for @configAgentBackupPassphraseShow.
  ///
  /// In en, this message translates to:
  /// **'Show passphrase'**
  String get configAgentBackupPassphraseShow;

  /// No description provided for @configAgentBackupPassphraseHide.
  ///
  /// In en, this message translates to:
  /// **'Hide passphrase'**
  String get configAgentBackupPassphraseHide;

  /// No description provided for @configAgentBackupCreateAction.
  ///
  /// In en, this message translates to:
  /// **'Create encrypted backup'**
  String get configAgentBackupCreateAction;

  /// No description provided for @configAgentBackupRestorePassphraseTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the backup passphrase'**
  String get configAgentBackupRestorePassphraseTitle;

  /// No description provided for @configAgentBackupRestorePassphraseHelp.
  ///
  /// In en, this message translates to:
  /// **'Enter the passphrase you chose when you made this backup. If it is lost, the backup cannot be restored.'**
  String get configAgentBackupRestorePassphraseHelp;

  /// No description provided for @configAgentBackupUnlockAction.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get configAgentBackupUnlockAction;

  /// No description provided for @configAgentBackupWrongPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Wrong passphrase, or the backup file was changed or damaged. Nothing was restored.'**
  String get configAgentBackupWrongPassphrase;

  /// No description provided for @configAgentBackupWorking.
  ///
  /// In en, this message translates to:
  /// **'Working... this takes a few seconds.'**
  String get configAgentBackupWorking;

  /// No description provided for @configAgentBackupLegacyTitle.
  ///
  /// In en, this message translates to:
  /// **'This backup is not encrypted'**
  String get configAgentBackupLegacyTitle;

  /// No description provided for @configAgentBackupLegacyWarning.
  ///
  /// In en, this message translates to:
  /// **'This file was made by an older version of the app and is not encrypted: anyone who gets a copy can read your conversations and memories. You can still restore it so you do not lose your data. Afterwards, create a new encrypted backup and delete this file. New backups are always encrypted.'**
  String get configAgentBackupLegacyWarning;

  /// No description provided for @configAgentBackupLegacyAction.
  ///
  /// In en, this message translates to:
  /// **'Restore anyway'**
  String get configAgentBackupLegacyAction;

  /// No description provided for @configAgentBackupNow.
  ///
  /// In en, this message translates to:
  /// **'Back up agent'**
  String get configAgentBackupNow;

  /// No description provided for @configAgentBackupRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore agent from file'**
  String get configAgentBackupRestore;

  /// No description provided for @configAgentBackupNever.
  ///
  /// In en, this message translates to:
  /// **'No agent backup yet.'**
  String get configAgentBackupNever;

  /// No description provided for @configAgentBackupLastOk.
  ///
  /// In en, this message translates to:
  /// **'Last successful agent backup: {time}'**
  String configAgentBackupLastOk(String time);

  /// No description provided for @configAgentBackupLastFailed.
  ///
  /// In en, this message translates to:
  /// **'Last attempt failed: {error}'**
  String configAgentBackupLastFailed(String error);

  /// No description provided for @configAgentBackupSaved.
  ///
  /// In en, this message translates to:
  /// **'Encrypted agent backup saved to {filename}'**
  String configAgentBackupSaved(String filename);

  /// No description provided for @configAgentBackupFailed.
  ///
  /// In en, this message translates to:
  /// **'Agent backup failed: {error}'**
  String configAgentBackupFailed(String error);

  /// No description provided for @configAgentBackupRestoreTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore agent from backup?'**
  String get configAgentBackupRestoreTitle;

  /// No description provided for @configAgentBackupRestoreConfirm.
  ///
  /// In en, this message translates to:
  /// **'This backup was made on {date} and holds {rows} records. Restoring replaces this device\'s conversations, memories, personality and agent settings with the backup. Secrets are not part of a backup and are not changed. This cannot be undone.'**
  String configAgentBackupRestoreConfirm(String date, int rows);

  /// No description provided for @configAgentBackupNoAuditHistory.
  ///
  /// In en, this message translates to:
  /// **'This backup was made before the action log was included, so it carries no action history. The action log on this device is left as it is.'**
  String get configAgentBackupNoAuditHistory;

  /// No description provided for @configAgentBackupRestoreAction.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get configAgentBackupRestoreAction;

  /// No description provided for @configAgentBackupRestored.
  ///
  /// In en, this message translates to:
  /// **'Agent restored and reloaded. Your conversations, personality, theme and agent connection now show the backup.'**
  String get configAgentBackupRestored;

  /// No description provided for @configAgentBackupRestoredRestart.
  ///
  /// In en, this message translates to:
  /// **'Agent restored. Restart the app to apply it everywhere.'**
  String get configAgentBackupRestoredRestart;

  /// No description provided for @configAgentBackupRestoredPartial.
  ///
  /// In en, this message translates to:
  /// **'Agent restored, but these parts could not be reloaded and still show the previous state: {parts}. Restart the app to apply them.'**
  String configAgentBackupRestoredPartial(String parts);

  /// No description provided for @configAgentBackupChatNotSaved.
  ///
  /// In en, this message translates to:
  /// **'Until you restart, new chat messages are not saved.'**
  String get configAgentBackupChatNotSaved;

  /// No description provided for @configAgentBackupPartChat.
  ///
  /// In en, this message translates to:
  /// **'conversations'**
  String get configAgentBackupPartChat;

  /// No description provided for @configAgentBackupPartPersonality.
  ///
  /// In en, this message translates to:
  /// **'personality'**
  String get configAgentBackupPartPersonality;

  /// No description provided for @configAgentBackupPartTheme.
  ///
  /// In en, this message translates to:
  /// **'theme'**
  String get configAgentBackupPartTheme;

  /// No description provided for @configAgentBackupPartRuntime.
  ///
  /// In en, this message translates to:
  /// **'agent connection'**
  String get configAgentBackupPartRuntime;

  /// No description provided for @configAgentBackupRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Agent restore failed: {error}'**
  String configAgentBackupRestoreFailed(String error);

  /// No description provided for @configUpdateMajor.
  ///
  /// In en, this message translates to:
  /// **'Major version - may include breaking changes'**
  String get configUpdateMajor;

  /// No description provided for @configUpdateMinor.
  ///
  /// In en, this message translates to:
  /// **'Minor version - new features and improvements'**
  String get configUpdateMinor;

  /// No description provided for @configUpdatePatch.
  ///
  /// In en, this message translates to:
  /// **'Patch version - bug fixes and security updates'**
  String get configUpdatePatch;

  /// No description provided for @configWhatsNew.
  ///
  /// In en, this message translates to:
  /// **'What\'s New in {version}'**
  String configWhatsNew(String version);

  /// No description provided for @configNoChangelog.
  ///
  /// In en, this message translates to:
  /// **'No changelog available'**
  String get configNoChangelog;

  /// No description provided for @configChangelogLoadImage.
  ///
  /// In en, this message translates to:
  /// **'Load image'**
  String get configChangelogLoadImage;

  /// No description provided for @filesTitle.
  ///
  /// In en, this message translates to:
  /// **'File Operations'**
  String get filesTitle;

  /// No description provided for @filesLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load directory: {error}'**
  String filesLoadFailed(String error);

  /// No description provided for @filesNewDirectory.
  ///
  /// In en, this message translates to:
  /// **'New Directory'**
  String get filesNewDirectory;

  /// No description provided for @filesDirectoryName.
  ///
  /// In en, this message translates to:
  /// **'Directory Name'**
  String get filesDirectoryName;

  /// No description provided for @filesDirectoryNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter a directory name'**
  String get filesDirectoryNameRequired;

  /// No description provided for @filesCreateDirectoryFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to create directory: {error}'**
  String filesCreateDirectoryFailed(String error);

  /// No description provided for @filesNewFile.
  ///
  /// In en, this message translates to:
  /// **'New File'**
  String get filesNewFile;

  /// No description provided for @filesFileName.
  ///
  /// In en, this message translates to:
  /// **'File Name'**
  String get filesFileName;

  /// No description provided for @filesFileNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter a file name'**
  String get filesFileNameRequired;

  /// No description provided for @filesCreateFileFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to create file: {error}'**
  String filesCreateFileFailed(String error);

  /// No description provided for @filesConfirmDelete.
  ///
  /// In en, this message translates to:
  /// **'Confirm Delete'**
  String get filesConfirmDelete;

  /// No description provided for @filesDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Are you sure you want to delete 1 item?} other{Are you sure you want to delete {count} items?}}'**
  String filesDeleteConfirm(int count);

  /// No description provided for @filesDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to delete items: {error}'**
  String filesDeleteFailed(String error);

  /// No description provided for @filesCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied: {name}'**
  String filesCopied(String name);

  /// No description provided for @filesCut.
  ///
  /// In en, this message translates to:
  /// **'Cut: {name}'**
  String filesCut(String name);

  /// No description provided for @filesPasted.
  ///
  /// In en, this message translates to:
  /// **'Pasted successfully'**
  String get filesPasted;

  /// No description provided for @filesPasteIntoItself.
  ///
  /// In en, this message translates to:
  /// **'A folder cannot be pasted inside itself.'**
  String get filesPasteIntoItself;

  /// No description provided for @filesAlreadyInFolder.
  ///
  /// In en, this message translates to:
  /// **'The item is already in this folder.'**
  String get filesAlreadyInFolder;

  /// No description provided for @filesPastedAs.
  ///
  /// In en, this message translates to:
  /// **'Pasted as {name}'**
  String filesPastedAs(String name);

  /// No description provided for @filesMoved.
  ///
  /// In en, this message translates to:
  /// **'Moved successfully'**
  String get filesMoved;

  /// No description provided for @filesPasteFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to paste: {error}'**
  String filesPasteFailed(String error);

  /// No description provided for @filesRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get filesRename;

  /// No description provided for @filesNewName.
  ///
  /// In en, this message translates to:
  /// **'New Name'**
  String get filesNewName;

  /// No description provided for @filesNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter a name'**
  String get filesNameRequired;

  /// No description provided for @filesRenameFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to rename: {error}'**
  String filesRenameFailed(String error);

  /// No description provided for @filesOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get filesOk;

  /// No description provided for @filesSizeBytes.
  ///
  /// In en, this message translates to:
  /// **'{size} B'**
  String filesSizeBytes(String size);

  /// No description provided for @filesSizeKb.
  ///
  /// In en, this message translates to:
  /// **'{size} KB'**
  String filesSizeKb(String size);

  /// No description provided for @filesSizeMb.
  ///
  /// In en, this message translates to:
  /// **'{size} MB'**
  String filesSizeMb(String size);

  /// No description provided for @filesDirectory.
  ///
  /// In en, this message translates to:
  /// **'Directory'**
  String get filesDirectory;

  /// No description provided for @filesFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get filesFile;

  /// No description provided for @filesSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get filesSize;

  /// No description provided for @filesModified.
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get filesModified;

  /// No description provided for @filesPath.
  ///
  /// In en, this message translates to:
  /// **'Path'**
  String get filesPath;

  /// No description provided for @filesPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get filesPaste;

  /// No description provided for @filesGoHome.
  ///
  /// In en, this message translates to:
  /// **'Go Home'**
  String get filesGoHome;

  /// No description provided for @filesSelected.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String filesSelected(int count);

  /// No description provided for @filesCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get filesCopy;

  /// No description provided for @filesMove.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get filesMove;

  /// No description provided for @filesEmpty.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty'**
  String get filesEmpty;

  /// No description provided for @filesDetails.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get filesDetails;

  /// No description provided for @debugTitle.
  ///
  /// In en, this message translates to:
  /// **'Debug'**
  String get debugTitle;

  /// No description provided for @debugLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load debug data: {error}'**
  String debugLoadFailed(String error);

  /// No description provided for @debugConnectedToGateway.
  ///
  /// In en, this message translates to:
  /// **'Connected to Gateway'**
  String get debugConnectedToGateway;

  /// No description provided for @debugNoModel.
  ///
  /// In en, this message translates to:
  /// **'no model'**
  String get debugNoModel;

  /// No description provided for @debugUnknown.
  ///
  /// In en, this message translates to:
  /// **'unknown'**
  String get debugUnknown;

  /// No description provided for @debugConnectionDebugger.
  ///
  /// In en, this message translates to:
  /// **'Connection Debugger'**
  String get debugConnectionDebugger;

  /// No description provided for @debugConnectionDebuggerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Test Hermes gateway connectivity'**
  String get debugConnectionDebuggerSubtitle;

  /// No description provided for @debugTesting.
  ///
  /// In en, this message translates to:
  /// **'Testing...'**
  String get debugTesting;

  /// No description provided for @debugRunConnectionTest.
  ///
  /// In en, this message translates to:
  /// **'Run Connection Test'**
  String get debugRunConnectionTest;

  /// No description provided for @debugNoTestsYet.
  ///
  /// In en, this message translates to:
  /// **'No tests run yet. Click \"Run Connection Test\" to check Hermes gateway health.'**
  String get debugNoTestsYet;

  /// No description provided for @debugApiInspector.
  ///
  /// In en, this message translates to:
  /// **'API Inspector'**
  String get debugApiInspector;

  /// No description provided for @debugApiInspectorSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Send requests to any endpoint'**
  String get debugApiInspectorSubtitle;

  /// No description provided for @debugMethod.
  ///
  /// In en, this message translates to:
  /// **'Method'**
  String get debugMethod;

  /// No description provided for @debugUrl.
  ///
  /// In en, this message translates to:
  /// **'URL'**
  String get debugUrl;

  /// No description provided for @debugBodyJson.
  ///
  /// In en, this message translates to:
  /// **'Body (JSON)'**
  String get debugBodyJson;

  /// No description provided for @debugSending.
  ///
  /// In en, this message translates to:
  /// **'Sending...'**
  String get debugSending;

  /// No description provided for @debugSendRequest.
  ///
  /// In en, this message translates to:
  /// **'Send Request'**
  String get debugSendRequest;

  /// No description provided for @debugNoRequestsYet.
  ///
  /// In en, this message translates to:
  /// **'No requests sent yet.'**
  String get debugNoRequestsYet;

  /// No description provided for @debugUrlRequired.
  ///
  /// In en, this message translates to:
  /// **'Error: URL is required'**
  String get debugUrlRequired;

  /// No description provided for @debugSendingMethod.
  ///
  /// In en, this message translates to:
  /// **'Sending {method} request...'**
  String debugSendingMethod(String method);

  /// No description provided for @debugServiceStatus.
  ///
  /// In en, this message translates to:
  /// **'Service Status'**
  String get debugServiceStatus;

  /// No description provided for @debugServiceStatusSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Health checks and diagnostics'**
  String get debugServiceStatusSubtitle;

  /// No description provided for @debugConnectionManager.
  ///
  /// In en, this message translates to:
  /// **'Connection Manager'**
  String get debugConnectionManager;

  /// No description provided for @debugHermesGateway.
  ///
  /// In en, this message translates to:
  /// **'Hermes Gateway'**
  String get debugHermesGateway;

  /// No description provided for @debugActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get debugActive;

  /// No description provided for @debugUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Unreachable'**
  String get debugUnreachable;

  /// No description provided for @debugActiveModel.
  ///
  /// In en, this message translates to:
  /// **'Active Model'**
  String get debugActiveModel;

  /// No description provided for @debugNoneSelected.
  ///
  /// In en, this message translates to:
  /// **'None selected'**
  String get debugNoneSelected;

  /// No description provided for @debugModelsAvailable.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 model available} other{{count} models available}}'**
  String debugModelsAvailable(int count);

  /// No description provided for @debugLastError.
  ///
  /// In en, this message translates to:
  /// **'Last error: {error}'**
  String debugLastError(String error);

  /// No description provided for @debugAuto.
  ///
  /// In en, this message translates to:
  /// **'auto'**
  String get debugAuto;

  /// No description provided for @debugSettings.
  ///
  /// In en, this message translates to:
  /// **'Debug Settings'**
  String get debugSettings;

  /// No description provided for @debugExportLogs.
  ///
  /// In en, this message translates to:
  /// **'Export Logs'**
  String get debugExportLogs;

  /// No description provided for @debugExportLogsDescription.
  ///
  /// In en, this message translates to:
  /// **'Export application logs and diagnostics for troubleshooting'**
  String get debugExportLogsDescription;

  /// No description provided for @wizardStepOf.
  ///
  /// In en, this message translates to:
  /// **'Step {current} of {total}'**
  String wizardStepOf(int current, int total);

  /// No description provided for @wizardSetUpLater.
  ///
  /// In en, this message translates to:
  /// **'Set up later'**
  String get wizardSetUpLater;

  /// No description provided for @wizardComplete.
  ///
  /// In en, this message translates to:
  /// **'Complete'**
  String get wizardComplete;

  /// No description provided for @wizardLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading...'**
  String get wizardLoading;

  /// No description provided for @wizardNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get wizardNext;

  /// No description provided for @wizardCompletionFailed.
  ///
  /// In en, this message translates to:
  /// **'Setup could not be completed right now. Please try again.'**
  String get wizardCompletionFailed;

  /// No description provided for @welcomeStepSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Your privacy-first local AI companion'**
  String get welcomeStepSubtitle;

  /// No description provided for @welcomeFeatureChat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get welcomeFeatureChat;

  /// No description provided for @welcomeFeatureChatDescription.
  ///
  /// In en, this message translates to:
  /// **'Streaming AI responses'**
  String get welcomeFeatureChatDescription;

  /// No description provided for @welcomeFeatureRuntimes.
  ///
  /// In en, this message translates to:
  /// **'Agent Runtimes'**
  String get welcomeFeatureRuntimes;

  /// No description provided for @welcomeFeatureRuntimesDescription.
  ///
  /// In en, this message translates to:
  /// **'Hermes Agent on this device or over Tailscale'**
  String get welcomeFeatureRuntimesDescription;

  /// No description provided for @welcomeFeatureDesktopDescription.
  ///
  /// In en, this message translates to:
  /// **'GUI automation'**
  String get welcomeFeatureDesktopDescription;

  /// No description provided for @welcomeFeatureVisionDescription.
  ///
  /// In en, this message translates to:
  /// **'Screen understanding'**
  String get welcomeFeatureVisionDescription;

  /// No description provided for @welcomeStepInfo.
  ///
  /// In en, this message translates to:
  /// **'We\'ll set up your local AI in about 2 minutes. Processing happens on the machine that runs your agent runtime: this computer, or another machine you choose.'**
  String get welcomeStepInfo;

  /// No description provided for @locationTitle.
  ///
  /// In en, this message translates to:
  /// **'Where is Hermes running?'**
  String get locationTitle;

  /// No description provided for @locationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Hermes can run on this computer or on another machine you reach over Tailscale — including a VPS.'**
  String get locationSubtitle;

  /// No description provided for @locationThisDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get locationThisDevice;

  /// No description provided for @locationThisDeviceDescription.
  ///
  /// In en, this message translates to:
  /// **'Hermes is installed and running locally'**
  String get locationThisDeviceDescription;

  /// No description provided for @locationTailscale.
  ///
  /// In en, this message translates to:
  /// **'Tailscale device or VPS'**
  String get locationTailscale;

  /// No description provided for @locationTailscaleDescription.
  ///
  /// In en, this message translates to:
  /// **'Hermes on a home server, VPS, or other machine on your tailnet'**
  String get locationTailscaleDescription;

  /// No description provided for @tailscaleDiscovering.
  ///
  /// In en, this message translates to:
  /// **'Discovering Tailscale devices...'**
  String get tailscaleDiscovering;

  /// No description provided for @tailscaleScanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning your tailnet'**
  String get tailscaleScanning;

  /// No description provided for @tailscaleNoDevices.
  ///
  /// In en, this message translates to:
  /// **'No Tailscale Devices Found'**
  String get tailscaleNoDevices;

  /// No description provided for @tailscaleNoDevicesHelp.
  ///
  /// In en, this message translates to:
  /// **'Make sure Tailscale is installed and logged in.'**
  String get tailscaleNoDevicesHelp;

  /// No description provided for @tailscaleChooseOtherMethod.
  ///
  /// In en, this message translates to:
  /// **'Choose different connection method'**
  String get tailscaleChooseOtherMethod;

  /// No description provided for @tailscaleSelectServer.
  ///
  /// In en, this message translates to:
  /// **'Select your Hermes server'**
  String get tailscaleSelectServer;

  /// No description provided for @tailscaleSelectServerHelp.
  ///
  /// In en, this message translates to:
  /// **'Pick the VPS or machine running Hermes on your tailnet (port {port})'**
  String tailscaleSelectServerHelp(String port);

  /// No description provided for @tailscaleNoIp.
  ///
  /// In en, this message translates to:
  /// **'No IP'**
  String get tailscaleNoIp;

  /// No description provided for @tailscaleOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get tailscaleOnline;

  /// No description provided for @urlRemoteSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm the Tailscale URL, then paste the API key from your server.'**
  String get urlRemoteSubtitle;

  /// No description provided for @urlLooking.
  ///
  /// In en, this message translates to:
  /// **'Looking for Hermes on this device...'**
  String get urlLooking;

  /// No description provided for @urlDetected.
  ///
  /// In en, this message translates to:
  /// **'Hermes is running on this device. We auto-detected the connection details below.'**
  String get urlDetected;

  /// No description provided for @urlEnterLocal.
  ///
  /// In en, this message translates to:
  /// **'Enter the Hermes Agent URL for this device. The default port is {port}.'**
  String urlEnterLocal(String port);

  /// No description provided for @urlConnectRemote.
  ///
  /// In en, this message translates to:
  /// **'Connect to remote Hermes'**
  String get urlConnectRemote;

  /// No description provided for @urlConnectLocal.
  ///
  /// In en, this message translates to:
  /// **'Connect to Hermes Agent'**
  String get urlConnectLocal;

  /// No description provided for @urlLabel.
  ///
  /// In en, this message translates to:
  /// **'Hermes Agent URL'**
  String get urlLabel;

  /// No description provided for @urlAutoDetectingKey.
  ///
  /// In en, this message translates to:
  /// **'Auto-detecting API key...'**
  String get urlAutoDetectingKey;

  /// No description provided for @urlApiKeyRequired.
  ///
  /// In en, this message translates to:
  /// **'Hermes API Key (required)'**
  String get urlApiKeyRequired;

  /// No description provided for @urlApiKey.
  ///
  /// In en, this message translates to:
  /// **'Hermes API Key'**
  String get urlApiKey;

  /// No description provided for @urlApiKeyRemoteHint.
  ///
  /// In en, this message translates to:
  /// **'From API_SERVER_KEY on the remote server'**
  String get urlApiKeyRemoteHint;

  /// No description provided for @urlApiKeyLocalHint.
  ///
  /// In en, this message translates to:
  /// **'Auto-discovered from Hermes config'**
  String get urlApiKeyLocalHint;

  /// No description provided for @urlAutoDiscovered.
  ///
  /// In en, this message translates to:
  /// **'Auto-discovered from Hermes configuration'**
  String get urlAutoDiscovered;

  /// No description provided for @urlSaveContinue.
  ///
  /// In en, this message translates to:
  /// **'Save and Continue'**
  String get urlSaveContinue;

  /// No description provided for @urlCommandCopied.
  ///
  /// In en, this message translates to:
  /// **'Command copied — run it on your VPS'**
  String get urlCommandCopied;

  /// No description provided for @urlRemoteHelp.
  ///
  /// In en, this message translates to:
  /// **'On your VPS, run this command and paste the output into the API key field above.'**
  String get urlRemoteHelp;

  /// No description provided for @urlCopyCommand.
  ///
  /// In en, this message translates to:
  /// **'Copy command'**
  String get urlCopyCommand;

  /// No description provided for @connTesting.
  ///
  /// In en, this message translates to:
  /// **'Testing connection...'**
  String get connTesting;

  /// No description provided for @connDns.
  ///
  /// In en, this message translates to:
  /// **'DNS resolution'**
  String get connDns;

  /// No description provided for @connTcp.
  ///
  /// In en, this message translates to:
  /// **'TCP connection'**
  String get connTcp;

  /// No description provided for @connNotTestedYet.
  ///
  /// In en, this message translates to:
  /// **'Connection not tested yet'**
  String get connNotTestedYet;

  /// No description provided for @connTestAction.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get connTestAction;

  /// No description provided for @connRuntimeApi.
  ///
  /// In en, this message translates to:
  /// **'Runtime API'**
  String get connRuntimeApi;

  /// No description provided for @connUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get connUnknown;

  /// No description provided for @connFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection Failed'**
  String get connFailed;

  /// No description provided for @connRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry Test'**
  String get connRetry;

  /// No description provided for @connCheckSettings.
  ///
  /// In en, this message translates to:
  /// **'Check connection settings'**
  String get connCheckSettings;

  /// No description provided for @connConnectingTo.
  ///
  /// In en, this message translates to:
  /// **'Connecting to: {url}'**
  String connConnectingTo(String url);

  /// No description provided for @connSuccess.
  ///
  /// In en, this message translates to:
  /// **'Connection Successful!'**
  String get connSuccess;

  /// No description provided for @connConnectedTo.
  ///
  /// In en, this message translates to:
  /// **'Connected to:'**
  String get connConnectedTo;

  /// No description provided for @completionAllSet.
  ///
  /// In en, this message translates to:
  /// **'Almost done'**
  String get completionAllSet;

  /// No description provided for @completionConfigured.
  ///
  /// In en, this message translates to:
  /// **'Review your setup, then select Complete to save it.'**
  String get completionConfigured;

  /// No description provided for @completionSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving configuration...'**
  String get completionSaving;

  /// No description provided for @completionConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Configuration:'**
  String get completionConfiguration;

  /// No description provided for @completionRuntime.
  ///
  /// In en, this message translates to:
  /// **'Runtime'**
  String get completionRuntime;

  /// No description provided for @completionLocation.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get completionLocation;

  /// No description provided for @completionLocal.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get completionLocal;

  /// No description provided for @completionRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote'**
  String get completionRemote;

  /// No description provided for @completionReady.
  ///
  /// In en, this message translates to:
  /// **'Next: start chatting'**
  String get completionReady;

  /// No description provided for @completionDone.
  ///
  /// In en, this message translates to:
  /// **'After you select Complete, the chat opens.'**
  String get completionDone;

  /// No description provided for @installStatusInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get installStatusInstalled;

  /// No description provided for @installStatusSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get installStatusSkipped;

  /// No description provided for @installStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get installStatusFailed;

  /// No description provided for @providerCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get providerCustom;

  /// No description provided for @botInstallComplete.
  ///
  /// In en, this message translates to:
  /// **'Install complete. All steps succeeded or were skipped.'**
  String get botInstallComplete;

  /// No description provided for @botInstallFailed.
  ///
  /// In en, this message translates to:
  /// **'Install failed: {steps}'**
  String botInstallFailed(String steps);

  /// No description provided for @eventsTitle.
  ///
  /// In en, this message translates to:
  /// **'Event Stream'**
  String get eventsTitle;

  /// No description provided for @eventsRunFinished.
  ///
  /// In en, this message translates to:
  /// **'Run finished'**
  String get eventsRunFinished;

  /// No description provided for @eventsNoRuntime.
  ///
  /// In en, this message translates to:
  /// **'No agent runtime connected'**
  String get eventsNoRuntime;

  /// No description provided for @eventsConnectHelp.
  ///
  /// In en, this message translates to:
  /// **'Connect to a Hermes runtime to see live events.'**
  String get eventsConnectHelp;

  /// No description provided for @eventsResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get eventsResume;

  /// No description provided for @eventsPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get eventsPause;

  /// No description provided for @eventsWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for agent events…'**
  String get eventsWaiting;

  /// No description provided for @guiTitle.
  ///
  /// In en, this message translates to:
  /// **'GUI Automation'**
  String get guiTitle;

  /// No description provided for @guiActionsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'GUI control is off for this runtime. The runtime plugin does that work, and this runtime has none.'**
  String get guiActionsUnavailable;

  /// No description provided for @guiLocalRuntime.
  ///
  /// In en, this message translates to:
  /// **'The Hermes computer-use tool is blocked. Desktop control goes through the {product} plugin, and you approve every action in this app. Those controls are not available yet. This app does not capture the screen or send it anywhere.'**
  String guiLocalRuntime(String product);

  /// No description provided for @guiHarnessConsent.
  ///
  /// In en, this message translates to:
  /// **'Allow the runtime plugin to use its other screenshot tools'**
  String get guiHarnessConsent;

  /// No description provided for @guiHarnessAllowed.
  ///
  /// In en, this message translates to:
  /// **'Allowed for the other screenshot tools only. The Hermes computer-use tool stays blocked. This app does not capture the screen.'**
  String get guiHarnessAllowed;

  /// No description provided for @guiAuditUnavailable.
  ///
  /// In en, this message translates to:
  /// **'GUI control stays off because the audit log could not be written.'**
  String get guiAuditUnavailable;

  /// No description provided for @guiStateUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Screen control stays off. This app cannot reach the Hermes folder where the plugin reads this setting.'**
  String get guiStateUnavailable;

  /// No description provided for @guiStateWriteFailed.
  ///
  /// In en, this message translates to:
  /// **'The setting could not be saved, so screen control stays as it was.'**
  String get guiStateWriteFailed;

  /// No description provided for @adminUsersTitle.
  ///
  /// In en, this message translates to:
  /// **'User Management'**
  String get adminUsersTitle;

  /// No description provided for @adminUsersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'View and manage user accounts, subscriptions, and permissions'**
  String get adminUsersSubtitle;

  /// No description provided for @adminUsersSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by email, username, or user ID...'**
  String get adminUsersSearchHint;

  /// No description provided for @adminUsersTierFilter.
  ///
  /// In en, this message translates to:
  /// **'Subscription Tier'**
  String get adminUsersTierFilter;

  /// No description provided for @adminUsersAllTiers.
  ///
  /// In en, this message translates to:
  /// **'All Tiers'**
  String get adminUsersAllTiers;

  /// No description provided for @adminUsersStatusFilter.
  ///
  /// In en, this message translates to:
  /// **'Account Status'**
  String get adminUsersStatusFilter;

  /// No description provided for @adminUsersAllStatuses.
  ///
  /// In en, this message translates to:
  /// **'All Statuses'**
  String get adminUsersAllStatuses;

  /// No description provided for @adminStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get adminStatusActive;

  /// No description provided for @adminStatusSuspended.
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get adminStatusSuspended;

  /// No description provided for @adminStatusDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get adminStatusDeleted;

  /// No description provided for @adminUsersSortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort By'**
  String get adminUsersSortBy;

  /// No description provided for @adminUsersSortRegistration.
  ///
  /// In en, this message translates to:
  /// **'Registration Date'**
  String get adminUsersSortRegistration;

  /// No description provided for @adminUsersLastLogin.
  ///
  /// In en, this message translates to:
  /// **'Last Login'**
  String get adminUsersLastLogin;

  /// No description provided for @adminEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get adminEmail;

  /// No description provided for @adminUsersAscending.
  ///
  /// In en, this message translates to:
  /// **'Ascending'**
  String get adminUsersAscending;

  /// No description provided for @adminUsersDescending.
  ///
  /// In en, this message translates to:
  /// **'Descending'**
  String get adminUsersDescending;

  /// No description provided for @adminUsersNoPermissionView.
  ///
  /// In en, this message translates to:
  /// **'You do not have permission to view users'**
  String get adminUsersNoPermissionView;

  /// No description provided for @adminUsersLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load users: {error}'**
  String adminUsersLoadFailed(String error);

  /// No description provided for @adminUsersNone.
  ///
  /// In en, this message translates to:
  /// **'No users found'**
  String get adminUsersNone;

  /// No description provided for @adminUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get adminUsername;

  /// No description provided for @adminSubscription.
  ///
  /// In en, this message translates to:
  /// **'Subscription'**
  String get adminSubscription;

  /// No description provided for @adminRegistered.
  ///
  /// In en, this message translates to:
  /// **'Registered'**
  String get adminRegistered;

  /// No description provided for @adminNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'N/A'**
  String get adminNotAvailable;

  /// No description provided for @adminViewDetails.
  ///
  /// In en, this message translates to:
  /// **'View Details'**
  String get adminViewDetails;

  /// No description provided for @adminSuspend.
  ///
  /// In en, this message translates to:
  /// **'Suspend'**
  String get adminSuspend;

  /// No description provided for @adminReactivate.
  ///
  /// In en, this message translates to:
  /// **'Reactivate'**
  String get adminReactivate;

  /// No description provided for @adminUsersShowing.
  ///
  /// In en, this message translates to:
  /// **'Showing {from}-{to} of {total} users'**
  String adminUsersShowing(int from, int to, int total);

  /// No description provided for @adminPageOf.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {total}'**
  String adminPageOf(int page, int total);

  /// No description provided for @adminUserDetailsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load user details: {error}'**
  String adminUserDetailsLoadFailed(String error);

  /// No description provided for @adminUserDetails.
  ///
  /// In en, this message translates to:
  /// **'User Details'**
  String get adminUserDetails;

  /// No description provided for @adminNoUserDetails.
  ///
  /// In en, this message translates to:
  /// **'No user details available'**
  String get adminNoUserDetails;

  /// No description provided for @adminProfileInfo.
  ///
  /// In en, this message translates to:
  /// **'Profile Information'**
  String get adminProfileInfo;

  /// No description provided for @adminUserId.
  ///
  /// In en, this message translates to:
  /// **'User ID'**
  String get adminUserId;

  /// No description provided for @adminSubscriptionInfo.
  ///
  /// In en, this message translates to:
  /// **'Subscription Information'**
  String get adminSubscriptionInfo;

  /// No description provided for @adminTier.
  ///
  /// In en, this message translates to:
  /// **'Tier'**
  String get adminTier;

  /// No description provided for @adminPeriodStart.
  ///
  /// In en, this message translates to:
  /// **'Current Period Start'**
  String get adminPeriodStart;

  /// No description provided for @adminPeriodEnd.
  ///
  /// In en, this message translates to:
  /// **'Current Period End'**
  String get adminPeriodEnd;

  /// No description provided for @adminCancellation.
  ///
  /// In en, this message translates to:
  /// **'Cancellation'**
  String get adminCancellation;

  /// No description provided for @adminCancelAtPeriodEnd.
  ///
  /// In en, this message translates to:
  /// **'Scheduled at period end'**
  String get adminCancelAtPeriodEnd;

  /// No description provided for @adminRecentPayments.
  ///
  /// In en, this message translates to:
  /// **'Recent Payment History'**
  String get adminRecentPayments;

  /// No description provided for @adminActiveSessions.
  ///
  /// In en, this message translates to:
  /// **'Active Sessions'**
  String get adminActiveSessions;

  /// No description provided for @adminRecentActivity.
  ///
  /// In en, this message translates to:
  /// **'Recent Activity'**
  String get adminRecentActivity;

  /// No description provided for @adminDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get adminDate;

  /// No description provided for @adminAmount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get adminAmount;

  /// No description provided for @adminMethod.
  ///
  /// In en, this message translates to:
  /// **'Method'**
  String get adminMethod;

  /// No description provided for @adminIpAddress.
  ///
  /// In en, this message translates to:
  /// **'IP Address'**
  String get adminIpAddress;

  /// No description provided for @adminUserAgent.
  ///
  /// In en, this message translates to:
  /// **'User Agent'**
  String get adminUserAgent;

  /// No description provided for @adminLastActive.
  ///
  /// In en, this message translates to:
  /// **'Last Active'**
  String get adminLastActive;

  /// No description provided for @adminUnknownAction.
  ///
  /// In en, this message translates to:
  /// **'Unknown action'**
  String get adminUnknownAction;

  /// No description provided for @adminInvalidDate.
  ///
  /// In en, this message translates to:
  /// **'Invalid date'**
  String get adminInvalidDate;

  /// No description provided for @adminNoPermissionEdit.
  ///
  /// In en, this message translates to:
  /// **'You do not have permission to edit users'**
  String get adminNoPermissionEdit;

  /// No description provided for @adminSubscriptionUpdated.
  ///
  /// In en, this message translates to:
  /// **'User subscription updated successfully'**
  String get adminSubscriptionUpdated;

  /// No description provided for @adminUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to update user: {error}'**
  String adminUpdateFailed(String error);

  /// No description provided for @adminEditSubscriptionTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit User Subscription'**
  String get adminEditSubscriptionTitle;

  /// No description provided for @adminUserLabel.
  ///
  /// In en, this message translates to:
  /// **'User: {email}'**
  String adminUserLabel(String email);

  /// No description provided for @adminSuspendReasonMissing.
  ///
  /// In en, this message translates to:
  /// **'Please provide a reason for suspension'**
  String get adminSuspendReasonMissing;

  /// No description provided for @adminNoPermissionSuspend.
  ///
  /// In en, this message translates to:
  /// **'You do not have permission to suspend users'**
  String get adminNoPermissionSuspend;

  /// No description provided for @adminSuspended.
  ///
  /// In en, this message translates to:
  /// **'User suspended successfully'**
  String get adminSuspended;

  /// No description provided for @adminSuspendFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to suspend user: {error}'**
  String adminSuspendFailed(String error);

  /// No description provided for @adminSuspendTitle.
  ///
  /// In en, this message translates to:
  /// **'Suspend User Account'**
  String get adminSuspendTitle;

  /// No description provided for @adminSuspendWarning.
  ///
  /// In en, this message translates to:
  /// **'This will suspend the user account and prevent them from accessing the application.'**
  String get adminSuspendWarning;

  /// No description provided for @adminSuspendReason.
  ///
  /// In en, this message translates to:
  /// **'Reason for suspension *'**
  String get adminSuspendReason;

  /// No description provided for @adminSuspendReasonHint.
  ///
  /// In en, this message translates to:
  /// **'Enter the reason for suspending this account'**
  String get adminSuspendReasonHint;

  /// No description provided for @adminNoPermissionReactivate.
  ///
  /// In en, this message translates to:
  /// **'You do not have permission to reactivate users'**
  String get adminNoPermissionReactivate;

  /// No description provided for @adminReactivated.
  ///
  /// In en, this message translates to:
  /// **'User reactivated successfully'**
  String get adminReactivated;

  /// No description provided for @adminReactivateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to reactivate user: {error}'**
  String adminReactivateFailed(String error);

  /// No description provided for @adminReactivateTitle.
  ///
  /// In en, this message translates to:
  /// **'Reactivate User Account'**
  String get adminReactivateTitle;

  /// No description provided for @adminReactivateInfo.
  ///
  /// In en, this message translates to:
  /// **'This will reactivate the user account and restore their access to the application.'**
  String get adminReactivateInfo;

  /// No description provided for @adminDashboardTitle.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get adminDashboardTitle;

  /// No description provided for @adminRefreshMetrics.
  ///
  /// In en, this message translates to:
  /// **'Refresh metrics'**
  String get adminRefreshMetrics;

  /// No description provided for @adminTotalUsers.
  ///
  /// In en, this message translates to:
  /// **'Total Users'**
  String get adminTotalUsers;

  /// No description provided for @adminNewThisMonth.
  ///
  /// In en, this message translates to:
  /// **'{count} new this month'**
  String adminNewThisMonth(String count);

  /// No description provided for @adminActiveUsers.
  ///
  /// In en, this message translates to:
  /// **'Active Users'**
  String get adminActiveUsers;

  /// No description provided for @adminPercentOfTotal.
  ///
  /// In en, this message translates to:
  /// **'{percent}% of total'**
  String adminPercentOfTotal(String percent);

  /// No description provided for @adminMrr.
  ///
  /// In en, this message translates to:
  /// **'Monthly Recurring Revenue'**
  String get adminMrr;

  /// No description provided for @adminFromSubscribers.
  ///
  /// In en, this message translates to:
  /// **'From {count} subscribers'**
  String adminFromSubscribers(String count);

  /// No description provided for @adminCurrentMonthRevenue.
  ///
  /// In en, this message translates to:
  /// **'Current Month Revenue'**
  String get adminCurrentMonthRevenue;

  /// No description provided for @adminTransactionsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} transactions'**
  String adminTransactionsCount(String count);

  /// No description provided for @adminSubscriptionDistribution.
  ///
  /// In en, this message translates to:
  /// **'Subscription Distribution'**
  String get adminSubscriptionDistribution;

  /// No description provided for @adminConversionRate.
  ///
  /// In en, this message translates to:
  /// **'Conversion Rate: {rate}%'**
  String adminConversionRate(String rate);

  /// No description provided for @adminTierFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get adminTierFree;

  /// No description provided for @adminTierPremium.
  ///
  /// In en, this message translates to:
  /// **'Premium'**
  String get adminTierPremium;

  /// No description provided for @adminTierEnterprise.
  ///
  /// In en, this message translates to:
  /// **'Enterprise'**
  String get adminTierEnterprise;

  /// No description provided for @adminCountPercent.
  ///
  /// In en, this message translates to:
  /// **'{count} ({percent}%)'**
  String adminCountPercent(int count, String percent);

  /// No description provided for @adminNoRecentTransactions.
  ///
  /// In en, this message translates to:
  /// **'No recent transactions'**
  String get adminNoRecentTransactions;

  /// No description provided for @adminRecentTransactions.
  ///
  /// In en, this message translates to:
  /// **'Recent Transactions'**
  String get adminRecentTransactions;

  /// No description provided for @adminToday.
  ///
  /// In en, this message translates to:
  /// **'Today {time}'**
  String adminToday(String time);

  /// No description provided for @adminYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get adminYesterday;

  /// No description provided for @adminDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{days} days ago'**
  String adminDaysAgo(int days);

  /// No description provided for @auditLoadDetailsFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load log details: {error}'**
  String auditLoadDetailsFailed(String error);

  /// No description provided for @auditExported.
  ///
  /// In en, this message translates to:
  /// **'Audit logs exported successfully'**
  String get auditExported;

  /// No description provided for @auditExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to export logs: {error}'**
  String auditExportFailed(String error);

  /// No description provided for @auditTitle.
  ///
  /// In en, this message translates to:
  /// **'Audit Logs'**
  String get auditTitle;

  /// No description provided for @auditFilters.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get auditFilters;

  /// No description provided for @auditExportCsv.
  ///
  /// In en, this message translates to:
  /// **'Export CSV'**
  String get auditExportCsv;

  /// No description provided for @auditFilterAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin: {value}'**
  String auditFilterAdmin(String value);

  /// No description provided for @auditFilterAction.
  ///
  /// In en, this message translates to:
  /// **'Action: {value}'**
  String auditFilterAction(String value);

  /// No description provided for @auditFilterResource.
  ///
  /// In en, this message translates to:
  /// **'Resource: {value}'**
  String auditFilterResource(String value);

  /// No description provided for @auditFilterAffectedUser.
  ///
  /// In en, this message translates to:
  /// **'Affected User: {value}'**
  String auditFilterAffectedUser(String value);

  /// No description provided for @auditFilterFrom.
  ///
  /// In en, this message translates to:
  /// **'From: {date}'**
  String auditFilterFrom(String date);

  /// No description provided for @auditFilterTo.
  ///
  /// In en, this message translates to:
  /// **'To: {date}'**
  String auditFilterTo(String date);

  /// No description provided for @auditFilterSeverity.
  ///
  /// In en, this message translates to:
  /// **'Severity: {value}'**
  String auditFilterSeverity(String value);

  /// No description provided for @auditTimestamp.
  ///
  /// In en, this message translates to:
  /// **'Timestamp'**
  String get auditTimestamp;

  /// No description provided for @auditAction.
  ///
  /// In en, this message translates to:
  /// **'Action'**
  String get auditAction;

  /// No description provided for @auditResource.
  ///
  /// In en, this message translates to:
  /// **'Resource'**
  String get auditResource;

  /// No description provided for @auditAdmin.
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get auditAdmin;

  /// No description provided for @auditAffectedUser.
  ///
  /// In en, this message translates to:
  /// **'Affected User'**
  String get auditAffectedUser;

  /// No description provided for @auditSeverity.
  ///
  /// In en, this message translates to:
  /// **'Severity'**
  String get auditSeverity;

  /// No description provided for @auditShowing.
  ///
  /// In en, this message translates to:
  /// **'Showing {from}-{to} of {total} logs'**
  String auditShowing(int from, int to, int total);

  /// No description provided for @auditError.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String auditError(String error);

  /// No description provided for @auditNone.
  ///
  /// In en, this message translates to:
  /// **'No audit logs found'**
  String get auditNone;

  /// No description provided for @auditClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get auditClearFilters;

  /// No description provided for @auditFilterTitle.
  ///
  /// In en, this message translates to:
  /// **'Filter Audit Logs'**
  String get auditFilterTitle;

  /// No description provided for @auditAdminUserId.
  ///
  /// In en, this message translates to:
  /// **'Admin User ID'**
  String get auditAdminUserId;

  /// No description provided for @auditAdminUserIdHint.
  ///
  /// In en, this message translates to:
  /// **'Filter by admin user ID'**
  String get auditAdminUserIdHint;

  /// No description provided for @auditActionHint.
  ///
  /// In en, this message translates to:
  /// **'e.g., user_suspended, refund_processed'**
  String get auditActionHint;

  /// No description provided for @auditResourceType.
  ///
  /// In en, this message translates to:
  /// **'Resource Type'**
  String get auditResourceType;

  /// No description provided for @auditResourceTypeHint.
  ///
  /// In en, this message translates to:
  /// **'e.g., user, subscription, transaction'**
  String get auditResourceTypeHint;

  /// No description provided for @auditAffectedUserId.
  ///
  /// In en, this message translates to:
  /// **'Affected User ID'**
  String get auditAffectedUserId;

  /// No description provided for @auditAffectedUserIdHint.
  ///
  /// In en, this message translates to:
  /// **'Filter by affected user ID'**
  String get auditAffectedUserIdHint;

  /// No description provided for @auditDateRange.
  ///
  /// In en, this message translates to:
  /// **'Date Range'**
  String get auditDateRange;

  /// No description provided for @auditStartDate.
  ///
  /// In en, this message translates to:
  /// **'Start Date'**
  String get auditStartDate;

  /// No description provided for @auditEndDate.
  ///
  /// In en, this message translates to:
  /// **'End Date'**
  String get auditEndDate;

  /// No description provided for @auditAllSeverities.
  ///
  /// In en, this message translates to:
  /// **'All severities'**
  String get auditAllSeverities;

  /// No description provided for @auditClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear All'**
  String get auditClearAll;

  /// No description provided for @auditDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Audit Log Details'**
  String get auditDetailsTitle;

  /// No description provided for @auditLogId.
  ///
  /// In en, this message translates to:
  /// **'Log ID'**
  String get auditLogId;

  /// No description provided for @auditResourceId.
  ///
  /// In en, this message translates to:
  /// **'Resource ID'**
  String get auditResourceId;

  /// No description provided for @auditAdminUser.
  ///
  /// In en, this message translates to:
  /// **'Admin User'**
  String get auditAdminUser;

  /// No description provided for @auditRole.
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get auditRole;

  /// No description provided for @auditActionDetails.
  ///
  /// In en, this message translates to:
  /// **'Action Details'**
  String get auditActionDetails;

  /// No description provided for @adminsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load administrators: {error}'**
  String adminsLoadFailed(String error);

  /// No description provided for @adminsRevokeTitle.
  ///
  /// In en, this message translates to:
  /// **'Revoke Admin Role'**
  String get adminsRevokeTitle;

  /// No description provided for @adminsRevokeConfirm.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to revoke the {role} role from {email}?'**
  String adminsRevokeConfirm(String role, String email);

  /// No description provided for @adminsRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get adminsRevoke;

  /// No description provided for @adminsRevoked.
  ///
  /// In en, this message translates to:
  /// **'Admin role revoked successfully'**
  String get adminsRevoked;

  /// No description provided for @adminsRevokeFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to revoke role: {error}'**
  String adminsRevokeFailed(String error);

  /// No description provided for @adminsRoleSuper.
  ///
  /// In en, this message translates to:
  /// **'Super Admin'**
  String get adminsRoleSuper;

  /// No description provided for @adminsRoleSupport.
  ///
  /// In en, this message translates to:
  /// **'Support Admin'**
  String get adminsRoleSupport;

  /// No description provided for @adminsRoleFinance.
  ///
  /// In en, this message translates to:
  /// **'Finance Admin'**
  String get adminsRoleFinance;

  /// No description provided for @adminsSuperRequired.
  ///
  /// In en, this message translates to:
  /// **'Super Admin Access Required'**
  String get adminsSuperRequired;

  /// No description provided for @adminsSuperRequiredBody.
  ///
  /// In en, this message translates to:
  /// **'Only Super Admins can manage administrator accounts.'**
  String get adminsSuperRequiredBody;

  /// No description provided for @adminsTitle.
  ///
  /// In en, this message translates to:
  /// **'Admin Management'**
  String get adminsTitle;

  /// No description provided for @adminsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage administrator accounts and roles'**
  String get adminsSubtitle;

  /// No description provided for @adminsAdd.
  ///
  /// In en, this message translates to:
  /// **'Add Admin'**
  String get adminsAdd;

  /// No description provided for @adminsNone.
  ///
  /// In en, this message translates to:
  /// **'No administrators found'**
  String get adminsNone;

  /// No description provided for @adminsTotalActions.
  ///
  /// In en, this message translates to:
  /// **'Total Actions'**
  String get adminsTotalActions;

  /// No description provided for @adminsRecent30d.
  ///
  /// In en, this message translates to:
  /// **'Recent (30d)'**
  String get adminsRecent30d;

  /// No description provided for @adminsLastAction.
  ///
  /// In en, this message translates to:
  /// **'Last Action'**
  String get adminsLastAction;

  /// No description provided for @adminsToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get adminsToday;

  /// No description provided for @adminsWeeksAgo.
  ///
  /// In en, this message translates to:
  /// **'{weeks}w ago'**
  String adminsWeeksAgo(int weeks);

  /// No description provided for @adminsMonthsAgo.
  ///
  /// In en, this message translates to:
  /// **'{months}mo ago'**
  String adminsMonthsAgo(int months);

  /// No description provided for @adminsUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get adminsUnknown;

  /// No description provided for @adminsAssigned.
  ///
  /// In en, this message translates to:
  /// **'Admin role assigned successfully'**
  String get adminsAssigned;

  /// No description provided for @adminsAddTitle.
  ///
  /// In en, this message translates to:
  /// **'Add Administrator'**
  String get adminsAddTitle;

  /// No description provided for @adminsEmailAddress.
  ///
  /// In en, this message translates to:
  /// **'Email Address'**
  String get adminsEmailAddress;

  /// No description provided for @adminsEmailRequired.
  ///
  /// In en, this message translates to:
  /// **'Email is required'**
  String get adminsEmailRequired;

  /// No description provided for @adminsEmailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid email address'**
  String get adminsEmailInvalid;

  /// No description provided for @adminsSelectRole.
  ///
  /// In en, this message translates to:
  /// **'Select Role'**
  String get adminsSelectRole;

  /// No description provided for @adminsSupportDescription.
  ///
  /// In en, this message translates to:
  /// **'User management and support'**
  String get adminsSupportDescription;

  /// No description provided for @adminsFinanceDescription.
  ///
  /// In en, this message translates to:
  /// **'Payments, refunds, and reports'**
  String get adminsFinanceDescription;

  /// No description provided for @commonCopyMessage.
  ///
  /// In en, this message translates to:
  /// **'Copy message'**
  String get commonCopyMessage;

  /// No description provided for @crashReportingTitle.
  ///
  /// In en, this message translates to:
  /// **'Send crash reports'**
  String get crashReportingTitle;

  /// No description provided for @cloudLlmProvidersTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow cloud LLM providers'**
  String get cloudLlmProvidersTitle;

  /// No description provided for @microsoftSpeechTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow Microsoft online speech'**
  String get microsoftSpeechTitle;

  /// No description provided for @navExpandSidebar.
  ///
  /// In en, this message translates to:
  /// **'Expand sidebar'**
  String get navExpandSidebar;

  /// No description provided for @navCollapseSidebar.
  ///
  /// In en, this message translates to:
  /// **'Collapse sidebar'**
  String get navCollapseSidebar;

  /// No description provided for @agentStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent Status'**
  String get agentStatusTitle;

  /// No description provided for @agentStatusBackToChat.
  ///
  /// In en, this message translates to:
  /// **'Back to Chat'**
  String get agentStatusBackToChat;

  /// No description provided for @constructionBackToApp.
  ///
  /// In en, this message translates to:
  /// **'Back to App'**
  String get constructionBackToApp;

  /// No description provided for @voiceActionTest.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get voiceActionTest;

  /// No description provided for @voiceActionListen.
  ///
  /// In en, this message translates to:
  /// **'Listen'**
  String get voiceActionListen;

  /// No description provided for @voiceActionResetVoice.
  ///
  /// In en, this message translates to:
  /// **'Reset voice'**
  String get voiceActionResetVoice;

  /// No description provided for @voiceStatusListening.
  ///
  /// In en, this message translates to:
  /// **'Listening'**
  String get voiceStatusListening;

  /// No description provided for @voiceStatusWake.
  ///
  /// In en, this message translates to:
  /// **'Wake'**
  String get voiceStatusWake;

  /// No description provided for @voiceStatusUserLine.
  ///
  /// In en, this message translates to:
  /// **'User line'**
  String get voiceStatusUserLine;

  /// No description provided for @voiceStatusAssistantReply.
  ///
  /// In en, this message translates to:
  /// **'Assistant reply'**
  String get voiceStatusAssistantReply;

  /// No description provided for @voiceStatusDoneSpeaking.
  ///
  /// In en, this message translates to:
  /// **'Done speaking'**
  String get voiceStatusDoneSpeaking;

  /// Title of the critical-action approval dialog.
  ///
  /// In en, this message translates to:
  /// **'Approval required'**
  String get approvalTitle;

  /// Subtitle explaining human-in-the-loop approval.
  ///
  /// In en, this message translates to:
  /// **'Review what the agent wants to do before it runs.'**
  String get approvalSubtitle;

  /// Button to approve a critical action.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get approvalApprove;

  /// Button to deny a critical action.
  ///
  /// In en, this message translates to:
  /// **'Deny'**
  String get approvalDeny;

  /// Heading for the pending action detail list.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get approvalDetailsHeading;

  /// Shows which workflow requested approval.
  ///
  /// In en, this message translates to:
  /// **'Workflow: {workflowId}'**
  String approvalWorkflow(String workflowId);

  /// Label for data-export critical actions.
  ///
  /// In en, this message translates to:
  /// **'Data export'**
  String get approvalCategoryDataExport;

  /// Label for outbound integration critical actions.
  ///
  /// In en, this message translates to:
  /// **'Integration call'**
  String get approvalCategoryIntegrationCall;

  /// Label for custom workflow-marked critical actions.
  ///
  /// In en, this message translates to:
  /// **'Critical action'**
  String get approvalCategoryCustom;

  /// Label for an agent tool call that runs a shell command or code.
  ///
  /// In en, this message translates to:
  /// **'Run a command'**
  String get approvalCategoryShell;

  /// Label for an agent tool call that writes a file outside the workspace.
  ///
  /// In en, this message translates to:
  /// **'Write a file outside the workspace'**
  String get approvalCategoryFileWrite;

  /// Label for an agent tool call that sends an email, message or invoice.
  ///
  /// In en, this message translates to:
  /// **'Send an email or message'**
  String get approvalCategoryEmailSend;

  /// Label for an agent tool call that pays or refunds.
  ///
  /// In en, this message translates to:
  /// **'Make a payment'**
  String get approvalCategoryPayment;

  /// Label for an agent tool call that deletes data.
  ///
  /// In en, this message translates to:
  /// **'Delete something'**
  String get approvalCategoryDeletion;

  /// Label for a request to click, type or press keys in another application.
  ///
  /// In en, this message translates to:
  /// **'Control the desktop'**
  String get approvalCategoryDesktopInput;

  /// Heading of the approval card for one desktop action. {requester} is the name of the program that asked.
  ///
  /// In en, this message translates to:
  /// **'{requester} wants to do this on your desktop'**
  String desktopInputApprovalHeading(String requester);

  /// Card row: the application the action goes to.
  ///
  /// In en, this message translates to:
  /// **'Application'**
  String get desktopInputApp;

  /// Card row: the window the action goes to.
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get desktopInputWindow;

  /// Card row: the kind of action.
  ///
  /// In en, this message translates to:
  /// **'Action'**
  String get desktopInputAction;

  /// Card row: the element the action hits.
  ///
  /// In en, this message translates to:
  /// **'Element'**
  String get desktopInputTarget;

  /// Card row: the full text that will be typed.
  ///
  /// In en, this message translates to:
  /// **'Text to type (exactly as it will be typed)'**
  String get desktopInputText;

  /// Card row: the key chord that will be pressed.
  ///
  /// In en, this message translates to:
  /// **'Key combination'**
  String get desktopInputKeys;

  /// Shown when the system did not report a value.
  ///
  /// In en, this message translates to:
  /// **'(not reported)'**
  String get desktopInputNotReported;

  /// Kind of desktop action.
  ///
  /// In en, this message translates to:
  /// **'Click'**
  String get desktopInputKindClick;

  /// Kind of desktop action.
  ///
  /// In en, this message translates to:
  /// **'Type text'**
  String get desktopInputKindTypeText;

  /// Kind of desktop action.
  ///
  /// In en, this message translates to:
  /// **'Press keys'**
  String get desktopInputKindKeyChord;

  /// Kind of desktop action.
  ///
  /// In en, this message translates to:
  /// **'Scroll'**
  String get desktopInputKindScroll;

  /// Card value: element role and name.
  ///
  /// In en, this message translates to:
  /// **'{role}: {name}'**
  String desktopInputTargetValue(String role, String name);

  /// Explains that an approval covers one desktop action.
  ///
  /// In en, this message translates to:
  /// **'Approving allows this one action only. The next action asks again.'**
  String get desktopInputOnceNotice;

  /// Names the agent tool waiting for approval.
  ///
  /// In en, this message translates to:
  /// **'Tool: {tool}'**
  String approvalToolLine(String tool);

  /// Explains that the agent waits and that the answer covers one call.
  ///
  /// In en, this message translates to:
  /// **'The agent is paused until you decide. Approving allows this one action only.'**
  String get approvalPausedNotice;

  /// Button that approves exactly one tool call.
  ///
  /// In en, this message translates to:
  /// **'Approve once'**
  String get approvalApproveOnce;

  /// Chat notice: an agent tool call that needed approval was refused because no one answered within the time limit (unattended request).
  ///
  /// In en, this message translates to:
  /// **'Nobody answered in time, so {tool} was refused and did not run.'**
  String approvalNoticeTimedOut(String tool);

  /// Chat notice: an agent tool call was refused without asking because the request did not say what it is for.
  ///
  /// In en, this message translates to:
  /// **'{tool} was refused without asking you, because the app could not show what it would do. It did not run.'**
  String approvalNoticeNotDescribed(String tool);

  /// Chat notice: the run ended while an approval card was waiting, so the tool call was refused.
  ///
  /// In en, this message translates to:
  /// **'The request for {tool} ended before you decided, so it was refused and did not run.'**
  String approvalNoticeRunEnded(String tool);

  /// Banner chip when a critical action awaits approval.
  ///
  /// In en, this message translates to:
  /// **'Pending approval'**
  String get approvalPendingBanner;

  /// Banner chip reminding that desktop actions need approval.
  ///
  /// In en, this message translates to:
  /// **'Desktop actions require approval'**
  String get approvalDesktopActions;

  /// Snack shown when the user denies a critical action.
  ///
  /// In en, this message translates to:
  /// **'Action denied'**
  String get approvalDeniedSnack;

  /// Summary shown before approving a settings export.
  ///
  /// In en, this message translates to:
  /// **'Export all app settings to {filename}.'**
  String approvalExportSettingsSummary(String filename);

  /// Summary shown before approving an audit-log export.
  ///
  /// In en, this message translates to:
  /// **'Download admin audit logs as a CSV file.'**
  String get approvalExportAuditSummary;

  /// Summary shown before approving a device revoke integration call.
  ///
  /// In en, this message translates to:
  /// **'Revoke cloud connector access for device {deviceId}.'**
  String approvalRevokeDeviceSummary(String deviceId);

  /// Warning above the chat when saving the conversation history failed.
  ///
  /// In en, this message translates to:
  /// **'Chat history is not being saved on this device. Check that the system keyring is available, then restart the app.'**
  String get chatHistoryNotSaved;

  /// Label of the button that stops a reply while it is written. Used only when the agent runtime really cancels the work.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get chatStopReply;

  /// Label of the stop button when the agent runtime cannot cancel: the app stops showing the reply but the agent may keep working.
  ///
  /// In en, this message translates to:
  /// **'Stop showing reply'**
  String get chatStopShowingReply;

  /// Small note under a reply the user stopped; the text above it is what had arrived.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get chatReplyStopped;

  /// Label in the assistant bubble while the agent is thinking and no tool is running.
  ///
  /// In en, this message translates to:
  /// **'Thinking…'**
  String get chatThinking;

  /// Summary line in an assistant bubble when one or more tool calls finished; collapsed view that expands on tap.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 tool call} other{{count} tool calls}}'**
  String toolCallsCount(int count);

  /// Summary line in an assistant bubble while a tool call is still running; shown instead of the count.
  ///
  /// In en, this message translates to:
  /// **'Running {tool}…'**
  String toolCallsRunning(String tool);

  /// Failure marker appended to the tool calls summary when one or more calls errored; rendered in the danger colour.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{(1 failed)} other{({count} failed)}}'**
  String toolCallsFailures(int count);

  /// No description provided for @sessionsTabAgents.
  ///
  /// In en, this message translates to:
  /// **'Agent sessions'**
  String get sessionsTabAgents;

  /// No description provided for @sessionsTabScheduled.
  ///
  /// In en, this message translates to:
  /// **'Scheduled'**
  String get sessionsTabScheduled;

  /// No description provided for @sessionsPreview.
  ///
  /// In en, this message translates to:
  /// **'Last message'**
  String get sessionsPreview;

  /// No description provided for @sessionsLastActive.
  ///
  /// In en, this message translates to:
  /// **'Last active'**
  String get sessionsLastActive;

  /// No description provided for @agentsRegistrySignInRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign in to see registered agents.'**
  String get agentsRegistrySignInRequired;

  /// Shown when the app refuses a sign-in callback link.
  ///
  /// In en, this message translates to:
  /// **'Sign-in was not completed: the sign-in link is invalid, expired, or was not started from this app. Start sign-in again from the app.'**
  String get authCallbackRejected;

  /// Shown when a sign-in link would replace the signed-in account without the user starting a sign-in.
  ///
  /// In en, this message translates to:
  /// **'This sign-in link is for a different account. Your current session was kept. Sign out, then start sign-in again from the app to switch accounts.'**
  String get authCallbackDifferentAccount;

  /// No description provided for @agentsRegistryForbidden.
  ///
  /// In en, this message translates to:
  /// **'Your account is not allowed to view the agent registry.'**
  String get agentsRegistryForbidden;

  /// Error shown when the agent registry cannot be loaded.
  ///
  /// In en, this message translates to:
  /// **'Could not load the agent registry: {error}'**
  String agentsRegistryLoadFailed(String error);

  /// No description provided for @adminDnsDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete DNS record?'**
  String get adminDnsDeleteConfirmTitle;

  /// Confirmation shown before an admin deletes a live DNS record.
  ///
  /// In en, this message translates to:
  /// **'This removes the {recordType} record \"{recordName}\" from the live DNS zone. Email delivery or authentication that relies on it can stop working.'**
  String adminDnsDeleteConfirmBody(String recordType, String recordName);

  /// No description provided for @adminDnsDeleteConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Delete record'**
  String get adminDnsDeleteConfirmAction;

  /// No description provided for @adminDnsValidationPassed.
  ///
  /// In en, this message translates to:
  /// **'All DNS records passed validation'**
  String get adminDnsValidationPassed;

  /// No description provided for @adminDnsValidationFailed.
  ///
  /// In en, this message translates to:
  /// **'Some DNS records failed validation:'**
  String get adminDnsValidationFailed;

  /// One failed DNS record in the validation result list.
  ///
  /// In en, this message translates to:
  /// **'{recordType}: {message}'**
  String adminDnsValidationErrorLine(String recordType, String message);

  /// No description provided for @adminDnsValidationNoDetails.
  ///
  /// In en, this message translates to:
  /// **'No details were returned for this record.'**
  String get adminDnsValidationNoDetails;

  /// No description provided for @adminEmailSaveNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Saving email provider settings is not available yet: the server does not accept this configuration from the app. Nothing on this form is saved.'**
  String get adminEmailSaveNotAvailable;

  /// No description provided for @adminEmailSaveNotAvailableButton.
  ///
  /// In en, this message translates to:
  /// **'Save (not available yet)'**
  String get adminEmailSaveNotAvailableButton;

  /// No description provided for @cloudServicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Cloud services'**
  String get cloudServicesTitle;

  /// No description provided for @cloudServicesSubtitleDefault.
  ///
  /// In en, this message translates to:
  /// **'Off by default. While off, nothing is sent to the {product} cloud service.'**
  String cloudServicesSubtitleDefault(String product);

  /// No description provided for @cloudServicesSubtitleOnRegistered.
  ///
  /// In en, this message translates to:
  /// **'On. This device is registered with the {product} cloud service. Brain sync and chat history use it from their next sync.'**
  String cloudServicesSubtitleOnRegistered(String product);

  /// No description provided for @cloudServicesSubtitleOnPending.
  ///
  /// In en, this message translates to:
  /// **'On. Brain sync and chat history use the {product} cloud service from their next sync. Device registration has not completed; the app tries again the next time it starts.'**
  String cloudServicesSubtitleOnPending(String product);

  /// No description provided for @cloudServicesSubtitleOff.
  ///
  /// In en, this message translates to:
  /// **'Off. Nothing more is sent to the {product} cloud service. Data already uploaded stays on the server: turning this off does not delete it.'**
  String cloudServicesSubtitleOff(String product);

  /// No description provided for @cloudServicesSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save this setting. Nothing was changed.'**
  String get cloudServicesSaveFailed;

  /// No description provided for @cloudServicesDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Turn on cloud services?'**
  String get cloudServicesDialogTitle;

  /// No description provided for @cloudServicesDialogIntro.
  ///
  /// In en, this message translates to:
  /// **'While this is on, the app sends the following to the {product} cloud service:'**
  String cloudServicesDialogIntro(String product);

  /// No description provided for @cloudServicesDialogDeviceRegistration.
  ///
  /// In en, this message translates to:
  /// **'Device registration and a heartbeat every 2 minutes: this device\'s ID, name, platform and app version.'**
  String get cloudServicesDialogDeviceRegistration;

  /// No description provided for @cloudServicesDialogBrainSync.
  ///
  /// In en, this message translates to:
  /// **'Brain sync every 5 minutes: agent activity events and pending record changes stored on this device are uploaded, and recent events are downloaded.'**
  String get cloudServicesDialogBrainSync;

  /// No description provided for @cloudServicesDialogChatHistory.
  ///
  /// In en, this message translates to:
  /// **'Chat history, while you are signed in: your conversations and their messages are uploaded, and conversations saved on the server are downloaded.'**
  String get cloudServicesDialogChatHistory;

  /// No description provided for @cloudServicesDialogWebNote.
  ///
  /// In en, this message translates to:
  /// **'In the web app, chat history is uploaded only while this is on. With it off, the current session stays in memory and is not stored in the browser or on the server.'**
  String get cloudServicesDialogWebNote;

  /// No description provided for @wizardCloudServicesQuietNote.
  ///
  /// In en, this message translates to:
  /// **'Cloud services are off. You can turn them on later in Settings.'**
  String get wizardCloudServicesQuietNote;

  /// No description provided for @cloudServicesDialogOutro.
  ///
  /// In en, this message translates to:
  /// **'You can turn this off at any time. Turning it off stops new uploads; it does not delete data already uploaded.'**
  String get cloudServicesDialogOutro;

  /// No description provided for @cloudServicesDialogCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cloudServicesDialogCancel;

  /// No description provided for @cloudServicesDialogConfirm.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get cloudServicesDialogConfirm;

  /// No description provided for @localModelCheckChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking whether this computer can host a local model...'**
  String get localModelCheckChecking;

  /// No description provided for @appRuntimeCheckSupportedTitle.
  ///
  /// In en, this message translates to:
  /// **'The app can run on this computer'**
  String get appRuntimeCheckSupportedTitle;

  /// No description provided for @appRuntimeCheckSupportedBody.
  ///
  /// In en, this message translates to:
  /// **'No hardware minimum is defined for the app itself yet, so an ordinary desktop or laptop is reported as supported unless detection fails. This is separate from the local model check below.'**
  String get appRuntimeCheckSupportedBody;

  /// No description provided for @appRuntimeCheckUnknownTitle.
  ///
  /// In en, this message translates to:
  /// **'Could not check whether the app can run here'**
  String get appRuntimeCheckUnknownTitle;

  /// No description provided for @appRuntimeCheckUnknownBody.
  ///
  /// In en, this message translates to:
  /// **'Hardware detection did not return a result. This does not mean the app cannot run on this computer: no hardware minimum is defined for the app itself yet.'**
  String get appRuntimeCheckUnknownBody;

  /// No description provided for @localModelCheckSectionLabel.
  ///
  /// In en, this message translates to:
  /// **'Local model (separate from running the app)'**
  String get localModelCheckSectionLabel;

  /// No description provided for @localModelGpuNote.
  ///
  /// In en, this message translates to:
  /// **'Only harness evidence counts: Hermes loaded models or catalog GPU fit (not spill to system RAM), or a reachable Ollama, LM Studio, or llama.cpp server with a model already loaded. System memory alone and CPU-only inference do not count.'**
  String get localModelGpuNote;

  /// No description provided for @localModelCheckSufficientTitle.
  ///
  /// In en, this message translates to:
  /// **'This computer can host a local model'**
  String get localModelCheckSufficientTitle;

  /// No description provided for @localModelCheckSufficientBody.
  ///
  /// In en, this message translates to:
  /// **'Your agent runtime and its local model can run here.'**
  String get localModelCheckSufficientBody;

  /// No description provided for @localModelCheckInsufficientTitle.
  ///
  /// In en, this message translates to:
  /// **'This computer may not have enough hardware for a local model'**
  String get localModelCheckInsufficientTitle;

  /// No description provided for @localModelCheckInsufficientBody.
  ///
  /// In en, this message translates to:
  /// **'You can still use the app here: the model can run on a local machine we provide, or on another computer you choose.'**
  String get localModelCheckInsufficientBody;

  /// No description provided for @localModelCheckUnknownTitle.
  ///
  /// In en, this message translates to:
  /// **'Local model check not available'**
  String get localModelCheckUnknownTitle;

  /// No description provided for @localModelCheckUnknownBody.
  ///
  /// In en, this message translates to:
  /// **'A local model needs harness evidence: a Hermes loaded model or GPU-fit catalog entry, or a loaded model in Ollama, LM Studio, or llama.cpp. If this computer has none of these, the model can run on a local machine we provide.'**
  String get localModelCheckUnknownBody;

  /// No description provided for @localModelReasonUnsupportedPlatform.
  ///
  /// In en, this message translates to:
  /// **'Harness detection is not available on this platform.'**
  String get localModelReasonUnsupportedPlatform;

  /// No description provided for @localModelReasonNoHarness.
  ///
  /// In en, this message translates to:
  /// **'Not proven: no local model harness was detected. System memory ({memoryGb} GB) alone does not count.'**
  String localModelReasonNoHarness(String memoryGb);

  /// No description provided for @localModelReasonHarnessEvidenceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Not proven: a local harness was found, but it exposed no loaded-model or fit evidence.'**
  String get localModelReasonHarnessEvidenceUnavailable;

  /// No description provided for @localModelReasonHermesLoadedModel.
  ///
  /// In en, this message translates to:
  /// **'Qualified by Hermes: at least one managed local model is loaded.'**
  String get localModelReasonHermesLoadedModel;

  /// No description provided for @localModelReasonHermesCatalogGpuFit.
  ///
  /// In en, this message translates to:
  /// **'Qualified by Hermes: the catalog reports a build that fits fully on GPU for this machine.'**
  String get localModelReasonHermesCatalogGpuFit;

  /// No description provided for @localModelReasonHermesCatalogSpillOnly.
  ///
  /// In en, this message translates to:
  /// **'Not proven: Hermes catalog builds for this machine spill to system RAM, which does not count as local-model capability.'**
  String get localModelReasonHermesCatalogSpillOnly;

  /// No description provided for @localModelReasonHermesCatalogNoFit.
  ///
  /// In en, this message translates to:
  /// **'Not proven: Hermes catalog reports no build that fits this machine.'**
  String get localModelReasonHermesCatalogNoFit;

  /// No description provided for @localModelArchitectureUnknown.
  ///
  /// In en, this message translates to:
  /// **'architecture not detected'**
  String get localModelArchitectureUnknown;

  /// No description provided for @localModelReasonLoadedModel.
  ///
  /// In en, this message translates to:
  /// **'Qualified by a loaded model: {providers} is running with at least one model loaded.'**
  String localModelReasonLoadedModel(String providers);

  /// No description provided for @localModelReasonProviderNoModel.
  ///
  /// In en, this message translates to:
  /// **'Not proven: {providers} is running but reports no loaded model. System memory ({memoryGb} GB) alone does not count.'**
  String localModelReasonProviderNoModel(String providers, String memoryGb);

  /// No description provided for @downloadLocalModelRequirement.
  ///
  /// In en, this message translates to:
  /// **'Running a local model on the same computer needs harness evidence: a Hermes loaded model or GPU-fit catalog entry, or a loaded model in Ollama, LM Studio, or llama.cpp. Without that, the app can use a local machine we provide to run the model.'**
  String get downloadLocalModelRequirement;

  /// No description provided for @connectorsTitle.
  ///
  /// In en, this message translates to:
  /// **'Connectors'**
  String get connectorsTitle;

  /// No description provided for @connectorsNav.
  ///
  /// In en, this message translates to:
  /// **'Connectors'**
  String get connectorsNav;

  /// No description provided for @connectorsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search connectors'**
  String get connectorsSearchHint;

  /// No description provided for @connectorsFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All ({count})'**
  String connectorsFilterAll(int count);

  /// No description provided for @connectorsFilterConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected ({count})'**
  String connectorsFilterConnected(int count);

  /// No description provided for @connectorsFilterAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available ({count})'**
  String connectorsFilterAvailable(int count);

  /// No description provided for @connectorsCategoryAll.
  ///
  /// In en, this message translates to:
  /// **'All categories'**
  String get connectorsCategoryAll;

  /// No description provided for @connectorsCategoryProductivity.
  ///
  /// In en, this message translates to:
  /// **'Productivity'**
  String get connectorsCategoryProductivity;

  /// No description provided for @connectorsCategoryEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get connectorsCategoryEmail;

  /// No description provided for @connectorsSectionConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connectorsSectionConnected;

  /// No description provided for @connectorsSectionAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get connectorsSectionAvailable;

  /// No description provided for @connectorsEmptyConnected.
  ///
  /// In en, this message translates to:
  /// **'No connected accounts'**
  String get connectorsEmptyConnected;

  /// No description provided for @connectorsEmptyAvailable.
  ///
  /// In en, this message translates to:
  /// **'No connectors match'**
  String get connectorsEmptyAvailable;

  /// No description provided for @connectorsConnectedBadge.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connectorsConnectedBadge;

  /// No description provided for @connectorsAddTooltip.
  ///
  /// In en, this message translates to:
  /// **'View connector'**
  String get connectorsAddTooltip;

  /// No description provided for @connectorsScopedTools.
  ///
  /// In en, this message translates to:
  /// **'Scoped tools'**
  String get connectorsScopedTools;

  /// No description provided for @connectorsNoTools.
  ///
  /// In en, this message translates to:
  /// **'No tools are granted'**
  String get connectorsNoTools;

  /// No description provided for @connectorsToolsNotGranted.
  ///
  /// In en, this message translates to:
  /// **'These tools are not granted until an account is connected.'**
  String get connectorsToolsNotGranted;

  /// No description provided for @connectorsAlias.
  ///
  /// In en, this message translates to:
  /// **'Account alias'**
  String get connectorsAlias;

  /// No description provided for @connectorsLastSync.
  ///
  /// In en, this message translates to:
  /// **'Last successful sync'**
  String get connectorsLastSync;

  /// No description provided for @connectorsLastSyncNever.
  ///
  /// In en, this message translates to:
  /// **'No successful sync'**
  String get connectorsLastSyncNever;

  /// No description provided for @connectorsAliasEmpty.
  ///
  /// In en, this message translates to:
  /// **'No alias'**
  String get connectorsAliasEmpty;

  /// No description provided for @connectorsHealth.
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get connectorsHealth;

  /// No description provided for @connectorsHealthHealthy.
  ///
  /// In en, this message translates to:
  /// **'Healthy'**
  String get connectorsHealthHealthy;

  /// No description provided for @connectorsHealthDegraded.
  ///
  /// In en, this message translates to:
  /// **'Degraded'**
  String get connectorsHealthDegraded;

  /// No description provided for @connectorsHealthUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get connectorsHealthUnknown;

  /// No description provided for @connectorsRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get connectorsRevoke;

  /// No description provided for @connectorsReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get connectorsReconnect;

  /// No description provided for @connectorsActionNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Not available yet'**
  String get connectorsActionNotAvailable;

  /// No description provided for @connectorsReadOnlyNote.
  ///
  /// In en, this message translates to:
  /// **'Read-only. Nothing is sent.'**
  String get connectorsReadOnlyNote;

  /// No description provided for @emailTriageTitle.
  ///
  /// In en, this message translates to:
  /// **'Email triage'**
  String get emailTriageTitle;

  /// No description provided for @emailTriageIntro.
  ///
  /// In en, this message translates to:
  /// **'Sort the latest messages of your connected mailbox into urgent, routine or spam when you ask. {product} only reads them: your mailbox is not changed and nothing is sent. Messages are classified on this computer, and the results stay here.'**
  String emailTriageIntro(String product);

  /// No description provided for @emailTriageRunButton.
  ///
  /// In en, this message translates to:
  /// **'Triage inbox now'**
  String get emailTriageRunButton;

  /// No description provided for @emailTriageRunning.
  ///
  /// In en, this message translates to:
  /// **'Triaging...'**
  String get emailTriageRunning;

  /// No description provided for @emailTriageReasonDesktopOnly.
  ///
  /// In en, this message translates to:
  /// **'Triage is available in the desktop app only.'**
  String get emailTriageReasonDesktopOnly;

  /// No description provided for @emailTriageReasonNotConnected.
  ///
  /// In en, this message translates to:
  /// **'Connect an IMAP mailbox above to triage it.'**
  String get emailTriageReasonNotConnected;

  /// No description provided for @emailTriageReasonNoReadAccess.
  ///
  /// In en, this message translates to:
  /// **'This mailbox is not allowed to be read right now. Disconnect it and connect it again.'**
  String get emailTriageReasonNoReadAccess;

  /// No description provided for @emailTriageDone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No messages were found in the mailbox.} =1{Triaged 1 message.} other{Triaged {count} messages.}}'**
  String emailTriageDone(int count);

  /// No description provided for @emailTriageStopped.
  ///
  /// In en, this message translates to:
  /// **'Triage stopped because the mailbox was disconnected or can no longer be read. Messages triaged before that: {count}.'**
  String emailTriageStopped(int count);

  /// No description provided for @emailTriageAuditFailed.
  ///
  /// In en, this message translates to:
  /// **'Triage stopped because a decision could not be recorded in the audit journal on this device.'**
  String get emailTriageAuditFailed;

  /// No description provided for @emailTriageListFailed.
  ///
  /// In en, this message translates to:
  /// **'Triage could not read the mailbox. Check the connection and try again.'**
  String get emailTriageListFailed;

  /// No description provided for @emailTriageCategoryUrgent.
  ///
  /// In en, this message translates to:
  /// **'Urgent'**
  String get emailTriageCategoryUrgent;

  /// No description provided for @emailTriageCategoryRoutine.
  ///
  /// In en, this message translates to:
  /// **'Routine'**
  String get emailTriageCategoryRoutine;

  /// No description provided for @emailTriageCategorySpam.
  ///
  /// In en, this message translates to:
  /// **'Spam'**
  String get emailTriageCategorySpam;

  /// No description provided for @emailTriageSourceRules.
  ///
  /// In en, this message translates to:
  /// **'keyword rules'**
  String get emailTriageSourceRules;

  /// No description provided for @emailTriageSourceModel.
  ///
  /// In en, this message translates to:
  /// **'local model'**
  String get emailTriageSourceModel;

  /// No description provided for @emailTriageDecidedBy.
  ///
  /// In en, this message translates to:
  /// **'Decided by {source}'**
  String emailTriageDecidedBy(String source);

  /// No description provided for @emailTriageNoSubject.
  ///
  /// In en, this message translates to:
  /// **'(no subject)'**
  String get emailTriageNoSubject;

  /// No description provided for @emailTriageLocalNote.
  ///
  /// In en, this message translates to:
  /// **'These results and any drafts stay on this device and are lost when the app closes. The audit journal keeps only the category, how it was decided and a reference, never the subject, sender or text.'**
  String get emailTriageLocalNote;

  /// No description provided for @emailTriageDraftButton.
  ///
  /// In en, this message translates to:
  /// **'Create draft reply'**
  String get emailTriageDraftButton;

  /// No description provided for @emailTriageDraftsOff.
  ///
  /// In en, this message translates to:
  /// **'Drafts are off for this mailbox, so no draft reply can be created. Turn on drafts in the mailbox settings above.'**
  String get emailTriageDraftsOff;

  /// No description provided for @emailTriageNoReplyAddress.
  ///
  /// In en, this message translates to:
  /// **'This message has no reply address, so no draft can be created.'**
  String get emailTriageNoReplyAddress;

  /// No description provided for @emailTriageDraftTitle.
  ///
  /// In en, this message translates to:
  /// **'Draft reply'**
  String get emailTriageDraftTitle;

  /// No description provided for @emailTriageDraftTo.
  ///
  /// In en, this message translates to:
  /// **'To: {to}'**
  String emailTriageDraftTo(String to);

  /// No description provided for @emailTriageDraftSubject.
  ///
  /// In en, this message translates to:
  /// **'Subject: {subject}'**
  String emailTriageDraftSubject(String subject);

  /// No description provided for @emailTriageDraftBodyLabel.
  ///
  /// In en, this message translates to:
  /// **'Your reply'**
  String get emailTriageDraftBodyLabel;

  /// No description provided for @emailTriageDraftNotSent.
  ///
  /// In en, this message translates to:
  /// **'The draft stays inside {product}. It is not sent and not saved in your mailbox. You send it yourself.'**
  String emailTriageDraftNotSent(String product);

  /// No description provided for @emailTriageDraftSave.
  ///
  /// In en, this message translates to:
  /// **'Save draft'**
  String get emailTriageDraftSave;

  /// No description provided for @emailTriageDraftCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get emailTriageDraftCancel;

  /// No description provided for @emailTriageDraftSaved.
  ///
  /// In en, this message translates to:
  /// **'Draft saved in the app. Nothing was sent.'**
  String get emailTriageDraftSaved;

  /// No description provided for @emailTriageDraftInApp.
  ///
  /// In en, this message translates to:
  /// **'Draft saved in the app (not sent).'**
  String get emailTriageDraftInApp;

  /// No description provided for @emailTriageDraftFailed.
  ///
  /// In en, this message translates to:
  /// **'The draft could not be saved.'**
  String get emailTriageDraftFailed;

  /// No description provided for @accountDeletionTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get accountDeletionTitle;

  /// No description provided for @accountDeletionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete your {product} cloud account and its server data.'**
  String accountDeletionSubtitle(String product);

  /// No description provided for @accountDeletionDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete your account?'**
  String get accountDeletionDialogTitle;

  /// No description provided for @accountDeletionDialogBody.
  ///
  /// In en, this message translates to:
  /// **'This permanently deletes your {product} cloud account and the data stored for it on our server: sessions, subscriptions, conversations, preferences and usage records. It cannot be undone.'**
  String accountDeletionDialogBody(String product);

  /// No description provided for @accountDeletionLocalDataNote.
  ///
  /// In en, this message translates to:
  /// **'It does not delete data stored on this device. To remove that, use \"Delete all local data\" under Local agent data in Configuration.'**
  String get accountDeletionLocalDataNote;

  /// No description provided for @accountDeletionTypePrompt.
  ///
  /// In en, this message translates to:
  /// **'To confirm, type {phrase} below, exactly as shown.'**
  String accountDeletionTypePrompt(String phrase);

  /// No description provided for @accountDeletionPhraseLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirmation phrase'**
  String get accountDeletionPhraseLabel;

  /// No description provided for @accountDeletionConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Delete my account'**
  String get accountDeletionConfirmAction;

  /// No description provided for @accountDeletionWorking.
  ///
  /// In en, this message translates to:
  /// **'Deleting your account...'**
  String get accountDeletionWorking;

  /// No description provided for @accountDeletionDone.
  ///
  /// In en, this message translates to:
  /// **'Your account was deleted and you were signed out. Data on this device was not deleted.'**
  String get accountDeletionDone;

  /// No description provided for @accountDeletionErrorCloudOff.
  ///
  /// In en, this message translates to:
  /// **'Cloud services are off, so nothing was sent and your account was not deleted. Turn on Cloud services in General settings, then try again.'**
  String get accountDeletionErrorCloudOff;

  /// No description provided for @accountDeletionErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many deletion attempts. Your account was not deleted. Try again in an hour.'**
  String get accountDeletionErrorRateLimited;

  /// No description provided for @accountDeletionErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your sign-in is no longer valid, so your account was not deleted. Sign in again and retry.'**
  String get accountDeletionErrorUnauthorized;

  /// No description provided for @accountDeletionErrorSubscriptionActive.
  ///
  /// In en, this message translates to:
  /// **'Cancel your paid plan first, then delete your account. Your account was not deleted and you are still signed in.'**
  String get accountDeletionErrorSubscriptionActive;

  /// No description provided for @accountDeletionErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the server, so your account was not deleted. Check your connection and retry.'**
  String get accountDeletionErrorNetwork;

  /// No description provided for @accountDeletionErrorServer.
  ///
  /// In en, this message translates to:
  /// **'The server did not delete your account ({detail}). You are still signed in.'**
  String accountDeletionErrorServer(String detail);

  /// No description provided for @adminBackupsTitle.
  ///
  /// In en, this message translates to:
  /// **'Backups'**
  String get adminBackupsTitle;

  /// No description provided for @adminBackupsRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh backup status'**
  String get adminBackupsRefresh;

  /// No description provided for @adminBackupRestoreReady.
  ///
  /// In en, this message translates to:
  /// **'Restore ready'**
  String get adminBackupRestoreReady;

  /// No description provided for @adminBackupYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get adminBackupYes;

  /// No description provided for @adminBackupNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get adminBackupNo;

  /// No description provided for @adminBackupLastBackup.
  ///
  /// In en, this message translates to:
  /// **'Last backup'**
  String get adminBackupLastBackup;

  /// No description provided for @adminBackupNone.
  ///
  /// In en, this message translates to:
  /// **'No backup yet'**
  String get adminBackupNone;

  /// No description provided for @adminBackupAgeNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get adminBackupAgeNow;

  /// No description provided for @adminBackupAgeMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count} min ago'**
  String adminBackupAgeMinutes(int count);

  /// No description provided for @adminBackupAgeHours.
  ///
  /// In en, this message translates to:
  /// **'{count} h ago'**
  String adminBackupAgeHours(int count);

  /// No description provided for @adminBackupAgeDays.
  ///
  /// In en, this message translates to:
  /// **'{count} d ago'**
  String adminBackupAgeDays(int count);

  /// No description provided for @adminBackupLastVerification.
  ///
  /// In en, this message translates to:
  /// **'Last verification'**
  String get adminBackupLastVerification;

  /// No description provided for @adminBackupVerifyPassed.
  ///
  /// In en, this message translates to:
  /// **'Passed'**
  String get adminBackupVerifyPassed;

  /// No description provided for @adminBackupVerifyNotRun.
  ///
  /// In en, this message translates to:
  /// **'Not verified yet'**
  String get adminBackupVerifyNotRun;

  /// No description provided for @adminBackupVerifyFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed: {reason}'**
  String adminBackupVerifyFailed(String reason);

  /// No description provided for @adminBackupReasonChecksumMismatch.
  ///
  /// In en, this message translates to:
  /// **'the backup file does not match its checksum'**
  String get adminBackupReasonChecksumMismatch;

  /// No description provided for @adminBackupReasonFileMissing.
  ///
  /// In en, this message translates to:
  /// **'the backup file is missing'**
  String get adminBackupReasonFileMissing;

  /// No description provided for @adminBackupReasonEmptyFile.
  ///
  /// In en, this message translates to:
  /// **'the backup file is empty'**
  String get adminBackupReasonEmptyFile;

  /// No description provided for @adminBackupReasonError.
  ///
  /// In en, this message translates to:
  /// **'verification stopped because of an error'**
  String get adminBackupReasonError;

  /// No description provided for @adminBackupReasonUnknown.
  ///
  /// In en, this message translates to:
  /// **'unknown reason'**
  String get adminBackupReasonUnknown;

  /// No description provided for @adminBackupNotReadyNoBackup.
  ///
  /// In en, this message translates to:
  /// **'There is no backup to restore from.'**
  String get adminBackupNotReadyNoBackup;

  /// No description provided for @adminBackupNotReadyNotVerified.
  ///
  /// In en, this message translates to:
  /// **'The latest backup has not been verified.'**
  String get adminBackupNotReadyNotVerified;

  /// No description provided for @adminBackupNotReadyVerificationFailed.
  ///
  /// In en, this message translates to:
  /// **'The latest backup failed verification.'**
  String get adminBackupNotReadyVerificationFailed;

  /// No description provided for @adminBackupNotReadyFileMissing.
  ///
  /// In en, this message translates to:
  /// **'The latest backup file is missing.'**
  String get adminBackupNotReadyFileMissing;

  /// No description provided for @adminBackupShowDetails.
  ///
  /// In en, this message translates to:
  /// **'Show details'**
  String get adminBackupShowDetails;

  /// No description provided for @adminBackupHideDetails.
  ///
  /// In en, this message translates to:
  /// **'Hide details'**
  String get adminBackupHideDetails;

  /// No description provided for @adminBackupRetention.
  ///
  /// In en, this message translates to:
  /// **'Retention'**
  String get adminBackupRetention;

  /// No description provided for @adminBackupRetentionValue.
  ///
  /// In en, this message translates to:
  /// **'{days} days, up to {max} backups'**
  String adminBackupRetentionValue(int days, int max);

  /// No description provided for @adminBackupAppVersion.
  ///
  /// In en, this message translates to:
  /// **'App version'**
  String get adminBackupAppVersion;

  /// No description provided for @adminBackupEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Environment'**
  String get adminBackupEnvironment;

  /// No description provided for @adminBackupDatabaseReachable.
  ///
  /// In en, this message translates to:
  /// **'Database reachable'**
  String get adminBackupDatabaseReachable;

  /// No description provided for @adminBackupLastAttempt.
  ///
  /// In en, this message translates to:
  /// **'Last backup attempt'**
  String get adminBackupLastAttempt;

  /// No description provided for @adminBackupAttemptNotRecorded.
  ///
  /// In en, this message translates to:
  /// **'Not recorded'**
  String get adminBackupAttemptNotRecorded;

  /// No description provided for @adminBackupAttemptOk.
  ///
  /// In en, this message translates to:
  /// **'Succeeded {when}'**
  String adminBackupAttemptOk(String when);

  /// No description provided for @adminBackupAttemptFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed {when}: {reason}'**
  String adminBackupAttemptFailed(String when, String reason);

  /// No description provided for @adminBackupNoRestoreTest.
  ///
  /// In en, this message translates to:
  /// **'Verification checks the backup file only. No trial restore has been run.'**
  String get adminBackupNoRestoreTest;

  /// No description provided for @adminBackupErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session has expired. Sign in again to see backup status.'**
  String get adminBackupErrorUnauthorized;

  /// No description provided for @adminBackupErrorForbidden.
  ///
  /// In en, this message translates to:
  /// **'Your account is not allowed to see backup status.'**
  String get adminBackupErrorForbidden;

  /// No description provided for @adminBackupErrorCloudOff.
  ///
  /// In en, this message translates to:
  /// **'Cloud services are off, so backup status was not requested. Turn them on in Settings to see it.'**
  String get adminBackupErrorCloudOff;

  /// No description provided for @adminBackupErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Backup status could not be loaded. Check the connection and try again.'**
  String get adminBackupErrorNetwork;

  /// Sidebar entry for the chat home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// Sidebar section title.
  ///
  /// In en, this message translates to:
  /// **'Navigation'**
  String get navSectionNavigation;

  /// Sidebar entry.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get navOverview;

  /// Sidebar entry.
  ///
  /// In en, this message translates to:
  /// **'Channels'**
  String get navChannels;

  /// Sidebar entry.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get navSessions;

  /// Sidebar entry for agent runtimes.
  ///
  /// In en, this message translates to:
  /// **'Runtimes'**
  String get navRuntimes;

  /// Sidebar entry.
  ///
  /// In en, this message translates to:
  /// **'Usage'**
  String get navUsage;

  /// Sidebar section title.
  ///
  /// In en, this message translates to:
  /// **'Management'**
  String get navSectionManagement;

  /// Sidebar entry.
  ///
  /// In en, this message translates to:
  /// **'Agents'**
  String get navAgents;

  /// Sidebar entry.
  ///
  /// In en, this message translates to:
  /// **'Skills'**
  String get navSkills;

  /// Sidebar entry.
  ///
  /// In en, this message translates to:
  /// **'Nodes'**
  String get navNodes;

  /// Sidebar entry for scheduled jobs.
  ///
  /// In en, this message translates to:
  /// **'Cron Jobs'**
  String get navCronJobs;

  /// Sidebar section title.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get navSectionAdvanced;

  /// Sidebar entry.
  ///
  /// In en, this message translates to:
  /// **'Config'**
  String get navConfig;

  /// Sidebar entry.
  ///
  /// In en, this message translates to:
  /// **'Debug'**
  String get navDebug;

  /// Sidebar entry.
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get navLogs;

  /// Sidebar link to the online documentation.
  ///
  /// In en, this message translates to:
  /// **'Docs'**
  String get navDocs;

  /// Top banner text when no agent runtime is active.
  ///
  /// In en, this message translates to:
  /// **'No agent runtime'**
  String get bannerNoAgentRuntime;

  /// Top banner chip: the runtime answers.
  ///
  /// In en, this message translates to:
  /// **'Runtime healthy'**
  String get bannerRuntimeHealthy;

  /// Top banner chip: the runtime does not answer.
  ///
  /// In en, this message translates to:
  /// **'Runtime offline'**
  String get bannerRuntimeOffline;

  /// Top banner chip with the number of models the runtime offers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 runtime model} other{{count} runtime models}}'**
  String bannerRuntimeModelCount(int count);

  /// System tray menu item that shows the main window.
  ///
  /// In en, this message translates to:
  /// **'Show {productName}'**
  String trayShow(String productName);

  /// System tray menu item that hides the window.
  ///
  /// In en, this message translates to:
  /// **'Hide to Tray'**
  String get trayHide;

  /// Disabled system tray menu line showing the connection state.
  ///
  /// In en, this message translates to:
  /// **'Status: {status}'**
  String trayStatusLine(String status);

  /// Tray connection state.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get trayStatusConnected;

  /// Tray connection state.
  ///
  /// In en, this message translates to:
  /// **'Partially Connected'**
  String get trayStatusPartiallyConnected;

  /// Tray connection state.
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get trayStatusConnecting;

  /// Tray connection state.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get trayStatusDisconnected;

  /// System tray menu item that opens settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get traySettings;

  /// System tray menu item that quits the app.
  ///
  /// In en, this message translates to:
  /// **'Quit'**
  String get trayQuit;

  /// Tooltip of the system tray icon.
  ///
  /// In en, this message translates to:
  /// **'{productName} - {status}'**
  String trayTooltip(String productName, String status);

  /// Shown when the Hermes runtime did not open a session.
  ///
  /// In en, this message translates to:
  /// **'Could not open a Hermes session for this chat.'**
  String get harnessErrorSessionNotOpened;

  /// Shown when the Hermes runtime refused a chat turn.
  ///
  /// In en, this message translates to:
  /// **'Hermes did not accept that turn.'**
  String get harnessErrorTurnNotAccepted;

  /// Shown when the runtime sent an approval request without the ids needed to answer it. Nothing was approved.
  ///
  /// In en, this message translates to:
  /// **'The agent asked for approval in a form this app could not read, so that action did not run.'**
  String get harnessErrorApprovalUnreadable;

  /// Shown for a harness error without a more specific code.
  ///
  /// In en, this message translates to:
  /// **'The agent could not complete that request.'**
  String get harnessErrorUnknown;

  /// No description provided for @configPageBookkeeping.
  ///
  /// In en, this message translates to:
  /// **'Bookkeeping'**
  String get configPageBookkeeping;

  /// No description provided for @configPageBookkeepingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Receipts and bank CSV into reviewed drafts'**
  String get configPageBookkeepingSubtitle;

  /// No description provided for @bookkeepingTitle.
  ///
  /// In en, this message translates to:
  /// **'Bookkeeping drafts'**
  String get bookkeepingTitle;

  /// No description provided for @bookkeepingLocalNote.
  ///
  /// In en, this message translates to:
  /// **'Everything stays on this device. Nothing is posted or sent: only drafts you confirm are exported to a CSV file you save.'**
  String get bookkeepingLocalNote;

  /// No description provided for @bookkeepingOcrNote.
  ///
  /// In en, this message translates to:
  /// **'Receipt text is read on this device from images (PNG, JPG, and similar) and from PDFs that contain text. Scanned PDFs without a text layer cannot be read, and PDFs are not available in the web version. Text recognition is not available on every platform. Suggested categories come from a model running on this computer when one is found, otherwise from keyword rules. They are never sent to a cloud service.'**
  String get bookkeepingOcrNote;

  /// No description provided for @bookkeepingImportReceipts.
  ///
  /// In en, this message translates to:
  /// **'Import receipts'**
  String get bookkeepingImportReceipts;

  /// No description provided for @bookkeepingImportBankCsv.
  ///
  /// In en, this message translates to:
  /// **'Import bank CSV'**
  String get bookkeepingImportBankCsv;

  /// No description provided for @bookkeepingExportConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Export confirmed ({count})'**
  String bookkeepingExportConfirmed(int count);

  /// No description provided for @bookkeepingChartOfAccounts.
  ///
  /// In en, this message translates to:
  /// **'Chart of accounts'**
  String get bookkeepingChartOfAccounts;

  /// No description provided for @bookkeepingEmpty.
  ///
  /// In en, this message translates to:
  /// **'No drafts yet. Import receipt images or a bank CSV.'**
  String get bookkeepingEmpty;

  /// No description provided for @bookkeepingSuggested.
  ///
  /// In en, this message translates to:
  /// **'Suggested'**
  String get bookkeepingSuggested;

  /// No description provided for @bookkeepingSuggestedByModel.
  ///
  /// In en, this message translates to:
  /// **'Suggested by the local model'**
  String get bookkeepingSuggestedByModel;

  /// No description provided for @bookkeepingSuggestedByRules.
  ///
  /// In en, this message translates to:
  /// **'Suggested by keyword rules'**
  String get bookkeepingSuggestedByRules;

  /// No description provided for @bookkeepingConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get bookkeepingConfirmed;

  /// No description provided for @bookkeepingNeedsReview.
  ///
  /// In en, this message translates to:
  /// **'Needs review'**
  String get bookkeepingNeedsReview;

  /// No description provided for @bookkeepingConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get bookkeepingConfirm;

  /// No description provided for @bookkeepingReopen.
  ///
  /// In en, this message translates to:
  /// **'Reopen'**
  String get bookkeepingReopen;

  /// No description provided for @bookkeepingEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get bookkeepingEdit;

  /// No description provided for @bookkeepingDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get bookkeepingDelete;

  /// No description provided for @bookkeepingFieldVendor.
  ///
  /// In en, this message translates to:
  /// **'Vendor or description'**
  String get bookkeepingFieldVendor;

  /// No description provided for @bookkeepingFieldDate.
  ///
  /// In en, this message translates to:
  /// **'Date (YYYY-MM-DD)'**
  String get bookkeepingFieldDate;

  /// No description provided for @bookkeepingFieldTotal.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get bookkeepingFieldTotal;

  /// No description provided for @bookkeepingFieldGst.
  ///
  /// In en, this message translates to:
  /// **'GST (TPS)'**
  String get bookkeepingFieldGst;

  /// No description provided for @bookkeepingFieldQst.
  ///
  /// In en, this message translates to:
  /// **'QST (TVQ)'**
  String get bookkeepingFieldQst;

  /// No description provided for @bookkeepingFieldCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get bookkeepingFieldCategory;

  /// No description provided for @bookkeepingUncategorised.
  ///
  /// In en, this message translates to:
  /// **'Uncategorised'**
  String get bookkeepingUncategorised;

  /// No description provided for @bookkeepingInvalidValue.
  ///
  /// In en, this message translates to:
  /// **'Check the date and amounts.'**
  String get bookkeepingInvalidValue;

  /// No description provided for @bookkeepingSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get bookkeepingSave;

  /// No description provided for @bookkeepingCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get bookkeepingCancel;

  /// No description provided for @bookkeepingNeedsCategory.
  ///
  /// In en, this message translates to:
  /// **'Choose a category and enter a non-zero total before confirming.'**
  String get bookkeepingNeedsCategory;

  /// No description provided for @bookkeepingImported.
  ///
  /// In en, this message translates to:
  /// **'{count} drafts added'**
  String bookkeepingImported(int count);

  /// No description provided for @bookkeepingSkippedPdf.
  ///
  /// In en, this message translates to:
  /// **'{name}: PDF text cannot be read on this platform, not imported.'**
  String bookkeepingSkippedPdf(String name);

  /// No description provided for @bookkeepingSkippedPdfNoText.
  ///
  /// In en, this message translates to:
  /// **'{name}: this PDF has no text layer (for example a scan). Scanned PDFs cannot be read; import a photo of the receipt instead. Not imported.'**
  String bookkeepingSkippedPdfNoText(String name);

  /// No description provided for @bookkeepingSkippedPdfUnreadable.
  ///
  /// In en, this message translates to:
  /// **'{name}: the PDF is password protected, damaged or could not be opened, not imported.'**
  String bookkeepingSkippedPdfUnreadable(String name);

  /// No description provided for @bookkeepingSkippedPdfTooLong.
  ///
  /// In en, this message translates to:
  /// **'{name}: the PDF has too many pages for a receipt, not imported.'**
  String bookkeepingSkippedPdfTooLong(String name);

  /// No description provided for @bookkeepingSkippedOcr.
  ///
  /// In en, this message translates to:
  /// **'{name}: text recognition is not available on this device, not imported.'**
  String bookkeepingSkippedOcr(String name);

  /// No description provided for @bookkeepingSkippedNoText.
  ///
  /// In en, this message translates to:
  /// **'{name}: no text found, not imported.'**
  String bookkeepingSkippedNoText(String name);

  /// No description provided for @bookkeepingSkippedUnsupported.
  ///
  /// In en, this message translates to:
  /// **'{name}: unsupported file type, not imported.'**
  String bookkeepingSkippedUnsupported(String name);

  /// No description provided for @bookkeepingSkippedCsv.
  ///
  /// In en, this message translates to:
  /// **'{name}: columns not recognised (a date, a description and an amount or debit column are needed).'**
  String bookkeepingSkippedCsv(String name);

  /// No description provided for @bookkeepingCsvSkipped.
  ///
  /// In en, this message translates to:
  /// **'{credits} deposits and {unreadable} unreadable rows skipped.'**
  String bookkeepingCsvSkipped(int credits, int unreadable);

  /// No description provided for @bookkeepingImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Import failed: {error}'**
  String bookkeepingImportFailed(String error);

  /// No description provided for @bookkeepingExportNone.
  ///
  /// In en, this message translates to:
  /// **'No confirmed drafts to export.'**
  String get bookkeepingExportNone;

  /// No description provided for @bookkeepingExported.
  ///
  /// In en, this message translates to:
  /// **'Exported {count} confirmed drafts as {filename}'**
  String bookkeepingExported(int count, String filename);

  /// No description provided for @bookkeepingExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Export failed: {error}'**
  String bookkeepingExportFailed(String error);

  /// No description provided for @bookkeepingAccountCode.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get bookkeepingAccountCode;

  /// No description provided for @bookkeepingAccountName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get bookkeepingAccountName;

  /// No description provided for @bookkeepingAccountKeywords.
  ///
  /// In en, this message translates to:
  /// **'Suggestion keywords (comma separated)'**
  String get bookkeepingAccountKeywords;

  /// No description provided for @bookkeepingAddAccount.
  ///
  /// In en, this message translates to:
  /// **'Add account'**
  String get bookkeepingAddAccount;

  /// No description provided for @bookkeepingAccountCodeTaken.
  ///
  /// In en, this message translates to:
  /// **'That code is already used.'**
  String get bookkeepingAccountCodeTaken;

  /// No description provided for @deploymentProfileTitle.
  ///
  /// In en, this message translates to:
  /// **'Deployment profile'**
  String get deploymentProfileTitle;

  /// No description provided for @deploymentProfileExplanation.
  ///
  /// In en, this message translates to:
  /// **'Personal: optional cloud model providers follow the Cloud services and cloud model switches, as before. Sealed: the model runs on this computer or on a local machine we provide, and larger cloud inference is limited to enterprise providers under a data processing agreement. Cloud services must still be on for any cloud inference. No provider is marked as covered by such an agreement yet, so a sealed setup uses no cloud inference for now. A change applies fully after the app restarts.'**
  String get deploymentProfileExplanation;

  /// No description provided for @deploymentProfilePersonal.
  ///
  /// In en, this message translates to:
  /// **'Personal'**
  String get deploymentProfilePersonal;

  /// No description provided for @deploymentProfileSealed.
  ///
  /// In en, this message translates to:
  /// **'Sealed'**
  String get deploymentProfileSealed;

  /// No description provided for @deploymentProfileSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'The profile could not be saved. It was not changed.'**
  String get deploymentProfileSaveFailed;

  /// No description provided for @deploymentProfileConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch to a sealed setup?'**
  String get deploymentProfileConfirmTitle;

  /// No description provided for @deploymentProfileConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'A sealed setup keeps the model local and limits larger cloud inference to enterprise providers under a data processing agreement. No provider is marked as covered by such an agreement yet, so no cloud model will be offered. You can switch back to Personal at any time.'**
  String get deploymentProfileConfirmBody;

  /// No description provided for @deploymentProfileConfirmCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get deploymentProfileConfirmCancel;

  /// No description provided for @deploymentProfileConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Switch to sealed'**
  String get deploymentProfileConfirmAction;

  /// No description provided for @sealedLocalModelChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking whether this computer can load a local model...'**
  String get sealedLocalModelChecking;

  /// No description provided for @sealedLocalModelReadyTitle.
  ///
  /// In en, this message translates to:
  /// **'Local model: ready'**
  String get sealedLocalModelReadyTitle;

  /// No description provided for @sealedLocalModelReadyBody.
  ///
  /// In en, this message translates to:
  /// **'This computer can host a decent local model, as a sealed setup needs.'**
  String get sealedLocalModelReadyBody;

  /// No description provided for @sealedLocalModelNotReadyTitle.
  ///
  /// In en, this message translates to:
  /// **'Local model: not ready'**
  String get sealedLocalModelNotReadyTitle;

  /// No description provided for @sealedLocalModelNotReadyBody.
  ///
  /// In en, this message translates to:
  /// **'This computer is below what a local model needs. A local machine we provide can host the model.'**
  String get sealedLocalModelNotReadyBody;

  /// No description provided for @sealedLocalModelUnknownTitle.
  ///
  /// In en, this message translates to:
  /// **'Local model: unknown'**
  String get sealedLocalModelUnknownTitle;

  /// No description provided for @sealedLocalModelUnknownBody.
  ///
  /// In en, this message translates to:
  /// **'The hardware check is not available here, so we cannot say whether this computer can host a local model. If it cannot, a local machine we provide can host the model.'**
  String get sealedLocalModelUnknownBody;

  /// No description provided for @codeBlockCopyTooltip.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get codeBlockCopyTooltip;

  /// No description provided for @codeBlockCopied.
  ///
  /// In en, this message translates to:
  /// **'Code copied to the clipboard'**
  String get codeBlockCopied;

  /// Tooltip of the discreet conversations button in the chat header.
  ///
  /// In en, this message translates to:
  /// **'Conversations'**
  String get conversationsTooltip;

  /// Title of the conversations sheet.
  ///
  /// In en, this message translates to:
  /// **'Conversations'**
  String get conversationsTitle;

  /// Starts another conversation.
  ///
  /// In en, this message translates to:
  /// **'New conversation'**
  String get conversationsNew;

  /// Badge on the main conversation.
  ///
  /// In en, this message translates to:
  /// **'Main'**
  String get conversationsMain;

  /// Menu entry to rename a conversation.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get conversationsRename;

  /// Title of the rename dialog.
  ///
  /// In en, this message translates to:
  /// **'Rename conversation'**
  String get conversationsRenameTitle;

  /// Menu entry that moves a conversation to Trash.
  ///
  /// In en, this message translates to:
  /// **'Move to Trash'**
  String get conversationsMoveToTrash;

  /// Heading of the Trash section. {count} is the number of conversations in it.
  ///
  /// In en, this message translates to:
  /// **'Trash ({count})'**
  String conversationsTrashSection(int count);

  /// Shown when Trash holds no conversation.
  ///
  /// In en, this message translates to:
  /// **'Trash is empty.'**
  String get conversationsTrashEmpty;

  /// Brings a conversation back from Trash.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get conversationsRestore;

  /// Permanently deletes a conversation from Trash after approval.
  ///
  /// In en, this message translates to:
  /// **'Delete permanently'**
  String get conversationsPurge;

  /// Shown after a conversation is moved to Trash.
  ///
  /// In en, this message translates to:
  /// **'Moved to Trash on this device. The runtime keeps its own copy and has no Trash; it is only asked to end it if you delete permanently.'**
  String get conversationsTrashed;

  /// Shown after a conversation is restored.
  ///
  /// In en, this message translates to:
  /// **'Restored from Trash.'**
  String get conversationsRestored;

  /// Shown when switching is refused during a reply.
  ///
  /// In en, this message translates to:
  /// **'Wait for the reply to finish before switching conversations.'**
  String get conversationsBusy;

  /// Title of the approval prompt for a purge.
  ///
  /// In en, this message translates to:
  /// **'Delete a conversation permanently'**
  String get conversationsPurgeApprovalTitle;

  /// Summary of the approval prompt for a purge.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete \"{title}\" ({count} messages) from this device. This cannot be undone.'**
  String conversationsPurgeApprovalSummary(String title, int count);

  /// Result of a purge with no runtime session.
  ///
  /// In en, this message translates to:
  /// **'Deleted permanently from this device. No runtime copy was linked to it.'**
  String get conversationsPurgedNoRuntime;

  /// Result of a purge where the runtime ended its session.
  ///
  /// In en, this message translates to:
  /// **'Deleted permanently from this device, and the runtime ended its copy.'**
  String get conversationsPurgedRuntimeEnded;

  /// Result of a purge where the runtime copy could not be ended.
  ///
  /// In en, this message translates to:
  /// **'Deleted permanently from this device. The runtime could not be reached, so its copy may remain there.'**
  String get conversationsPurgedRuntimeNotReached;

  /// Shown when the approval was denied or timed out.
  ///
  /// In en, this message translates to:
  /// **'Not deleted: the approval was denied.'**
  String get conversationsPurgeDenied;

  /// Shown when no approval gate exists.
  ///
  /// In en, this message translates to:
  /// **'Not deleted: approvals are not available.'**
  String get conversationsPurgeUnavailable;

  /// Shown when a purge targets a conversation that is not in Trash.
  ///
  /// In en, this message translates to:
  /// **'Not deleted: the conversation is no longer in Trash.'**
  String get conversationsPurgeNotInTrash;

  /// No description provided for @accessProfileStepTitle.
  ///
  /// In en, this message translates to:
  /// **'How much should {product} be allowed to do?'**
  String accessProfileStepTitle(String product);

  /// No description provided for @accessProfileStepIntro.
  ///
  /// In en, this message translates to:
  /// **'Pick the starting point that fits you. Each profile sets the options below, and you can change any of them before you apply. Everything stays changeable later in Settings.'**
  String get accessProfileStepIntro;

  /// No description provided for @accessProfilePersonalTitle.
  ///
  /// In en, this message translates to:
  /// **'Personal'**
  String get accessProfilePersonalTitle;

  /// No description provided for @accessProfilePersonalSummary.
  ///
  /// In en, this message translates to:
  /// **'Local first, as the app works today. Cloud services follow your own switches. The agent cannot control your screen or change its own skills.'**
  String get accessProfilePersonalSummary;

  /// No description provided for @accessProfileBusinessTitle.
  ///
  /// In en, this message translates to:
  /// **'Business'**
  String get accessProfileBusinessTitle;

  /// No description provided for @accessProfileBusinessSummary.
  ///
  /// In en, this message translates to:
  /// **'A sealed setup for work: the model stays local and larger cloud inference is limited to providers under a data processing agreement. No screen control and no self-changes.'**
  String get accessProfileBusinessSummary;

  /// No description provided for @accessProfileRegulatedTitle.
  ///
  /// In en, this message translates to:
  /// **'Regulated'**
  String get accessProfileRegulatedTitle;

  /// No description provided for @accessProfileRegulatedSummary.
  ///
  /// In en, this message translates to:
  /// **'The strictest setup: sealed, and the cloud switches are turned off. No screen control and no self-changes.'**
  String get accessProfileRegulatedSummary;

  /// No description provided for @accessProfileOperatorTitle.
  ///
  /// In en, this message translates to:
  /// **'Operator'**
  String get accessProfileOperatorTitle;

  /// No description provided for @accessProfileOperatorSummary.
  ///
  /// In en, this message translates to:
  /// **'For people who want the agent to do more: screen control and self-improvement are requested, and each only turns on after you read the risks and confirm.'**
  String get accessProfileOperatorSummary;

  /// No description provided for @accessProfileCustomized.
  ///
  /// In en, this message translates to:
  /// **'Customized'**
  String get accessProfileCustomized;

  /// No description provided for @accessProfileWhatItSets.
  ///
  /// In en, this message translates to:
  /// **'What this sets'**
  String get accessProfileWhatItSets;

  /// No description provided for @accessProfileCustomizeTitle.
  ///
  /// In en, this message translates to:
  /// **'Customize'**
  String get accessProfileCustomizeTitle;

  /// No description provided for @accessProfileApply.
  ///
  /// In en, this message translates to:
  /// **'Apply these settings'**
  String get accessProfileApply;

  /// No description provided for @accessProfileApplying.
  ///
  /// In en, this message translates to:
  /// **'Applying…'**
  String get accessProfileApplying;

  /// No description provided for @accessSettingDeploymentProfile.
  ///
  /// In en, this message translates to:
  /// **'Deployment profile'**
  String get accessSettingDeploymentProfile;

  /// No description provided for @accessSettingCloudOutbound.
  ///
  /// In en, this message translates to:
  /// **'Cloud use'**
  String get accessSettingCloudOutbound;

  /// No description provided for @accessSettingLocalModel.
  ///
  /// In en, this message translates to:
  /// **'Local model required'**
  String get accessSettingLocalModel;

  /// No description provided for @accessSettingConnectors.
  ///
  /// In en, this message translates to:
  /// **'Connector scopes'**
  String get accessSettingConnectors;

  /// No description provided for @accessSettingScreenControl.
  ///
  /// In en, this message translates to:
  /// **'Screen control'**
  String get accessSettingScreenControl;

  /// No description provided for @accessSettingSelfImprovement.
  ///
  /// In en, this message translates to:
  /// **'Agent self-improvement'**
  String get accessSettingSelfImprovement;

  /// No description provided for @accessSettingApproval.
  ///
  /// In en, this message translates to:
  /// **'Approval of critical actions'**
  String get accessSettingApproval;

  /// No description provided for @accessSettingLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout mode'**
  String get accessSettingLayout;

  /// No description provided for @accessSettingAudit.
  ///
  /// In en, this message translates to:
  /// **'Backup and audit visibility'**
  String get accessSettingAudit;

  /// No description provided for @accessSettingAttachments.
  ///
  /// In en, this message translates to:
  /// **'Sharing attachments with the cloud'**
  String get accessSettingAttachments;

  /// No description provided for @accessValueCloudOff.
  ///
  /// In en, this message translates to:
  /// **'Off: Cloud services and the cloud model switch are turned off'**
  String get accessValueCloudOff;

  /// No description provided for @accessValueCloudExisting.
  ///
  /// In en, this message translates to:
  /// **'As you set it in Cloud services (off until you turn it on)'**
  String get accessValueCloudExisting;

  /// No description provided for @accessValueOn.
  ///
  /// In en, this message translates to:
  /// **'On, after you confirm'**
  String get accessValueOn;

  /// No description provided for @accessValueOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get accessValueOff;

  /// No description provided for @accessValueAlwaysOn.
  ///
  /// In en, this message translates to:
  /// **'Always on: you approve emails, payments, deletions and other critical actions'**
  String get accessValueAlwaysOn;

  /// No description provided for @accessValueNotAvailableYet.
  ///
  /// In en, this message translates to:
  /// **'Not available yet. This profile does not change it.'**
  String get accessValueNotAvailableYet;

  /// No description provided for @accessValueNotAvailableHere.
  ///
  /// In en, this message translates to:
  /// **'Not available on this setup. It needs Hermes on this computer, so it stays off.'**
  String get accessValueNotAvailableHere;

  /// No description provided for @accessNoteLocalModel.
  ///
  /// In en, this message translates to:
  /// **'Sealed setups show whether this computer can run a local model in General settings. Nothing blocks use yet.'**
  String get accessNoteLocalModel;

  /// No description provided for @accessRiskNeedsConfirm.
  ///
  /// In en, this message translates to:
  /// **'Needs your confirmation. Until you confirm, nothing changes.'**
  String get accessRiskNeedsConfirm;

  /// No description provided for @accessRiskConfirm.
  ///
  /// In en, this message translates to:
  /// **'I have read this and I allow it'**
  String get accessRiskConfirm;

  /// No description provided for @accessRiskScreenTitle.
  ///
  /// In en, this message translates to:
  /// **'Screen control'**
  String get accessRiskScreenTitle;

  /// No description provided for @accessRiskScreenBody.
  ///
  /// In en, this message translates to:
  /// **'The agent can look at your screen and operate your mouse and keyboard through Hermes. It may see anything that is open, including private messages and passwords on screen, and it can click or type for you. You can turn it off at any time.'**
  String get accessRiskScreenBody;

  /// No description provided for @accessRiskSelfTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent self-improvement'**
  String get accessRiskSelfTitle;

  /// No description provided for @accessRiskSelfBody.
  ///
  /// In en, this message translates to:
  /// **'The agent can create, change and delete its own skills, which are instructions and code it runs later. A mistake or a bad source could make it behave differently without you reviewing each change. You can turn it off at any time; skills already changed stay changed.'**
  String get accessRiskSelfBody;

  /// No description provided for @accessRiskSealedTitle.
  ///
  /// In en, this message translates to:
  /// **'Sealed setup'**
  String get accessRiskSealedTitle;

  /// No description provided for @accessRiskSealedBody.
  ///
  /// In en, this message translates to:
  /// **'The model must run on this computer or on a local machine we provide, and larger cloud inference is limited to providers under a data processing agreement. No provider is marked as covered yet, so no cloud model is offered. You can switch back to Personal in General settings.'**
  String get accessRiskSealedBody;

  /// No description provided for @accessApplyTitle.
  ///
  /// In en, this message translates to:
  /// **'Result'**
  String get accessApplyTitle;

  /// No description provided for @accessApplyApplied.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get accessApplyApplied;

  /// No description provided for @accessApplyUnchanged.
  ///
  /// In en, this message translates to:
  /// **'Already set'**
  String get accessApplyUnchanged;

  /// No description provided for @accessApplyNotConfirmed.
  ///
  /// In en, this message translates to:
  /// **'Not confirmed, so not changed'**
  String get accessApplyNotConfirmed;

  /// No description provided for @accessApplyFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not be saved or confirmed. It was not changed.'**
  String get accessApplyFailed;

  /// No description provided for @accessApplyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Not available, not changed'**
  String get accessApplyUnavailable;

  /// No description provided for @accessApplyDone.
  ///
  /// In en, this message translates to:
  /// **'These settings are saved. You can change any of them later in Settings.'**
  String get accessApplyDone;

  /// No description provided for @accessApplyIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Some settings were not changed. What is shown above is what is in effect.'**
  String get accessApplyIncomplete;

  /// No description provided for @selfImprovementTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent self-improvement'**
  String get selfImprovementTitle;

  /// No description provided for @selfImprovementExplanation.
  ///
  /// In en, this message translates to:
  /// **'Off by default. When on, the agent may create, change and delete its own skills.'**
  String get selfImprovementExplanation;

  /// No description provided for @selfImprovementUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Not available on this setup. It needs Hermes on this computer, so it stays off.'**
  String get selfImprovementUnavailable;

  /// No description provided for @selfImprovementFailed.
  ///
  /// In en, this message translates to:
  /// **'The change could not be saved or confirmed. It was not changed.'**
  String get selfImprovementFailed;

  /// No description provided for @selfImprovementAuditFailed.
  ///
  /// In en, this message translates to:
  /// **'The change could not be recorded in the audit log, so it was not made.'**
  String get selfImprovementAuditFailed;

  /// No description provided for @selfImprovementConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get selfImprovementConfirmAction;

  /// No description provided for @selfImprovementConfirmCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get selfImprovementConfirmCancel;

  /// No description provided for @configPageKnowledge.
  ///
  /// In en, this message translates to:
  /// **'Business documents'**
  String get configPageKnowledge;

  /// No description provided for @configPageKnowledgeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Folders you allow to be searched on this device'**
  String get configPageKnowledgeSubtitle;

  /// No description provided for @knowledgeTitle.
  ///
  /// In en, this message translates to:
  /// **'Business documents'**
  String get knowledgeTitle;

  /// No description provided for @knowledgeIntro.
  ///
  /// In en, this message translates to:
  /// **'Choose the folders the app may read. Only these folders are indexed, on this device. Remove a folder to delete its index.'**
  String get knowledgeIntro;

  /// No description provided for @knowledgeUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Not available in the web app. Open the desktop app to index local folders.'**
  String get knowledgeUnsupported;

  /// No description provided for @knowledgeAddFolder.
  ///
  /// In en, this message translates to:
  /// **'Add folder'**
  String get knowledgeAddFolder;

  /// No description provided for @knowledgeNoFolders.
  ///
  /// In en, this message translates to:
  /// **'No folder allowed yet. Nothing is read.'**
  String get knowledgeNoFolders;

  /// No description provided for @knowledgeReindexAll.
  ///
  /// In en, this message translates to:
  /// **'Re-index all'**
  String get knowledgeReindexAll;

  /// No description provided for @knowledgeReindexFolder.
  ///
  /// In en, this message translates to:
  /// **'Re-index'**
  String get knowledgeReindexFolder;

  /// No description provided for @knowledgeRemoveFolder.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get knowledgeRemoveFolder;

  /// No description provided for @knowledgeFolderFiles.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file indexed} other{{count} files indexed}}'**
  String knowledgeFolderFiles(int count);

  /// No description provided for @knowledgeFolderChunks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 passage} other{{count} passages}}'**
  String knowledgeFolderChunks(int count);

  /// No description provided for @knowledgeLastIndexed.
  ///
  /// In en, this message translates to:
  /// **'Last file indexed: {when}'**
  String knowledgeLastIndexed(String when);

  /// No description provided for @knowledgeNeverIndexed.
  ///
  /// In en, this message translates to:
  /// **'Nothing indexed yet'**
  String get knowledgeNeverIndexed;

  /// No description provided for @knowledgeLastRun.
  ///
  /// In en, this message translates to:
  /// **'Last re-index: {indexed} new or changed, {unchanged} unchanged, {removed} removed, {skipped} skipped'**
  String knowledgeLastRun(int indexed, int unchanged, int removed, int skipped);

  /// No description provided for @knowledgeSearchKeyword.
  ///
  /// In en, this message translates to:
  /// **'Search mode: keywords only. No embedding model was found on this computer (Ollama or LM Studio), so nothing is embedded.'**
  String get knowledgeSearchKeyword;

  /// No description provided for @knowledgeSearchSemantic.
  ///
  /// In en, this message translates to:
  /// **'Search mode: local embeddings, {provider}, model {model}. Passages are embedded on this computer only.'**
  String knowledgeSearchSemantic(String provider, String model);

  /// No description provided for @knowledgeSearchPartial.
  ///
  /// In en, this message translates to:
  /// **'An embedding model was found on this computer ({provider}, model {model}), but only {embedded} of {total} passages are embedded with it. Search uses keywords until you re-index.'**
  String knowledgeSearchPartial(
    String provider,
    String model,
    int embedded,
    int total,
  );

  /// No description provided for @knowledgeEmbeddingLocalServer.
  ///
  /// In en, this message translates to:
  /// **'a local server'**
  String get knowledgeEmbeddingLocalServer;

  /// No description provided for @knowledgeEmbeddingNote.
  ///
  /// In en, this message translates to:
  /// **'Embeddings come from a model server on this computer (Ollama or LM Studio, loopback addresses only). Nothing is sent to the cloud. If none is found, or it stops answering, the app uses keyword search without an error.'**
  String get knowledgeEmbeddingNote;

  /// No description provided for @knowledgeEmbeddingRecheck.
  ///
  /// In en, this message translates to:
  /// **'Look for an embedding model again'**
  String get knowledgeEmbeddingRecheck;

  /// No description provided for @knowledgeLimits.
  ///
  /// In en, this message translates to:
  /// **'Plain text, Markdown and PDF files (.txt, .md, .pdf), up to 1 MiB each and 2000 files per folder. PDFs of more than 200 pages are skipped. Links that lead outside a folder are skipped.'**
  String get knowledgeLimits;

  /// No description provided for @knowledgePdfNote.
  ///
  /// In en, this message translates to:
  /// **'PDFs are indexed from their text layer, read on this device. Scanned PDFs made of images have no text layer and are skipped: text inside images is not read.'**
  String get knowledgePdfNote;

  /// No description provided for @knowledgeFolderNoTextLayer.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 PDF has no text layer and is not searchable} other{{count} PDFs have no text layer and are not searchable}}'**
  String knowledgeFolderNoTextLayer(int count);

  /// No description provided for @knowledgeFileNoTextLayer.
  ///
  /// In en, this message translates to:
  /// **'{name}: no text layer (scanned)'**
  String knowledgeFileNoTextLayer(String name);

  /// No description provided for @knowledgeLastRunUnreadable.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 PDF could not be read (password protected or damaged)} other{{count} PDFs could not be read (password protected or damaged)}}'**
  String knowledgeLastRunUnreadable(int count);

  /// No description provided for @knowledgeUseDocumentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Use my documents in chat'**
  String get knowledgeUseDocumentsTitle;

  /// No description provided for @knowledgeUseDocumentsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Off by default. When on, each chat message is looked up in the folders above on this device, and the best matching passages are sent to your agent with the message. The reply lists them.'**
  String get knowledgeUseDocumentsSubtitle;

  /// No description provided for @knowledgeUseDocumentsCloudNote.
  ///
  /// In en, this message translates to:
  /// **'While Cloud services are off, no document text is sent: the app cannot verify that your agent\'s model runs on this device.'**
  String get knowledgeUseDocumentsCloudNote;

  /// No description provided for @knowledgeUseDocumentsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'The setting could not be saved.'**
  String get knowledgeUseDocumentsSaveFailed;

  /// No description provided for @knowledgeSourcesTitle.
  ///
  /// In en, this message translates to:
  /// **'Sources sent with this message'**
  String get knowledgeSourcesTitle;

  /// No description provided for @knowledgeSourceLine.
  ///
  /// In en, this message translates to:
  /// **'[{n}] {file}, characters {start}-{end}'**
  String knowledgeSourceLine(int n, String file, int start, int end);

  /// Citation line for a passage that comes from a paginated source (a PDF); replaces the character-range form.
  ///
  /// In en, this message translates to:
  /// **'[{n}] {file}, p. {page}'**
  String knowledgeSourceLineWithPage(int n, String file, int page);

  /// No description provided for @knowledgeSourceCited.
  ///
  /// In en, this message translates to:
  /// **'cited in the reply'**
  String get knowledgeSourceCited;

  /// No description provided for @knowledgeSourceNotCited.
  ///
  /// In en, this message translates to:
  /// **'sent, not cited'**
  String get knowledgeSourceNotCited;

  /// No description provided for @knowledgeUnknownMarkers.
  ///
  /// In en, this message translates to:
  /// **'The reply mentions {markers}, which were not among the passages sent.'**
  String knowledgeUnknownMarkers(String markers);

  /// No description provided for @knowledgeNoticeCloudOff.
  ///
  /// In en, this message translates to:
  /// **'\"Use my documents\" is on, but Cloud services are off and the app cannot verify that your agent\'s model runs on this device, so no document text was sent.'**
  String get knowledgeNoticeCloudOff;

  /// No description provided for @knowledgeNoticeNoPassages.
  ///
  /// In en, this message translates to:
  /// **'No passage in your allowed folders matched this message, so no document text was sent.'**
  String get knowledgeNoticeNoPassages;

  /// No description provided for @knowledgeNoticeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Searching your documents failed, so no document text was sent.'**
  String get knowledgeNoticeUnavailable;

  /// No description provided for @knowledgeAddedFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder added. Re-index to read it.'**
  String get knowledgeAddedFolder;

  /// No description provided for @knowledgeAlreadyPermitted.
  ///
  /// In en, this message translates to:
  /// **'This folder is already allowed.'**
  String get knowledgeAlreadyPermitted;

  /// No description provided for @knowledgeOverlaps.
  ///
  /// In en, this message translates to:
  /// **'This folder overlaps a folder that is already allowed.'**
  String get knowledgeOverlaps;

  /// No description provided for @knowledgeFolderNotFound.
  ///
  /// In en, this message translates to:
  /// **'That folder could not be found.'**
  String get knowledgeFolderNotFound;

  /// No description provided for @knowledgeAddNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Folders cannot be added on this platform.'**
  String get knowledgeAddNotAvailable;

  /// No description provided for @knowledgeRemoved.
  ///
  /// In en, this message translates to:
  /// **'Folder removed and its index deleted.'**
  String get knowledgeRemoved;

  /// No description provided for @knowledgeReindexFailed.
  ///
  /// In en, this message translates to:
  /// **'Re-index failed: {error}'**
  String knowledgeReindexFailed(String error);

  /// No description provided for @knowledgeReindexing.
  ///
  /// In en, this message translates to:
  /// **'Indexing...'**
  String get knowledgeReindexing;

  /// No description provided for @knowledgeRemoveConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove this folder?'**
  String get knowledgeRemoveConfirmTitle;

  /// No description provided for @knowledgeRemoveConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Its index on this device is deleted. The files themselves are not touched.'**
  String get knowledgeRemoveConfirmBody;

  /// No description provided for @knowledgeCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get knowledgeCancel;

  /// No description provided for @imapDesktopOnly.
  ///
  /// In en, this message translates to:
  /// **'Mailbox access is available in the desktop app only.'**
  String get imapDesktopOnly;

  /// No description provided for @imapIntro.
  ///
  /// In en, this message translates to:
  /// **'{product} contacts only the mail server you enter, straight from this device, and only when you press Test connection or Connect. The connection must use TLS. Your password is kept in this device\'s secure storage.'**
  String imapIntro(String product);

  /// No description provided for @imapHostLabel.
  ///
  /// In en, this message translates to:
  /// **'Mail server (IMAP host)'**
  String get imapHostLabel;

  /// No description provided for @imapPortLabel.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get imapPortLabel;

  /// No description provided for @imapUsernameLabel.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get imapUsernameLabel;

  /// No description provided for @imapPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password or app password'**
  String get imapPasswordLabel;

  /// No description provided for @imapSecurityLabel.
  ///
  /// In en, this message translates to:
  /// **'Connection security'**
  String get imapSecurityLabel;

  /// No description provided for @imapSecurityTls.
  ///
  /// In en, this message translates to:
  /// **'TLS (usually port 993)'**
  String get imapSecurityTls;

  /// No description provided for @imapSecurityStartTls.
  ///
  /// In en, this message translates to:
  /// **'STARTTLS (usually port 143)'**
  String get imapSecurityStartTls;

  /// No description provided for @imapTestButton.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get imapTestButton;

  /// No description provided for @imapConnectButton.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get imapConnectButton;

  /// No description provided for @imapTesting.
  ///
  /// In en, this message translates to:
  /// **'Contacting the mail server...'**
  String get imapTesting;

  /// No description provided for @imapTestOk.
  ///
  /// In en, this message translates to:
  /// **'Signed in to the mail server. Nothing was read or changed.'**
  String get imapTestOk;

  /// No description provided for @imapNeedsTest.
  ///
  /// In en, this message translates to:
  /// **'Test the connection first. Connect stays off until it works.'**
  String get imapNeedsTest;

  /// No description provided for @imapDraftsToggle.
  ///
  /// In en, this message translates to:
  /// **'Allow drafts in the app'**
  String get imapDraftsToggle;

  /// No description provided for @imapDraftsExplain.
  ///
  /// In en, this message translates to:
  /// **'Off by default, so access is read-only. When on, an agent can write drafts that stay inside {product}. Nothing is sent and nothing is written to your mailbox. Drafts are kept in memory only and are lost when the app closes.'**
  String imapDraftsExplain(String product);

  /// No description provided for @imapConnectedAs.
  ///
  /// In en, this message translates to:
  /// **'Connected as {account}'**
  String imapConnectedAs(String account);

  /// No description provided for @imapAccessReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Access: read-only'**
  String get imapAccessReadOnly;

  /// No description provided for @imapAccessDrafts.
  ///
  /// In en, this message translates to:
  /// **'Access: read, and create drafts in the app'**
  String get imapAccessDrafts;

  /// No description provided for @imapRevokeButton.
  ///
  /// In en, this message translates to:
  /// **'Disconnect and delete password'**
  String get imapRevokeButton;

  /// No description provided for @imapRevoked.
  ///
  /// In en, this message translates to:
  /// **'Disconnected. The saved password was deleted from this device. To make an app password stop working, remove it at your mail provider.'**
  String get imapRevoked;

  /// No description provided for @imapConnectedOk.
  ///
  /// In en, this message translates to:
  /// **'Connected.'**
  String get imapConnectedOk;

  /// No description provided for @imapErrUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the mail server. Check the server and port.'**
  String get imapErrUnreachable;

  /// No description provided for @imapErrTimeout.
  ///
  /// In en, this message translates to:
  /// **'The mail server did not answer in time.'**
  String get imapErrTimeout;

  /// No description provided for @imapErrTls.
  ///
  /// In en, this message translates to:
  /// **'Could not set up a secure connection. The certificate was not accepted, or the server does not offer TLS on this port.'**
  String get imapErrTls;

  /// No description provided for @imapErrAuth.
  ///
  /// In en, this message translates to:
  /// **'The mail server refused the username or password.'**
  String get imapErrAuth;

  /// No description provided for @imapErrInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check the server, port, username and password. Unencrypted connections are not allowed.'**
  String get imapErrInvalid;

  /// No description provided for @imapErrGeneric.
  ///
  /// In en, this message translates to:
  /// **'The mail server gave an unexpected answer.'**
  String get imapErrGeneric;

  /// No description provided for @imapAlreadyConnected.
  ///
  /// In en, this message translates to:
  /// **'This mailbox is already connected.'**
  String get imapAlreadyConnected;

  /// No description provided for @imapLimitReached.
  ///
  /// In en, this message translates to:
  /// **'You can connect up to {limit} mailboxes. Disconnect one to add another.'**
  String imapLimitReached(int limit);

  /// No description provided for @imapAddAnother.
  ///
  /// In en, this message translates to:
  /// **'Add another mailbox'**
  String get imapAddAnother;

  /// No description provided for @adminMachineTitle.
  ///
  /// In en, this message translates to:
  /// **'This machine'**
  String get adminMachineTitle;

  /// No description provided for @adminMachineLabel.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get adminMachineLabel;

  /// No description provided for @adminMachineLabelNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get adminMachineLabelNotSet;

  /// No description provided for @adminMachineEditLabel.
  ///
  /// In en, this message translates to:
  /// **'Edit label'**
  String get adminMachineEditLabel;

  /// No description provided for @adminMachineLabelHint.
  ///
  /// In en, this message translates to:
  /// **'A short name, for example Front desk'**
  String get adminMachineLabelHint;

  /// No description provided for @adminMachineSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get adminMachineSave;

  /// No description provided for @adminMachineCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get adminMachineCancel;

  /// No description provided for @adminMachineErrorAddress.
  ///
  /// In en, this message translates to:
  /// **'Use a plain name. Network addresses are not allowed.'**
  String get adminMachineErrorAddress;

  /// No description provided for @adminMachineErrorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a name.'**
  String get adminMachineErrorEmpty;

  /// No description provided for @adminMachineErrorTooLong.
  ///
  /// In en, this message translates to:
  /// **'Use 40 characters or fewer.'**
  String get adminMachineErrorTooLong;

  /// No description provided for @adminMachineRole.
  ///
  /// In en, this message translates to:
  /// **'Role'**
  String get adminMachineRole;

  /// No description provided for @adminMachineRoleHub.
  ///
  /// In en, this message translates to:
  /// **'Hub'**
  String get adminMachineRoleHub;

  /// No description provided for @adminMachineHealth.
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get adminMachineHealth;

  /// No description provided for @adminMachineHealthRunning.
  ///
  /// In en, this message translates to:
  /// **'Local router running'**
  String get adminMachineHealthRunning;

  /// No description provided for @adminMachineHealthStopped.
  ///
  /// In en, this message translates to:
  /// **'Local router not running'**
  String get adminMachineHealthStopped;

  /// No description provided for @adminMachineNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Not available in this version'**
  String get adminMachineNotAvailable;

  /// No description provided for @adminMachineNote.
  ///
  /// In en, this message translates to:
  /// **'The label stays on this device. Network addresses are never shown.'**
  String get adminMachineNote;

  /// No description provided for @hermesInstallTitle.
  ///
  /// In en, this message translates to:
  /// **'Install Hermes'**
  String get hermesInstallTitle;

  /// No description provided for @hermesInstallIntro.
  ///
  /// In en, this message translates to:
  /// **'{product} works with Hermes, the agent that runs on this computer. {product} was tested with Hermes {version}. A newer Hermes works too. Installing downloads Hermes from its GitHub release, and only after you click Install.'**
  String hermesInstallIntro(String product, String version);

  /// No description provided for @hermesInstallChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking this computer for Hermes…'**
  String get hermesInstallChecking;

  /// No description provided for @hermesInstallUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Installing Hermes is available in the desktop app only.'**
  String get hermesInstallUnsupported;

  /// No description provided for @hermesInstallAbsent.
  ///
  /// In en, this message translates to:
  /// **'Hermes is not installed on this computer.'**
  String get hermesInstallAbsent;

  /// No description provided for @hermesInstallMatch.
  ///
  /// In en, this message translates to:
  /// **'Hermes {version} is installed. This is the version {product} was tested with.'**
  String hermesInstallMatch(String version, String product);

  /// No description provided for @hermesInstallOlder.
  ///
  /// In en, this message translates to:
  /// **'Hermes {installed} is installed. {product} was tested with {version}. You can update to that version.'**
  String hermesInstallOlder(String installed, String product, String version);

  /// No description provided for @hermesInstallNewer.
  ///
  /// In en, this message translates to:
  /// **'Hermes {installed} is installed. {product} was tested with {version}, and newer versions work too. Nothing to install.'**
  String hermesInstallNewer(String installed, String product, String version);

  /// No description provided for @hermesInstallUnknown.
  ///
  /// In en, this message translates to:
  /// **'A Hermes launcher was found, but its version could not be read. You can install the supported version {version}.'**
  String hermesInstallUnknown(String version);

  /// No description provided for @hermesInstallButton.
  ///
  /// In en, this message translates to:
  /// **'Install Hermes {version}'**
  String hermesInstallButton(String version);

  /// No description provided for @hermesInstallProgress.
  ///
  /// In en, this message translates to:
  /// **'Installing Hermes. This can take several minutes. You can cancel at any time.'**
  String get hermesInstallProgress;

  /// No description provided for @hermesStepClone.
  ///
  /// In en, this message translates to:
  /// **'Downloaded Hermes'**
  String get hermesStepClone;

  /// No description provided for @hermesStepSetup.
  ///
  /// In en, this message translates to:
  /// **'Installed dependencies'**
  String get hermesStepSetup;

  /// No description provided for @hermesStepVerifyVersion.
  ///
  /// In en, this message translates to:
  /// **'Installed version checked'**
  String get hermesStepVerifyVersion;

  /// No description provided for @hermesStepStart.
  ///
  /// In en, this message translates to:
  /// **'Hermes started'**
  String get hermesStepStart;

  /// No description provided for @hermesStepHealth.
  ///
  /// In en, this message translates to:
  /// **'Health check on this computer'**
  String get hermesStepHealth;

  /// No description provided for @hermesReportInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed: Hermes {version}'**
  String hermesReportInstalled(String version);

  /// No description provided for @hermesReportModelNone.
  ///
  /// In en, this message translates to:
  /// **'Model: none loaded. Choosing a model is a separate step that is not part of this install.'**
  String get hermesReportModelNone;

  /// No description provided for @hermesReportModels.
  ///
  /// In en, this message translates to:
  /// **'Model: {models}'**
  String hermesReportModels(String models);

  /// No description provided for @hermesReportReady.
  ///
  /// In en, this message translates to:
  /// **'Ready. Hermes {version} is running on this computer and answers health checks.'**
  String hermesReportReady(String version);

  /// No description provided for @hermesReportNotReady.
  ///
  /// In en, this message translates to:
  /// **'Not ready.'**
  String get hermesReportNotReady;

  /// No description provided for @hermesFailUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Installing Hermes is available in the desktop app only.'**
  String get hermesFailUnsupported;

  /// No description provided for @hermesFailClone.
  ///
  /// In en, this message translates to:
  /// **'Hermes could not be downloaded from GitHub. Check your internet connection, then try again.'**
  String get hermesFailClone;

  /// No description provided for @hermesFailSetup.
  ///
  /// In en, this message translates to:
  /// **'Hermes dependencies could not be installed.'**
  String get hermesFailSetup;

  /// No description provided for @hermesFailVersion.
  ///
  /// In en, this message translates to:
  /// **'Hermes is not the supported version {version}.'**
  String hermesFailVersion(String version);

  /// No description provided for @hermesFailStart.
  ///
  /// In en, this message translates to:
  /// **'Hermes could not be started.'**
  String get hermesFailStart;

  /// No description provided for @hermesFailHealth.
  ///
  /// In en, this message translates to:
  /// **'Hermes was installed but did not answer its health check in time.'**
  String get hermesFailHealth;

  /// No description provided for @hermesFailCancelled.
  ///
  /// In en, this message translates to:
  /// **'Install cancelled. Nothing further was changed.'**
  String get hermesFailCancelled;

  /// No description provided for @hermesFailBudget.
  ///
  /// In en, this message translates to:
  /// **'The install took longer than the allowed time and was stopped.'**
  String get hermesFailBudget;

  /// No description provided for @emailTriageAccountLabel.
  ///
  /// In en, this message translates to:
  /// **'Mailbox'**
  String get emailTriageAccountLabel;

  /// No description provided for @emailTriageAccountAll.
  ///
  /// In en, this message translates to:
  /// **'All mailboxes'**
  String get emailTriageAccountAll;

  /// No description provided for @emailTriageDraftMailbox.
  ///
  /// In en, this message translates to:
  /// **'Mailbox: {alias}'**
  String emailTriageDraftMailbox(String alias);

  /// Error message shown when the app fails to initialize.
  ///
  /// In en, this message translates to:
  /// **'Initialization Error'**
  String get commonInitializationError;

  /// No description provided for @commonErrorMessage.
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String commonErrorMessage(String error);

  /// No description provided for @egressLedgerTileTitle.
  ///
  /// In en, this message translates to:
  /// **'Network activity log'**
  String get egressLedgerTileTitle;

  /// No description provided for @egressLedgerTileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'See which hosts this app contacted or refused to contact.'**
  String get egressLedgerTileSubtitle;

  /// No description provided for @egressLedgerTitle.
  ///
  /// In en, this message translates to:
  /// **'Network activity log'**
  String get egressLedgerTitle;

  /// No description provided for @egressLedgerLocalNote.
  ///
  /// In en, this message translates to:
  /// **'This list is stored only on this device and is never sent anywhere or exported. Each entry holds the host name, the reason and the time, nothing else. Only the most recent entries are kept.'**
  String get egressLedgerLocalNote;

  /// No description provided for @egressLedgerRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get egressLedgerRefresh;

  /// No description provided for @egressLedgerFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get egressLedgerFilterAll;

  /// No description provided for @egressLedgerFilterAllowed.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get egressLedgerFilterAllowed;

  /// No description provided for @egressLedgerFilterBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get egressLedgerFilterBlocked;

  /// No description provided for @egressLedgerAllowed.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get egressLedgerAllowed;

  /// No description provided for @egressLedgerBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get egressLedgerBlocked;

  /// No description provided for @egressLedgerEmpty.
  ///
  /// In en, this message translates to:
  /// **'No network activity has been recorded yet.'**
  String get egressLedgerEmpty;

  /// No description provided for @egressLedgerEmptyFiltered.
  ///
  /// In en, this message translates to:
  /// **'No entries match this filter.'**
  String get egressLedgerEmptyFiltered;

  /// No description provided for @egressLedgerLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read the log from this device.'**
  String get egressLedgerLoadFailed;

  /// No description provided for @egressLedgerReasonLocal.
  ///
  /// In en, this message translates to:
  /// **'This computer or local network'**
  String get egressLedgerReasonLocal;

  /// No description provided for @egressLedgerReasonRegistered.
  ///
  /// In en, this message translates to:
  /// **'Registered host'**
  String get egressLedgerReasonRegistered;

  /// No description provided for @egressLedgerReasonUserConfigured.
  ///
  /// In en, this message translates to:
  /// **'Endpoint you configured'**
  String get egressLedgerReasonUserConfigured;

  /// No description provided for @egressLedgerReasonUnregistered.
  ///
  /// In en, this message translates to:
  /// **'Not registered, so refused'**
  String get egressLedgerReasonUnregistered;

  /// No description provided for @agentActionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent actions that can\'t be undone'**
  String get agentActionsTitle;

  /// No description provided for @agentActionsNote.
  ///
  /// In en, this message translates to:
  /// **'These actions are refused unless you turn them on here.'**
  String get agentActionsNote;

  /// No description provided for @agentActionsEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Send email'**
  String get agentActionsEmailLabel;

  /// No description provided for @agentActionsPaymentLabel.
  ///
  /// In en, this message translates to:
  /// **'Make payments'**
  String get agentActionsPaymentLabel;

  /// No description provided for @agentActionsDeleteLabel.
  ///
  /// In en, this message translates to:
  /// **'Delete data'**
  String get agentActionsDeleteLabel;

  /// No description provided for @agentActionsFailed.
  ///
  /// In en, this message translates to:
  /// **'The change could not be saved or confirmed. It was not changed.'**
  String get agentActionsFailed;

  /// No description provided for @agentActionsConfirmEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow the agent to send email?'**
  String get agentActionsConfirmEmailTitle;

  /// No description provided for @agentActionsConfirmEmailBody.
  ///
  /// In en, this message translates to:
  /// **'The agent may send email as you, without asking again. Sent email cannot be taken back. You can turn this off at any time.'**
  String get agentActionsConfirmEmailBody;

  /// No description provided for @agentActionsConfirmPaymentTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow the agent to make payments?'**
  String get agentActionsConfirmPaymentTitle;

  /// No description provided for @agentActionsConfirmPaymentBody.
  ///
  /// In en, this message translates to:
  /// **'The agent may spend your money, without asking again. Payments may not be refundable. You can turn this off at any time.'**
  String get agentActionsConfirmPaymentBody;

  /// No description provided for @agentActionsConfirmDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow the agent to delete data?'**
  String get agentActionsConfirmDeleteTitle;

  /// No description provided for @agentActionsConfirmDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'The agent may delete files and data, without asking again. Deleted data may not be recoverable. You can turn this off at any time.'**
  String get agentActionsConfirmDeleteBody;

  /// No description provided for @agentActionsConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get agentActionsConfirmAction;

  /// No description provided for @agentActionsConfirmCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get agentActionsConfirmCancel;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
