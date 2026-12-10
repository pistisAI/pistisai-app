import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../config/theme.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/navigation/breadcrumb_bar.dart';
import '../../widgets/settings/account_deletion_tile.dart';
import '../../widgets/settings/cloud_llm_providers_tile.dart';
import '../../widgets/settings/cloud_services_tile.dart';
import '../../widgets/settings/deployment_profile_tile.dart';
import '../../widgets/settings/agent_actions_tile.dart';
import '../../widgets/settings/self_improvement_tile.dart';
import '../../widgets/settings/crash_reporting_tile.dart';
import '../../widgets/settings/microsoft_speech_tile.dart';

/// General Settings Screen - Application preferences and configuration
class GeneralSettingsScreen extends StatelessWidget {
  const GeneralSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spacing = AppTheme.spacingOf(context);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsGeneralTitle),
        elevation: 0,
        leading: BackButton(
          onPressed: () {
            context.go('/config');
          },
        ),
      ),
      body: Column(
        children: [
          // Breadcrumb navigation
          const AutoBreadcrumbBar(),

          Expanded(
            child: ListView(
              padding: EdgeInsets.all(spacing.l),
              children: [
                Text(l10n.settingsGeneralTitle,
                    style: theme.textTheme.headlineMedium),
                const SizedBox(height: 16),
                Text(l10n.settingsGeneralDescription),
                const SizedBox(height: 32),

                // Theme Setting
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.palette),
                    title: Text(l10n.settingsAppearanceTitle),
                    subtitle: Text(l10n.settingsAppearanceSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/settings/appearance'),
                  ),
                ),
                const SizedBox(height: 8),
                // About — surfaces the running build's identity
                // (version + build number + git commit + build date, or an
                // explicit "asset missing" message) so the owner can answer
                // "which build is this?" from Settings without opening
                // Config. (#1489)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: const Text('About'),
                    subtitle: const Text(
                        'Application version and build information'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/settings/about'),
                  ),
                ),
                const SizedBox(height: 8),

                // Privacy: crash reports and cloud outbound are opt-in
                const CloudServicesTile(),
                const SizedBox(height: 8),
                const DeploymentProfileTile(),
                const SizedBox(height: 8),
                const SelfImprovementTile(),
                const SizedBox(height: 8),
                const AgentActionsTile(),
                const SizedBox(height: 8),
                const CrashReportingTile(),
                const SizedBox(height: 8),
                const CloudLlmProvidersTile(),
                const SizedBox(height: 8),
                const MicrosoftSpeechTile(),
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.fact_check_outlined),
                    title: Text(l10n.egressLedgerTileTitle),
                    subtitle: Text(l10n.egressLedgerTileSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/settings/egress-ledger'),
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.bug_report),
                    title: Text(l10n.debugSettings),
                    subtitle: Text(l10n.debugExportLogsDescription),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/settings/debug'),
                  ),
                ),
                const SizedBox(height: 8),
                // Only visible while signed in to a cloud account
                const AccountDeletionTile(),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
