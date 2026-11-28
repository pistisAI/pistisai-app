import 'connector_models.dart';

/// Pure account lifecycle for Connector Center.
///
/// Tools are authorized only for [ConnectorAccountStatus.connected] with at
/// least one granted scope. Every other state, including an unrecognized wire
/// value, stays closed.
class ConnectorStateMachine {
  static const Duration connectLinkTtl = Duration(minutes: 10);

  const ConnectorStateMachine();

  ConnectorAccountStatus parseStatus(String? wire) {
    switch (wire) {
      case ConnectorWireStatus.unlinked:
        return ConnectorAccountStatus.unlinked;
      case ConnectorWireStatus.linkPending:
        return ConnectorAccountStatus.linkPending;
      case ConnectorWireStatus.connected:
        return ConnectorAccountStatus.connected;
      case ConnectorWireStatus.degraded:
        return ConnectorAccountStatus.degraded;
      case ConnectorWireStatus.expired:
        return ConnectorAccountStatus.expired;
      case ConnectorWireStatus.revoked:
        return ConnectorAccountStatus.revoked;
      default:
        return ConnectorAccountStatus.unlinked;
    }
  }

  bool toolsAuthorizedFor(
    ConnectorAccountStatus status,
    List<String> toolIds,
  ) {
    return status == ConnectorAccountStatus.connected && toolIds.isNotEmpty;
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
          status: ConnectorAccountStatus.unlinked,
        );
    if (alias.trim().isEmpty || requestedScopes.isEmpty) {
      return ConnectorStep(
        account: current,
        applied: false,
        error: alias.trim().isEmpty
            ? ConnectorWireError.invalidTransition
            : ConnectorWireError.scopeDenied,
      );
    }
    if (_linkStillLive(current, now)) {
      return ConnectorStep(
        account: current,
        applied: false,
        error: ConnectorWireError.alreadyPending,
      );
    }
    const openable = {
      ConnectorAccountStatus.unlinked,
      ConnectorAccountStatus.linkPending,
      ConnectorAccountStatus.expired,
      ConnectorAccountStatus.revoked,
      ConnectorAccountStatus.degraded,
    };
    if (!openable.contains(current.status)) {
      return ConnectorStep(
        account: current,
        applied: false,
        error: ConnectorWireError.invalidTransition,
      );
    }

    final expiresAt = now.add(connectLinkTtl);
    final trimmed = alias.trim();
    return ConnectorStep(
      account: current.copyWith(
        alias: trimmed,
        status: ConnectorAccountStatus.linkPending,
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
        status: ConnectorAccountStatus.linkPending,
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
    if (account.status != ConnectorAccountStatus.linkPending ||
        account.pendingOperationId != operation.id) {
      return ConnectorStep(
        account: account,
        applied: false,
        error: ConnectorWireError.invalidTransition,
      );
    }
    if (!now.isBefore(operation.expiresAt)) {
      return _close(
        account,
        ConnectorAccountStatus.expired,
        ConnectorWireError.linkExpired,
      );
    }
    final offered = {for (final scope in offeredScopes) scope.id};
    final requested = {for (final scope in operation.requestedScopes) scope.id};
    final allowed = grantedScopes.isNotEmpty &&
        grantedScopes.every(
          (scope) => offered.contains(scope.id) && requested.contains(scope.id),
        );
    if (!allowed) {
      return _close(
        account,
        ConnectorAccountStatus.unlinked,
        ConnectorWireError.scopeDenied,
      );
    }
    return ConnectorStep(
      account: account.copyWith(
        status: ConnectorAccountStatus.connected,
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
        error: ConnectorWireError.failClosed,
      );
    }
    return ConnectorStep(
      account: account.copyWith(lastSuccessfulSync: at, clearError: true),
      applied: true,
    );
  }

  ConnectorStep markDegraded({
    required ConnectorAccount account,
    required DateTime now,
  }) {
    if (account.status != ConnectorAccountStatus.connected) {
      return ConnectorStep(
        account: account,
        applied: false,
        error: ConnectorWireError.invalidTransition,
      );
    }
    return ConnectorStep(
      account: account.copyWith(
        status: ConnectorAccountStatus.degraded,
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
    if (account.status == ConnectorAccountStatus.revoked) {
      return ConnectorStep(
        account: account.copyWith(
          grantedTools: const [],
          clearPending: true,
          clearPendingExpiry: true,
        ),
        applied: true,
      );
    }
    const revocable = {
      ConnectorAccountStatus.connected,
      ConnectorAccountStatus.degraded,
      ConnectorAccountStatus.linkPending,
      ConnectorAccountStatus.expired,
    };
    if (!revocable.contains(account.status)) {
      return ConnectorStep(
        account: account,
        applied: false,
        error: ConnectorWireError.invalidTransition,
      );
    }
    return ConnectorStep(
      account: account.copyWith(
        status: ConnectorAccountStatus.revoked,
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
    if (account.status != ConnectorAccountStatus.connected &&
        account.status != ConnectorAccountStatus.degraded) {
      return ConnectorStep(
        account: account,
        applied: false,
        error: ConnectorWireError.invalidTransition,
      );
    }
    if (requestedScopes.isEmpty) {
      return ConnectorStep(
        account: account,
        applied: false,
        error: ConnectorWireError.scopeDenied,
      );
    }
    final expiresAt = now.add(connectLinkTtl);
    return ConnectorStep(
      account: account.copyWith(
        status: ConnectorAccountStatus.linkPending,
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
        status: ConnectorAccountStatus.linkPending,
      ),
    );
  }

  ConnectorStep fail({
    required ConnectorAccount account,
    required ConnectOperation operation,
    required ConnectorWireError error,
    required DateTime now,
  }) {
    if (account.status != ConnectorAccountStatus.linkPending ||
        account.pendingOperationId != operation.id) {
      return ConnectorStep(
        account: account,
        applied: false,
        error: ConnectorWireError.invalidTransition,
      );
    }
    if (error == ConnectorWireError.alreadyPending ||
        error == ConnectorWireError.invalidTransition) {
      return ConnectorStep(
        account: account,
        applied: false,
        error: ConnectorWireError.invalidTransition,
      );
    }
    final status = error == ConnectorWireError.linkExpired
        ? ConnectorAccountStatus.expired
        : ConnectorAccountStatus.unlinked;
    final closed = _close(account, status, error);
    return ConnectorStep(
      account: closed.account,
      applied: true,
      error: error,
    );
  }

  bool _linkStillLive(ConnectorAccount account, DateTime now) {
    if (account.status != ConnectorAccountStatus.linkPending) return false;
    final expiresAt = account.pendingLinkExpiresAt;
    if (expiresAt == null) return true;
    return now.isBefore(expiresAt);
  }

  ConnectorStep _close(
    ConnectorAccount account,
    ConnectorAccountStatus status,
    ConnectorWireError error,
  ) {
    return ConnectorStep(
      account: account.copyWith(
        status: status,
        grantedTools: const [],
        clearPending: true,
        clearPendingExpiry: true,
        error: error,
      ),
      applied: false,
      error: error,
    );
  }
}
