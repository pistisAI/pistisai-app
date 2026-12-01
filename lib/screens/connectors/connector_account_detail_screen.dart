/// Deeper node for one connector account.
///
/// Shows scoped tools, alias, last successful sync, and health. Revoke and
/// reconnect stay disabled until a gateway exists, so the controls do not
/// report a success they did not perform.
library;

import 'package:flutter/material.dart';

import '../../connectors/connector_models.dart';
import '../../connectors/imap/imap_connector_adapter.dart';
import '../../connectors/imap/imap_connector_controller.dart';
import '../../connectors/triage/slack_triage_notifier.dart';
import '../../l10n/app_localizations.dart';
import 'email_triage_settings_card.dart';
import 'imap_account_card.dart';

class ConnectorAccountDetailScreen extends StatelessWidget {
  final ConnectorCatalogItem item;
  final ConnectorAccount? account;
  final List<ConnectorScope> offeredScopes;

  /// Where the email triage Slack opt-in is kept. Defaults to secure storage.
  final SlackTriageSettingsStore? triageStore;

  /// Drives the IMAP form. Null on web and wherever the connector is not
  /// registered, which shows a desktop-only note instead.
  final ImapConnectorController? imapController;

  /// Called after the IMAP account is connected, changed or revoked.
  final VoidCallback? onAccountChanged;

  const ConnectorAccountDetailScreen({
    super.key,
    required this.item,
    this.account,
    this.offeredScopes = const [],
    this.triageStore,
    this.imapController,
    this.onAccountChanged,
  });

  bool get _isImap => item.providerId == ImapConnectorAdapter.id;

  bool get _granted {
    final current = account;
    return current != null &&
        current.status == ConnectionStatus.active &&
        current.grantedTools.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tools = _granted
        ? account!.grantedTools
        : [for (final scope in offeredScopes) scope.tool];
    final alias = _granted && account!.alias.trim().isNotEmpty
        ? account!.alias
        : l10n.connectorsAliasEmpty;

    return Scaffold(
      appBar: AppBar(title: Text(item.name)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(l10n.connectorsReadOnlyNote),
          const SizedBox(height: 20),
          _label(context, l10n.connectorsScopedTools),
          const SizedBox(height: 8),
          if (tools.isEmpty)
            Text(l10n.connectorsNoTools)
          else
            for (final tool in tools)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(tool.label),
              ),
          if (!_granted) ...[
            const SizedBox(height: 4),
            Text(l10n.connectorsToolsNotGranted),
          ],
          const SizedBox(height: 20),
          _label(context, l10n.connectorsAlias),
          const SizedBox(height: 8),
          Text(alias),
          const SizedBox(height: 20),
          _label(context, l10n.connectorsLastSync),
          const SizedBox(height: 8),
          Text(_syncLabel(context, l10n)),
          const SizedBox(height: 20),
          _label(context, l10n.connectorsHealth),
          const SizedBox(height: 8),
          Text(_healthLabel(l10n)),
          const SizedBox(height: 28),
          if (_isImap)
            ImapAccountCard(
              controller: imapController,
              onChanged: onAccountChanged,
            )
          else ...[
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                TextButton(onPressed: null, child: Text(l10n.connectorsRevoke)),
                TextButton(
                  onPressed: null,
                  child: Text(l10n.connectorsReconnect),
                ),
              ],
            ),
            Text(l10n.connectorsActionNotAvailable),
          ],
          const SizedBox(height: 28),
          EmailTriageSettingsCard(store: triageStore),
        ],
      ),
    );
  }

  Widget _label(BuildContext context, String text) {
    return Text(text, style: Theme.of(context).textTheme.titleSmall);
  }

  String _syncLabel(BuildContext context, AppLocalizations l10n) {
    final sync = _granted ? account!.lastSuccessfulSync : null;
    if (sync == null) return l10n.connectorsLastSyncNever;
    final local = sync.toLocal();
    final material = MaterialLocalizations.of(context);
    final time = material.formatTimeOfDay(TimeOfDay.fromDateTime(local));
    return '${material.formatShortDate(local)} $time';
  }

  String _healthLabel(AppLocalizations l10n) {
    final health = account?.health ?? ConnectorHealth.unknown;
    switch (health) {
      case ConnectorHealth.healthy:
        return l10n.connectorsHealthHealthy;
      case ConnectorHealth.degraded:
        return l10n.connectorsHealthDegraded;
      case ConnectorHealth.unknown:
        return l10n.connectorsHealthUnknown;
    }
  }
}
