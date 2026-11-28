/// Reload steps that apply a restored agent backup to the running app.
///
/// Order matters: the chat is reloaded first so that the personality reload
/// (which can rename the main channel) acts on the restored conversations, not
/// on the ones being replaced. Services that are not registered (for example
/// on the web build) are skipped: there is nothing running to refresh.
library;

import 'package:get_it/get_it.dart';
import 'package:pistisai/config/app_config.dart';
import 'package:pistisai/services/agent_backup_service.dart';
import 'package:pistisai/services/avatar/avatar_state_service.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:pistisai/services/streaming_chat_service.dart';
import 'package:pistisai/services/theme_provider.dart';

List<AgentBackupReloadStep> buildAgentBackupReloadSteps(GetIt locator) {
  return [
    AgentBackupReloadStep(AgentBackupParts.chat, () async {
      if (locator.isRegistered<StreamingChatService>()) {
        await locator<StreamingChatService>().reloadAfterRestore();
      }
    }),
    AgentBackupReloadStep(AgentBackupParts.personality, () async {
      if (locator.isRegistered<AvatarStateService>()) {
        final avatar = locator<AvatarStateService>();
        await avatar.loadProfile();
        // loadProfile reports a failed read through error, not by throwing.
        final error = avatar.error;
        if (error != null) throw StateError(error);
      }
    }),
    AgentBackupReloadStep(AgentBackupParts.theme, () async {
      if (locator.isRegistered<ThemeProvider>()) {
        final theme = locator<ThemeProvider>();
        await theme.reload();
        final error = theme.lastError;
        if (error != null) throw StateError(error);
      }
    }),
    AgentBackupReloadStep(AgentBackupParts.runtime, () async {
      // Same reload the setup wizard uses after it saves a runtime: drop the
      // old connection, re-read the saved runtime, test it.
      if (!locator.isRegistered<ConnectionManagerService>()) return;
      final connection = locator<ConnectionManagerService>();
      connection.close();
      await connection.reloadConfiguredRuntime();

      String? saved;
      if (locator.isRegistered<SettingsPreferenceService>()) {
        saved = await locator<SettingsPreferenceService>().getHermesUrl();
      }
      final url = (saved != null && saved.isNotEmpty)
          ? AppConfig.normalizeHermesUrl(saved)
          : AppConfig.defaultHermesUrl;
      connection.hermesStreamingService.updateBaseUrl(url);
    }),
  ];
}
