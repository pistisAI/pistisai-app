/// What the Connector Center screen drives for IMAP mailboxes (#1124).
///
/// Several mailboxes per person, each its own account: its own stable id, its
/// own credential in secure storage, its own read-only/drafts setting, its own
/// drafts. Nothing connects until the person presses "Connect", and a
/// credential is stored only after a sign-in with it worked. The default is
/// read-only; drafts are an extra switch per account, and there is no way to
/// send.
///
/// Reading mail for a given account is `service.read(accountId, 'mail.list')`
/// and `service.read(accountId, 'mail.read', params: {'id': ...})`; [listMail]
/// and [readMail] are thin wrappers for that.
library;

import 'package:uuid/uuid.dart';

import '../connector_models.dart';
import '../connector_runtime.dart';
import 'imap_account_index.dart';
import 'imap_connection_settings.dart';
import 'imap_connector_adapter.dart';
import 'imap_connector_client.dart';
import 'imap_mail_session.dart';

enum ImapConnectOutcome {
  connected,
  invalidSettings,

  /// The same server, port and username is already connected as an account.
  alreadyConnected,

  /// The account limit is reached; disconnect a mailbox to add another.
  limitReached,
  failed,
}

class ImapConnectResult {
  final ImapConnectOutcome outcome;

  /// Why a failed attempt failed, when the server was involved.
  final ImapFailure? failure;

  /// The new account's id when [outcome] is [ImapConnectOutcome.connected].
  final String? accountId;

  const ImapConnectResult(this.outcome, [this.failure, this.accountId]);
}

class ImapConnectorController {
  ImapConnectorController({
    required this.service,
    required this.client,
    required this.vault,
    ImapAccountIndex? index,
    this.accountLimit = defaultAccountLimit,
    this.operationId = _newOperationId,
    this.newAccountId = _newAccountId,
  }) : index = index ?? InMemoryImapAccountIndex();

  /// Mailboxes a person may connect. The free plan entitles 3 (Q35). This is
  /// a local limit on this device, not billing.
  static const int defaultAccountLimit = 3;

  /// The id the first IMAP release gave its one mailbox. An account stored
  /// under it keeps working: it is listed and keeps its credential. New
  /// accounts get their own ids.
  static const String legacyAccountId = 'imap-primary';

  /// Kept for code written for the single-mailbox release.
  static const String accountId = legacyAccountId;

  final ConnectorService service;
  final ImapConnectorClient client;
  final ConnectorCredentialVault vault;
  final ImapAccountIndex index;
  final int accountLimit;
  final String Function() operationId;
  final String Function() newAccountId;

  static String _newOperationId() => const Uuid().v4();
  static String _newAccountId() => 'imap-${const Uuid().v4()}';

  Future<void>? _tail;

