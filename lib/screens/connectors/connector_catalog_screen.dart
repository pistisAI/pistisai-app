/// Front door for Connector Center.
///
/// The catalog is the only door. Account detail is the deeper node, opened
/// from a card. The default snapshot has no accounts, so nothing is connected
/// and the screen does not start sign-in.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../connectors/connector_catalog.dart';
import '../../connectors/connector_models.dart';
import '../../connectors/connector_provider_adapter.dart';
import '../../connectors/google_workspace_connector_adapter.dart';
import '../../connectors/imap/imap_connector_adapter.dart';
import '../../connectors/imap/imap_connector_controller.dart';
import '../../connectors/triage/email_triage_controller.dart';
import '../../di/locator.dart';
import '../../l10n/app_localizations.dart';
import '../../services/agent_action_audit_service.dart';
import 'connector_account_detail_screen.dart';

class ConnectorCatalogScreen extends StatefulWidget {
  final ConnectorSnapshot snapshot;
  final List<ConnectorProviderAdapter> adapters;

  /// The IMAP connector. Null resolves the registered one on desktop; web and
  /// tests without one show the desktop-only note.
  final ImapConnectorController? imapController;

  /// "Triage inbox now". Null builds one over the IMAP connector and the
  /// registered audit journal.
  final EmailTriageController? triageController;

  const ConnectorCatalogScreen({
    super.key,
    this.snapshot = ConnectorSnapshot.door,
    this.adapters = const [
      GoogleWorkspaceConnectorAdapter(),
      ImapConnectorAdapter(),
    ],
    this.imapController,
    this.triageController,
  });

  @override
  State<ConnectorCatalogScreen> createState() => _ConnectorCatalogScreenState();
}

