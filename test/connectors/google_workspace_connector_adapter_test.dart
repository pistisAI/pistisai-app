import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/connector_models.dart';
import 'package:pistisai/connectors/connector_provider_adapter.dart';
import 'package:pistisai/connectors/connector_state_machine.dart';
import 'package:pistisai/connectors/google_workspace_connector_adapter.dart';

void main() {
  const adapter = GoogleWorkspaceConnectorAdapter();
  const machine = ConnectorStateMachine();
  final now = DateTime.utc(2026, 11, 28, 18, 0);

  test('the stub is read-only and cannot send', () {
    expect(adapter, isA<ConnectorProviderAdapter>());
    expect(adapter.providerId, 'google-workspace');
    expect(adapter.readOnly, isTrue);
    expect(adapter.canSend, isFalse);
    expect(adapter.offeredScopes, isNotEmpty);
    for (final scope in adapter.offeredScopes) {
      expect(scope.id.toLowerCase(), isNot(contains('send')));
      expect(scope.id.toLowerCase(), isNot(contains('write')));
      expect(scope.id.toLowerCase(), isNot(contains('modify')));
      expect(scope.id.toLowerCase(), isNot(contains('delete')));
      expect(scope.id.toLowerCase(), endsWith('.readonly'));
    }
  });

  test('beginConnect stores a local ten-minute placeholder, not an OAuth URL',
      () {
    final step = adapter.beginConnect(
      machine: machine,
      existing: null,
      accountId: 'acct-1',
      operationId: 'op-1',
      alias: 'Work mailbox',
      now: now,
    );

    expect(step.applied, isTrue);
    expect(step.account.status, ConnectorAccountStatus.linkPending);
    expect(machine.toolsAuthorized(step.account), isFalse);
    final link = step.operation!.link;
    expect(link.scheme, 'pistisai-local');
    expect(link.toString(), isNot(contains('http')));
    expect(link.toString().toLowerCase(), isNot(contains('oauth')));
    expect(link.toString().toLowerCase(), isNot(contains('googleapis')));
    expect(
      step.operation!.expiresAt.difference(step.operation!.issuedAt),
      ConnectorStateMachine.connectLinkTtl,
    );
  });

  test('a send scope is refused and revoke does not leave tools open', () {
    const send = ConnectorScope(
      id: 'gmail.send',
      toolId: 'gmail.send',
      label: 'Send mail',
    );
    final refused = adapter.beginConnect(
      machine: machine,
      existing: null,
      accountId: 'acct-1',
      operationId: 'op-send',
      alias: 'Work mailbox',
      now: now,
      scopes: {send},
    );
    expect(refused.applied, isFalse);
    expect(refused.error, ConnectorWireError.scopeDenied);
    expect(refused.operation, isNull);
    expect(machine.toolsAuthorized(refused.account), isFalse);

    final connected = ConnectorAccount(
      id: 'acct-1',
      providerId: adapter.providerId,
      alias: 'Work mailbox',
      status: ConnectorAccountStatus.connected,
      grantedTools: [adapter.offeredScopes.first.tool],
      lastSuccessfulSync: now,
    );
    final revoked = adapter.revoke(
      machine: machine,
      account: connected,
      now: now,
    );
    expect(revoked.account.status, ConnectorAccountStatus.revoked);
    expect(machine.toolsAuthorized(revoked.account), isFalse);
  });
}
