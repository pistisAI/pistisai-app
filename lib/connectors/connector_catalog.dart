import 'connector_models.dart';

enum ConnectorCatalogChip { all, connected, available }

/// Search, category, and chip projection of the connector front door.
class ConnectorCatalogView {
  final List<ConnectorCatalogItem> connected;
  final List<ConnectorCatalogItem> available;
  final int allCount;
  final int connectedCount;
  final int availableCount;

  const ConnectorCatalogView({
    required this.connected,
    required this.available,
    required this.allCount,
    required this.connectedCount,
    required this.availableCount,
  });

  static ConnectorCatalogView query({
    required ConnectorSnapshot snapshot,
    required String search,
    required ConnectorCategory? category,
    required ConnectorCatalogChip chip,
  }) {
    final needle = search.trim().toLowerCase();
    bool matches(ConnectorCatalogItem item) {
      if (category != null && item.category != category) return false;
      if (needle.isEmpty) return true;
      return item.name.toLowerCase().contains(needle) ||
          item.description.toLowerCase().contains(needle);
    }

    bool isConnected(ConnectorCatalogItem item) {
      return snapshot.accounts.any(
        (account) =>
            account.providerId == item.providerId &&
            account.status == ConnectorAccountStatus.connected &&
            account.grantedTools.isNotEmpty,
      );
    }

    final matched = snapshot.items.where(matches).toList(growable: false);
    final connectedItems = matched.where(isConnected).toList(growable: false);
    final availableItems =
        matched.where((item) => !isConnected(item)).toList(growable: false);

    return ConnectorCatalogView(
      connected:
          chip == ConnectorCatalogChip.available ? const [] : connectedItems,
      available:
          chip == ConnectorCatalogChip.connected ? const [] : availableItems,
      allCount: matched.length,
      connectedCount: connectedItems.length,
      availableCount: availableItems.length,
    );
  }
}
