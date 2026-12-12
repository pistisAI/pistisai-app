// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get settingsGeneralTitle => 'General Settings';

  @override
  String get settingsGeneralDescription =>
      'Application preferences and configuration.';

  @override
  String get settingsAppearanceTitle => 'Appearance Settings';

  @override
  String get settingsAppearanceSubtitle => 'Customize the look and feel';

  @override
  String get appearanceScreenTitle => 'Appearance';

  @override
  String get appearanceDescription =>
      'Customize the look and feel of the application.';

  @override
  String get appearanceThemeMode => 'Theme Mode';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeSystem => 'System';

  @override
  String get appearanceAccentColor => 'Accent Color';

  @override
  String get appearanceLanguage => 'Language';

  @override
  String get appearanceLanguageSystem => 'Follow device';

  @override
  String get appearanceLanguageEnglish => 'English';

  @override
  String get appearanceLanguageFrench => 'Français';

  @override
  String get commonBackToSettings => 'Back to Settings';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonRetry => 'Retry';

  @override
  String get desktopSettingsTitle => 'Desktop Settings';

  @override
  String get desktopHeading => 'Desktop';

  @override
  String get desktopDescription =>
      'Desktop-specific settings and file operations.';

  @override
  String get desktopFileOperations => 'File Operations';

  @override
  String get desktopFileOperationsSubtitle =>
      'Manage file operations and permissions';

  @override
  String get desktopGuiAutomation => 'GUI Automation';

  @override
  String get desktopGuiAutomationSubtitle =>
      'Runtime plugin. Off unless that runtime provides it.';

  @override
  String get llmProviderSettingsTitle => 'LLM Provider Settings';

  @override
  String get llmProviderHermesDescription =>
      'This application uses Hermes Agent as the primary runtime. Chat and related features go through your local Hermes install.';

  @override
  String get llmProviderOpenConfig => 'Open Config';

  @override
  String get llmProviderSystemStatus => 'System Status';

  @override
  String get llmProviderPrimaryRuntime => 'Primary agent runtime';

  @override
  String get llmProviderSupportProviders => 'Support model providers';

  @override
  String get llmProviderSupportProvidersSubtitle =>
      'Optional helpers such as Ollama or LM Studio';

  @override
  String get visionSettingsTitle => 'Vision Settings';

  @override
  String get visionServiceStatus => 'Service Status';

  @override
  String get visionMainService => 'Main Vision Service';

  @override
  String get visionRegionCaptureService => 'Region Capture Service';

  @override
  String get visionCameraCaptureService => 'Camera Capture Service';

  @override
  String get visionOcrService => 'OCR Engine Service';

  @override
  String get visionInitialized => 'Initialized';

  @override
  String get visionNotInitialized => 'Not initialized';

  @override
  String get visionCameraPreview => 'Camera Preview';

  @override
  String get visionCameraPreviewNote =>
      'Local-only preview (v4l2/ffmpeg). Frames are not saved or sent.';

  @override
  String get visionTestResults => 'Test Results';

  @override
  String get visionInitializeAll => 'Initialize All Services';

  @override
  String get visionInitializing => 'Initializing services...';

  @override
  String get visionInitComplete => 'Initialization complete';

  @override
  String get visionInitIncomplete =>
      'Some services did not start. See the results below.';

  @override
  String visionInitFailed(String error) {
    return 'Initialization failed: $error';
  }

  @override
  String visionResultInitialized(String service) {
    return '✅ $service initialized';
  }

  @override
  String visionResultError(String service, String error) {
    return '❌ $service: $error';
  }

  @override
  String visionLinuxCameraStarted(String device) {
    return '✅ Linux camera capture started ($device)';
  }

  @override
  String visionLinuxCameraError(String error) {
    return '❌ Linux camera: $error';
  }

  @override
  String visionFatalError(String error) {
    return '❌ Fatal error: $error';
  }

  @override
  String get meshTitle => 'Device Mesh';

  @override
  String get meshRevokeTitle => 'Revoke device?';

  @override
  String meshRevokeBody(String device) {
    return 'Revoke $device? The device will need to re-register to reconnect.';
  }

  @override
  String get meshRevoke => 'Revoke';

  @override
  String get meshRevoked => 'Device revoked';

  @override
  String get meshRevokeFailed => 'Failed to revoke device';

  @override
  String get meshThisDevice => 'This device';

  @override
  String get meshRegisteredDevices => 'Registered devices';

  @override
  String get meshLoadFailed => 'Failed to load devices';

  @override
  String get meshNoDevices => 'No other devices registered.';

  @override
  String get meshStatusConnected => 'Connected to cloud connector';

  @override
  String get meshStatusConnecting => 'Connecting…';

  @override
  String get meshStatusError => 'Connection error';

  @override
  String get meshStatusDisconnected => 'Disconnected';

  @override
  String get meshUnknownPlatform => 'unknown platform';

  @override
  String get meshNever => 'never';

  @override
  String get meshOnline => 'online';

  @override
  String meshLastSeen(String time) {
    return 'last seen $time';
  }

  @override
  String get meshRuntimeAvailable => 'runtime available';

  @override
  String get commonConnected => 'Connected';

  @override
  String get commonDisconnected => 'Disconnected';

  @override
  String get connectionSettingsTitle => 'Connection Settings';

  @override
  String get connectionHeading => 'Connection';

  @override
  String get connectionDescription => 'Manage tunnel and daemon connections.';

  @override
  String get connectionDaemonSettings => 'Daemon Settings';

  @override
  String get connectionDaemonSubtitle => 'Configure system tray daemon';

  @override
  String get connectionDeviceMeshSubtitle =>
      'Registered devices and cloud presence';

  @override
  String get connectionStatusTitle => 'Connection Status';

  @override
  String get connectionStatusSubtitle => 'View current connection status';

  @override
  String get connectionRemoteHubTitle => 'Remote hub access';

  @override
  String get connectionRemoteHubSubtitle =>
      'Off by default. When on, the hub listens beyond this computer and every private endpoint requires a token. Applies after a restart.';

  @override
  String get connectionRemoteHubRestart =>
      'Restart the app to apply this change.';

  @override
  String get connectionRemoteHubTokenLabel =>
      'Hub token (enter this on your phone)';

  @override
  String get connectionRemoteHubTokenPending =>
      'A token will be created when the app restarts.';

  @override
  String get connectionRemoteHubCopy => 'Copy token';

  @override
  String get connectionRemoteHubCopied => 'Hub token copied.';

  @override
  String get connectionRerunWizard => 'Re-run Setup Wizard';

  @override
  String get connectionRerunWizardSubtitle =>
      'Configure gateway connection again';

  @override
  String get connectionRerunWizardBody =>
      'This will clear your saved setup configuration and restart the setup wizard. You will need to reconfigure your gateway connection.\n\nContinue?';

  @override
  String get connectionClearAndRerun => 'Clear & Re-run';

  @override
  String connectionClearFailed(String error) {
    return 'Failed to clear setup data: $error';
  }

  @override
  String get daemonSettingsTitle => 'System Tray Daemon Settings';

  @override
  String get daemonHeading => 'System Tray Configuration';

  @override
  String get daemonDescription =>
      'Configure the system tray daemon behavior and appearance';

  @override
  String get daemonNotAvailableYet =>
      'Not available yet: the tray and connection settings below are not saved or applied. The values shown are defaults.';

  @override
  String get daemonRealtimeStatus => 'Real-time Connection Status';

  @override
  String get daemonConnectionType => 'Connection Type';

  @override
  String get daemonVersion => 'Version';

  @override
  String get daemonAvailableModels => 'Available Models';

  @override
  String daemonModelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count models',
      one: '1 model',
    );
    return '$_temp0';
  }

  @override
  String get daemonError => 'Error';

  @override
  String daemonLastUpdated(String time) {
    return 'Last updated: $time';
  }

  @override
  String get daemonLoadingStatus => 'Loading connection status...';

  @override
  String get daemonEnableTray => 'Enable System Tray';

  @override
  String get daemonStartMinimized => 'Start Minimized';

  @override
  String get daemonStartMinimizedSubtitle =>
      'Start application minimized to system tray';

  @override
  String get daemonEnableNotifications => 'Enable Notifications';

  @override
  String get daemonEnableNotificationsSubtitle =>
      'Show system notifications for important events';

  @override
  String get daemonAutoStart => 'Auto-start Daemon';

  @override
  String get daemonAutoStartSubtitle =>
      'Automatically start tray daemon with system';

  @override
  String get daemonTrayIconTheme => 'Tray Icon Theme';

  @override
  String get daemonTrayIconThemeSubtitle => 'Choose icon style for system tray';

  @override
  String get themeMonochrome => 'Monochrome';

  @override
  String get daemonConnectionTimeout => 'Connection Timeout';

  @override
  String get daemonConnectionTimeoutSubtitle =>
      'Timeout for daemon connections (seconds)';

  @override
  String get daemonHealthCheckInterval => 'Health Check Interval';

  @override
  String get daemonHealthCheckIntervalSubtitle =>
      'Interval for daemon health checks (seconds)';

  @override
  String get commonRefresh => 'Refresh';

  @override
  String get commonClose => 'Close';

  @override
  String get commonClear => 'Clear';

  @override
  String commonErrorDetails(String error) {
    return 'Error: $error';
  }

  @override
  String get nodesTitle => 'Nodes';

  @override
  String get nodesAgentRuntimes => 'Agent Runtimes';

  @override
  String get nodesNoAgentRuntimes => 'No agent runtimes discovered';

  @override
  String get nodesSupportProviders => 'Support Providers';

  @override
  String get nodesNoSupportProviders => 'No support providers discovered';

  @override
  String get nodesTailscaleDevices => 'Tailscale Devices';

  @override
  String get nodesNoTailscaleDevices => 'No Tailscale devices discovered';

  @override
  String nodesLoadError(String error) {
    return 'Failed to load discovery data: $error';
  }

  @override
  String get nodesRuntimeSwitchNotAvailable =>
      'Discovered runtimes are listed for information. Switching the agent runtime from this screen is not available yet.';

  @override
  String get channelDetailsTitle => 'Channel Details';

  @override
  String get channelNotFound => 'Channel not found';

  @override
  String get channelBadgeNew => 'New';

  @override
  String get channelBadgeRead => 'Read';

  @override
  String get channelStatistics => 'Statistics';

  @override
  String get channelMessages => 'Messages';

  @override
  String get channelPlatform => 'Platform';

  @override
  String get channelPlatformUnknown => 'Unknown';

  @override
  String get channelLastActivity => 'Last Activity';

  @override
  String get channelNever => 'Never';

  @override
  String get channelControls => 'Controls';

  @override
  String get channelStart => 'Start Channel';

  @override
  String get channelStop => 'Stop Channel';

  @override
  String get channelReconnect => 'Reconnect';

  @override
  String get channelViewLogs => 'View Logs';

  @override
  String get channelActionNotAvailable => 'Not available yet';

  @override
  String get channelControlsNotAvailable =>
      'Per-channel controls are not available yet. Manage the gateway from the Instances screen.';

  @override
  String get channelGatewayProfileCurrent => 'Active gateway profile (current)';

  @override
  String get channelGatewayProfile => 'Gateway profile';

  @override
  String get channelJustNow => 'Just now';

  @override
  String channelMinutesAgo(int minutes) {
    return '${minutes}m ago';
  }

  @override
  String channelHoursAgo(int hours) {
    return '${hours}h ago';
  }

  @override
  String channelDaysAgo(int days) {
    return '${days}d ago';
  }

  @override
  String get usageTitle => 'Usage';

  @override
  String get usageActiveConcurrency => 'Active Concurrency';

  @override
  String usageOfLimit(int limit) {
    return 'of $limit';
  }

  @override
  String get usageConcurrencySubtitle => 'Concurrent requests in flight';

  @override
  String get usageConcurrencyUtilization => 'Concurrency utilization';

  @override
  String get usageDefaultLimitsNote =>
      'Limits are built-in defaults per model, not your provider\'s actual limits.';

  @override
  String get usageNotAvailableYet =>
      'Request rate, token rate and usage history are not available yet.';

  @override
  String get usageNoActiveModels => 'No active models';

  @override
  String get usagePerModelConcurrency => 'Per-model concurrency';

  @override
  String get logsTitle => 'Logs';

  @override
  String get logsExport => 'Export Logs';

  @override
  String get logsServiceUnavailable => 'Log service unavailable';

  @override
  String logsExportedTo(String path) {
    return 'Logs exported to $path';
  }

  @override
  String get logsCopied => 'Logs copied to clipboard';

  @override
  String get logsNoneFound => 'No logs found';

  @override
  String get logsAdjustFilters => 'Try adjusting your filters';

  @override
  String get logsNoneAvailable => 'No logs available';

  @override
  String logsLoadFailed(String error) {
    return 'Could not load logs: $error';
  }

  @override
  String get logsSearchHint => 'Search logs...';

  @override
  String get logsSeverity => 'Severity';

  @override
  String get logsSource => 'Source';

  @override
  String get logsClearAll => 'Clear All';

  @override
  String get logsViewDetails => 'View details';

  @override
  String get logsDetailsTitle => 'Log Details';

  @override
  String get logsTimestamp => 'Timestamp';

  @override
  String get logsMessage => 'Message';

  @override
  String get logsError => 'Error';

  @override
  String get logsStackTrace => 'Stack Trace';

  @override
  String get logsFilterBySource => 'Filter by Source';

  @override
  String logsDetailLabel(String label) {
    return '$label:';
  }

  @override
  String get commonRemove => 'Remove';

  @override
  String get commonSave => 'Save';

  @override
  String get commonUnknownError => 'Unknown error';

  @override
  String commonFieldLabel(String label) {
    return '$label:';
  }

  @override
  String get commonStatus => 'Status';

  @override
  String get commonError => 'Error';

  @override
  String get commonActions => 'Actions';

  @override
  String get commonName => 'Name';

  @override
  String get commonType => 'Type';

  @override
  String get commonMessages => 'Messages';

  @override
  String get commonNever => 'Never';

  @override
  String get timeJustNow => 'Just now';

  @override
  String timeSecondsAgo(int seconds) {
    return '${seconds}s ago';
  }

  @override
  String timeMinutesAgo(int minutes) {
    return '${minutes}m ago';
  }

  @override
  String timeHoursAgo(int hours) {
    return '${hours}h ago';
  }

  @override
  String timeDaysAgo(int days) {
    return '${days}d ago';
  }

  @override
  String get agentsTitle => 'Agents';

  @override
  String get agentsAdd => 'Add Agent';

  @override
  String get agentsTabRegistry => 'Registry';

  @override
  String get agentsTabMonitor => 'Monitor';

  @override
  String get agentsTabAudit => 'Audit';

  @override
  String get agentsAuditTitle => 'Agent action audit';

  @override
  String get agentsAuditUnavailable =>
      'Local audit journal is unavailable on this platform';

  @override
  String get agentsAuditEmptyTitle => 'No agent actions logged yet';

  @override
  String get agentsAuditEmptyMessage =>
      'Reads, writes, and tool calls by agents will appear here and stay on this device until you export them.';

  @override
  String agentsAuditShowing(int count) {
    return 'Showing $count local audit entries';
  }

  @override
  String get agentsAuditExportJson => 'Export JSON';

  @override
  String get agentsAuditExportCsv => 'Export CSV';

  @override
  String agentsAuditExported(String filename) {
    return 'Audit trail saved as $filename';
  }

  @override
  String agentsAuditExportFailed(String error) {
    return 'Could not export audit trail: $error';
  }

  @override
  String get agentsAuditDataTouched => 'Data touched';

  @override
  String get agentsAuditAuthorizedBy => 'Authorized by';

  @override
  String get agentsAuditAgent => 'Agent';

  @override
  String get agentsEmptyTitle => 'No Agents Registered';

  @override
  String get agentsEmptyMessage => 'Agents will appear here when registered';

  @override
  String get agentsNoTask => 'No task assigned';

  @override
  String agentsActivityCompleted(String task) {
    return 'Completed: $task';
  }

  @override
  String agentsActivityFailed(String error) {
    return 'Failed: $error';
  }

  @override
  String agentsActivityStarted(String task) {
    return 'Started: $task';
  }

  @override
  String get agentsActivityTaskFallback => 'task';

  @override
  String get agentsActivityErrorFallback => 'unknown error';

  @override
  String get agentsRegistryUnavailable =>
      'Agent registry is unavailable until the API backend is connected';

  @override
  String get agentsRegisterFailed => 'Failed to register agent';

  @override
  String agentsRegistered(String name) {
    return 'Registered $name';
  }

  @override
  String agentsEditTitle(String name) {
    return 'Edit $name';
  }

  @override
  String agentsUpdateFailed(String name) {
    return 'Failed to update $name';
  }

  @override
  String agentsUpdated(String name) {
    return 'Updated $name';
  }

  @override
  String agentsRemoveFailed(String name) {
    return 'Failed to remove $name';
  }

  @override
  String agentsRemoved(String name) {
    return '$name removed';
  }

  @override
  String get agentsStatLastActive => 'Last Active';

  @override
  String get agentsStatusOnline => 'ONLINE';

  @override
  String get agentsStatusBusy => 'BUSY';

  @override
  String get agentsStatusOffline => 'OFFLINE';

  @override
  String get agentsStatusError => 'ERROR';

  @override
  String get agentsTotal => 'Total Agents';

  @override
  String get agentsErrors => 'Errors';

  @override
  String get agentsNoActivityTitle => 'No Recent Activity';

  @override
  String get agentsNoActivityMessage => 'Agent activity will appear here';

  @override
  String get agentsPause => 'Pause Agent';

  @override
  String get agentsResume => 'Resume Agent';

  @override
  String get agentsRestart => 'Restart Agent';

  @override
  String get agentsEditConfig => 'Edit Configuration';

  @override
  String get agentsRemove => 'Remove Agent';

  @override
  String agentsRemoveConfirm(String name) {
    return 'Are you sure you want to remove $name?';
  }

  @override
  String get agentsRegisterTitle => 'Register Agent';

  @override
  String get agentsRegister => 'Register';

  @override
  String get agentsIdsRequired =>
      'Subagent ID and parent agent ID are required';

  @override
  String get agentsSubagentId => 'Subagent ID';

  @override
  String get agentsParentId => 'Parent Agent ID';

  @override
  String get agentsDisplayLabel => 'Display Label';

  @override
  String get agentsTaskDescription => 'Task Description';

  @override
  String get agentDetailTitle => 'Agent Details';

  @override
  String get agentDetailNotFound => 'Agent not found';

  @override
  String agentDetailIdValue(String id) {
    return 'ID: $id';
  }

  @override
  String get agentDetailActivity => 'Activity';

  @override
  String get agentDetailLastUpdate => 'Last Update';

  @override
  String get agentDetailStart => 'Start';

  @override
  String get agentDetailStop => 'Stop';

  @override
  String get agentDetailRestart => 'Restart';

  @override
  String get agentDetailInformation => 'Information';

  @override
  String get agentControlNotAvailable =>
      'Agent control is not available for this runtime yet';

  @override
  String get agentDetailId => 'ID';

  @override
  String get agentStateIdle => 'Idle';

  @override
  String get agentStateStarting => 'Starting...';

  @override
  String get agentStateRunning => 'Running';

  @override
  String get agentStateStopping => 'Stopping...';

  @override
  String get agentStateError => 'Error';

  @override
  String get agentStateOffline => 'Offline';

  @override
  String get sessionsTitle => 'Sessions';

  @override
  String get sessionsRefresh => 'Refresh sessions';

  @override
  String get sessionsEmptyTitle => 'No Sessions';

  @override
  String get sessionsEmptyMessage => 'No active sessions for this category.';

  @override
  String get sessionsDetailsTitle => 'Session Details';

  @override
  String get sessionsId => 'Session ID';

  @override
  String get sessionsUserOrAgent => 'User/Agent';

  @override
  String sessionsDurationHoursMinutes(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String sessionsDurationMinutesSeconds(int minutes, int seconds) {
    return '${minutes}m ${seconds}s';
  }

  @override
  String sessionsDurationSeconds(int seconds) {
    return '${seconds}s';
  }

  @override
  String get sessionsTerminateTitle => 'Terminate Session';

  @override
  String sessionsTerminateConfirm(String id, String who) {
    return 'Are you sure you want to terminate session $id?\n\nThis will disconnect $who and cannot be undone.';
  }

  @override
  String get sessionsServiceUnavailable => 'Session service unavailable';

  @override
  String sessionsTerminated(String id) {
    return 'Session $id terminated';
  }

  @override
  String sessionsTerminateFailed(String id) {
    return 'Failed to terminate session $id';
  }

  @override
  String get sessionsTerminate => 'Terminate';

  @override
  String get sessionsViewDetails => 'View details';

  @override
  String get sessionsTerminateTooltip => 'Terminate session';

  @override
  String get channelsTitle => 'Channels';

  @override
  String get channelsRefresh => 'Refresh channels';

  @override
  String channelsLoadError(String error) {
    return 'Failed to load channels: $error';
  }

  @override
  String get channelsEmptyTitle => 'No Channels';

  @override
  String get channelsEmptyMessage =>
      'No communication channels are currently available.';

  @override
  String channelsMessageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages',
      one: '1 message',
    );
    return '$_temp0';
  }

  @override
  String get homeSettings => 'Settings';

  @override
  String get homeNoAgentTitle => 'No Agent Connected';

  @override
  String get homeNoAgentBanner =>
      'Configure an agent runtime in Settings to enable AI responses and desktop control.';

  @override
  String get homeStatusConfigured => 'Configured';

  @override
  String get homeStatusOffline => 'Offline';

  @override
  String get homeNoAgentStandalone =>
      'Configure an agent runtime in Settings to get started, or use the avatar and local features while offline.';

  @override
  String get homeOpenSettings => 'Open Settings';

  @override
  String get homeConfigureManually => 'Configure connection manually';

  @override
  String homeMessagePlaceholder(String name) {
    return 'Message $name...';
  }

  @override
  String get homePillarAvatar => 'Avatar';

  @override
  String get homePillarTools => 'Tools';

  @override
  String get homePillarMood => 'Mood';

  @override
  String homeMoodTitle(String possessive, String name) {
    return '$possessive Mood';
  }

  @override
  String get homeMoodNotReady => 'Personality engine not ready yet.';

  @override
  String homeMoodAgent(String name) {
    return 'Agent: $name';
  }

  @override
  String get homeTraitFormality => 'Formality';

  @override
  String get homeTraitHumor => 'Humor';

  @override
  String get homeTraitEnthusiasm => 'Enthusiasm';

  @override
  String get homeTraitEmpathy => 'Empathy';

  @override
  String homeMoodEvolution(String stage) {
    return 'Evolution: $stage';
  }

  @override
  String homeToolsTitle(String name) {
    return 'What $name Can Do';
  }

  @override
  String get homeToolsSubtitle => 'As reported by your connected agent runtime';

  @override
  String get homeToolDesktop => 'Desktop Control';

  @override
  String get homeToolDesktopDescription =>
      'Click, type, scroll, drag on your PC';

  @override
  String get homeToolVision => 'Vision';

  @override
  String get homeToolVisionDescription => 'See and analyze your screen';

  @override
  String get homeToolVoice => 'Voice';

  @override
  String get homeToolVoiceDescription => 'Speak and listen';

  @override
  String get homeToolWebSearch => 'Web Search';

  @override
  String get homeToolWebSearchDescription => 'Search and extract web content';

  @override
  String get homeToolRequiresAgent => 'Requires agent connection';

  @override
  String get homeToolCode => 'Code Execution';

  @override
  String get homeToolCodeDescription => 'Run Python, shell, and Dart scripts';

  @override
  String get homeToolAvailable => 'available';

  @override
  String get homeToolUnavailable => 'unavailable';

  @override
  String get homeToolNotReported =>
      'Your agent runtime does not report this tool';

  @override
  String get brainInsightsTitle => 'Brain Insights';

  @override
  String get brainInsightsJournalTitle => 'Agent activity journal';

  @override
  String get brainInsightsJournalSubtitle =>
      'Actions your agent took, recorded on this device.';

  @override
  String get brainInsightsEmpty =>
      'No agent actions recorded yet. Tool use in chat appears here.';

  @override
  String get brainInsightsLoadError => 'Could not read the activity journal.';

  @override
  String get brainInsightsUnavailable =>
      'The activity journal is not available on this device.';

  @override
  String constructionLinkOpenFailed(String url) {
    return 'Could not open $url';
  }

  @override
  String get mobileConnectTitle => 'Connect this phone';

  @override
  String get mobileConnectIntro =>
      'Your desktop app is the hub. This phone does not install Hermes — it joins that hub.';

  @override
  String get mobileTailscaleTitle => 'Self-Hosted via Tailscale';

  @override
  String get mobileTailscaleDescription =>
      'Reach the desktop hub on your tailnet. Install Tailscale on this phone first.';

  @override
  String get mobileHubHostLabel => 'Desktop Tailscale MagicDNS name';

  @override
  String get mobileHubHostHelper =>
      'Same tailnet as the PC. Android allows cleartext only to *.ts.net.';

  @override
  String get mobileHubConnect => 'Connect to desktop hub';

  @override
  String get mobileHubTokenLabel => 'Hub token';

  @override
  String get mobileHubTokenHelper =>
      'Copy this from desktop Settings → Connections → Remote hub access. Needed for chat through a remote hub.';

  @override
  String get mobileHubRemoteAccessNote =>
      'By default the desktop hub only accepts this computer. On the PC, open Settings → Connections and turn on Remote hub access, then restart the desktop app and enter its hub token here.';

  @override
  String get welcomeSubtitle =>
      'Your agent companion.\nFully offline until you choose to connect.';

  @override
  String get welcomeHint =>
      'Type a message below or tap /new to start fresh. Connect an agent runtime in Settings for AI responses and agent features.';

  @override
  String get messageInputPlaceholder => 'Type your message...';

  @override
  String get messageInputNewChat => 'New Chat';

  @override
  String get messageInputNoModels => 'No models available';

  @override
  String get messageInputSelectModel => 'Select model';

  @override
  String get messageCopied => 'Copied to clipboard';

  @override
  String get commonStart => 'Start';

  @override
  String get commonStop => 'Stop';

  @override
  String get commonRestart => 'Restart';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonEdit => 'Edit';

  @override
  String get commonCreate => 'Create';

  @override
  String get commonEnable => 'Enable';

  @override
  String get commonDisable => 'Disable';

  @override
  String get commonDescription => 'Description';

  @override
  String get commonCategory => 'Category';

  @override
  String get commonApply => 'Apply';

  @override
  String get cronTitle => 'Cron Jobs';

  @override
  String get cronAddJob => 'Add Job';

  @override
  String get cronEmptyTitle => 'No Cron Jobs';

  @override
  String get cronEmptyMessage =>
      'Create scheduled tasks to automate maintenance';

  @override
  String cronTriggered(String name) {
    return 'Triggered: $name';
  }

  @override
  String cronRunFailed(String name) {
    return 'Could not run: $name';
  }

  @override
  String get cronDeleteTitle => 'Delete Scheduled Job';

  @override
  String cronDeleteConfirm(String name) {
    return 'Are you sure you want to delete \"$name\"? This action cannot be undone.';
  }

  @override
  String get cronDeleted => 'Job deleted successfully';

  @override
  String get cronDeleteFailed => 'Failed to delete job';

  @override
  String get cronEditTitle => 'Edit Scheduled Job';

  @override
  String get cronCreateTitle => 'Create Scheduled Job';

  @override
  String get cronJobName => 'Job Name';

  @override
  String get cronJobNameHint => 'e.g. Daily Briefing';

  @override
  String get cronJobNameRequired => 'Please enter a job name';

  @override
  String get cronSchedule => 'Schedule Expression / Interval';

  @override
  String get cronScheduleHint => 'e.g. 30m, every 2h, or 0 9 * * *';

  @override
  String get cronScheduleRequired => 'Please enter a schedule';

  @override
  String get cronExecutionMode => 'Execution Mode';

  @override
  String get cronModeAgent => 'LLM Agent';

  @override
  String get cronModeScript => 'Script Only (Watchdog)';

  @override
  String get cronPrompt => 'Agent Instruction / Prompt';

  @override
  String get cronPromptHint =>
      'Describe the task the agent should perform periodically...';

  @override
  String get cronPromptRequired =>
      'Please enter instructions or attach a script';

  @override
  String get cronScriptRequiredLabel => 'Script File (Required)';

  @override
  String get cronScriptOptionalLabel => 'Script File (Optional)';

  @override
  String get cronScriptHint => 'e.g. backup-vault.sh';

  @override
  String get cronScriptHelper => 'Scripts must live under ~/.hermes/scripts/';

  @override
  String get cronScriptRequired => 'Script file is required in Watchdog mode';

  @override
  String get cronWorkdir => 'Workspace Directory (Optional)';

  @override
  String get cronWorkdirHint => 'Absolute path to project directory';

  @override
  String get cronWorkdirHelper =>
      'Injects project-level AGENTS.md/CLAUDE.md context';

  @override
  String get cronUpdated => 'Job updated successfully';

  @override
  String get cronCreated => 'Job created successfully';

  @override
  String get cronSaveFailed => 'Failed to save scheduled job';

  @override
  String get cronScheduleLabel => 'Schedule';

  @override
  String get cronNextRun => 'Next run';

  @override
  String get cronLastRun => 'Last run';

  @override
  String get cronMode => 'Mode';

  @override
  String get cronModeWatchdog => 'Watchdog (No Agent)';

  @override
  String get cronWorkdirLabel => 'Workdir';

  @override
  String get cronRunNow => 'Run Now';

  @override
  String get skillsTitle => 'Skills';

  @override
  String get skillsRegisterTitle => 'Register Skill';

  @override
  String get skillsTabRegistry => 'Registry';

  @override
  String get skillsTabCategories => 'Categories';

  @override
  String get skillsEmptyTitle => 'No Skills Registered';

  @override
  String get skillsEmptyMessage => 'Skills will appear here when registered';

  @override
  String get skillsServiceUnavailable =>
      'Skill service is unavailable on this platform';

  @override
  String skillsRegistered(String name) {
    return 'Registered skill $name';
  }

  @override
  String skillsRegisterFailed(String error) {
    return 'Failed to register skill: $error';
  }

  @override
  String get skillsByCategory => 'Skills by category';

  @override
  String skillsCountInCategory(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count skills',
      one: '1 skill',
    );
    return '$_temp0';
  }

  @override
  String skillsFileCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return '$_temp0';
  }

  @override
  String skillsModified(String when) {
    return 'Modified $when';
  }

  @override
  String get skillsNameDescriptionRequired =>
      'Name and description are required';

  @override
  String skillsCreatesUnder(String directory) {
    return 'Creates SKILL.md under $directory';
  }

  @override
  String get instancesTitle => 'Instances';

  @override
  String get instancesRefresh => 'Refresh instances';

  @override
  String get instancesNotStarted => 'Not started';

  @override
  String instancesUptimeDaysHours(int days, int hours) {
    return '${days}d ${hours}h';
  }

  @override
  String get instancesStartFailed => 'Failed to start gateway';

  @override
  String get instancesStopFailed => 'Failed to stop gateway';

  @override
  String get instancesRestartFailed => 'Failed to restart gateway';

  @override
  String get instancesNoGatewayState => 'No gateway state available';

  @override
  String get instancesGatewayProcess => 'Gateway Process';

  @override
  String get instancesModelInstances => 'Model Instances';

  @override
  String instancesPort(String port) {
    return 'Port $port';
  }

  @override
  String instancesUptime(String uptime) {
    return 'Uptime: $uptime';
  }

  @override
  String get instancesRequests => 'Requests';

  @override
  String instancesUtilized(int percent) {
    return '$percent% utilized';
  }

  @override
  String get instancesHermesEnabledSnack =>
      'Hermes Agent enabled — chat will use Hermes';

  @override
  String get instancesHermesDisabledSnack => 'Switched back to default gateway';

  @override
  String instancesHermesApplyFailed(String error) {
    return 'Hermes settings saved, but the connection could not be switched: $error';
  }

  @override
  String instancesHermesSaveFailed(String error) {
    return 'Could not save the Hermes settings: $error';
  }

  @override
  String get instancesHermesTitle => 'Hermes Agent';

  @override
  String get instancesHermesActive =>
      'Active — routing chat through Hermes API server';

  @override
  String get instancesHermesInactive =>
      'Disabled — using the default Hermes gateway';

  @override
  String get instancesHermesEnable => 'Enable Hermes Agent';

  @override
  String get instancesHermesEnableSubtitle =>
      'Route chat through Hermes for tool use, file ops, web search, and code execution';

  @override
  String get instancesHermesUrl => 'Hermes API URL';

  @override
  String get instancesApiKeyOptional => 'API Key (optional)';

  @override
  String get instancesApiKeyHint => 'Leave empty for local-only use';

  @override
  String get instancesTestConnection => 'Test Connection';

  @override
  String get instancesRuntimeSection => 'Agent Runtime';

  @override
  String instancesRuntimeEndpoint(String url) {
    return 'Endpoint: $url';
  }

  @override
  String get instancesRuntimeNoRuntime =>
      'No agent runtime is selected. Enable Hermes Agent below to connect.';

  @override
  String get instancesRuntimeControlUnavailable =>
      'Starting and stopping the agent runtime from the app is not available yet. Start it on its host, then refresh.';

  @override
  String get instancesNoModels => 'No model providers found on this device.';

  @override
  String instancesModelsLoadFailed(String error) {
    return 'Could not scan model providers: $error';
  }

  @override
  String get runtimeStatusConnected => 'Connected';

  @override
  String get runtimeStatusUnreachable => 'Not reachable';

  @override
  String get runtimeStatusNotConfigured => 'Not configured';

  @override
  String get overviewTitle => 'Overview';

  @override
  String get overviewSubtitle =>
      'Agent runtime status, where the app connects, and a fast health read.';

  @override
  String get overviewVoiceTitle => 'Voice Companion';

  @override
  String get overviewVoiceUnavailable =>
      'Voice conversation service is only wired on desktop builds right now.';

  @override
  String get overviewAccessTitle => 'Runtime Access';

  @override
  String get overviewAccessDescription =>
      'Where the app connects and whether it sends an API key.';

  @override
  String get overviewRuntime => 'Runtime';

  @override
  String get overviewNoRuntime => 'No agent runtime selected';

  @override
  String get overviewRuntimeUrl => 'Runtime URL';

  @override
  String get overviewApiKey => 'API key';

  @override
  String get overviewApiKeySet => 'Set';

  @override
  String get overviewApiKeyNotSet => 'Not set';

  @override
  String get overviewCheckConnection => 'Check connection';

  @override
  String get overviewSnapshotTitle => 'Snapshot';

  @override
  String get overviewSnapshotDescription =>
      'Result of the latest health check from this screen.';

  @override
  String get overviewStatus => 'Status';

  @override
  String get overviewLastChecked => 'Last checked';

  @override
  String get overviewNotCheckedYet => 'Not checked yet';

  @override
  String get overviewModelsReported => 'Models reported';

  @override
  String get overviewLastError => 'Last error';

  @override
  String get commonBack => 'Back';

  @override
  String get commonReset => 'Reset';

  @override
  String get commonSelect => 'Select';

  @override
  String get avatarStateIdle => 'Idle';

  @override
  String get avatarStateThinking => 'Thinking';

  @override
  String get avatarStateWorking => 'Working';

  @override
  String get avatarStateHappy => 'Happy';

  @override
  String get avatarSizeSmall => 'Small';

  @override
  String get avatarSizeMedium => 'Medium';

  @override
  String get avatarSizeLarge => 'Large';

  @override
  String get avatarGlowEffect => 'Glow Effect';

  @override
  String get avatarGlowSubtitle => 'Enable pulsing glow effect around avatar';

  @override
  String get avatarStageCuriousExplorer => 'Curious Explorer';

  @override
  String get avatarStageCuriousExplorerInitial => 'Curious Explorer (Initial)';

  @override
  String get avatarStageKnowledgeSeeker => 'Knowledge Seeker';

  @override
  String get avatarStageWiseCompanion => 'Wise Companion';

  @override
  String get avatarStageEnlightenedGuide => 'Enlightened Guide';

  @override
  String get avatarSettingsTitle => 'Avatar Settings';

  @override
  String avatarInitFailed(String error) {
    return 'Failed to initialize avatar service: $error';
  }

  @override
  String get avatarSaved => 'Avatar settings saved successfully';

  @override
  String avatarSaveFailed(String error) {
    return 'Failed to save settings: $error';
  }

  @override
  String get avatarEvolutionReasonMissing =>
      'Please provide a reason for evolution';

  @override
  String avatarEvolutionApproved(String stage) {
    return 'Evolution to $stage approved! Your avatar has evolved.';
  }

  @override
  String avatarEvolutionDenied(String reason) {
    return 'Evolution request denied: $reason';
  }

  @override
  String avatarEvolutionFailed(String error) {
    return 'Failed to request evolution: $error';
  }

  @override
  String get avatarSaveSettings => 'Save Settings';

  @override
  String get avatarLivePreview => 'Live Preview';

  @override
  String avatarStageValue(String stage) {
    return 'Stage: $stage';
  }

  @override
  String get avatarConversations => 'Conversations';

  @override
  String get avatarDepthScore => 'Depth Score';

  @override
  String get avatarAgentName => 'Agent Name';

  @override
  String get avatarAgentNameHint => 'Enter agent name';

  @override
  String get avatarAgentNameRequired => 'Please enter an agent name';

  @override
  String get avatarAgentNameTooShort => 'Name must be at least 2 characters';

  @override
  String get avatarAgentNameTooLong => 'Name must be less than 50 characters';

  @override
  String get avatarAgentNameHelp =>
      'This name will be used to address your avatar in conversations.';

  @override
  String get avatarPersonalityTraits => 'Personality Traits';

  @override
  String get avatarPersonalityHelp =>
      'Adjust these sliders to customize your avatar\'s personality. Changes are reflected in the live preview above.';

  @override
  String get avatarFormalityDescription => 'How formal the avatar communicates';

  @override
  String get avatarHumorDescription => 'Frequency and intensity of humor';

  @override
  String get avatarEnthusiasmDescription => 'Energy and excitement levels';

  @override
  String get avatarEmpathyDescription => 'Emotional understanding and support';

  @override
  String get avatarAppearance => 'Appearance';

  @override
  String get avatarAppearanceHelp =>
      'Customize your avatar\'s visual style and animation.';

  @override
  String get avatarAppearanceNotAvailable =>
      'Not available yet: the color theme and animation style are not applied to the avatar.';

  @override
  String get avatarColorTheme => 'Color Theme';

  @override
  String get avatarColorPersonality => 'Personality-Derived';

  @override
  String get avatarColorOceanBlue => 'Ocean Blue';

  @override
  String get avatarColorForestGreen => 'Forest Green';

  @override
  String get avatarColorSunsetOrange => 'Sunset Orange';

  @override
  String get avatarColorRoyalPurple => 'Royal Purple';

  @override
  String get avatarColorMonochrome => 'Monochrome';

  @override
  String get avatarAnimationStyle => 'Animation Style';

  @override
  String get avatarAnimationBounce => 'Bounce';

  @override
  String get avatarAnimationPulse => 'Pulse';

  @override
  String get avatarAnimationFloat => 'Float';

  @override
  String get avatarAnimationShake => 'Shake';

  @override
  String get avatarAnimationNone => 'None (Static)';

  @override
  String get avatarSize => 'Avatar Size';

  @override
  String get avatarAdvancedTitle => 'Advanced Visual Customization';

  @override
  String get avatarAdvancedHelp =>
      'Fine-tune your avatar\'s color, type, and effects in the dedicated customization screen.';

  @override
  String get avatarOpenAdvanced => 'Open Advanced Customization';

  @override
  String get avatarAchievements => 'Achievements';

  @override
  String get avatarAchievementsHelp =>
      'View your unlocked achievements and track your progress.';

  @override
  String get avatarViewAchievements => 'View Achievements';

  @override
  String get avatarEvolution => 'Evolution';

  @override
  String get avatarEvolutionHelp =>
      'Evolve your avatar to unlock new personality capabilities.';

  @override
  String get avatarCurrentStage => 'Current Stage:';

  @override
  String get avatarEvolveTo => 'Evolve to Stage';

  @override
  String get avatarEvolutionReason => 'Reason for Evolution';

  @override
  String get avatarEvolutionReasonHint =>
      'Explain why you want to evolve your avatar...';

  @override
  String get avatarRequesting => 'Requesting...';

  @override
  String get avatarRequestEvolution => 'Request Evolution';

  @override
  String get avatarReadyToEvolve => 'Ready to Evolve!';

  @override
  String get avatarEvolutionRequirements => 'Evolution Requirements';

  @override
  String get avatarDeepConversations => 'Deep Conversations';

  @override
  String get avatarAverageNovelty => 'Average Novelty';

  @override
  String avatarRequirementPercent(int current, int required) {
    return '$current% / $required%';
  }

  @override
  String get avatarCustomizationTitle => 'Avatar Customization';

  @override
  String get avatarCustomizationSaved =>
      'Avatar customization saved successfully';

  @override
  String get avatarResetTitle => 'Reset to Defaults';

  @override
  String get avatarResetConfirm =>
      'Are you sure you want to reset all avatar settings to defaults?';

  @override
  String get avatarResetDone => 'Avatar settings reset to defaults';

  @override
  String get avatarResetTooltip => 'Reset to defaults';

  @override
  String get avatarSaveCustomization => 'Save Customization';

  @override
  String get avatarPreview => 'Avatar Preview';

  @override
  String get avatarType => 'Avatar Type';

  @override
  String get avatarTypeEmoji => 'Emoji';

  @override
  String get avatarColor => 'Avatar Color';

  @override
  String get avatarCustomColorSelected => 'Custom color selected';

  @override
  String get avatarUsingPersonalityColors => 'Using personality-derived colors';

  @override
  String get avatarPickColor => 'Pick Color';

  @override
  String get avatarUsePersonalityColors => 'Use personality colors';

  @override
  String get avatarPickColorTitle => 'Pick Avatar Color';

  @override
  String get achievementsTitle => 'Achievements';

  @override
  String achievementsLoadFailed(String error) {
    return 'Failed to load achievements: $error';
  }

  @override
  String get achievementsUnlockedSection => 'Unlocked';

  @override
  String get achievementsLockedSection => 'Locked';

  @override
  String get achievementsNoneUnlocked =>
      'No achievements unlocked yet. Start conversing!';

  @override
  String get achievementsProgress => 'Achievement Progress';

  @override
  String achievementsUnlockedCount(int unlocked, int total) {
    return '$unlocked of $total unlocked';
  }

  @override
  String achievementsPercent(int percent) {
    return '$percent%';
  }

  @override
  String achievementsUnlockedWhen(String when) {
    return 'Unlocked $when';
  }

  @override
  String get achievementsToday => 'today';

  @override
  String get achievementsYesterday => 'yesterday';

  @override
  String get achievementFirstChat => 'First Conversation';

  @override
  String get achievementFirstChatDescription =>
      'Complete your first conversation with the avatar';

  @override
  String get achievementGettingToKnow => 'Getting to Know You';

  @override
  String get achievementDeepThinker => 'Deep Thinker';

  @override
  String get achievementConversationalMaster => 'Conversational Master';

  @override
  String achievementDeepConversationsDescription(int count) {
    return 'Have $count deep conversations';
  }

  @override
  String get achievementNoveltySeeker => 'Novelty Seeker';

  @override
  String get achievementNoveltySeekerDescription =>
      'Maintain high novelty in conversations (60%+)';

  @override
  String achievementEvolveDescription(String stage) {
    return 'Evolve your avatar to the $stage stage';
  }

  @override
  String get configPageGeneral => 'General';

  @override
  String get configPageGeneralSubtitle => 'App preferences';

  @override
  String get configPageAppearance => 'Appearance';

  @override
  String get configPageAppearanceSubtitle => 'Theme and look';

  @override
  String get configPageConnection => 'Connection';

  @override
  String get configPageConnectionSubtitle => 'Daemon, mesh, and account';

  @override
  String get configPageLlm => 'LLM providers';

  @override
  String get configPageLlmSubtitle => 'Model provider settings';

  @override
  String get configPageVision => 'Vision';

  @override
  String get configPageVisionSubtitle => 'Screen and vision tools';

  @override
  String get configPageAvatar => 'Avatar';

  @override
  String get configPageAvatarSubtitle => 'Companion appearance';

  @override
  String get configPageAchievements => 'Achievements';

  @override
  String get configPageAchievementsSubtitle => 'Avatar milestones';

  @override
  String get configPageDesktop => 'Desktop';

  @override
  String get configPageDesktopSubtitle => 'Local desktop tools';

  @override
  String get configPageAbout => 'About';

  @override
  String get configPagePlans => 'Plans';

  @override
  String get configPagePlansSubtitle => 'Subscription options';

  @override
  String get configPageBrain => 'Brain insights';

  @override
  String get configPageBrainSubtitle => 'Local brain activity';

  @override
  String get configPageRoadmap => 'Roadmap';

  @override
  String get configPageRoadmapSubtitle => 'What is in progress';

  @override
  String get configTitle => 'Runtime Settings';

  @override
  String get configBackToChannel => 'Back to runtime channel';

  @override
  String get configTabRuntime => 'Runtime';

  @override
  String get configTabApp => 'App';

  @override
  String get configTabStorage => 'Storage';

  @override
  String get configTabSystem => 'System';

  @override
  String configLoadFailed(String error) {
    return 'Failed to load config: $error';
  }

  @override
  String get configSaved => 'Configuration saved';

  @override
  String configSaveFailed(String error) {
    return 'Failed to save configuration: $error';
  }

  @override
  String get configResetTitle => 'Reset to Defaults';

  @override
  String get configResetBody =>
      'This resets runtime preferences (theme, language, timeouts, proxy, developer flags) to their defaults.\n\nGateway URLs, API keys, and avatar settings are not affected.';

  @override
  String get configResetDone => 'Configuration reset to defaults';

  @override
  String configResetFailed(String error) {
    return 'Failed to reset configuration: $error';
  }

  @override
  String configExported(String filename) {
    return 'Settings exported to $filename';
  }

  @override
  String configExportFailed(String error) {
    return 'Export failed: $error';
  }

  @override
  String get configImported => 'Settings imported successfully';

  @override
  String configImportFailed(String error) {
    return 'Import failed: $error';
  }

  @override
  String get configRuntimeNone => 'None';

  @override
  String get configActiveRuntime => 'Active Agent Runtime';

  @override
  String configSecureChannelRuntime(String runtime) {
    return 'Secure channel runtime: $runtime';
  }

  @override
  String get configNoRuntime => 'No runtime selected - choose one below';

  @override
  String get configAgentRuntime => 'Agent Runtime';

  @override
  String get configAgentRuntimeHelper =>
      'Select the runtime used by the secure channel';

  @override
  String configRuntimeSet(String runtime) {
    return 'Active runtime set to $runtime';
  }

  @override
  String get configRuntimeCleared => 'Runtime cleared';

  @override
  String get configSupportProviders => 'Support Model Providers';

  @override
  String get configSupportProvidersSubtitle =>
      'Optional helpers for memory, summaries, OCR cleanup, and background tasks';

  @override
  String get configSupportProvidersNote =>
      'Support providers cannot complete setup or receive desktop-control authority unless wrapped by an agent runtime.';

  @override
  String get configWindow => 'Window';

  @override
  String get configCloseToTray => 'Keep running in the tray when closed';

  @override
  String get configCloseToTraySubtitle =>
      'When off, closing the window quits the app.';

  @override
  String get configNotAvailableYetNote =>
      'Not available yet: language, notifications, proxy, request timeouts, security, history and developer settings. The app does not offer these controls until it can apply them.';

  @override
  String get configAppearance => 'Appearance';

  @override
  String get configTheme => 'Theme';

  @override
  String get configCacheManagement => 'Cache Management';

  @override
  String get configClearCacheNow => 'Clear Cache Now';

  @override
  String get configApplication => 'Application';

  @override
  String get configVersion => 'Version';

  @override
  String configVersionValue(String version, String build) {
    return '$version (build $build)';
  }

  @override
  String get configPlatform => 'Platform';

  @override
  String get configDartVersion => 'Dart Version';

  @override
  String get configSettingsPages => 'Settings pages';

  @override
  String get configPaths => 'Paths';

  @override
  String get configAppPath => 'App Path';

  @override
  String get configConfigPath => 'Config Path';

  @override
  String get configDataPath => 'Data Path';

  @override
  String get configWorkingDirectory => 'Working Directory';

  @override
  String get configSoftwareUpdates => 'Software Updates';

  @override
  String get configCheckingUpdates => 'Checking for updates...';

  @override
  String get configDownloadingUpdate => 'Downloading update...';

  @override
  String get configInstallingUpdate => 'Installing update...';

  @override
  String configUpdateAvailable(String version) {
    return 'Update Available: $version';
  }

  @override
  String configCurrentVersion(String version) {
    return 'Current version: $version';
  }

  @override
  String get configDownloadUpdate => 'Download Update';

  @override
  String get configViewChangelog => 'View Changelog';

  @override
  String get configUpdateReady => 'Update Ready to Install';

  @override
  String get configInstallRestart => 'Install & Restart';

  @override
  String get configUpToDate => 'Up to date';

  @override
  String get configCheckNow => 'Check Now';

  @override
  String get configExport => 'Export';

  @override
  String get configImport => 'Import';

  @override
  String get configClearCacheTitle => 'Clear Cache';

  @override
  String get configCacheUnit => 'MB';

  @override
  String configClearCacheConfirmMeasured(String size) {
    return 'Delete generated speech audio and cached images? ($size on disk)';
  }

  @override
  String configCacheClearedFreed(String size) {
    return 'Cache cleared ($size freed)';
  }

  @override
  String configCacheClearFailed(String error) {
    return 'Could not clear the cache: $error';
  }

  @override
  String get configLocalAgentData => 'Local agent data';

  @override
  String get configLocalAgentDataSubtitle =>
      'Export or permanently delete on-device agent data (conversations, memories, logs). The export is a plain, unencrypted JSON file: keep it private, or use the encrypted Agent backup above. Local wipe finishes in seconds; cloud account deletion is separate.';

  @override
  String get configExportLocalAgentData =>
      'Export all local data (unencrypted JSON)';

  @override
  String get configDeleteLocalAgentData => 'Delete all local data';

  @override
  String get configDeleteLocalAgentDataTitle => 'Delete all local agent data?';

  @override
  String get configDeleteLocalAgentDataConfirm =>
      'This permanently deletes on-device agent data: the local database, the encrypted conversation store, the avatar Markdown files in the agent skill folder and the app\'s temporary captures. Your agent runtime keeps its own copy of the chat; this app will not import messages from before the wipe again, but it cannot delete them from the runtime. Cloud account data is not removed. This cannot be undone.';

  @override
  String get configDeleteLocalAgentDataAction => 'Delete permanently';

  @override
  String configLocalAgentDataExported(String filename) {
    return 'Local agent data exported to $filename';
  }

  @override
  String configLocalAgentDataExportFailed(String error) {
    return 'Local data export failed: $error';
  }

  @override
  String configLocalAgentDataDeleted(int durationMs) {
    return 'Local agent data deleted and verified empty ($durationMs ms)';
  }

  @override
  String configLocalAgentDataDeleteFailed(String error) {
    return 'Local data deletion failed: $error';
  }

  @override
  String get configLocalAgentDataDeleteIncomplete =>
      'Deletion finished but verification found remaining rows. Check Storage diagnostics.';

  @override
  String get configAgentBackup => 'Agent backup';

  @override
  String get configAgentBackupSubtitle =>
      'Saves the agent\'s own state to one encrypted file so it can be recovered after a reinstall or machine change: conversations, memories, personality and identity, the action log, and Hermes reconnect settings (URL only). The file is encrypted with a passphrase you choose; if you lose the passphrase, the backup cannot be restored. It never includes API keys, tokens or passwords, and it does not include business data or documents.';

  @override
  String get configAgentBackupPassphraseTitle =>
      'Protect this backup with a passphrase';

  @override
  String get configAgentBackupPassphraseIntro =>
      'The backup file is encrypted with a key made from your passphrase. The passphrase is not saved anywhere and is not written in the file.';

  @override
  String get configAgentBackupPassphraseWarning =>
      'If you lose this passphrase, this backup cannot be restored. It cannot be recovered or reset, by you or by anyone else.';

  @override
  String get configAgentBackupPassphraseLabel => 'Passphrase';

  @override
  String get configAgentBackupPassphraseConfirmLabel => 'Confirm passphrase';

  @override
  String configAgentBackupPassphraseTooShort(int min) {
    return 'Use at least $min characters.';
  }

  @override
  String get configAgentBackupPassphraseMismatch =>
      'The two passphrases do not match.';

  @override
  String get configAgentBackupPassphraseShow => 'Show passphrase';

  @override
  String get configAgentBackupPassphraseHide => 'Hide passphrase';

  @override
  String get configAgentBackupCreateAction => 'Create encrypted backup';

  @override
  String get configAgentBackupRestorePassphraseTitle =>
      'Enter the backup passphrase';

  @override
  String get configAgentBackupRestorePassphraseHelp =>
      'Enter the passphrase you chose when you made this backup. If it is lost, the backup cannot be restored.';

  @override
  String get configAgentBackupUnlockAction => 'Unlock';

  @override
  String get configAgentBackupWrongPassphrase =>
      'Wrong passphrase, or the backup file was changed or damaged. Nothing was restored.';

  @override
  String get configAgentBackupWorking => 'Working... this takes a few seconds.';

  @override
  String get configAgentBackupLegacyTitle => 'This backup is not encrypted';

  @override
  String get configAgentBackupLegacyWarning =>
      'This file was made by an older version of the app and is not encrypted: anyone who gets a copy can read your conversations and memories. You can still restore it so you do not lose your data. Afterwards, create a new encrypted backup and delete this file. New backups are always encrypted.';

  @override
  String get configAgentBackupLegacyAction => 'Restore anyway';

  @override
  String get configAgentBackupNow => 'Back up agent';

  @override
  String get configAgentBackupRestore => 'Restore agent from file';

  @override
  String get configAgentBackupNever => 'No agent backup yet.';

  @override
  String configAgentBackupLastOk(String time) {
    return 'Last successful agent backup: $time';
  }

  @override
  String configAgentBackupLastFailed(String error) {
    return 'Last attempt failed: $error';
  }

  @override
  String configAgentBackupSaved(String filename) {
    return 'Encrypted agent backup saved to $filename';
  }

  @override
  String configAgentBackupFailed(String error) {
    return 'Agent backup failed: $error';
  }

  @override
  String get configAgentBackupRestoreTitle => 'Restore agent from backup?';

  @override
  String configAgentBackupRestoreConfirm(String date, int rows) {
    return 'This backup was made on $date and holds $rows records. Restoring replaces this device\'s conversations, memories, personality and agent settings with the backup. Secrets are not part of a backup and are not changed. This cannot be undone.';
  }

  @override
  String get configAgentBackupNoAuditHistory =>
      'This backup was made before the action log was included, so it carries no action history. The action log on this device is left as it is.';

  @override
  String get configAgentBackupRestoreAction => 'Restore';

  @override
  String get configAgentBackupRestored =>
      'Agent restored and reloaded. Your conversations, personality, theme and agent connection now show the backup.';

  @override
  String get configAgentBackupRestoredRestart =>
      'Agent restored. Restart the app to apply it everywhere.';

  @override
  String configAgentBackupRestoredPartial(String parts) {
    return 'Agent restored, but these parts could not be reloaded and still show the previous state: $parts. Restart the app to apply them.';
  }

  @override
  String get configAgentBackupChatNotSaved =>
      'Until you restart, new chat messages are not saved.';

  @override
  String get configAgentBackupPartChat => 'conversations';

  @override
  String get configAgentBackupPartPersonality => 'personality';

  @override
  String get configAgentBackupPartTheme => 'theme';

  @override
  String get configAgentBackupPartRuntime => 'agent connection';

  @override
  String configAgentBackupRestoreFailed(String error) {
    return 'Agent restore failed: $error';
  }

  @override
  String get configUpdateMajor =>
      'Major version - may include breaking changes';

  @override
  String get configUpdateMinor =>
      'Minor version - new features and improvements';

  @override
  String get configUpdatePatch =>
      'Patch version - bug fixes and security updates';

  @override
  String configWhatsNew(String version) {
    return 'What\'s New in $version';
  }

  @override
  String get configNoChangelog => 'No changelog available';

  @override
  String get configChangelogLoadImage => 'Load image';

  @override
  String get filesTitle => 'File Operations';

  @override
  String filesLoadFailed(String error) {
    return 'Failed to load directory: $error';
  }

  @override
  String get filesNewDirectory => 'New Directory';

  @override
  String get filesDirectoryName => 'Directory Name';

  @override
  String get filesDirectoryNameRequired => 'Please enter a directory name';

  @override
  String filesCreateDirectoryFailed(String error) {
    return 'Failed to create directory: $error';
  }

  @override
  String get filesNewFile => 'New File';

  @override
  String get filesFileName => 'File Name';

  @override
  String get filesFileNameRequired => 'Please enter a file name';

  @override
  String filesCreateFileFailed(String error) {
    return 'Failed to create file: $error';
  }

  @override
  String get filesConfirmDelete => 'Confirm Delete';

  @override
  String filesDeleteConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Are you sure you want to delete $count items?',
      one: 'Are you sure you want to delete 1 item?',
    );
    return '$_temp0';
  }

  @override
  String filesDeleteFailed(String error) {
    return 'Failed to delete items: $error';
  }

  @override
  String filesCopied(String name) {
    return 'Copied: $name';
  }

  @override
  String filesCut(String name) {
    return 'Cut: $name';
  }

  @override
  String get filesPasted => 'Pasted successfully';

  @override
  String get filesPasteIntoItself => 'A folder cannot be pasted inside itself.';

  @override
  String get filesAlreadyInFolder => 'The item is already in this folder.';

  @override
  String filesPastedAs(String name) {
    return 'Pasted as $name';
  }

  @override
  String get filesMoved => 'Moved successfully';

  @override
  String filesPasteFailed(String error) {
    return 'Failed to paste: $error';
  }

  @override
  String get filesRename => 'Rename';

  @override
  String get filesNewName => 'New Name';

  @override
  String get filesNameRequired => 'Please enter a name';

  @override
  String filesRenameFailed(String error) {
    return 'Failed to rename: $error';
  }

  @override
  String get filesOk => 'OK';

  @override
  String filesSizeBytes(String size) {
    return '$size B';
  }

  @override
  String filesSizeKb(String size) {
    return '$size KB';
  }

  @override
  String filesSizeMb(String size) {
    return '$size MB';
  }

  @override
  String get filesDirectory => 'Directory';

  @override
  String get filesFile => 'File';

  @override
  String get filesSize => 'Size';

  @override
  String get filesModified => 'Modified';

  @override
  String get filesPath => 'Path';

  @override
  String get filesPaste => 'Paste';

  @override
  String get filesGoHome => 'Go Home';

  @override
  String filesSelected(int count) {
    return '$count selected';
  }

  @override
  String get filesCopy => 'Copy';

  @override
  String get filesMove => 'Move';

  @override
  String get filesEmpty => 'This folder is empty';

  @override
  String get filesDetails => 'Details';

  @override
  String get debugTitle => 'Debug';

  @override
  String debugLoadFailed(String error) {
    return 'Failed to load debug data: $error';
  }

  @override
  String get debugConnectedToGateway => 'Connected to Gateway';

  @override
  String get debugNoModel => 'no model';

  @override
  String get debugUnknown => 'unknown';

  @override
  String get debugConnectionDebugger => 'Connection Debugger';

  @override
  String get debugConnectionDebuggerSubtitle =>
      'Test Hermes gateway connectivity';

  @override
  String get debugTesting => 'Testing...';

  @override
  String get debugRunConnectionTest => 'Run Connection Test';

  @override
  String get debugNoTestsYet =>
      'No tests run yet. Click \"Run Connection Test\" to check Hermes gateway health.';

  @override
  String get debugApiInspector => 'API Inspector';

  @override
  String get debugApiInspectorSubtitle => 'Send requests to any endpoint';

  @override
  String get debugMethod => 'Method';

  @override
  String get debugUrl => 'URL';

  @override
  String get debugBodyJson => 'Body (JSON)';

  @override
  String get debugSending => 'Sending...';

  @override
  String get debugSendRequest => 'Send Request';

  @override
  String get debugNoRequestsYet => 'No requests sent yet.';

  @override
  String get debugUrlRequired => 'Error: URL is required';

  @override
  String debugSendingMethod(String method) {
    return 'Sending $method request...';
  }

  @override
  String get debugServiceStatus => 'Service Status';

  @override
  String get debugServiceStatusSubtitle => 'Health checks and diagnostics';

  @override
  String get debugConnectionManager => 'Connection Manager';

  @override
  String get debugHermesGateway => 'Hermes Gateway';

  @override
  String get debugActive => 'Active';

  @override
  String get debugUnreachable => 'Unreachable';

  @override
  String get debugActiveModel => 'Active Model';

  @override
  String get debugNoneSelected => 'None selected';

  @override
  String debugModelsAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count models available',
      one: '1 model available',
    );
    return '$_temp0';
  }

  @override
  String debugLastError(String error) {
    return 'Last error: $error';
  }

  @override
  String get debugAuto => 'auto';

  @override
  String get debugSettings => 'Debug Settings';

  @override
  String get debugExportLogs => 'Export Logs';

  @override
  String get debugExportLogsDescription =>
      'Export application logs and diagnostics for troubleshooting';

  @override
  String wizardStepOf(int current, int total) {
    return 'Step $current of $total';
  }

  @override
  String get wizardSetUpLater => 'Set up later';

  @override
  String get wizardComplete => 'Complete';

  @override
  String get wizardLoading => 'Loading...';

  @override
  String get wizardNext => 'Next';

  @override
  String get wizardCompletionFailed =>
      'Setup could not be completed right now. Please try again.';

  @override
  String get welcomeStepSubtitle => 'Your privacy-first local AI companion';

  @override
  String get welcomeFeatureChat => 'Chat';

  @override
  String get welcomeFeatureChatDescription => 'Streaming AI responses';

  @override
  String get welcomeFeatureRuntimes => 'Agent Runtimes';

  @override
  String get welcomeFeatureRuntimesDescription =>
      'Hermes Agent on this device or over Tailscale';

  @override
  String get welcomeFeatureDesktopDescription => 'GUI automation';

  @override
  String get welcomeFeatureVisionDescription => 'Screen understanding';

  @override
  String get welcomeStepInfo =>
      'We\'ll set up your local AI in about 2 minutes. Processing happens on the machine that runs your agent runtime: this computer, or another machine you choose.';

  @override
  String get locationTitle => 'Where is Hermes running?';

  @override
  String get locationSubtitle =>
      'Hermes can run on this computer or on another machine you reach over Tailscale — including a VPS.';

  @override
  String get locationThisDevice => 'This device';

  @override
  String get locationThisDeviceDescription =>
      'Hermes is installed and running locally';

  @override
  String get locationTailscale => 'Tailscale device or VPS';

  @override
  String get locationTailscaleDescription =>
      'Hermes on a home server, VPS, or other machine on your tailnet';

  @override
  String get tailscaleDiscovering => 'Discovering Tailscale devices...';

  @override
  String get tailscaleScanning => 'Scanning your tailnet';

  @override
  String get tailscaleNoDevices => 'No Tailscale Devices Found';

  @override
  String get tailscaleNoDevicesHelp =>
      'Make sure Tailscale is installed and logged in.';

  @override
  String get tailscaleChooseOtherMethod => 'Choose different connection method';

  @override
  String get tailscaleSelectServer => 'Select your Hermes server';

  @override
  String tailscaleSelectServerHelp(String port) {
    return 'Pick the VPS or machine running Hermes on your tailnet (port $port)';
  }

  @override
  String get tailscaleNoIp => 'No IP';

  @override
  String get tailscaleOnline => 'Online';

  @override
  String get urlRemoteSubtitle =>
      'Confirm the Tailscale URL, then paste the API key from your server.';

  @override
  String get urlLooking => 'Looking for Hermes on this device...';

  @override
  String get urlDetected =>
      'Hermes is running on this device. We auto-detected the connection details below.';

  @override
  String urlEnterLocal(String port) {
    return 'Enter the Hermes Agent URL for this device. The default port is $port.';
  }

  @override
  String get urlConnectRemote => 'Connect to remote Hermes';

  @override
  String get urlConnectLocal => 'Connect to Hermes Agent';

  @override
  String get urlLabel => 'Hermes Agent URL';

  @override
  String get urlAutoDetectingKey => 'Auto-detecting API key...';

  @override
  String get urlApiKeyRequired => 'Hermes API Key (required)';

  @override
  String get urlApiKey => 'Hermes API Key';

  @override
  String get urlApiKeyRemoteHint => 'From API_SERVER_KEY on the remote server';

  @override
  String get urlApiKeyLocalHint => 'Auto-discovered from Hermes config';

  @override
  String get urlAutoDiscovered => 'Auto-discovered from Hermes configuration';

  @override
  String get urlSaveContinue => 'Save and Continue';

  @override
  String get urlCommandCopied => 'Command copied — run it on your VPS';

  @override
  String get urlRemoteHelp =>
      'On your VPS, run this command and paste the output into the API key field above.';

  @override
  String get urlCopyCommand => 'Copy command';

  @override
  String get connTesting => 'Testing connection...';

  @override
  String get connDns => 'DNS resolution';

  @override
  String get connTcp => 'TCP connection';

  @override
  String get connNotTestedYet => 'Connection not tested yet';

  @override
  String get connTestAction => 'Test connection';

  @override
  String get connRuntimeApi => 'Runtime API';

  @override
  String get connUnknown => 'Unknown';

  @override
  String get connFailed => 'Connection Failed';

  @override
  String get connRetry => 'Retry Test';

  @override
  String get connCheckSettings => 'Check connection settings';

  @override
  String connConnectingTo(String url) {
    return 'Connecting to: $url';
  }

  @override
  String get connSuccess => 'Connection Successful!';

  @override
  String get connConnectedTo => 'Connected to:';

  @override
  String get completionAllSet => 'Almost done';

  @override
  String get completionConfigured =>
      'Review your setup, then select Complete to save it.';

  @override
  String get completionSaving => 'Saving configuration...';

  @override
  String get completionConfiguration => 'Configuration:';

  @override
  String get completionRuntime => 'Runtime';

  @override
  String get completionLocation => 'Location';

  @override
  String get completionLocal => 'Local';

  @override
  String get completionRemote => 'Remote';

  @override
  String get completionReady => 'Next: start chatting';

  @override
  String get completionDone => 'After you select Complete, the chat opens.';

  @override
  String get installStatusInstalled => 'Installed';

  @override
  String get installStatusSkipped => 'Skipped';

  @override
  String get installStatusFailed => 'Failed';

  @override
  String get providerCustom => 'Custom';

  @override
  String get botInstallComplete =>
      'Install complete. All steps succeeded or were skipped.';

  @override
  String botInstallFailed(String steps) {
    return 'Install failed: $steps';
  }

  @override
  String get eventsTitle => 'Event Stream';

  @override
  String get eventsRunFinished => 'Run finished';

  @override
  String get eventsNoRuntime => 'No agent runtime connected';

  @override
  String get eventsConnectHelp =>
      'Connect to a Hermes runtime to see live events.';

  @override
  String get eventsResume => 'Resume';

  @override
  String get eventsPause => 'Pause';

  @override
  String get eventsWaiting => 'Waiting for agent events…';

  @override
  String get guiTitle => 'GUI Automation';

  @override
  String get guiActionsUnavailable =>
      'GUI control is off for this runtime. The runtime plugin does that work, and this runtime has none.';

  @override
  String guiLocalRuntime(String product) {
    return 'The Hermes computer-use tool is blocked. Desktop control goes through the $product plugin, and you approve every action in this app. Those controls are not available yet. This app does not capture the screen or send it anywhere.';
  }

  @override
  String get guiHarnessConsent =>
      'Allow the runtime plugin to use its other screenshot tools';

  @override
  String get guiHarnessAllowed =>
      'Allowed for the other screenshot tools only. The Hermes computer-use tool stays blocked. This app does not capture the screen.';

  @override
  String get guiAuditUnavailable =>
      'GUI control stays off because the audit log could not be written.';

  @override
  String get guiStateUnavailable =>
      'Screen control stays off. This app cannot reach the Hermes folder where the plugin reads this setting.';

  @override
  String get guiStateWriteFailed =>
      'The setting could not be saved, so screen control stays as it was.';

  @override
  String get adminUsersTitle => 'User Management';

  @override
  String get adminUsersSubtitle =>
      'View and manage user accounts, subscriptions, and permissions';

  @override
  String get adminUsersSearchHint => 'Search by email, username, or user ID...';

  @override
  String get adminUsersTierFilter => 'Subscription Tier';

  @override
  String get adminUsersAllTiers => 'All Tiers';

  @override
  String get adminUsersStatusFilter => 'Account Status';

  @override
  String get adminUsersAllStatuses => 'All Statuses';

  @override
  String get adminStatusActive => 'Active';

  @override
  String get adminStatusSuspended => 'Suspended';

  @override
  String get adminStatusDeleted => 'Deleted';

  @override
  String get adminUsersSortBy => 'Sort By';

  @override
  String get adminUsersSortRegistration => 'Registration Date';

  @override
  String get adminUsersLastLogin => 'Last Login';

  @override
  String get adminEmail => 'Email';

  @override
  String get adminUsersAscending => 'Ascending';

  @override
  String get adminUsersDescending => 'Descending';

  @override
  String get adminUsersNoPermissionView =>
      'You do not have permission to view users';

  @override
  String adminUsersLoadFailed(String error) {
    return 'Failed to load users: $error';
  }

  @override
  String get adminUsersNone => 'No users found';

  @override
  String get adminUsername => 'Username';

  @override
  String get adminSubscription => 'Subscription';

  @override
  String get adminRegistered => 'Registered';

  @override
  String get adminNotAvailable => 'N/A';

  @override
  String get adminViewDetails => 'View Details';

  @override
  String get adminSuspend => 'Suspend';

  @override
  String get adminReactivate => 'Reactivate';

  @override
  String adminUsersShowing(int from, int to, int total) {
    return 'Showing $from-$to of $total users';
  }

  @override
  String adminPageOf(int page, int total) {
    return 'Page $page of $total';
  }

  @override
  String adminUserDetailsLoadFailed(String error) {
    return 'Failed to load user details: $error';
  }

  @override
  String get adminUserDetails => 'User Details';

  @override
  String get adminNoUserDetails => 'No user details available';

  @override
  String get adminProfileInfo => 'Profile Information';

  @override
  String get adminUserId => 'User ID';

  @override
  String get adminSubscriptionInfo => 'Subscription Information';

  @override
  String get adminTier => 'Tier';

  @override
  String get adminPeriodStart => 'Current Period Start';

  @override
  String get adminPeriodEnd => 'Current Period End';

  @override
  String get adminCancellation => 'Cancellation';

  @override
  String get adminCancelAtPeriodEnd => 'Scheduled at period end';

  @override
  String get adminRecentPayments => 'Recent Payment History';

  @override
  String get adminActiveSessions => 'Active Sessions';

  @override
  String get adminRecentActivity => 'Recent Activity';

  @override
  String get adminDate => 'Date';

  @override
  String get adminAmount => 'Amount';

  @override
  String get adminMethod => 'Method';

  @override
  String get adminIpAddress => 'IP Address';

  @override
  String get adminUserAgent => 'User Agent';

  @override
  String get adminLastActive => 'Last Active';

  @override
  String get adminUnknownAction => 'Unknown action';

  @override
  String get adminInvalidDate => 'Invalid date';

  @override
  String get adminNoPermissionEdit =>
      'You do not have permission to edit users';

  @override
  String get adminSubscriptionUpdated =>
      'User subscription updated successfully';

  @override
  String adminUpdateFailed(String error) {
    return 'Failed to update user: $error';
  }

  @override
  String get adminEditSubscriptionTitle => 'Edit User Subscription';

  @override
  String adminUserLabel(String email) {
    return 'User: $email';
  }

  @override
  String get adminSuspendReasonMissing =>
      'Please provide a reason for suspension';

  @override
  String get adminNoPermissionSuspend =>
      'You do not have permission to suspend users';

  @override
  String get adminSuspended => 'User suspended successfully';

  @override
  String adminSuspendFailed(String error) {
    return 'Failed to suspend user: $error';
  }

  @override
  String get adminSuspendTitle => 'Suspend User Account';

  @override
  String get adminSuspendWarning =>
      'This will suspend the user account and prevent them from accessing the application.';

  @override
  String get adminSuspendReason => 'Reason for suspension *';

  @override
  String get adminSuspendReasonHint =>
      'Enter the reason for suspending this account';

  @override
  String get adminNoPermissionReactivate =>
      'You do not have permission to reactivate users';

  @override
  String get adminReactivated => 'User reactivated successfully';

  @override
  String adminReactivateFailed(String error) {
    return 'Failed to reactivate user: $error';
  }

  @override
  String get adminReactivateTitle => 'Reactivate User Account';

  @override
  String get adminReactivateInfo =>
      'This will reactivate the user account and restore their access to the application.';

  @override
  String get adminDashboardTitle => 'Dashboard';

  @override
  String get adminRefreshMetrics => 'Refresh metrics';

  @override
  String get adminTotalUsers => 'Total Users';

  @override
  String adminNewThisMonth(String count) {
    return '$count new this month';
  }

  @override
  String get adminActiveUsers => 'Active Users';

  @override
  String adminPercentOfTotal(String percent) {
    return '$percent% of total';
  }

  @override
  String get adminMrr => 'Monthly Recurring Revenue';

  @override
  String adminFromSubscribers(String count) {
    return 'From $count subscribers';
  }

  @override
  String get adminCurrentMonthRevenue => 'Current Month Revenue';

  @override
  String adminTransactionsCount(String count) {
    return '$count transactions';
  }

  @override
  String get adminSubscriptionDistribution => 'Subscription Distribution';

  @override
  String adminConversionRate(String rate) {
    return 'Conversion Rate: $rate%';
  }

  @override
  String get adminTierFree => 'Free';

  @override
  String get adminTierPremium => 'Premium';

  @override
  String get adminTierEnterprise => 'Enterprise';

  @override
  String adminCountPercent(int count, String percent) {
    return '$count ($percent%)';
  }

  @override
  String get adminNoRecentTransactions => 'No recent transactions';

  @override
  String get adminRecentTransactions => 'Recent Transactions';

  @override
  String adminToday(String time) {
    return 'Today $time';
  }

  @override
  String get adminYesterday => 'Yesterday';

  @override
  String adminDaysAgo(int days) {
    return '$days days ago';
  }

  @override
  String auditLoadDetailsFailed(String error) {
    return 'Failed to load log details: $error';
  }

  @override
  String get auditExported => 'Audit logs exported successfully';

  @override
  String auditExportFailed(String error) {
    return 'Failed to export logs: $error';
  }

  @override
  String get auditTitle => 'Audit Logs';

  @override
  String get auditFilters => 'Filters';

  @override
  String get auditExportCsv => 'Export CSV';

  @override
  String auditFilterAdmin(String value) {
    return 'Admin: $value';
  }

  @override
  String auditFilterAction(String value) {
    return 'Action: $value';
  }

  @override
  String auditFilterResource(String value) {
    return 'Resource: $value';
  }

  @override
  String auditFilterAffectedUser(String value) {
    return 'Affected User: $value';
  }

  @override
  String auditFilterFrom(String date) {
    return 'From: $date';
  }

  @override
  String auditFilterTo(String date) {
    return 'To: $date';
  }

  @override
  String auditFilterSeverity(String value) {
    return 'Severity: $value';
  }

  @override
  String get auditTimestamp => 'Timestamp';

  @override
  String get auditAction => 'Action';

  @override
  String get auditResource => 'Resource';

  @override
  String get auditAdmin => 'Admin';

  @override
  String get auditAffectedUser => 'Affected User';

  @override
  String get auditSeverity => 'Severity';

  @override
  String auditShowing(int from, int to, int total) {
    return 'Showing $from-$to of $total logs';
  }

  @override
  String auditError(String error) {
    return 'Error: $error';
  }

  @override
  String get auditNone => 'No audit logs found';

  @override
  String get auditClearFilters => 'Clear filters';

  @override
  String get auditFilterTitle => 'Filter Audit Logs';

  @override
  String get auditAdminUserId => 'Admin User ID';

  @override
  String get auditAdminUserIdHint => 'Filter by admin user ID';

  @override
  String get auditActionHint => 'e.g., user_suspended, refund_processed';

  @override
  String get auditResourceType => 'Resource Type';

  @override
  String get auditResourceTypeHint => 'e.g., user, subscription, transaction';

  @override
  String get auditAffectedUserId => 'Affected User ID';

  @override
  String get auditAffectedUserIdHint => 'Filter by affected user ID';

  @override
  String get auditDateRange => 'Date Range';

  @override
  String get auditStartDate => 'Start Date';

  @override
  String get auditEndDate => 'End Date';

  @override
  String get auditAllSeverities => 'All severities';

  @override
  String get auditClearAll => 'Clear All';

  @override
  String get auditDetailsTitle => 'Audit Log Details';

  @override
  String get auditLogId => 'Log ID';

  @override
  String get auditResourceId => 'Resource ID';

  @override
  String get auditAdminUser => 'Admin User';

  @override
  String get auditRole => 'Role';

  @override
  String get auditActionDetails => 'Action Details';

  @override
  String adminsLoadFailed(String error) {
    return 'Failed to load administrators: $error';
  }

  @override
  String get adminsRevokeTitle => 'Revoke Admin Role';

  @override
  String adminsRevokeConfirm(String role, String email) {
    return 'Are you sure you want to revoke the $role role from $email?';
  }

  @override
  String get adminsRevoke => 'Revoke';

  @override
  String get adminsRevoked => 'Admin role revoked successfully';

  @override
  String adminsRevokeFailed(String error) {
    return 'Failed to revoke role: $error';
  }

  @override
  String get adminsRoleSuper => 'Super Admin';

  @override
  String get adminsRoleSupport => 'Support Admin';

  @override
  String get adminsRoleFinance => 'Finance Admin';

  @override
  String get adminsSuperRequired => 'Super Admin Access Required';

  @override
  String get adminsSuperRequiredBody =>
      'Only Super Admins can manage administrator accounts.';

  @override
  String get adminsTitle => 'Admin Management';

  @override
  String get adminsSubtitle => 'Manage administrator accounts and roles';

  @override
  String get adminsAdd => 'Add Admin';

  @override
  String get adminsNone => 'No administrators found';

  @override
  String get adminsTotalActions => 'Total Actions';

  @override
  String get adminsRecent30d => 'Recent (30d)';

  @override
  String get adminsLastAction => 'Last Action';

  @override
  String get adminsToday => 'Today';

  @override
  String adminsWeeksAgo(int weeks) {
    return '${weeks}w ago';
  }

  @override
  String adminsMonthsAgo(int months) {
    return '${months}mo ago';
  }

  @override
  String get adminsUnknown => 'Unknown';

  @override
  String get adminsAssigned => 'Admin role assigned successfully';

  @override
  String get adminsAddTitle => 'Add Administrator';

  @override
  String get adminsEmailAddress => 'Email Address';

  @override
  String get adminsEmailRequired => 'Email is required';

  @override
  String get adminsEmailInvalid => 'Invalid email address';

  @override
  String get adminsSelectRole => 'Select Role';

  @override
  String get adminsSupportDescription => 'User management and support';

  @override
  String get adminsFinanceDescription => 'Payments, refunds, and reports';

  @override
  String get commonCopyMessage => 'Copy message';

  @override
  String get crashReportingTitle => 'Send crash reports';

  @override
  String get cloudLlmProvidersTitle => 'Allow cloud LLM providers';

  @override
  String get microsoftSpeechTitle => 'Allow Microsoft online speech';

  @override
  String get navExpandSidebar => 'Expand sidebar';

  @override
  String get navCollapseSidebar => 'Collapse sidebar';

  @override
  String get agentStatusTitle => 'Agent Status';

  @override
  String get agentStatusBackToChat => 'Back to Chat';

  @override
  String get constructionBackToApp => 'Back to App';

  @override
  String get voiceActionTest => 'Test';

  @override
  String get voiceActionListen => 'Listen';

  @override
  String get voiceActionResetVoice => 'Reset voice';

  @override
  String get voiceStatusListening => 'Listening';

  @override
  String get voiceStatusWake => 'Wake';

  @override
  String get voiceStatusUserLine => 'User line';

  @override
  String get voiceStatusAssistantReply => 'Assistant reply';

  @override
  String get voiceStatusDoneSpeaking => 'Done speaking';

  @override
  String get approvalTitle => 'Approval required';

  @override
  String get approvalSubtitle =>
      'Review what the agent wants to do before it runs.';

  @override
  String get approvalApprove => 'Approve';

  @override
  String get approvalDeny => 'Deny';

  @override
  String get approvalDetailsHeading => 'Details';

  @override
  String approvalWorkflow(String workflowId) {
    return 'Workflow: $workflowId';
  }

  @override
  String get approvalCategoryDataExport => 'Data export';

  @override
  String get approvalCategoryIntegrationCall => 'Integration call';

  @override
  String get approvalCategoryCustom => 'Critical action';

  @override
  String get approvalCategoryShell => 'Run a command';

  @override
  String get approvalCategoryFileWrite => 'Write a file outside the workspace';

  @override
  String get approvalCategoryEmailSend => 'Send an email or message';

  @override
  String get approvalCategoryPayment => 'Make a payment';

  @override
  String get approvalCategoryDeletion => 'Delete something';

  @override
  String get approvalCategoryDesktopInput => 'Control the desktop';

  @override
  String desktopInputApprovalHeading(String requester) {
    return '$requester wants to do this on your desktop';
  }

  @override
  String get desktopInputApp => 'Application';

  @override
  String get desktopInputWindow => 'Window';

  @override
  String get desktopInputAction => 'Action';

  @override
  String get desktopInputTarget => 'Element';

  @override
  String get desktopInputText => 'Text to type (exactly as it will be typed)';

  @override
  String get desktopInputKeys => 'Key combination';

  @override
  String get desktopInputNotReported => '(not reported)';

  @override
  String get desktopInputKindClick => 'Click';

  @override
  String get desktopInputKindTypeText => 'Type text';

  @override
  String get desktopInputKindKeyChord => 'Press keys';

  @override
  String get desktopInputKindScroll => 'Scroll';

  @override
  String desktopInputTargetValue(String role, String name) {
    return '$role: $name';
  }

  @override
  String get desktopInputOnceNotice =>
      'Approving allows this one action only. The next action asks again.';

  @override
  String approvalToolLine(String tool) {
    return 'Tool: $tool';
  }

  @override
  String get approvalPausedNotice =>
      'The agent is paused until you decide. Approving allows this one action only.';

  @override
  String get approvalApproveOnce => 'Approve once';

  @override
  String approvalNoticeTimedOut(String tool) {
    return 'Nobody answered in time, so $tool was refused and did not run.';
  }

  @override
  String approvalNoticeNotDescribed(String tool) {
    return '$tool was refused without asking you, because the app could not show what it would do. It did not run.';
  }

  @override
  String approvalNoticeRunEnded(String tool) {
    return 'The request for $tool ended before you decided, so it was refused and did not run.';
  }

  @override
  String get approvalPendingBanner => 'Pending approval';

  @override
  String get approvalDesktopActions => 'Desktop actions require approval';

  @override
  String get approvalDeniedSnack => 'Action denied';

  @override
  String approvalExportSettingsSummary(String filename) {
    return 'Export all app settings to $filename.';
  }

  @override
  String get approvalExportAuditSummary =>
      'Download admin audit logs as a CSV file.';

  @override
  String approvalRevokeDeviceSummary(String deviceId) {
    return 'Revoke cloud connector access for device $deviceId.';
  }

  @override
  String get chatHistoryNotSaved =>
      'Chat history is not being saved on this device. Check that the system keyring is available, then restart the app.';

  @override
  String get chatStopReply => 'Stop';

  @override
  String get chatStopShowingReply => 'Stop showing reply';

  @override
  String get chatReplyStopped => 'Stopped';

  @override
  String get chatThinking => 'Thinking…';

  @override
  String toolCallsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tool calls',
      one: '1 tool call',
    );
    return '$_temp0';
  }

  @override
  String toolCallsRunning(String tool) {
    return 'Running $tool…';
  }

  @override
  String toolCallsFailures(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '($count failed)',
      one: '(1 failed)',
    );
    return '$_temp0';
  }

  @override
  String get sessionsTabAgents => 'Agent sessions';

  @override
  String get sessionsTabScheduled => 'Scheduled';

  @override
  String get sessionsPreview => 'Last message';

  @override
  String get sessionsLastActive => 'Last active';

  @override
  String get agentsRegistrySignInRequired =>
      'Sign in to see registered agents.';

  @override
  String get authCallbackRejected =>
      'Sign-in was not completed: the sign-in link is invalid, expired, or was not started from this app. Start sign-in again from the app.';

  @override
  String get authCallbackDifferentAccount =>
      'This sign-in link is for a different account. Your current session was kept. Sign out, then start sign-in again from the app to switch accounts.';

  @override
  String get agentsRegistryForbidden =>
      'Your account is not allowed to view the agent registry.';

  @override
  String agentsRegistryLoadFailed(String error) {
    return 'Could not load the agent registry: $error';
  }

  @override
  String get adminDnsDeleteConfirmTitle => 'Delete DNS record?';

  @override
  String adminDnsDeleteConfirmBody(String recordType, String recordName) {
    return 'This removes the $recordType record \"$recordName\" from the live DNS zone. Email delivery or authentication that relies on it can stop working.';
  }

  @override
  String get adminDnsDeleteConfirmAction => 'Delete record';

  @override
  String get adminDnsValidationPassed => 'All DNS records passed validation';

  @override
  String get adminDnsValidationFailed => 'Some DNS records failed validation:';

  @override
  String adminDnsValidationErrorLine(String recordType, String message) {
    return '$recordType: $message';
  }

  @override
  String get adminDnsValidationNoDetails =>
      'No details were returned for this record.';

  @override
  String get adminEmailSaveNotAvailable =>
      'Saving email provider settings is not available yet: the server does not accept this configuration from the app. Nothing on this form is saved.';

  @override
  String get adminEmailSaveNotAvailableButton => 'Save (not available yet)';

  @override
  String get cloudServicesTitle => 'Cloud services';

  @override
  String cloudServicesSubtitleDefault(String product) {
    return 'Off by default. While off, nothing is sent to the $product cloud service.';
  }

  @override
  String cloudServicesSubtitleOnRegistered(String product) {
    return 'On. This device is registered with the $product cloud service. Brain sync and chat history use it from their next sync.';
  }

  @override
  String cloudServicesSubtitleOnPending(String product) {
    return 'On. Brain sync and chat history use the $product cloud service from their next sync. Device registration has not completed; the app tries again the next time it starts.';
  }

  @override
  String cloudServicesSubtitleOff(String product) {
    return 'Off. Nothing more is sent to the $product cloud service. Data already uploaded stays on the server: turning this off does not delete it.';
  }

  @override
  String get cloudServicesSaveFailed =>
      'Could not save this setting. Nothing was changed.';

  @override
  String get cloudServicesDialogTitle => 'Turn on cloud services?';

  @override
  String cloudServicesDialogIntro(String product) {
    return 'While this is on, the app sends the following to the $product cloud service:';
  }

  @override
  String get cloudServicesDialogDeviceRegistration =>
      'Device registration and a heartbeat every 2 minutes: this device\'s ID, name, platform and app version.';

  @override
  String get cloudServicesDialogBrainSync =>
      'Brain sync every 5 minutes: agent activity events and pending record changes stored on this device are uploaded, and recent events are downloaded.';

  @override
  String get cloudServicesDialogChatHistory =>
      'Chat history, while you are signed in: your conversations and their messages are uploaded, and conversations saved on the server are downloaded.';

  @override
  String get cloudServicesDialogWebNote =>
      'In the web app, chat history is uploaded only while this is on. With it off, the current session stays in memory and is not stored in the browser or on the server.';

  @override
  String get wizardCloudServicesQuietNote =>
      'Cloud services are off. You can turn them on later in Settings.';

  @override
  String get cloudServicesDialogOutro =>
      'You can turn this off at any time. Turning it off stops new uploads; it does not delete data already uploaded.';

  @override
  String get cloudServicesDialogCancel => 'Cancel';

  @override
  String get cloudServicesDialogConfirm => 'Turn on';

  @override
  String get localModelCheckChecking =>
      'Checking whether this computer can host a local model...';

  @override
  String get appRuntimeCheckSupportedTitle =>
      'The app can run on this computer';

  @override
  String get appRuntimeCheckSupportedBody =>
      'No hardware minimum is defined for the app itself yet, so an ordinary desktop or laptop is reported as supported unless detection fails. This is separate from the local model check below.';

  @override
  String get appRuntimeCheckUnknownTitle =>
      'Could not check whether the app can run here';

  @override
  String get appRuntimeCheckUnknownBody =>
      'Hardware detection did not return a result. This does not mean the app cannot run on this computer: no hardware minimum is defined for the app itself yet.';

  @override
  String get localModelCheckSectionLabel =>
      'Local model (separate from running the app)';

  @override
  String get localModelGpuNote =>
      'Only harness evidence counts: Hermes loaded models or catalog GPU fit (not spill to system RAM), or a reachable Ollama, LM Studio, or llama.cpp server with a model already loaded. System memory alone and CPU-only inference do not count.';

  @override
  String get localModelCheckSufficientTitle =>
      'This computer can host a local model';

  @override
  String get localModelCheckSufficientBody =>
      'Your agent runtime and its local model can run here.';

  @override
  String get localModelCheckInsufficientTitle =>
      'This computer may not have enough hardware for a local model';

  @override
  String get localModelCheckInsufficientBody =>
      'You can still use the app here: the model can run on a local machine we provide, or on another computer you choose.';

  @override
  String get localModelCheckUnknownTitle => 'Local model check not available';

  @override
  String get localModelCheckUnknownBody =>
      'A local model needs harness evidence: a Hermes loaded model or GPU-fit catalog entry, or a loaded model in Ollama, LM Studio, or llama.cpp. If this computer has none of these, the model can run on a local machine we provide.';

  @override
  String get localModelReasonUnsupportedPlatform =>
      'Harness detection is not available on this platform.';

  @override
  String localModelReasonNoHarness(String memoryGb) {
    return 'Not proven: no local model harness was detected. System memory ($memoryGb GB) alone does not count.';
  }

  @override
  String get localModelReasonHarnessEvidenceUnavailable =>
      'Not proven: a local harness was found, but it exposed no loaded-model or fit evidence.';

  @override
  String get localModelReasonHermesLoadedModel =>
      'Qualified by Hermes: at least one managed local model is loaded.';

  @override
  String get localModelReasonHermesCatalogGpuFit =>
      'Qualified by Hermes: the catalog reports a build that fits fully on GPU for this machine.';

  @override
  String get localModelReasonHermesCatalogSpillOnly =>
      'Not proven: Hermes catalog builds for this machine spill to system RAM, which does not count as local-model capability.';

  @override
  String get localModelReasonHermesCatalogNoFit =>
      'Not proven: Hermes catalog reports no build that fits this machine.';

  @override
  String get localModelArchitectureUnknown => 'architecture not detected';

  @override
  String localModelReasonLoadedModel(String providers) {
    return 'Qualified by a loaded model: $providers is running with at least one model loaded.';
  }

  @override
  String localModelReasonProviderNoModel(String providers, String memoryGb) {
    return 'Not proven: $providers is running but reports no loaded model. System memory ($memoryGb GB) alone does not count.';
  }

  @override
  String get downloadLocalModelRequirement =>
      'Running a local model on the same computer needs harness evidence: a Hermes loaded model or GPU-fit catalog entry, or a loaded model in Ollama, LM Studio, or llama.cpp. Without that, the app can use a local machine we provide to run the model.';

  @override
  String get connectorsTitle => 'Connectors';

  @override
  String get connectorsNav => 'Connectors';

  @override
  String get connectorsSearchHint => 'Search connectors';

  @override
  String connectorsFilterAll(int count) {
    return 'All ($count)';
  }

  @override
  String connectorsFilterConnected(int count) {
    return 'Connected ($count)';
  }

  @override
  String connectorsFilterAvailable(int count) {
    return 'Available ($count)';
  }

  @override
  String get connectorsCategoryAll => 'All categories';

  @override
  String get connectorsCategoryProductivity => 'Productivity';

  @override
  String get connectorsCategoryEmail => 'Email';

  @override
  String get connectorsSectionConnected => 'Connected';

  @override
  String get connectorsSectionAvailable => 'Available';

  @override
  String get connectorsEmptyConnected => 'No connected accounts';

  @override
  String get connectorsEmptyAvailable => 'No connectors match';

  @override
  String get connectorsConnectedBadge => 'Connected';

  @override
  String get connectorsAddTooltip => 'View connector';

  @override
  String get connectorsScopedTools => 'Scoped tools';

  @override
  String get connectorsNoTools => 'No tools are granted';

  @override
  String get connectorsToolsNotGranted =>
      'These tools are not granted until an account is connected.';

  @override
  String get connectorsAlias => 'Account alias';

  @override
  String get connectorsLastSync => 'Last successful sync';

  @override
  String get connectorsLastSyncNever => 'No successful sync';

  @override
  String get connectorsAliasEmpty => 'No alias';

  @override
  String get connectorsHealth => 'Health';

  @override
  String get connectorsHealthHealthy => 'Healthy';

  @override
  String get connectorsHealthDegraded => 'Degraded';

  @override
  String get connectorsHealthUnknown => 'Unknown';

  @override
  String get connectorsRevoke => 'Revoke';

  @override
  String get connectorsReconnect => 'Reconnect';

  @override
  String get connectorsActionNotAvailable => 'Not available yet';

  @override
  String get connectorsReadOnlyNote => 'Read-only. Nothing is sent.';

  @override
  String get emailTriageTitle => 'Email triage';

  @override
  String emailTriageIntro(String product) {
    return 'Sort the latest messages of your connected mailbox into urgent, routine or spam when you ask. $product only reads them: your mailbox is not changed and nothing is sent. Messages are classified on this computer, and the results stay here.';
  }

  @override
  String get emailTriageRunButton => 'Triage inbox now';

  @override
  String get emailTriageRunning => 'Triaging...';

  @override
  String get emailTriageReasonDesktopOnly =>
      'Triage is available in the desktop app only.';

  @override
  String get emailTriageReasonNotConnected =>
      'Connect an IMAP mailbox above to triage it.';

  @override
  String get emailTriageReasonNoReadAccess =>
      'This mailbox is not allowed to be read right now. Disconnect it and connect it again.';

  @override
  String emailTriageDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Triaged $count messages.',
      one: 'Triaged 1 message.',
      zero: 'No messages were found in the mailbox.',
    );
    return '$_temp0';
  }

  @override
  String emailTriageStopped(int count) {
    return 'Triage stopped because the mailbox was disconnected or can no longer be read. Messages triaged before that: $count.';
  }

  @override
  String get emailTriageAuditFailed =>
      'Triage stopped because a decision could not be recorded in the audit journal on this device.';

  @override
  String get emailTriageListFailed =>
      'Triage could not read the mailbox. Check the connection and try again.';

  @override
  String get emailTriageCategoryUrgent => 'Urgent';

  @override
  String get emailTriageCategoryRoutine => 'Routine';

  @override
  String get emailTriageCategorySpam => 'Spam';

  @override
  String get emailTriageSourceRules => 'keyword rules';

  @override
  String get emailTriageSourceModel => 'local model';

  @override
  String emailTriageDecidedBy(String source) {
    return 'Decided by $source';
  }

  @override
  String get emailTriageNoSubject => '(no subject)';

  @override
  String get emailTriageLocalNote =>
      'These results and any drafts stay on this device and are lost when the app closes. The audit journal keeps only the category, how it was decided and a reference, never the subject, sender or text.';

  @override
  String get emailTriageDraftButton => 'Create draft reply';

  @override
  String get emailTriageDraftsOff =>
      'Drafts are off for this mailbox, so no draft reply can be created. Turn on drafts in the mailbox settings above.';

  @override
  String get emailTriageNoReplyAddress =>
      'This message has no reply address, so no draft can be created.';

  @override
  String get emailTriageDraftTitle => 'Draft reply';

  @override
  String emailTriageDraftTo(String to) {
    return 'To: $to';
  }

  @override
  String emailTriageDraftSubject(String subject) {
    return 'Subject: $subject';
  }

  @override
  String get emailTriageDraftBodyLabel => 'Your reply';

  @override
  String emailTriageDraftNotSent(String product) {
    return 'The draft stays inside $product. It is not sent and not saved in your mailbox. You send it yourself.';
  }

  @override
  String get emailTriageDraftSave => 'Save draft';

  @override
  String get emailTriageDraftCancel => 'Cancel';

  @override
  String get emailTriageDraftSaved =>
      'Draft saved in the app. Nothing was sent.';

  @override
  String get emailTriageDraftInApp => 'Draft saved in the app (not sent).';

  @override
  String get emailTriageDraftFailed => 'The draft could not be saved.';

  @override
  String get accountDeletionTitle => 'Delete my account';

  @override
  String accountDeletionSubtitle(String product) {
    return 'Permanently delete your $product cloud account and its server data.';
  }

  @override
  String get accountDeletionDialogTitle => 'Delete your account?';

  @override
  String accountDeletionDialogBody(String product) {
    return 'This permanently deletes your $product cloud account and the data stored for it on our server: sessions, subscriptions, conversations, preferences and usage records. It cannot be undone.';
  }

  @override
  String get accountDeletionLocalDataNote =>
      'It does not delete data stored on this device. To remove that, use \"Delete all local data\" under Local agent data in Configuration.';

  @override
  String accountDeletionTypePrompt(String phrase) {
    return 'To confirm, type $phrase below, exactly as shown.';
  }

  @override
  String get accountDeletionPhraseLabel => 'Confirmation phrase';

  @override
  String get accountDeletionConfirmAction => 'Delete my account';

  @override
  String get accountDeletionWorking => 'Deleting your account...';

  @override
  String get accountDeletionDone =>
      'Your account was deleted and you were signed out. Data on this device was not deleted.';

  @override
  String get accountDeletionErrorCloudOff =>
      'Cloud services are off, so nothing was sent and your account was not deleted. Turn on Cloud services in General settings, then try again.';

  @override
  String get accountDeletionErrorRateLimited =>
      'Too many deletion attempts. Your account was not deleted. Try again in an hour.';

  @override
  String get accountDeletionErrorUnauthorized =>
      'Your sign-in is no longer valid, so your account was not deleted. Sign in again and retry.';

  @override
  String get accountDeletionErrorSubscriptionActive =>
      'Cancel your paid plan first, then delete your account. Your account was not deleted and you are still signed in.';

  @override
  String get accountDeletionErrorNetwork =>
      'Could not reach the server, so your account was not deleted. Check your connection and retry.';

  @override
  String accountDeletionErrorServer(String detail) {
    return 'The server did not delete your account ($detail). You are still signed in.';
  }

  @override
  String get adminBackupsTitle => 'Backups';

  @override
  String get adminBackupsRefresh => 'Refresh backup status';

  @override
  String get adminBackupRestoreReady => 'Restore ready';

  @override
  String get adminBackupYes => 'Yes';

  @override
  String get adminBackupNo => 'No';

  @override
  String get adminBackupLastBackup => 'Last backup';

  @override
  String get adminBackupNone => 'No backup yet';

  @override
  String get adminBackupAgeNow => 'Just now';

  @override
  String adminBackupAgeMinutes(int count) {
    return '$count min ago';
  }

  @override
  String adminBackupAgeHours(int count) {
    return '$count h ago';
  }

  @override
  String adminBackupAgeDays(int count) {
    return '$count d ago';
  }

  @override
  String get adminBackupLastVerification => 'Last verification';

  @override
  String get adminBackupVerifyPassed => 'Passed';

  @override
  String get adminBackupVerifyNotRun => 'Not verified yet';

  @override
  String adminBackupVerifyFailed(String reason) {
    return 'Failed: $reason';
  }

  @override
  String get adminBackupReasonChecksumMismatch =>
      'the backup file does not match its checksum';

  @override
  String get adminBackupReasonFileMissing => 'the backup file is missing';

  @override
  String get adminBackupReasonEmptyFile => 'the backup file is empty';

  @override
  String get adminBackupReasonError =>
      'verification stopped because of an error';

  @override
  String get adminBackupReasonUnknown => 'unknown reason';

  @override
  String get adminBackupNotReadyNoBackup =>
      'There is no backup to restore from.';

  @override
  String get adminBackupNotReadyNotVerified =>
      'The latest backup has not been verified.';

  @override
  String get adminBackupNotReadyVerificationFailed =>
      'The latest backup failed verification.';

  @override
  String get adminBackupNotReadyFileMissing =>
      'The latest backup file is missing.';

  @override
  String get adminBackupShowDetails => 'Show details';

  @override
  String get adminBackupHideDetails => 'Hide details';

  @override
  String get adminBackupRetention => 'Retention';

  @override
  String adminBackupRetentionValue(int days, int max) {
    return '$days days, up to $max backups';
  }

  @override
  String get adminBackupAppVersion => 'App version';

  @override
  String get adminBackupEnvironment => 'Environment';

  @override
  String get adminBackupDatabaseReachable => 'Database reachable';

  @override
  String get adminBackupLastAttempt => 'Last backup attempt';

  @override
  String get adminBackupAttemptNotRecorded => 'Not recorded';

  @override
  String adminBackupAttemptOk(String when) {
    return 'Succeeded $when';
  }

  @override
  String adminBackupAttemptFailed(String when, String reason) {
    return 'Failed $when: $reason';
  }

  @override
  String get adminBackupNoRestoreTest =>
      'Verification checks the backup file only. No trial restore has been run.';

  @override
  String get adminBackupErrorUnauthorized =>
      'Your session has expired. Sign in again to see backup status.';

  @override
  String get adminBackupErrorForbidden =>
      'Your account is not allowed to see backup status.';

  @override
  String get adminBackupErrorCloudOff =>
      'Cloud services are off, so backup status was not requested. Turn them on in Settings to see it.';

  @override
  String get adminBackupErrorNetwork =>
      'Backup status could not be loaded. Check the connection and try again.';

  @override
  String get navHome => 'Home';

  @override
  String get navSectionNavigation => 'Navigation';

  @override
  String get navOverview => 'Overview';

  @override
  String get navChannels => 'Channels';

  @override
  String get navSessions => 'Sessions';

  @override
  String get navRuntimes => 'Runtimes';

  @override
  String get navUsage => 'Usage';

  @override
  String get navSectionManagement => 'Management';

  @override
  String get navAgents => 'Agents';

  @override
  String get navSkills => 'Skills';

  @override
  String get navNodes => 'Nodes';

  @override
  String get navCronJobs => 'Cron Jobs';

  @override
  String get navSectionAdvanced => 'Advanced';

  @override
  String get navConfig => 'Config';

  @override
  String get navDebug => 'Debug';

  @override
  String get navLogs => 'Logs';

  @override
  String get navDocs => 'Docs';

  @override
  String get bannerNoAgentRuntime => 'No agent runtime';

  @override
  String get bannerRuntimeHealthy => 'Runtime healthy';

  @override
  String get bannerRuntimeOffline => 'Runtime offline';

  @override
  String bannerRuntimeModelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count runtime models',
      one: '1 runtime model',
    );
    return '$_temp0';
  }

  @override
  String trayShow(String productName) {
    return 'Show $productName';
  }

  @override
  String get trayHide => 'Hide to Tray';

  @override
  String trayStatusLine(String status) {
    return 'Status: $status';
  }

  @override
  String get trayStatusConnected => 'Connected';

  @override
  String get trayStatusPartiallyConnected => 'Partially Connected';

  @override
  String get trayStatusConnecting => 'Connecting...';

  @override
  String get trayStatusDisconnected => 'Disconnected';

  @override
  String get traySettings => 'Settings';

  @override
  String get trayQuit => 'Quit';

  @override
  String trayTooltip(String productName, String status) {
    return '$productName - $status';
  }

  @override
  String get harnessErrorSessionNotOpened =>
      'Could not open a Hermes session for this chat.';

  @override
  String get harnessErrorTurnNotAccepted => 'Hermes did not accept that turn.';

  @override
  String get harnessErrorApprovalUnreadable =>
      'The agent asked for approval in a form this app could not read, so that action did not run.';

  @override
  String get harnessErrorUnknown =>
      'The agent could not complete that request.';

  @override
  String get configPageBookkeeping => 'Bookkeeping';

  @override
  String get configPageBookkeepingSubtitle =>
      'Receipts and bank CSV into reviewed drafts';

  @override
  String get bookkeepingTitle => 'Bookkeeping drafts';

  @override
  String get bookkeepingLocalNote =>
      'Everything stays on this device. Nothing is posted or sent: only drafts you confirm are exported to a CSV file you save.';

  @override
  String get bookkeepingOcrNote =>
      'Receipt text is read on this device from images (PNG, JPG, and similar) and from PDFs that contain text. Scanned PDFs without a text layer cannot be read, and PDFs are not available in the web version. Text recognition is not available on every platform. Suggested categories come from a model running on this computer when one is found, otherwise from keyword rules. They are never sent to a cloud service.';

  @override
  String get bookkeepingImportReceipts => 'Import receipts';

  @override
  String get bookkeepingImportBankCsv => 'Import bank CSV';

  @override
  String bookkeepingExportConfirmed(int count) {
    return 'Export confirmed ($count)';
  }

  @override
  String get bookkeepingChartOfAccounts => 'Chart of accounts';

  @override
  String get bookkeepingEmpty =>
      'No drafts yet. Import receipt images or a bank CSV.';

  @override
  String get bookkeepingSuggested => 'Suggested';

  @override
  String get bookkeepingSuggestedByModel => 'Suggested by the local model';

  @override
  String get bookkeepingSuggestedByRules => 'Suggested by keyword rules';

  @override
  String get bookkeepingConfirmed => 'Confirmed';

  @override
  String get bookkeepingNeedsReview => 'Needs review';

  @override
  String get bookkeepingConfirm => 'Confirm';

  @override
  String get bookkeepingReopen => 'Reopen';

  @override
  String get bookkeepingEdit => 'Edit';

  @override
  String get bookkeepingDelete => 'Delete';

  @override
  String get bookkeepingFieldVendor => 'Vendor or description';

  @override
  String get bookkeepingFieldDate => 'Date (YYYY-MM-DD)';

  @override
  String get bookkeepingFieldTotal => 'Total';

  @override
  String get bookkeepingFieldGst => 'GST (TPS)';

  @override
  String get bookkeepingFieldQst => 'QST (TVQ)';

  @override
  String get bookkeepingFieldCategory => 'Category';

  @override
  String get bookkeepingUncategorised => 'Uncategorised';

  @override
  String get bookkeepingInvalidValue => 'Check the date and amounts.';

  @override
  String get bookkeepingSave => 'Save';

  @override
  String get bookkeepingCancel => 'Cancel';

  @override
  String get bookkeepingNeedsCategory =>
      'Choose a category and enter a non-zero total before confirming.';

  @override
  String bookkeepingImported(int count) {
    return '$count drafts added';
  }

  @override
  String bookkeepingSkippedPdf(String name) {
    return '$name: PDF text cannot be read on this platform, not imported.';
  }

  @override
  String bookkeepingSkippedPdfNoText(String name) {
    return '$name: this PDF has no text layer (for example a scan). Scanned PDFs cannot be read; import a photo of the receipt instead. Not imported.';
  }

  @override
  String bookkeepingSkippedPdfUnreadable(String name) {
    return '$name: the PDF is password protected, damaged or could not be opened, not imported.';
  }

  @override
  String bookkeepingSkippedPdfTooLong(String name) {
    return '$name: the PDF has too many pages for a receipt, not imported.';
  }

  @override
  String bookkeepingSkippedOcr(String name) {
    return '$name: text recognition is not available on this device, not imported.';
  }

  @override
  String bookkeepingSkippedNoText(String name) {
    return '$name: no text found, not imported.';
  }

  @override
  String bookkeepingSkippedUnsupported(String name) {
    return '$name: unsupported file type, not imported.';
  }

  @override
  String bookkeepingSkippedCsv(String name) {
    return '$name: columns not recognised (a date, a description and an amount or debit column are needed).';
  }

  @override
  String bookkeepingCsvSkipped(int credits, int unreadable) {
    return '$credits deposits and $unreadable unreadable rows skipped.';
  }

  @override
  String bookkeepingImportFailed(String error) {
    return 'Import failed: $error';
  }

  @override
  String get bookkeepingExportNone => 'No confirmed drafts to export.';

  @override
  String bookkeepingExported(int count, String filename) {
    return 'Exported $count confirmed drafts as $filename';
  }

  @override
  String bookkeepingExportFailed(String error) {
    return 'Export failed: $error';
  }

  @override
  String get bookkeepingAccountCode => 'Code';

  @override
  String get bookkeepingAccountName => 'Name';

  @override
  String get bookkeepingAccountKeywords =>
      'Suggestion keywords (comma separated)';

  @override
  String get bookkeepingAddAccount => 'Add account';

  @override
  String get bookkeepingAccountCodeTaken => 'That code is already used.';

  @override
  String get deploymentProfileTitle => 'Deployment profile';

  @override
  String get deploymentProfileExplanation =>
      'Personal: optional cloud model providers follow the Cloud services and cloud model switches, as before. Sealed: the model runs on this computer or on a local machine we provide, and larger cloud inference is limited to enterprise providers under a data processing agreement. Cloud services must still be on for any cloud inference. No provider is marked as covered by such an agreement yet, so a sealed setup uses no cloud inference for now. A change applies fully after the app restarts.';

  @override
  String get deploymentProfilePersonal => 'Personal';

  @override
  String get deploymentProfileSealed => 'Sealed';

  @override
  String get deploymentProfileSaveFailed =>
      'The profile could not be saved. It was not changed.';

  @override
  String get deploymentProfileConfirmTitle => 'Switch to a sealed setup?';

  @override
  String get deploymentProfileConfirmBody =>
      'A sealed setup keeps the model local and limits larger cloud inference to enterprise providers under a data processing agreement. No provider is marked as covered by such an agreement yet, so no cloud model will be offered. You can switch back to Personal at any time.';

  @override
  String get deploymentProfileConfirmCancel => 'Cancel';

  @override
  String get deploymentProfileConfirmAction => 'Switch to sealed';

  @override
  String get sealedLocalModelChecking =>
      'Checking whether this computer can load a local model...';

  @override
  String get sealedLocalModelReadyTitle => 'Local model: ready';

  @override
  String get sealedLocalModelReadyBody =>
      'This computer can host a decent local model, as a sealed setup needs.';

  @override
  String get sealedLocalModelNotReadyTitle => 'Local model: not ready';

  @override
  String get sealedLocalModelNotReadyBody =>
      'This computer is below what a local model needs. A local machine we provide can host the model.';

  @override
  String get sealedLocalModelUnknownTitle => 'Local model: unknown';

  @override
  String get sealedLocalModelUnknownBody =>
      'The hardware check is not available here, so we cannot say whether this computer can host a local model. If it cannot, a local machine we provide can host the model.';

  @override
  String get codeBlockCopyTooltip => 'Copy code';

  @override
  String get codeBlockCopied => 'Code copied to the clipboard';

  @override
  String get conversationsTooltip => 'Conversations';

  @override
  String get conversationsTitle => 'Conversations';

  @override
  String get conversationsNew => 'New conversation';

  @override
  String get conversationsMain => 'Main';

  @override
  String get conversationsRename => 'Rename';

  @override
  String get conversationsRenameTitle => 'Rename conversation';

  @override
  String get conversationsMoveToTrash => 'Move to Trash';

  @override
  String conversationsTrashSection(int count) {
    return 'Trash ($count)';
  }

  @override
  String get conversationsTrashEmpty => 'Trash is empty.';

  @override
  String get conversationsRestore => 'Restore';

  @override
  String get conversationsPurge => 'Delete permanently';

  @override
  String get conversationsTrashed =>
      'Moved to Trash on this device. The runtime keeps its own copy and has no Trash; it is only asked to end it if you delete permanently.';

  @override
  String get conversationsRestored => 'Restored from Trash.';

  @override
  String get conversationsBusy =>
      'Wait for the reply to finish before switching conversations.';

  @override
  String get conversationsPurgeApprovalTitle =>
      'Delete a conversation permanently';

  @override
  String conversationsPurgeApprovalSummary(String title, int count) {
    return 'Permanently delete \"$title\" ($count messages) from this device. This cannot be undone.';
  }

  @override
  String get conversationsPurgedNoRuntime =>
      'Deleted permanently from this device. No runtime copy was linked to it.';

  @override
  String get conversationsPurgedRuntimeEnded =>
      'Deleted permanently from this device, and the runtime ended its copy.';

  @override
  String get conversationsPurgedRuntimeNotReached =>
      'Deleted permanently from this device. The runtime could not be reached, so its copy may remain there.';

  @override
  String get conversationsPurgeDenied =>
      'Not deleted: the approval was denied.';

  @override
  String get conversationsPurgeUnavailable =>
      'Not deleted: approvals are not available.';

  @override
  String get conversationsPurgeNotInTrash =>
      'Not deleted: the conversation is no longer in Trash.';

  @override
  String accessProfileStepTitle(String product) {
    return 'How much should $product be allowed to do?';
  }

  @override
  String get accessProfileStepIntro =>
      'Pick the starting point that fits you. Each profile sets the options below, and you can change any of them before you apply. Everything stays changeable later in Settings.';

  @override
  String get accessProfilePersonalTitle => 'Personal';

  @override
  String get accessProfilePersonalSummary =>
      'Local first, as the app works today. Cloud services follow your own switches. The agent cannot control your screen or change its own skills.';

  @override
  String get accessProfileBusinessTitle => 'Business';

  @override
  String get accessProfileBusinessSummary =>
      'A sealed setup for work: the model stays local and larger cloud inference is limited to providers under a data processing agreement. No screen control and no self-changes.';

  @override
  String get accessProfileRegulatedTitle => 'Regulated';

  @override
  String get accessProfileRegulatedSummary =>
      'The strictest setup: sealed, and the cloud switches are turned off. No screen control and no self-changes.';

  @override
  String get accessProfileOperatorTitle => 'Operator';

  @override
  String get accessProfileOperatorSummary =>
      'For people who want the agent to do more: screen control and self-improvement are requested, and each only turns on after you read the risks and confirm.';

  @override
  String get accessProfileCustomized => 'Customized';

  @override
  String get accessProfileWhatItSets => 'What this sets';

  @override
  String get accessProfileCustomizeTitle => 'Customize';

  @override
  String get accessProfileApply => 'Apply these settings';

  @override
  String get accessProfileApplying => 'Applying…';

  @override
  String get accessSettingDeploymentProfile => 'Deployment profile';

  @override
  String get accessSettingCloudOutbound => 'Cloud use';

  @override
  String get accessSettingLocalModel => 'Local model required';

  @override
  String get accessSettingConnectors => 'Connector scopes';

  @override
  String get accessSettingScreenControl => 'Screen control';

  @override
  String get accessSettingSelfImprovement => 'Agent self-improvement';

  @override
  String get accessSettingApproval => 'Approval of critical actions';

  @override
  String get accessSettingLayout => 'Layout mode';

  @override
  String get accessSettingAudit => 'Backup and audit visibility';

  @override
  String get accessSettingAttachments => 'Sharing attachments with the cloud';

  @override
  String get accessValueCloudOff =>
      'Off: Cloud services and the cloud model switch are turned off';

  @override
  String get accessValueCloudExisting =>
      'As you set it in Cloud services (off until you turn it on)';

  @override
  String get accessValueOn => 'On, after you confirm';

  @override
  String get accessValueOff => 'Off';

  @override
  String get accessValueAlwaysOn =>
      'Always on: you approve emails, payments, deletions and other critical actions';

  @override
  String get accessValueNotAvailableYet =>
      'Not available yet. This profile does not change it.';

  @override
  String get accessValueNotAvailableHere =>
      'Not available on this setup. It needs Hermes on this computer, so it stays off.';

  @override
  String get accessNoteLocalModel =>
      'Sealed setups show whether this computer can run a local model in General settings. Nothing blocks use yet.';

  @override
  String get accessRiskNeedsConfirm =>
      'Needs your confirmation. Until you confirm, nothing changes.';

  @override
  String get accessRiskConfirm => 'I have read this and I allow it';

  @override
  String get accessRiskScreenTitle => 'Screen control';

  @override
  String get accessRiskScreenBody =>
      'The agent can look at your screen and operate your mouse and keyboard through Hermes. It may see anything that is open, including private messages and passwords on screen, and it can click or type for you. You can turn it off at any time.';

  @override
  String get accessRiskSelfTitle => 'Agent self-improvement';

  @override
  String get accessRiskSelfBody =>
      'The agent can create, change and delete its own skills, which are instructions and code it runs later. A mistake or a bad source could make it behave differently without you reviewing each change. You can turn it off at any time; skills already changed stay changed.';

  @override
  String get accessRiskSealedTitle => 'Sealed setup';

  @override
  String get accessRiskSealedBody =>
      'The model must run on this computer or on a local machine we provide, and larger cloud inference is limited to providers under a data processing agreement. No provider is marked as covered yet, so no cloud model is offered. You can switch back to Personal in General settings.';

  @override
  String get accessApplyTitle => 'Result';

  @override
  String get accessApplyApplied => 'Saved';

  @override
  String get accessApplyUnchanged => 'Already set';

  @override
  String get accessApplyNotConfirmed => 'Not confirmed, so not changed';

  @override
  String get accessApplyFailed =>
      'Could not be saved or confirmed. It was not changed.';

  @override
  String get accessApplyUnavailable => 'Not available, not changed';

  @override
  String get accessApplyDone =>
      'These settings are saved. You can change any of them later in Settings.';

  @override
  String get accessApplyIncomplete =>
      'Some settings were not changed. What is shown above is what is in effect.';

  @override
  String get selfImprovementTitle => 'Agent self-improvement';

  @override
  String get selfImprovementExplanation =>
      'Off by default. When on, the agent may create, change and delete its own skills.';

  @override
  String get selfImprovementUnavailable =>
      'Not available on this setup. It needs Hermes on this computer, so it stays off.';

  @override
  String get selfImprovementFailed =>
      'The change could not be saved or confirmed. It was not changed.';

  @override
  String get selfImprovementAuditFailed =>
      'The change could not be recorded in the audit log, so it was not made.';

  @override
  String get selfImprovementConfirmAction => 'Allow';

  @override
  String get selfImprovementConfirmCancel => 'Cancel';

  @override
  String get configPageKnowledge => 'Business documents';

  @override
  String get configPageKnowledgeSubtitle =>
      'Folders you allow to be searched on this device';

  @override
  String get knowledgeTitle => 'Business documents';

  @override
  String get knowledgeIntro =>
      'Choose the folders the app may read. Only these folders are indexed, on this device. Remove a folder to delete its index.';

  @override
  String get knowledgeUnsupported =>
      'Not available in the web app. Open the desktop app to index local folders.';

  @override
  String get knowledgeAddFolder => 'Add folder';

  @override
  String get knowledgeNoFolders => 'No folder allowed yet. Nothing is read.';

  @override
  String get knowledgeReindexAll => 'Re-index all';

  @override
  String get knowledgeReindexFolder => 'Re-index';

  @override
  String get knowledgeRemoveFolder => 'Remove';

  @override
  String knowledgeFolderFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files indexed',
      one: '1 file indexed',
    );
    return '$_temp0';
  }

  @override
  String knowledgeFolderChunks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count passages',
      one: '1 passage',
    );
    return '$_temp0';
  }

  @override
  String knowledgeLastIndexed(String when) {
    return 'Last file indexed: $when';
  }

  @override
  String get knowledgeNeverIndexed => 'Nothing indexed yet';

  @override
  String knowledgeLastRun(
    int indexed,
    int unchanged,
    int removed,
    int skipped,
  ) {
    return 'Last re-index: $indexed new or changed, $unchanged unchanged, $removed removed, $skipped skipped';
  }

  @override
  String get knowledgeSearchKeyword =>
      'Search mode: keywords only. No embedding model was found on this computer (Ollama or LM Studio), so nothing is embedded.';

  @override
  String knowledgeSearchSemantic(String provider, String model) {
    return 'Search mode: local embeddings, $provider, model $model. Passages are embedded on this computer only.';
  }

  @override
  String knowledgeSearchPartial(
    String provider,
    String model,
    int embedded,
    int total,
  ) {
    return 'An embedding model was found on this computer ($provider, model $model), but only $embedded of $total passages are embedded with it. Search uses keywords until you re-index.';
  }

  @override
  String get knowledgeEmbeddingLocalServer => 'a local server';

  @override
  String get knowledgeEmbeddingNote =>
      'Embeddings come from a model server on this computer (Ollama or LM Studio, loopback addresses only). Nothing is sent to the cloud. If none is found, or it stops answering, the app uses keyword search without an error.';

  @override
  String get knowledgeEmbeddingRecheck => 'Look for an embedding model again';

  @override
  String get knowledgeLimits =>
      'Plain text, Markdown and PDF files (.txt, .md, .pdf), up to 1 MiB each and 2000 files per folder. PDFs of more than 200 pages are skipped. Links that lead outside a folder are skipped.';

  @override
  String get knowledgePdfNote =>
      'PDFs are indexed from their text layer, read on this device. Scanned PDFs made of images have no text layer and are skipped: text inside images is not read.';

  @override
  String knowledgeFolderNoTextLayer(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count PDFs have no text layer and are not searchable',
      one: '1 PDF has no text layer and is not searchable',
    );
    return '$_temp0';
  }

  @override
  String knowledgeFileNoTextLayer(String name) {
    return '$name: no text layer (scanned)';
  }

  @override
  String knowledgeLastRunUnreadable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count PDFs could not be read (password protected or damaged)',
      one: '1 PDF could not be read (password protected or damaged)',
    );
    return '$_temp0';
  }

  @override
  String get knowledgeUseDocumentsTitle => 'Use my documents in chat';

  @override
  String get knowledgeUseDocumentsSubtitle =>
      'Off by default. When on, each chat message is looked up in the folders above on this device, and the best matching passages are sent to your agent with the message. The reply lists them.';

  @override
  String get knowledgeUseDocumentsCloudNote =>
      'While Cloud services are off, no document text is sent: the app cannot verify that your agent\'s model runs on this device.';

  @override
  String get knowledgeUseDocumentsSaveFailed =>
      'The setting could not be saved.';

  @override
  String get knowledgeSourcesTitle => 'Sources sent with this message';

  @override
  String knowledgeSourceLine(int n, String file, int start, int end) {
    return '[$n] $file, characters $start-$end';
  }

  @override
  String knowledgeSourceLineWithPage(int n, String file, int page) {
    return '[$n] $file, p. $page';
  }

  @override
  String get knowledgeSourceCited => 'cited in the reply';

  @override
  String get knowledgeSourceNotCited => 'sent, not cited';

  @override
  String knowledgeUnknownMarkers(String markers) {
    return 'The reply mentions $markers, which were not among the passages sent.';
  }

  @override
  String get knowledgeNoticeCloudOff =>
      '\"Use my documents\" is on, but Cloud services are off and the app cannot verify that your agent\'s model runs on this device, so no document text was sent.';

  @override
  String get knowledgeNoticeNoPassages =>
      'No passage in your allowed folders matched this message, so no document text was sent.';

  @override
  String get knowledgeNoticeUnavailable =>
      'Searching your documents failed, so no document text was sent.';

  @override
  String get knowledgeAddedFolder => 'Folder added. Re-index to read it.';

  @override
  String get knowledgeAlreadyPermitted => 'This folder is already allowed.';

  @override
  String get knowledgeOverlaps =>
      'This folder overlaps a folder that is already allowed.';

  @override
  String get knowledgeFolderNotFound => 'That folder could not be found.';

  @override
  String get knowledgeAddNotAvailable =>
      'Folders cannot be added on this platform.';

  @override
  String get knowledgeRemoved => 'Folder removed and its index deleted.';

  @override
  String knowledgeReindexFailed(String error) {
    return 'Re-index failed: $error';
  }

  @override
  String get knowledgeReindexing => 'Indexing...';

  @override
  String get knowledgeRemoveConfirmTitle => 'Remove this folder?';

  @override
  String get knowledgeRemoveConfirmBody =>
      'Its index on this device is deleted. The files themselves are not touched.';

  @override
  String get knowledgeCancel => 'Cancel';

  @override
  String get imapDesktopOnly =>
      'Mailbox access is available in the desktop app only.';

  @override
  String imapIntro(String product) {
    return '$product contacts only the mail server you enter, straight from this device, and only when you press Test connection or Connect. The connection must use TLS. Your password is kept in this device\'s secure storage.';
  }

  @override
  String get imapHostLabel => 'Mail server (IMAP host)';

  @override
  String get imapPortLabel => 'Port';

  @override
  String get imapUsernameLabel => 'Username';

  @override
  String get imapPasswordLabel => 'Password or app password';

  @override
  String get imapSecurityLabel => 'Connection security';

  @override
  String get imapSecurityTls => 'TLS (usually port 993)';

  @override
  String get imapSecurityStartTls => 'STARTTLS (usually port 143)';

  @override
  String get imapTestButton => 'Test connection';

  @override
  String get imapConnectButton => 'Connect';

  @override
  String get imapTesting => 'Contacting the mail server...';

  @override
  String get imapTestOk =>
      'Signed in to the mail server. Nothing was read or changed.';

  @override
  String get imapNeedsTest =>
      'Test the connection first. Connect stays off until it works.';

  @override
  String get imapDraftsToggle => 'Allow drafts in the app';

  @override
  String imapDraftsExplain(String product) {
    return 'Off by default, so access is read-only. When on, an agent can write drafts that stay inside $product. Nothing is sent and nothing is written to your mailbox. Drafts are kept in memory only and are lost when the app closes.';
  }

  @override
  String imapConnectedAs(String account) {
    return 'Connected as $account';
  }

  @override
  String get imapAccessReadOnly => 'Access: read-only';

  @override
  String get imapAccessDrafts => 'Access: read, and create drafts in the app';

  @override
  String get imapRevokeButton => 'Disconnect and delete password';

  @override
  String get imapRevoked =>
      'Disconnected. The saved password was deleted from this device. To make an app password stop working, remove it at your mail provider.';

  @override
  String get imapConnectedOk => 'Connected.';

  @override
  String get imapErrUnreachable =>
      'Could not reach the mail server. Check the server and port.';

  @override
  String get imapErrTimeout => 'The mail server did not answer in time.';

  @override
  String get imapErrTls =>
      'Could not set up a secure connection. The certificate was not accepted, or the server does not offer TLS on this port.';

  @override
  String get imapErrAuth => 'The mail server refused the username or password.';

  @override
  String get imapErrInvalid =>
      'Check the server, port, username and password. Unencrypted connections are not allowed.';

  @override
  String get imapErrGeneric => 'The mail server gave an unexpected answer.';

  @override
  String get imapAlreadyConnected => 'This mailbox is already connected.';

  @override
  String imapLimitReached(int limit) {
    return 'You can connect up to $limit mailboxes. Disconnect one to add another.';
  }

  @override
  String get imapAddAnother => 'Add another mailbox';

  @override
  String get adminMachineTitle => 'This machine';

  @override
  String get adminMachineLabel => 'Label';

  @override
  String get adminMachineLabelNotSet => 'Not set';

  @override
  String get adminMachineEditLabel => 'Edit label';

  @override
  String get adminMachineLabelHint => 'A short name, for example Front desk';

  @override
  String get adminMachineSave => 'Save';

  @override
  String get adminMachineCancel => 'Cancel';

  @override
  String get adminMachineErrorAddress =>
      'Use a plain name. Network addresses are not allowed.';

  @override
  String get adminMachineErrorEmpty => 'Enter a name.';

  @override
  String get adminMachineErrorTooLong => 'Use 40 characters or fewer.';

  @override
  String get adminMachineRole => 'Role';

  @override
  String get adminMachineRoleHub => 'Hub';

  @override
  String get adminMachineHealth => 'Health';

  @override
  String get adminMachineHealthRunning => 'Local router running';

  @override
  String get adminMachineHealthStopped => 'Local router not running';

  @override
  String get adminMachineNotAvailable => 'Not available in this version';

  @override
  String get adminMachineNote =>
      'The label stays on this device. Network addresses are never shown.';

  @override
  String get hermesInstallTitle => 'Install Hermes';

  @override
  String hermesInstallIntro(String product, String version) {
    return '$product works with Hermes, the agent that runs on this computer. $product was tested with Hermes $version. A newer Hermes works too. Installing downloads Hermes from its GitHub release, and only after you click Install.';
  }

  @override
  String get hermesInstallChecking => 'Checking this computer for Hermes…';

  @override
  String get hermesInstallUnsupported =>
      'Installing Hermes is available in the desktop app only.';

  @override
  String get hermesInstallAbsent => 'Hermes is not installed on this computer.';

  @override
  String hermesInstallMatch(String version, String product) {
    return 'Hermes $version is installed. This is the version $product was tested with.';
  }

  @override
  String hermesInstallOlder(String installed, String product, String version) {
    return 'Hermes $installed is installed. $product was tested with $version. You can update to that version.';
  }

  @override
  String hermesInstallNewer(String installed, String product, String version) {
    return 'Hermes $installed is installed. $product was tested with $version, and newer versions work too. Nothing to install.';
  }

  @override
  String hermesInstallUnknown(String version) {
    return 'A Hermes launcher was found, but its version could not be read. You can install the supported version $version.';
  }

  @override
  String hermesInstallButton(String version) {
    return 'Install Hermes $version';
  }

  @override
  String get hermesInstallProgress =>
      'Installing Hermes. This can take several minutes. You can cancel at any time.';

  @override
  String get hermesStepClone => 'Downloaded Hermes';

  @override
  String get hermesStepSetup => 'Installed dependencies';

  @override
  String get hermesStepVerifyVersion => 'Installed version checked';

  @override
  String get hermesStepStart => 'Hermes started';

  @override
  String get hermesStepHealth => 'Health check on this computer';

  @override
  String hermesReportInstalled(String version) {
    return 'Installed: Hermes $version';
  }

  @override
  String get hermesReportModelNone =>
      'Model: none loaded. Choosing a model is a separate step that is not part of this install.';

  @override
  String hermesReportModels(String models) {
    return 'Model: $models';
  }

  @override
  String hermesReportReady(String version) {
    return 'Ready. Hermes $version is running on this computer and answers health checks.';
  }

  @override
  String get hermesReportNotReady => 'Not ready.';

  @override
  String get hermesFailUnsupported =>
      'Installing Hermes is available in the desktop app only.';

  @override
  String get hermesFailClone =>
      'Hermes could not be downloaded from GitHub. Check your internet connection, then try again.';

  @override
  String get hermesFailSetup => 'Hermes dependencies could not be installed.';

  @override
  String hermesFailVersion(String version) {
    return 'Hermes is not the supported version $version.';
  }

  @override
  String get hermesFailStart => 'Hermes could not be started.';

  @override
  String get hermesFailHealth =>
      'Hermes was installed but did not answer its health check in time.';

  @override
  String get hermesFailCancelled =>
      'Install cancelled. Nothing further was changed.';

  @override
  String get hermesFailBudget =>
      'The install took longer than the allowed time and was stopped.';

  @override
  String get emailTriageAccountLabel => 'Mailbox';

  @override
  String get emailTriageAccountAll => 'All mailboxes';

  @override
  String emailTriageDraftMailbox(String alias) {
    return 'Mailbox: $alias';
  }

  @override
  String get commonInitializationError => 'Initialization Error';

  @override
  String commonErrorMessage(String error) {
    return 'Error: $error';
  }

  @override
  String get egressLedgerTileTitle => 'Network activity log';

  @override
  String get egressLedgerTileSubtitle =>
      'See which hosts this app contacted or refused to contact.';

  @override
  String get egressLedgerTitle => 'Network activity log';

  @override
  String get egressLedgerLocalNote =>
      'This list is stored only on this device and is never sent anywhere or exported. Each entry holds the host name, the reason and the time, nothing else. Only the most recent entries are kept.';

  @override
  String get egressLedgerRefresh => 'Refresh';

  @override
  String get egressLedgerFilterAll => 'All';

  @override
  String get egressLedgerFilterAllowed => 'Allowed';

  @override
  String get egressLedgerFilterBlocked => 'Blocked';

  @override
  String get egressLedgerAllowed => 'Allowed';

  @override
  String get egressLedgerBlocked => 'Blocked';

  @override
  String get egressLedgerEmpty => 'No network activity has been recorded yet.';

  @override
  String get egressLedgerEmptyFiltered => 'No entries match this filter.';

  @override
  String get egressLedgerLoadFailed =>
      'Could not read the log from this device.';

  @override
  String get egressLedgerReasonLocal => 'This computer or local network';

  @override
  String get egressLedgerReasonRegistered => 'Registered host';

  @override
  String get egressLedgerReasonUserConfigured => 'Endpoint you configured';

  @override
  String get egressLedgerReasonUnregistered => 'Not registered, so refused';

  @override
  String get agentActionsTitle => 'Agent actions that can\'t be undone';

  @override
  String get agentActionsNote =>
      'These actions are refused unless you turn them on here.';

  @override
  String get agentActionsEmailLabel => 'Send email';

  @override
  String get agentActionsPaymentLabel => 'Make payments';

  @override
  String get agentActionsDeleteLabel => 'Delete data';

  @override
  String get agentActionsFailed =>
      'The change could not be saved or confirmed. It was not changed.';

  @override
  String get agentActionsConfirmEmailTitle => 'Allow the agent to send email?';

  @override
  String get agentActionsConfirmEmailBody =>
      'The agent may send email as you, without asking again. Sent email cannot be taken back. You can turn this off at any time.';

  @override
  String get agentActionsConfirmPaymentTitle =>
      'Allow the agent to make payments?';

  @override
  String get agentActionsConfirmPaymentBody =>
      'The agent may spend your money, without asking again. Payments may not be refundable. You can turn this off at any time.';

  @override
  String get agentActionsConfirmDeleteTitle =>
      'Allow the agent to delete data?';

  @override
  String get agentActionsConfirmDeleteBody =>
      'The agent may delete files and data, without asking again. Deleted data may not be recoverable. You can turn this off at any time.';

  @override
  String get agentActionsConfirmAction => 'Allow';

  @override
  String get agentActionsConfirmCancel => 'Cancel';
}
