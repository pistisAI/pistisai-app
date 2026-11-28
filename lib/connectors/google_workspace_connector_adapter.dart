import 'connector_models.dart';
import 'connector_provider_adapter.dart';
import 'connector_state_machine.dart';

/// Read-only Google Workspace adapter.
///
/// [beginConnect] records a local placeholder link. It does not open OAuth,
/// contact Google, or send mail.
class GoogleWorkspaceConnectorAdapter implements ConnectorProviderAdapter {
  static const String id = 'google-workspace';

  static const List<ConnectorScope> scopes = [
    ConnectorScope(
      id: 'gmail.readonly',
      toolId: 'gmail.list_messages',
      label: 'Read mail',
    ),
    ConnectorScope(
      id: 'calendar.readonly',
      toolId: 'calendar.list_events',
      label: 'Read calendar',
    ),
  ];

  const GoogleWorkspaceConnectorAdapter();

  @override
  String get providerId => id;

  @override
  String get displayName => 'Google Workspace';

  @override
  bool get readOnly => offeredScopes.every(_isReadOnlyScope);

  @override
  bool get canSend => false;

  @override
  List<ConnectorScope> get offeredScopes => scopes;

  /// Placeholder the app can show later. Not an OAuth endpoint.
  Uri placeholderLink(String operationId) {
    return Uri(
      scheme: 'pistisai-local',
      host: 'connector',
      path: '/google-workspace/$operationId',
    );
  }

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
        account: existing ??
            ConnectorAccount(
              id: accountId,
              providerId: providerId,
              alias: alias,
              status: ConnectorAccountStatus.unlinked,
            ),
        applied: false,
        error: ConnectorWireError.scopeDenied,
      );
    }
    return machine.issueLink(
      account: existing,
      providerId: providerId,
      accountId: accountId,
      operationId: operationId,
      alias: alias,
      requestedScopes: requested,
      link: placeholderLink(operationId),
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

  List<ConnectorScope>? _requested(Set<ConnectorScope>? scopes) {
    if (scopes == null) return offeredScopes;
    if (scopes.isEmpty) return null;
    final offeredIds = {for (final scope in offeredScopes) scope.id};
    if (scopes.any((scope) => !offeredIds.contains(scope.id))) return null;
    return [
      for (final scope in offeredScopes)
        if (scopes.contains(scope)) scope,
    ];
  }

  static bool _isReadOnlyScope(ConnectorScope scope) {
    final id = scope.id.toLowerCase();
    const blocked = [
      'send',
      'modify',
      'delete',
      'write',
      'insert',
      'compose',
      'update',
    ];
    if (blocked.any(id.contains)) return false;
    return id.endsWith('.readonly');
  }
}
