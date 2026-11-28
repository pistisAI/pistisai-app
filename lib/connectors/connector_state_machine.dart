import 'connector_models.dart';
import 'connector_wire.dart';

/// Pure account lifecycle for Connector Center.
///
/// Tools are authorized only for [ConnectionStatus.active] with at least one
/// granted scope. A value outside the six wire states is a contract break and
/// stays closed. The connect link lives [OPERATION_DEADLINE_SECONDS], which
/// is not a config key, so a slow authorization inside that window settles
/// active rather than failed.
class ConnectorStateMachine {
  static const Duration connectLinkTtl = Duration(seconds: 600);

  const ConnectorStateMachine();

  ConnectionStatusParse parseStatus(String? wire) =>
      parseConnectionStatus(wire);

  bool toolsAuthorizedFor(
    ConnectionStatus? status,
    List<String> toolIds,
  ) {
    return status == ConnectionStatus.active && toolIds.isNotEmpty;
  }

  bool toolsAuthorized(ConnectorAccount account) {
    return toolsAuthorizedFor(
      account.status,
      [for (final tool in account.grantedTools) tool.id],
    );
  }

  ConnectorStep issueLink({
    ConnectorAccount? account,
    required String providerId,
    required String accountId,
    required String operationId,
    required String alias,
    required List<ConnectorScope> requestedScopes,
    required Uri link,
    required DateTime now,
  }) {
    final current = account ??
        ConnectorAccount(
          id: accountId,
          providerId: providerId,
          alias: '',
          status: ConnectionStatus.inactive,
        );
    if (alias.trim().isEmpty || requestedScopes.isEmpty) {
      return ConnectorStep(
        account: current,
        applied: false,
        errorCode: alias.trim().isEmpty ? 'ALIAS_REQUIRED' : 'TOOL_NOT_ALLOWED',
      );
    }
    if (_linkStillLive(current, now)) {
      return ConnectorStep(account: current, applied: false);
    }
    const openable = {
      ConnectionStatus.inactive,
      ConnectionStatus.pending,
      ConnectionStatus.expired,
      ConnectionStatus.revoked,
      ConnectionStatus.failed,
    };
    if (!openable.contains(current.status)) {
      return ConnectorStep(account: current, applied: false);
    }

    final expiresAt = now.add(connectLinkTtl);
    final trimmed = alias.trim();
    return ConnectorStep(
      account: current.copyWith(
        alias: trimmed,
        status: ConnectionStatus.pending,
        grantedTools: const [],
        clearSync: true,
        pendingOperationId: operationId,
        pendingLinkExpiresAt: expiresAt,
        clearError: true,
      ),
      applied: true,
      operation: ConnectOperation(
        id: operationId,
        providerId: providerId,
        accountId: accountId,
        alias: trimmed,
        issuedAt: now,
        expiresAt: expiresAt,
        requestedScopes: List<ConnectorScope>.unmodifiable(requestedScopes),
        link: link,
        status: ConnectionStatus.pending,
      ),
    );
  }

  ConnectorStep complete({
    required ConnectorAccount account,
    required ConnectOperation operation,
    required List<ConnectorScope> grantedScopes,
    required List<ConnectorScope> offeredScopes,
    required DateTime now,
  }) {
    if (account.status != ConnectionStatus.pending ||
        account.pendingOperationId != operation.id) {
      return ConnectorStep(account: account, applied: false);
    }
    if (!now.isBefore(operation.expiresAt)) {
      return _close(
        account,
        ConnectionStatus.expired,
        'CONNECTION_EXPIRED',
      );
    }
    final offered = {for (final scope in offeredScopes) scope.id};
    final requested = {for (final scope in operation.requestedScopes) scope.id};
    if (grantedScopes.isEmpty) {
      return _close(account, ConnectionStatus.failed, 'INVALID_ARGUMENTS');
    }
    final allowed = grantedScopes.every(
      (scope) => offered.contains(scope.id) && requested.contains(scope.id),
    );
    if (!allowed) {
      return _close(account, ConnectionStatus.failed, 'TOOL_NOT_ALLOWED');
    }
    return ConnectorStep(
      account: account.copyWith(
        status: ConnectionStatus.active,
        grantedTools: [for (final scope in grantedScopes) scope.tool],
        clearPending: true,
        clearPendingExpiry: true,
        clearError: true,
      ),
      applied: true,
    );
  }