  /// Run [action] after earlier changes finished, so two quick presses cannot
  /// both pass the limit check.
  Future<T> _serialized<T>(Future<T> Function() action) {
    final previous = _tail;
    final result = previous == null
        ? action()
        : previous.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  /// Account ids on this device. The first read on a device that has only the
  /// single mailbox of the first release adds that account to the index
  /// (migration); its credential and settings stay where they are.
  Future<List<String>> _ids() async {
    try {
      final stored = await index.read();
      if (stored != null) return stored;
      final ids = <String>[];
      final legacy = await service.store.load(legacyAccountId);
      if (legacy != null && _occupiesSlot(legacy)) ids.add(legacyAccountId);
      await index.write(ids);
      return ids;
    } catch (_) {
      // Unreadable storage: show nothing rather than overwrite the list.
      return const [];
    }
  }

  static bool _occupiesSlot(ConnectorAccount account) =>
      account.status != ConnectionStatus.inactive &&
      account.status != ConnectionStatus.revoked;

  /// Every mailbox account that is not closed, in the order it was added.
  Future<List<ConnectorAccount>> accounts() async {
    final result = <ConnectorAccount>[];
    for (final id in await _ids()) {
      final account = await service.store.load(id);
      if (account != null &&
          account.providerId == ImapConnectorAdapter.id &&
          _occupiesSlot(account)) {
        result.add(account);
      }
    }
    return result;
  }

  /// One account. With no [id], the first one (what the single-mailbox
  /// release called "the account").
  Future<ConnectorAccount?> account([String? id]) async {
    final all = await accounts();
    if (id == null) return all.isEmpty ? null : all.first;
    for (final account in all) {
      if (account.id == id) return account;
    }
    return null;
  }

  Future<bool> limitReached() async =>
      (await accounts()).length >= accountLimit;

  Future<String?> _resolve(String? id) async => id ?? (await account())?.id;

  /// True while the account is active and the draft scope is granted.
  Future<bool> draftsEnabled([String? id]) async {
    final target = await _resolve(id);
    if (target == null) return false;
    final current = await account(target);
    if (current == null || current.status != ConnectionStatus.active) {
      return false;
    }
    final granted = current.grantedTools.any(
      (tool) => tool.id == ImapConnectorAdapter.draftTool,
    );
    return granted && await service.store.writesEnabled(target);
  }

  /// `mail.list` for one account.
  Future<ConnectorOutcome> listMail(String id, {int? limit}) =>
      service.read(
        id,
        ImapConnectorAdapter.listTool,
        params: {'limit': ?limit},
      );

  /// `mail.read` for one account.
  Future<ConnectorOutcome> readMail(String id, String messageId) =>
      service.read(
        id,
        ImapConnectorAdapter.readTool,
        params: {'id': messageId},
      );

  /// Sign in once and sign out, to check the settings. Stores nothing.
  Future<ImapTestResult> test(ImapConnectionSettings settings) =>
      client.test(settings);

  Future<bool> _duplicate(
    ImapConnectionSettings settings,
    List<String> ids,
  ) async {
    for (final id in ids) {
      final stored = ImapConnectionSettings.tryParse(await vault.read(id));
      if (stored == null) continue;
      if (stored.host.trim().toLowerCase() ==
              settings.host.trim().toLowerCase() &&
          stored.port == settings.port &&
          stored.username.trim().toLowerCase() ==
              settings.username.trim().toLowerCase()) {
        return true;
      }
    }
    return false;
  }

  /// Test, then store the credential and activate a new account. Read-only
  /// unless [allowDrafts]. Refused when the limit is reached or the same
  /// mailbox is already connected.
  Future<ImapConnectResult> connect(
    ImapConnectionSettings settings, {
    bool allowDrafts = false,
  }) => _serialized(() => _connect(settings, allowDrafts));

  Future<ImapConnectResult> _connect(
    ImapConnectionSettings settings,
    bool allowDrafts,
  ) async {
    if (!settings.isValid) {
      return const ImapConnectResult(ImapConnectOutcome.invalidSettings);
    }
    final current = await accounts();
    if (current.length >= accountLimit) {
      return const ImapConnectResult(ImapConnectOutcome.limitReached);
    }
    if (await _duplicate(settings, [for (final a in current) a.id])) {
      return const ImapConnectResult(ImapConnectOutcome.alreadyConnected);
    }

    final tested = await client.test(settings);
    if (!tested.ok) {
      return ImapConnectResult(ImapConnectOutcome.failed, tested.failure);
    }

    final id = newAccountId();
    Future<ImapConnectResult> abandon() async {
      await service.revoke(id);
      await service.setWritesEnabled(id, false);
      await client.drafts.clear(id);
      return const ImapConnectResult(ImapConnectOutcome.failed);
    }

    await service.setWritesEnabled(id, allowDrafts);
    final scopes = allowDrafts
        ? ImapConnectorAdapter.scopes.toSet()
        : ImapConnectorAdapter.readScopes.toSet();
    final begun = await service.beginConnect(
      accountId: id,
      operationId: operationId(),
      alias: settings.username.trim(),
      scopes: scopes,
    );
    final operation = begun.operation;
    if (!begun.applied || operation == null) return abandon();
    final done = await service.completeConnect(
      accountId: id,
      operation: operation,
      grantedScopes: operation.requestedScopes,
      credential: settings.toCredential(),
    );
    if (!done.applied || done.account.status != ConnectionStatus.active) {
      return abandon();
    }
    await index.write([...await _ids(), id]);
    return ImapConnectResult(ImapConnectOutcome.connected, null, id);
  }

  /// Turn drafts on or off for one connected account (the first one when
  /// [id] is null). Off applies at once. On re-authorizes locally with the
  /// stored credential; the person is not asked for the password again and no
  /// server is contacted.
  Future<bool> setDraftsAllowed(bool allowed, {String? id}) =>
      _serialized(() async {
        final target = await _resolve(id);
        if (target == null) return false;
        final current = await account(target);
        if (current == null || current.status != ConnectionStatus.active) {
          return false;
        }
        if (!allowed) {
          await service.setWritesEnabled(target, false);
          return true;
        }
        final credential = await vault.read(target);
        if (credential == null) return false;
        await service.setWritesEnabled(target, true);
        final step = await service.reconnect(
          accountId: target,
          operationId: operationId(),
          scopes: ImapConnectorAdapter.scopes.toSet(),
        );
        final operation = step.operation;
        if (!step.applied || operation == null) {
          await service.setWritesEnabled(target, false);
          return false;
        }
        final done = await service.completeConnect(
          accountId: target,
          operation: operation,
          grantedScopes: operation.requestedScopes,
          credential: credential,
        );
        return done.applied && done.account.status == ConnectionStatus.active;
      });

  /// Close one account and delete its stored credential and drafts (the first
  /// account when [id] is null). Other accounts are untouched. Works without
  /// any network: the credential is gone from this device either way.
  Future<void> revoke({String? id}) => _serialized(() async {
    final target = await _resolve(id);
    if (target == null) return;
    await service.revoke(target);
    await service.setWritesEnabled(target, false);
    await client.drafts.clear(target);
    await index.write([
      for (final known in await _ids())
        if (known != target) known,
    ]);
  });
}
