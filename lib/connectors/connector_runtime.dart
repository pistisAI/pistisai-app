/// Provider-independent runtime for connector adapters (#1124).
///
/// The service owns the rules; a provider only supplies a [ConnectorClient]
/// (the network part). Nothing here opens a connection, so no host is
/// contacted until a real client is wired in behind an opt-in setting.
///
/// Rules, all fail closed:
/// - An account is read-only until a person turns writes on for it.
/// - A tool runs only when the account is active, the scope that grants it was
///   authorized, and the account setting allows that access level.
/// - Every [ConnectorAccess.send] asks the approval gate first, once per
///   send. There is no setting that skips it.
/// - Revoking closes the account and deletes the credential even when the
///   provider cannot be reached.
library;

import '../services/approval_gate_service.dart';
import 'connector_models.dart';
import 'connector_provider_adapter.dart';
import 'connector_state_machine.dart';

/// Credentials for one account. Implementations must use secure storage;
/// the value is never logged or kept in preferences.
abstract class ConnectorCredentialVault {
  Future<void> write(String accountId, String secret);
  Future<String?> read(String accountId);
  Future<void> delete(String accountId);
}

/// Where accounts and their per-account settings are kept.
abstract class ConnectorAccountStore {
  Future<ConnectorAccount?> load(String accountId);
  Future<void> save(ConnectorAccount account);

  /// False when nothing was saved: read-only is the default.
  Future<bool> writesEnabled(String accountId);
  Future<void> setWritesEnabled(String accountId, bool enabled);
}

/// One tool call a client executes.
class ConnectorRequest {
  final String toolId;
  final ConnectorAccess access;
  final Map<String, Object?> params;

  const ConnectorRequest({
    required this.toolId,
    required this.access,
    this.params = const {},
  });
}

class ConnectorResult {
  final bool ok;
  final String? errorCode;
  final Object? data;

  const ConnectorResult.success([this.data])
      : ok = true,
        errorCode = null;

  const ConnectorResult.failure(this.errorCode)
      : ok = false,
        data = null;
}

/// The provider-specific network part. A real one is added behind an opt-in
/// setting together with its host in the privacy text.
abstract class ConnectorClient {
  Uri authorizationLink(String operationId, List<ConnectorScope> scopes);

  /// Ask the provider to drop the grant. Return false or throw when it could
  /// not; the service still closes the account locally.
  Future<bool> revokeRemote(String accountId, String credential);

  Future<ConnectorResult> execute(
    String accountId,
    String credential,
    ConnectorRequest request,
  );
}

/// Outcome of a service call. [errorCode] uses the wire error vocabulary.
class ConnectorOutcome {
  final bool ok;
  final String? errorCode;
  final Object? data;

  /// Only for revoke: the provider confirmed the grant is gone.
  final bool remoteRevoked;

  /// True when the person denied (or did not answer) the approval.
  final bool denied;

  const ConnectorOutcome({
    required this.ok,
    this.errorCode,
    this.data,
    this.remoteRevoked = false,
    this.denied = false,
  });

  const ConnectorOutcome.refused(String code)
      : this(ok: false, errorCode: code);
}

class ConnectorService {
  final ConnectorProviderAdapter adapter;
  final ConnectorClient client;
  final ConnectorCredentialVault vault;
  final ConnectorAccountStore store;
  final ApprovalGateService gate;
  final ConnectorStateMachine machine;
  final DateTime Function() clock;

  const ConnectorService({
    required this.adapter,
    required this.client,
    required this.vault,
    required this.store,
    required this.gate,
    this.machine = const ConnectorStateMachine(),
    this.clock = DateTime.now,
  });

  /// Turn writes on or off for one account. Turning them on does not widen
  /// what the provider granted; the person must also authorize a write scope
  /// (connect or reconnect). Turning them off applies at the next call.
  Future<void> setWritesEnabled(String accountId, bool enabled) =>
      store.setWritesEnabled(accountId, enabled);

  /// Scopes a connect may request: read scopes, plus write and send scopes
  /// only when the account allows writes.
  Future<List<ConnectorScope>> scopesAllowedFor(String accountId) async {
    final writes = await store.writesEnabled(accountId);
    return [
      for (final scope in adapter.offeredScopes)
        if (scope.access == ConnectorAccess.read || writes) scope,
    ];
  }