  ConnectorStep recordSuccessfulSync({
    required ConnectorAccount account,
    required DateTime at,
  }) {
    if (!toolsAuthorized(account)) {
      return ConnectorStep(
        account: account,
        applied: false,
        errorCode: 'CONNECTION_REQUIRED',
      );
    }
    return ConnectorStep(
      account: account.copyWith(lastSuccessfulSync: at, clearError: true),
      applied: true,
    );
  }

  ConnectorStep markInactive({
    required ConnectorAccount account,
    required DateTime now,
  }) {
    if (account.status != ConnectionStatus.active) {
      return ConnectorStep(account: account, applied: false);
    }
    return ConnectorStep(
      account: account.copyWith(
        status: ConnectionStatus.inactive,
        grantedTools: const [],
        clearPending: true,
        clearPendingExpiry: true,
      ),
      applied: true,
    );
  }

  ConnectorStep revoke({
    required ConnectorAccount account,
    required DateTime now,
  }) {
    if (account.status == ConnectionStatus.revoked) {
      return ConnectorStep(
        account: account.copyWith(
          grantedTools: const [],
          clearPending: true,
          clearPendingExpiry: true,
        ),
        applied: true,
      );
    }
    return ConnectorStep(
      account: account.copyWith(
        status: ConnectionStatus.revoked,
        grantedTools: const [],
        clearPending: true,
        clearPendingExpiry: true,
        clearError: true,
      ),
      applied: true,
    );
  }

  ConnectorStep beginReconnect({
    required ConnectorAccount account,
    required String operationId,
    required List<ConnectorScope> requestedScopes,
    required Uri link,
    required DateTime now,
  }) {
    if (account.status != ConnectionStatus.active &&
        account.status != ConnectionStatus.inactive) {
      return ConnectorStep(account: account, applied: false);
    }
    if (requestedScopes.isEmpty) {
      return ConnectorStep(
        account: account,
        applied: false,
        errorCode: 'TOOL_NOT_ALLOWED',
      );
    }
    final expiresAt = now.add(connectLinkTtl);
    return ConnectorStep(
      account: account.copyWith(
        status: ConnectionStatus.pending,
        grantedTools: const [],
        clearSync: true,
        pendingOperationId: operationId,
        pendingLinkExpiresAt: expiresAt,
        clearError: true,
      ),
      applied: true,
      operation: ConnectOperation(
        id: operationId,
        providerId: account.providerId,
        accountId: account.id,
        alias: account.alias,
        issuedAt: now,
        expiresAt: expiresAt,
        requestedScopes: List<ConnectorScope>.unmodifiable(requestedScopes),
        link: link,
        status: ConnectionStatus.pending,
      ),
    );
  }

  ConnectorStep fail({
    required ConnectorAccount account,
    required ConnectOperation operation,
    required String errorCode,
    required DateTime now,
  }) {
    if (account.status != ConnectionStatus.pending ||
        account.pendingOperationId != operation.id) {
      return ConnectorStep(account: account, applied: false);
    }
    final status = errorCode == 'CONNECTION_EXPIRED'
        ? ConnectionStatus.expired
        : ConnectionStatus.failed;
    final closed = _close(account, status, errorCode);
    return ConnectorStep(
      account: closed.account,
      applied: true,
      errorCode: errorCode,
    );
  }

  bool _linkStillLive(ConnectorAccount account, DateTime now) {
    if (account.status != ConnectionStatus.pending) return false;
    final expiresAt = account.pendingLinkExpiresAt;
    if (expiresAt == null) return true;
    return now.isBefore(expiresAt);
  }

  ConnectorStep _close(
    ConnectorAccount account,
    ConnectionStatus status,
    String errorCode,
  ) {
    return ConnectorStep(
      account: account.copyWith(
        status: status,
        grantedTools: const [],
        clearPending: true,
        clearPendingExpiry: true,
        errorCode: errorCode,
      ),
      applied: false,
      errorCode: errorCode,
    );
  }
}
