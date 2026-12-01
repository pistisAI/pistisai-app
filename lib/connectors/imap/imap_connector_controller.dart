/// What the Connector Center screen drives for the IMAP mailbox (#1124).
///
/// One mailbox per device. Nothing connects until the person presses
/// "Connect", and the credential is stored only after a sign-in with it
/// worked. The default is read-only; drafts are an extra switch, and there is
/// no way to send.
library;

import 'package:uuid/uuid.dart';

import '../connector_models.dart';
import '../connector_runtime.dart';
import 'imap_connection_settings.dart';
import 'imap_connector_adapter.dart';
import 'imap_connector_client.dart';
import 'imap_mail_session.dart';

enum ImapConnectOutcome { connected, invalidSettings, alreadyConnected, failed }

class ImapConnectResult {
  final ImapConnectOutcome outcome;

  /// Why a failed attempt failed, when the server was involved.
  final ImapFailure? failure;

  const ImapConnectResult(this.outcome, [this.failure]);
}

class ImapConnectorController {
  ImapConnectorController({
    required this.service,
    required this.client,
    required this.vault,
    this.operationId = _newOperationId,
  });

  /// The one mailbox slot.
  static const String accountId = 'imap-primary';

  final ConnectorService service;
  final ImapConnectorClient client;
  final ConnectorCredentialVault vault;
  final String Function() operationId;

  static String _newOperationId() => const Uuid().v4();

  Future<ConnectorAccount?> account() => service.store.load(accountId);

  /// True while the account is active and the draft scope is granted.
  Future<bool> draftsEnabled() async {
    final current = await account();
    if (current == null || current.status != ConnectionStatus.active) {
      return false;
    }
    final granted = current.grantedTools.any(
      (tool) => tool.id == ImapConnectorAdapter.draftTool,
    );
    return granted && await service.store.writesEnabled(accountId);
  }

  /// Sign in once and sign out, to check the settings. Stores nothing.
  Future<ImapTestResult> test(ImapConnectionSettings settings) =>
      client.test(settings);

  /// Test, then store the credential and activate the account. Read-only
  /// unless [allowDrafts].
  Future<ImapConnectResult> connect(
    ImapConnectionSettings settings, {
    bool allowDrafts = false,
  }) async {
    if (!settings.isValid) {
      return const ImapConnectResult(ImapConnectOutcome.invalidSettings);
    }
    final existing = await account();
    if (existing != null && existing.status == ConnectionStatus.active) {
      return const ImapConnectResult(ImapConnectOutcome.alreadyConnected);
    }
    if (existing != null && existing.status == ConnectionStatus.pending) {
      // A half-finished connect from an earlier run.
      await service.revoke(accountId);
    }

    final tested = await client.test(settings);
    if (!tested.ok) {
      return ImapConnectResult(ImapConnectOutcome.failed, tested.failure);
    }

    await service.setWritesEnabled(accountId, allowDrafts);
    final scopes = allowDrafts
        ? ImapConnectorAdapter.scopes.toSet()
        : ImapConnectorAdapter.readScopes.toSet();
    final begun = await service.beginConnect(
      accountId: accountId,
      operationId: operationId(),
      alias: settings.username.trim(),
      scopes: scopes,
    );
    final operation = begun.operation;
    if (!begun.applied || operation == null) {
      return const ImapConnectResult(ImapConnectOutcome.failed);
    }
    final done = await service.completeConnect(
      accountId: accountId,
      operation: operation,
      grantedScopes: operation.requestedScopes,
      credential: settings.toCredential(),
    );
    final active =
        done.applied && done.account.status == ConnectionStatus.active;
    return active
        ? const ImapConnectResult(ImapConnectOutcome.connected)
        : const ImapConnectResult(ImapConnectOutcome.failed);
  }

  /// Turn drafts on or off for the connected account. Off applies at once.
  /// On re-authorizes locally with the stored credential; the person is not
  /// asked for the password again and no server is contacted.
  Future<bool> setDraftsAllowed(bool allowed) async {
    final current = await account();
    if (current == null || current.status != ConnectionStatus.active) {
      return false;
    }
    if (!allowed) {
      await service.setWritesEnabled(accountId, false);
      return true;
    }
    final credential = await vault.read(accountId);
    if (credential == null) return false;
    await service.setWritesEnabled(accountId, true);
    final step = await service.reconnect(
      accountId: accountId,
      operationId: operationId(),
      scopes: ImapConnectorAdapter.scopes.toSet(),
    );
    final operation = step.operation;
    if (!step.applied || operation == null) {
      await service.setWritesEnabled(accountId, false);
      return false;
    }
    final done = await service.completeConnect(
      accountId: accountId,
      operation: operation,
      grantedScopes: operation.requestedScopes,
      credential: credential,
    );
    return done.applied && done.account.status == ConnectionStatus.active;
  }

  /// Close the account and delete the stored credential and drafts. Works
  /// without any network: the credential is gone from this device either way.
  Future<void> revoke() async {
    await service.revoke(accountId);
    await service.setWritesEnabled(accountId, false);
    await client.drafts.clear(accountId);
  }
}