  Future<ConnectorStep> beginConnect({
    required String accountId,
    required String operationId,
    required String alias,
    Set<ConnectorScope>? scopes,
  }) async {
    final existing = await store.load(accountId);
    final allowed = await scopesAllowedFor(accountId);
    final allowedIds = {for (final s in allowed) s.id};
    final requested = scopes ?? allowed.toSet();
    if (requested.isEmpty || requested.any((s) => !allowedIds.contains(s.id))) {
      return ConnectorStep(
        account: existing ??
            ConnectorAccount(
              id: accountId,
              providerId: adapter.providerId,
              alias: alias,
              status: ConnectionStatus.inactive,
            ),
        applied: false,
        errorCode: 'TOOL_NOT_ALLOWED',
      );
    }
    final step = adapter.beginConnect(
      machine: machine,
      existing: existing,
      accountId: accountId,
      operationId: operationId,
      alias: alias,
      now: clock(),
      scopes: requested,
    );
    if (step.applied) await store.save(step.account);
    return step;
  }

  /// Re-authorize an active or inactive account, for example to add a scope.
  Future<ConnectorStep> reconnect({
    required String accountId,
    required String operationId,
    Set<ConnectorScope>? scopes,
  }) async {
    final account = await store.load(accountId);
    if (account == null || account.providerId != adapter.providerId) {
      return ConnectorStep(
        account: account ??
            ConnectorAccount(
              id: accountId,
              providerId: adapter.providerId,
              alias: '',
              status: ConnectionStatus.inactive,
            ),
        applied: false,
        errorCode: 'CONNECTION_REQUIRED',
      );
    }
    final allowed = await scopesAllowedFor(accountId);
    final allowedIds = {for (final s in allowed) s.id};
    final requested = scopes ?? allowed.toSet();
    if (requested.isEmpty || requested.any((s) => !allowedIds.contains(s.id))) {
      return ConnectorStep(
        account: account,
        applied: false,
        errorCode: 'TOOL_NOT_ALLOWED',
      );
    }
    final list = [
      for (final s in adapter.offeredScopes)
        if (requested.contains(s)) s,
    ];
    final step = machine.beginReconnect(
      account: account,
      operationId: operationId,
      requestedScopes: list,
      link: client.authorizationLink(operationId, list),
      now: clock(),
    );
    if (step.applied) await store.save(step.account);
    return step;
  }

  /// Finish a connect once the person authorized. The credential is stored
  /// only when the account becomes active; any other outcome deletes it.
  Future<ConnectorStep> completeConnect({
    required String accountId,
    required ConnectOperation operation,
    required List<ConnectorScope> grantedScopes,
    required String credential,
  }) async {
    final account = await store.load(accountId);
    if (account == null) {
      await vault.delete(accountId);
      return ConnectorStep(
        account: ConnectorAccount(
          id: accountId,
          providerId: adapter.providerId,
          alias: operation.alias,
          status: ConnectionStatus.inactive,
        ),
        applied: false,
        errorCode: 'CONNECTION_REQUIRED',
      );
    }
    final writes = await store.writesEnabled(accountId);
    final beyondSetting =
        !writes && grantedScopes.any((s) => s.access != ConnectorAccess.read);
    final step = beyondSetting
        ? machine.fail(
            account: account,
            operation: operation,
            errorCode: 'TOOL_NOT_ALLOWED',
            now: clock(),
          )
        : machine.complete(
            account: account,
            operation: operation,
            grantedScopes: grantedScopes,
            offeredScopes: adapter.offeredScopes,
            now: clock(),
          );
    await store.save(step.account);
    if (step.applied && step.account.status == ConnectionStatus.active) {
      await vault.write(accountId, credential);
    } else {
      await vault.delete(accountId);
    }
    return step;
  }

  /// Close the account locally first, then ask the provider to drop the
  /// grant. The credential is deleted whatever the provider answers.
  Future<ConnectorOutcome> revoke(String accountId) async {
    final account = await store.load(accountId);
    if (account == null) return const ConnectorOutcome.refused('NOT_FOUND');
    final credential = await vault.read(accountId);
    final step = adapter.revoke(
      machine: machine,
      account: account,
      now: clock(),
    );
    await store.save(step.account);
    await vault.delete(accountId);
    var remote = false;
    if (credential != null) {
      try {
        remote = await client.revokeRemote(accountId, credential);
      } catch (_) {
        remote = false;
      }
    }
    return ConnectorOutcome(ok: true, remoteRevoked: remote);
  }

