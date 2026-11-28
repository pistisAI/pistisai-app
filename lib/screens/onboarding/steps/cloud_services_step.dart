import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../widgets/settings/cloud_services_tile.dart';

/// Optional setup step for the Cloud services switch.
///
/// The switch is off unless the person turns it on here and confirms.
/// Continuing without that confirmation leaves cloud services off. The same
/// switch lives in Settings → General.
class CloudServicesStep extends StatelessWidget {
  const CloudServicesStep({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(
            Icons.cloud_off_outlined,
            size: 48,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.wizardCloudServicesTitle,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            l10n.wizardCloudServicesBody,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          const CloudServicesTile(),
          const SizedBox(height: 12),
          Text(
            l10n.wizardCloudServicesSkipHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