class _ConnectorCatalogScreenState extends State<ConnectorCatalogScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _search = '';
  ConnectorCategory? _category;
  ConnectorCatalogChip _chip = ConnectorCatalogChip.all;

  /// Accounts shown as connected: the snapshot plus the IMAP account, which
  /// is read from secure storage on this device.
  late final ValueNotifier<List<ConnectorAccount>> _accounts =
      ValueNotifier<List<ConnectorAccount>>(widget.snapshot.accounts);

  ImapConnectorController? get _imap {
    if (widget.imapController != null) return widget.imapController;
    if (kIsWeb || !serviceLocator.isRegistered<ImapConnectorController>()) {
      return null;
    }
    return serviceLocator.get<ImapConnectorController>();
  }

  EmailTriageController? _triageController;

  /// Triage over the IMAP account. Null where there is no mailbox connector or
  /// no local audit journal, so the button stays off and says why.
  EmailTriageController? get _triage {
    if (widget.triageController != null) return widget.triageController;
    final cached = _triageController;
    if (cached != null) return cached;
    final imap = _imap;
    if (imap == null ||
        !serviceLocator.isRegistered<AgentActionAuditService>()) {
      return null;
    }
    return _triageController = EmailTriageController(
      imap: imap,
      audit: serviceLocator.get<AgentActionAuditService>(),
    );
  }

  @override
  void initState() {
    super.initState();
    _refreshAccounts();
  }

  Future<void> _refreshAccounts() async {
    final imap = _imap;
    if (imap == null) return;
    final accounts = await imap.accounts();
    if (!mounted) return;
    _accounts.value = [
      for (final a in widget.snapshot.accounts)
        if (a.providerId != ImapConnectorAdapter.id) a,
      ...accounts,
    ];
  }

  @override
  void dispose() {
    _searchController.dispose();
    _accounts.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<ConnectorAccount>>(
      valueListenable: _accounts,
      builder: (context, accounts, _) => _buildScreen(context, accounts),
    );
  }

  Widget _buildScreen(BuildContext context, List<ConnectorAccount> accounts) {
    final l10n = AppLocalizations.of(context);
    final view = ConnectorCatalogView.query(
      snapshot: ConnectorSnapshot(
        items: widget.snapshot.items,
        accounts: accounts,
      ),
      search: _search,
      category: _category,
      chip: _chip,
    );
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 840;
          return Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.connectorsTitle,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                _toolbar(l10n, wide),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _chipButton(
                      key: const Key('connector-chip-all'),
                      label: l10n.connectorsFilterAll(view.allCount),
                      selected: _chip == ConnectorCatalogChip.all,
                      onSelected: () =>
                          setState(() => _chip = ConnectorCatalogChip.all),
                    ),
                    _chipButton(
                      key: const Key('connector-chip-connected'),
                      label:
                          l10n.connectorsFilterConnected(view.connectedCount),
                      selected: _chip == ConnectorCatalogChip.connected,
                      onSelected: () => setState(
                        () => _chip = ConnectorCatalogChip.connected,
                      ),
                    ),
                    _chipButton(
                      key: const Key('connector-chip-available'),
                      label:
                          l10n.connectorsFilterAvailable(view.availableCount),
                      selected: _chip == ConnectorCatalogChip.available,
                      onSelected: () => setState(
                        () => _chip = ConnectorCatalogChip.available,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Expanded(child: _sections(l10n, view, wide)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _toolbar(AppLocalizations l10n, bool wide) {
    final search = TextField(
      key: const Key('connector-search'),
      controller: _searchController,
      decoration: InputDecoration(
        hintText: l10n.connectorsSearchHint,
        prefixIcon: const Icon(Icons.search),
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      onChanged: (value) => setState(() => _search = value),
    );
    final categories = _categoryMenu(l10n);
    if (!wide) {
      return Column(
        children: [
          search,
          const SizedBox(height: 12),
          categories,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: search),
        const SizedBox(width: 12),
        SizedBox(width: 220, child: categories),
      ],
    );
  }

  Widget _categoryMenu(AppLocalizations l10n) {
    return DropdownButtonFormField<String>(
      key: const Key('connector-category'),
      initialValue: _category?.name ?? 'all',
      isExpanded: true,
      decoration: const InputDecoration(
        border: OutlineInputBorder(),
        isDense: true,
      ),
      items: [
        DropdownMenuItem(
          value: 'all',
          child: Text(l10n.connectorsCategoryAll),
        ),
        DropdownMenuItem(
          value: ConnectorCategory.productivity.name,
          child: Text(l10n.connectorsCategoryProductivity),
        ),
        DropdownMenuItem(
          value: ConnectorCategory.email.name,
          child: Text(l10n.connectorsCategoryEmail),
        ),
      ],
      onChanged: (value) {
        setState(() {
          _category = switch (value) {
            'productivity' => ConnectorCategory.productivity,
            'email' => ConnectorCategory.email,
            _ => null,
          };
        });
      },
    );
  }

  Widget _chipButton({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    return ChoiceChip(
      key: key,
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
    );
  }

  Widget _sections(
    AppLocalizations l10n,
    ConnectorCatalogView view,
    bool wide,
  ) {
    final showConnected = _chip != ConnectorCatalogChip.available;
    final showAvailable = _chip != ConnectorCatalogChip.connected;
    final expand = wide && showConnected && showAvailable;
    final connected = _section(
      title: l10n.connectorsSectionConnected,
      items: view.connected,
      empty: l10n.connectorsEmptyConnected,
      expand: expand,
    );
    final available = _section(
      title: l10n.connectorsSectionAvailable,
      items: view.available,
      empty: l10n.connectorsEmptyAvailable,
      expand: expand,
    );
    if (expand) {
      return Row(
        key: const Key('connector-columns'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: connected),
          const SizedBox(width: 16),
          Expanded(child: available),
        ],
      );
    }
    return ListView(
      children: [
        if (showConnected) connected,
        if (showConnected && showAvailable) const SizedBox(height: 16),
        if (showAvailable) available,
      ],
    );
  }

  Widget _section({
    required String title,
    required List<ConnectorCatalogItem> items,
    required String empty,
    required bool expand,
  }) {
    final cards = <Widget>[
      for (final item in items) ...[
        _card(item),
        const SizedBox(height: 8),
      ],
    ];
    if (!expand) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(empty),
            )
          else
            ...cards,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            children: [
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(empty),
                )
              else
                ...cards,
            ],
          ),
        ),
      ],
    );
  }

  Widget _card(ConnectorCatalogItem item) {
    final l10n = AppLocalizations.of(context);
    final connected = _connectedAccount(item) != null;
    return Card(
      key: Key('connector-card-${item.providerId}'),
      child: InkWell(
        onTap: () => _open(item),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(_iconFor(item.iconKey), size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.description,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (connected)
                Container(
                  key: Key('connector-badge-${item.providerId}'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.colorsOf(context)
                        .success
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.colorsOf(context).success,
                    ),
                  ),
                  child: Text(
                    l10n.connectorsConnectedBadge,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppTheme.colorsOf(context).success,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                )
              else
                Tooltip(
                  message: l10n.connectorsAddTooltip,
                  child: Icon(
                    Icons.add,
                    key: Key('connector-add-${item.providerId}'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  ConnectorAccount? _connectedAccount(ConnectorCatalogItem item) {
    for (final account in _accounts.value) {
      if (account.providerId == item.providerId &&
          account.status == ConnectionStatus.active &&
          account.grantedTools.isNotEmpty) {
        return account;
      }
    }
    return null;
  }

  void _open(ConnectorCatalogItem item) {
    ConnectorProviderAdapter? adapter;
    for (final candidate in widget.adapters) {
      if (candidate.providerId == item.providerId) {
        adapter = candidate;
        break;
      }
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ValueListenableBuilder<List<ConnectorAccount>>(
          valueListenable: _accounts,
          builder: (context, accounts, _) => ConnectorAccountDetailScreen(
            accountsToken: accounts,
            item: item,
            account: _connectedAccount(item),
            offeredScopes: adapter?.offeredScopes ?? const [],
            imapController: _imap,
            triageController: _triage,
            onAccountChanged: _refreshAccounts,
          ),
        ),
      ),
    );
  }

  IconData _iconFor(String iconKey) {
    switch (iconKey) {
      case 'workspace':
        return Icons.workspaces_outlined;
      case 'microsoft':
        return Icons.grid_view_outlined;
      case 'mail':
        return Icons.mail_outline;
      default:
        return Icons.extension_outlined;
    }
  }
}