  Future<ConnectorOutcome> read(
    String accountId,
    String toolId, {
    Map<String, Object?> params = const {},
  }) =>
      _run(accountId, toolId, ConnectorAccess.read, params);

  Future<ConnectorOutcome> write(
    String accountId,
    String toolId, {
    Map<String, Object?> params = const {},
  }) =>
      _run(accountId, toolId, ConnectorAccess.write, params);

  /// Send on a person's behalf. [summary] is what the approval card shows
  /// (who receives what); it is required so a person never approves blind.
  Future<ConnectorOutcome> send(
    String accountId,
    String toolId, {
    required String summary,
    Map<String, Object?> params = const {},
  }) async {
    if (summary.trim().isEmpty) {
      return const ConnectorOutcome.refused('INVALID_ARGUMENTS');
    }
    final denial = await _check(accountId, toolId, ConnectorAccess.send);
    if (denial != null) return ConnectorOutcome.refused(denial);
    final account = (await store.load(accountId))!;
    const denied =
        ConnectorOutcome(ok: false, errorCode: 'DENIED', denied: true);
    final ApprovalDecision decision;
    try {
      decision = await gate.requestApproval(
        CriticalAction(
          category: CriticalActionCategory.emailSend,
          title: 'Send with ${adapter.displayName}',
          summary: summary,
          details: {
            'provider': adapter.providerId,
            'account': account.alias,
            'tool': toolId,
          },
          actionType: 'send_email',
          requiresApproval: true,
        ),
      );
    } catch (_) {
      return denied;
    }
    if (decision.verdict != ApprovalVerdict.approved) return denied;
    // The account may have been revoked or switched to read-only while the
    // person was deciding.
    final stillAllowed = await _check(accountId, toolId, ConnectorAccess.send);
    if (stillAllowed != null) return ConnectorOutcome.refused(stillAllowed);
    return _execute(accountId, toolId, ConnectorAccess.send, params);
  }

  Future<ConnectorOutcome> _run(
    String accountId,
    String toolId,
    ConnectorAccess access,
    Map<String, Object?> params,
  ) async {
    final denial = await _check(accountId, toolId, access);
    if (denial != null) return ConnectorOutcome.refused(denial);
    return _execute(accountId, toolId, access, params);
  }

  /// Null when the call may proceed, else the wire error code.
  Future<String?> _check(
    String accountId,
    String toolId,
    ConnectorAccess access,
  ) async {
    final account = await store.load(accountId);
    if (account == null ||
        account.providerId != adapter.providerId ||
        !machine.toolsAuthorized(account)) {
      return 'CONNECTION_REQUIRED';
    }
    final scopes = [
      for (final s in adapter.offeredScopes)
        if (s.toolId == toolId) s,
    ];
    final granted = {for (final t in account.grantedTools) t.id};
    // The tool must be offered, granted, and declared at exactly this level.
    if (scopes.isEmpty ||
        !granted.contains(toolId) ||
        scopes.any((s) => s.access != access)) {
      return 'TOOL_NOT_ALLOWED';
    }
    if (access != ConnectorAccess.read &&
        !await store.writesEnabled(accountId)) {
      return 'READ_ONLY';
    }
    return null;
  }

  Future<ConnectorOutcome> _execute(
    String accountId,
    String toolId,
    ConnectorAccess access,
    Map<String, Object?> params,
  ) async {
    final credential = await vault.read(accountId);
    if (credential == null) {
      return const ConnectorOutcome.refused('CONNECTION_REQUIRED');
    }
    final ConnectorResult result;
    try {
      result = await client.execute(
        accountId,
        credential,
        ConnectorRequest(toolId: toolId, access: access, params: params),
      );
    } catch (_) {
      return const ConnectorOutcome.refused('PROVIDER_ERROR');
    }
    if (!result.ok) {
      return ConnectorOutcome.refused(result.errorCode ?? 'PROVIDER_ERROR');
    }
    final account = await store.load(accountId);
    if (account != null) {
      final synced = machine.recordSuccessfulSync(
        account: account,
        at: clock(),
      );
      if (synced.applied) await store.save(synced.account);
    }
    return ConnectorOutcome(ok: true, data: result.data);
  }
}
