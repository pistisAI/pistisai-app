import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:pistisai/brand/brand.dart';
import 'package:pistisai/services/hermes/hermes_bot_install_service.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:pistisai/services/settings_preference_service.dart';
import 'package:pistisai/models/provider_configuration.dart';
import '../../../config/theme.dart';

/// Completion Step
/// Shows success message after setup is complete
class CompletionStep extends StatefulWidget {
  const CompletionStep({super.key});

  @override
  State<CompletionStep> createState() => _CompletionStepState();
}

class _CompletionStepState extends State<CompletionStep> {
  @override
  Widget build(BuildContext context) {
    return Consumer<SetupWizardService>(
      builder: (context, wizard, child) {
        final provider = wizard.state.selectedProvider;

        // Scrollable: config + bot-install report + next-steps exceed short
        // windows (observed 256px bottom overflow on XFCE).
        return LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 64,
                  minWidth: constraints.maxWidth,
                ),
                // Not IntrinsicHeight: it measures the wrapping install report
                // differently from how it lays it out, so the centered column
                // came out taller than the viewport and overflowed the bottom
                // (#1637). Centre a shrink-wrapped column inside the scroll
                // view instead; the scroll view handles the overflow.
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Success animation
                      if (!wizard.state.isLoading) ...[
                        Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            color: AppTheme.colorsOf(context)
                                .success
                                .withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.check_circle,
                            size: 60,
                            color: AppTheme.colorsOf(context).success,
                          ),
                        ),
                        const SizedBox(height: 32),
                        Text(
                          AppLocalizations.of(context).completionAllSet,
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: AppTheme.colorsOf(context).success,
                              ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          AppLocalizations.of(context).completionConfigured,
                          style: Theme.of(context).textTheme.bodyLarge,
                          textAlign: TextAlign.center,
                        ),
                      ] else ...[
                        const SizedBox(
                          width: 64,
                          height: 64,
                          child: CircularProgressIndicator(),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          AppLocalizations.of(context).completionSaving,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ],
                      const SizedBox(height: 32),

                      // Config summary
                      if (!wizard.state.isLoading && provider != null)
                        Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(maxWidth: 400),
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Theme.of(context).dividerColor,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppLocalizations.of(context)
                                    .completionConfiguration,
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                              const SizedBox(height: 12),
                              _buildConfigRow(
                                  AppLocalizations.of(context)
                                      .completionRuntime,
                                  provider.name),
                              _buildConfigRow(
                                  AppLocalizations.of(context).commonType,
                                  _getProviderTypeLabel(provider.type)),
                              _buildConfigRow(
                                  AppLocalizations.of(context).debugUrl,
                                  provider.url),
                              _buildConfigRow(
                                AppLocalizations.of(context).completionLocation,
                                provider.isLocal
                                    ? AppLocalizations.of(context)
                                        .completionLocal
                                    : AppLocalizations.of(context)
                                        .completionRemote,
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 32),

                      if (!wizard.state.isLoading)
                        _buildBotInstallReport(context, wizard),

                      if (!wizard.state.isLoading)
                        const CloudServicesQuietNote(),

                      // Next steps info
                      if (!wizard.state.isLoading)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppTheme.colorsOf(context)
                                .info
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: AppTheme.colorsOf(context)
                                    .info
                                    .withValues(alpha: 0.4)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.rocket_launch,
                                      color: AppTheme.colorsOf(context).info),
                                  const SizedBox(width: 8),
                                  Text(
                                    AppLocalizations.of(context)
                                        .completionReady,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.colorsOf(context).info,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                AppLocalizations.of(context).completionDone,
                                style: TextStyle(
                                    color: AppTheme.colorsOf(context).info),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildBotInstallReport(
      BuildContext context, SetupWizardService wizard) {
    final report = wizard.state.lastBotInstall;
    if (report == null) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 32),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(maxWidth: 480),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              Brand.current.packageTitle,
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 12),
            for (final step in report.steps)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '${step.name}: ${_installStatusLabel(step.status)} — ${step.detail}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _installStatusLabel(HermesBotInstallStatus status) {
    switch (status) {
      case HermesBotInstallStatus.installed:
        return AppLocalizations.of(context).installStatusInstalled;
      case HermesBotInstallStatus.skipped:
        return AppLocalizations.of(context).installStatusSkipped;
      case HermesBotInstallStatus.failed:
        return AppLocalizations.of(context).installStatusFailed;
    }
  }

  Widget _buildConfigRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              AppLocalizations.of(context).commonFieldLabel(label),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppTheme.colorsOf(context).textColorLight,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  String _getProviderTypeLabel(ProviderType type) {
    switch (type) {
      case ProviderType.hermes:
        return 'Hermes Agent';
      case ProviderType.lmStudio:
        return 'LM Studio';
      case ProviderType.ollama:
        return 'Ollama';
      case ProviderType.openAICompatible:
        return 'OpenAI Compatible';
      case ProviderType.custom:
        return AppLocalizations.of(context).providerCustom;
    }
  }
}

/// One quiet line on the last setup screen. It does not ask, and it does not
/// change the switch. The full control stays in Settings.
class CloudServicesQuietNote extends StatefulWidget {
  const CloudServicesQuietNote(
      {super.key, this._preferences});

  final SettingsPreferenceService? _preferences;

  @override
  State<CloudServicesQuietNote> createState() => _CloudServicesQuietNoteState();
}

class _CloudServicesQuietNoteState extends State<CloudServicesQuietNote> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    bool enabled;
    try {
      enabled = await (widget._preferences ?? SettingsPreferenceService())
          .isCloudServicesEnabled();
    } catch (_) {
      enabled = false;
    }
    if (!mounted || enabled) return;
    setState(() => _show = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Text(
        AppLocalizations.of(context).wizardCloudServicesQuietNote,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}
