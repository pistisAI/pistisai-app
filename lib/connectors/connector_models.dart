/// Local connector models for Connector Center.
///
/// Account status uses the six wire literals in [ConnectionStatus]. Error
/// codes are strings so a code from a newer gateway still renders.
library;

import 'connector_wire.dart';

export 'connector_wire.dart'
    show ConnectionStatus, ConnectionStatusParse, parseConnectionStatus;

enum ConnectorHealth { healthy, degraded, unknown }

enum ConnectorCategory { productivity, email }

/// What a scope or operation may do. Ordered from least to most powerful.
///
/// [send] leaves the device on a person's behalf (mail, invoices). It is never
/// reachable without the approval gate, whatever the account settings say.
enum ConnectorAccess { read, write, send }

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

  /// Defaults to [ConnectorAccess.read]; a write or send scope must say so.
  final ConnectorAccess access;

  const ConnectorScope({
    required this.id,
    required this.toolId,
    required this.label,
    this.access = ConnectorAccess.read,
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
  final ConnectionStatus status;
  final List<ConnectorTool> grantedTools;
  final DateTime? lastSuccessfulSync;
  final String? pendingOperationId;
  final DateTime? pendingLinkExpiresAt;
  final String? errorCode;

  const ConnectorAccount({
    required this.id,
    required this.providerId,
    required this.alias,
    required this.status,
    this.grantedTools = const [],
    this.lastSuccessfulSync,
    this.pendingOperationId,
    this.pendingLinkExpiresAt,
    this.errorCode,
  });

  /// Healthy only for an active account that has granted tools and a sync.
  /// Every other wire status, including inactive and failed, stays unknown.
  ConnectorHealth get health {
    if (status == ConnectionStatus.active &&
        grantedTools.isNotEmpty &&
        lastSuccessfulSync != null) {
      return ConnectorHealth.healthy;
    }
    return ConnectorHealth.unknown;
  }

  ConnectorAccount copyWith({
    String? alias,
    ConnectionStatus? status,
    List<ConnectorTool>? grantedTools,
    DateTime? lastSuccessfulSync,
    bool clearSync = false,
    String? pendingOperationId,
    bool clearPending = false,
    DateTime? pendingLinkExpiresAt,
    bool clearPendingExpiry = false,
    String? errorCode,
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
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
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
  final ConnectionStatus status;
  final String? errorCode;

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
    this.errorCode,
  });
}

class ConnectorStep {
  final ConnectorAccount account;
  final ConnectOperation? operation;
  final String? errorCode;
  final bool applied;

  const ConnectorStep({
    required this.account,
    this.operation,
    this.errorCode,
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
