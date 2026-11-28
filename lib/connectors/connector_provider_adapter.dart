import 'connector_models.dart';
import 'connector_state_machine.dart';

/// One provider behind the connector front door.
///
/// Adapters declare scopes and revocation. They do not open a network
/// connection in this version.
abstract class ConnectorProviderAdapter {
  String get providerId;
  String get displayName;
  bool get readOnly;
  bool get canSend;
  List<ConnectorScope> get offeredScopes;

  ConnectorStep beginConnect({
    required ConnectorStateMachine machine,
    ConnectorAccount? existing,
    required String accountId,
    required String operationId,
    required String alias,
    required DateTime now,
    Set<ConnectorScope>? scopes,
  });

  ConnectorStep revoke({
    required ConnectorStateMachine machine,
    required ConnectorAccount account,
    required DateTime now,
  });
}
