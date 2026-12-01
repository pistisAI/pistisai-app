import '../connector_models.dart';
import '../connector_provider_adapter.dart';
import '../connector_state_machine.dart';

/// Local IMAP adapter (#1124): the person's own mailbox, their own mailbox
/// credentials held on this device, no OAuth and no cloud middleman.
///
/// Scopes: `mail.list` and `mail.read` (read) and `mail.draft` (write, drafts
/// kept inside the app). There is no send scope: this adapter cannot send
/// mail, and [canSend] is false. Writes stay off until a person turns them on
/// for the account, so the default configuration is read-only.
class ImapConnectorAdapter implements ConnectorProviderAdapter {
  static const String id = 'imap';
  static const String listTool = 'mail.list';
  static const String readTool = 'mail.read';
  static const String draftTool = 'mail.draft';

  static const ConnectorScope listScope = ConnectorScope(
    id: 'imap.mail.list',
    toolId: listTool,
    label: 'List recent mail',
  );
  static const ConnectorScope readScope = ConnectorScope(
    id: 'imap.mail.read',
    toolId: readTool,
    label: 'Read a message',
  );
  static const ConnectorScope draftScope = ConnectorScope(
    id: 'imap.mail.draft',
    toolId: draftTool,
    label: 'Create drafts in the app',
    access: ConnectorAccess.write,
  );

  static const List<ConnectorScope> scopes = [listScope, readScope, draftScope];

  /// What a new account is asked for before a person turns writes on.
  static const List<ConnectorScope> readScopes = [listScope, readScope];

  const ImapConnectorAdapter();

  @override
  String get providerId => id;

  @override
  String get displayName => 'IMAP mailbox';

  @override
  bool get readOnly =>
      offeredScopes.every((scope) => scope.access == ConnectorAccess.read);

  @override
  bool get canSend => false;

  @override
  List<ConnectorScope> get offeredScopes => scopes;

  /// Local marker the runtime needs for a connect operation. Not a URL anyone
  /// opens: there is no sign-in page, the person types their own credentials.
  Uri localLink(String operationId) => Uri(
    scheme: 'pistisai-local',
    host: 'connector',
    path: '/imap/$operationId',
  );

  @override
  ConnectorStep beginConnect({
    required ConnectorStateMachine machine,
    ConnectorAccount? existing,
    required String accountId,
    required String operationId,
    required String alias,
    required DateTime now,
    Set<ConnectorScope>? scopes,
  }) {
    final requested = _requested(scopes);
    if (requested == null) {
      return ConnectorStep(
        account:
            existing ??
            ConnectorAccount(
              id: accountId,
              providerId: providerId,
              alias: alias,
              status: ConnectionStatus.inactive,
            ),
        applied: false,
        errorCode: 'TOOL_NOT_ALLOWED',
      );
    }
    return machine.issueLink(
      account: existing,
      providerId: providerId,
      accountId: accountId,
      operationId: operationId,
      alias: alias,
      requestedScopes: requested,
      link: localLink(operationId),
      now: now,
    );
  }

  @override
  ConnectorStep revoke({
    required ConnectorStateMachine machine,
    required ConnectorAccount account,
    required DateTime now,
  }) {
    return machine.revoke(account: account, now: now);
  }

  List<ConnectorScope>? _requested(Set<ConnectorScope>? requested) {
    if (requested == null) return readScopes;
    if (requested.isEmpty) return null;
    final offeredIds = {for (final scope in offeredScopes) scope.id};
    if (requested.any((scope) => !offeredIds.contains(scope.id))) return null;
    return [
      for (final scope in offeredScopes)
        if (requested.contains(scope)) scope,
    ];
  }
}
