/// Local connector models for Connector Center.
///
/// Wire names are an assumption. The public MIT gateway files
/// (`wire.py`, `config.py`, `operation.py`) were not in this environment.
/// Six account states, a fail-closed default, a ten-minute connect link,
/// and a closed set of error codes follow that contract's shape:
///
/// * `unlinked` — no authorization. Also the default for an unknown value.
/// * `link_pending` — a connect link is inside its ten-minute window.
/// * `connected` — scoped tools may be used.
/// * `degraded` — the account is linked, but tools stay closed.
/// * `expired` — the connect link or authorization timed out.
/// * `revoked` — a person revoked the account.
library;

/// Snake-case status values assumed for the connector wire.
abstract final class ConnectorWireStatus {
  static const String unlinked = 'unlinked';
  static const String linkPending = 'link_pending';
  static const String connected = 'connected';
  static const String degraded = 'degraded';
  static const String expired = 'expired';
  static const String revoked = 'revoked';
}

enum ConnectorAccountStatus {
  unlinked,
  linkPending,
  connected,
  degraded,
  expired,
  revoked,
}

/// Closed error set assumed for the wire. Unknown failures use [failClosed].
enum ConnectorWireError {
  failClosed,
  linkExpired,
  scopeDenied,
  unauthorized,
  providerUnavailable,
  alreadyPending,
  invalidTransition,
}

enum ConnectorHealth { healthy, degraded, unknown }

enum ConnectorCategory { productivity, email }

class ConnectorTool {
  final String id;
  final String label;

  const ConnectorTool({required this.id, required this.label});

  @override
  bool operator ==(Object other) =>
      other is ConnectorTool && other.id == id && other.label == label;

  @override
  int get hashCode => Object.hash(id, label);
}

class ConnectorScope {
  final String id;
  final String toolId;
  final String label;

  const ConnectorScope({
    required this.id,
    required this.toolId,
    required this.label,
  });

  ConnectorTool get tool => ConnectorTool(id: toolId, label: label);

  @override
  bool operator ==(Object other) => other is ConnectorScope && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class ConnectorAccount {
  final String id;
  final String providerId;
  final String alias;
  final ConnectorAccountStatus status;
  final List<ConnectorTool> grantedTools;
  final DateTime? lastSuccessfulSync;
  final String? pendingOperationId;
  final DateTime? pendingLinkExpiresAt;
  final ConnectorWireError? error;

  const ConnectorAccount({
    required this.id,
    required this.providerId,
    required this.alias,
    required this.status,
    this.grantedTools = const [],
    this.lastSuccessfulSync,
    this.pendingOperationId,
    this.pendingLinkExpiresAt,
    this.error,
  });

  /// Healthy only after a connected account records a sync. A degraded
  /// account stays degraded even if an older sync is still stored.
  ConnectorHealth get health {
    if (status == ConnectorAccountStatus.degraded) {
      return ConnectorHealth.degraded;
    }
    if (status == ConnectorAccountStatus.connected &&
        grantedTools.isNotEmpty &&
        lastSuccessfulSync != null) {
      return ConnectorHealth.healthy;
    }
    return ConnectorHealth.unknown;
  }

  ConnectorAccount copyWith({
    String? alias,
    ConnectorAccountStatus? status,
    List<ConnectorTool>? grantedTools,
    DateTime? lastSuccessfulSync,
    bool clearSync = false,
    String? pendingOperationId,
    bool clearPending = false,
    DateTime? pendingLinkExpiresAt,
    bool clearPendingExpiry = false,
    ConnectorWireError? error,
    bool clearError = false,
  }) {
    return ConnectorAccount(
      id: id,
      providerId: providerId,
      alias: alias ?? this.alias,
      status: status ?? this.status,
      grantedTools: grantedTools ?? this.grantedTools,
      lastSuccessfulSync:
          clearSync ? null : (lastSuccessfulSync ?? this.lastSuccessfulSync),
      pendingOperationId:
          clearPending ? null : (pendingOperationId ?? this.pendingOperationId),
      pendingLinkExpiresAt: clearPendingExpiry
          ? null
          : (pendingLinkExpiresAt ?? this.pendingLinkExpiresAt),
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class ConnectOperation {
  final String id;
  final String providerId;
  final String accountId;
  final String alias;
  final DateTime issuedAt;
  final DateTime expiresAt;
  final List<ConnectorScope> requestedScopes;
  final Uri link;
  final ConnectorAccountStatus status;
  final ConnectorWireError? error;

  const ConnectOperation({
    required this.id,
    required this.providerId,
    required this.accountId,
    required this.alias,
    required this.issuedAt,
    required this.expiresAt,
    required this.requestedScopes,
    required this.link,
    required this.status,
    this.error,
  });
}

class ConnectorStep {
  final ConnectorAccount account;
  final ConnectOperation? operation;
  final ConnectorWireError? error;
  final bool applied;

  const ConnectorStep({
    required this.account,
    this.operation,
    this.error,
    required this.applied,
  });
}

class ConnectorCatalogItem {
  final String providerId;
  final String name;
  final String description;
  final ConnectorCategory category;
  final String iconKey;

  const ConnectorCatalogItem({
    required this.providerId,
    required this.name,
    required this.description,
    required this.category,
    required this.iconKey,
  });
}

class ConnectorSnapshot {
  final List<ConnectorCatalogItem> items;
  final List<ConnectorAccount> accounts;

  const ConnectorSnapshot({required this.items, required this.accounts});

  static const List<ConnectorCatalogItem> doorItems = [
    ConnectorCatalogItem(
      providerId: 'google-workspace',
      name: 'Google Workspace',
      description: 'Read-only mail and calendar for one workspace account.',
      category: ConnectorCategory.productivity,
      iconKey: 'workspace',
    ),
    ConnectorCatalogItem(
      providerId: 'microsoft-365',
      name: 'Microsoft 365',
      description: 'Read-only mailbox for one Microsoft 365 account.',
      category: ConnectorCategory.productivity,
      iconKey: 'microsoft',
    ),
    ConnectorCatalogItem(
      providerId: 'imap',
      name: 'IMAP mailbox',
      description: 'Read-only mail from an IMAP mailbox.',
      category: ConnectorCategory.email,
      iconKey: 'mail',
    ),
  ];

  /// Front door with no accounts. Connecting stays off until a later version.
  static const ConnectorSnapshot door = ConnectorSnapshot(
    items: doorItems,
    accounts: [],
  );
}
