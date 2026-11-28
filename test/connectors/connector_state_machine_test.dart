import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/connector_models.dart';
import 'package:pistisai/connectors/connector_state_machine.dart';
import 'package:pistisai/connectors/connector_wire.dart';

void main() {
  const machine = ConnectorStateMachine();
  final issuedAt = DateTime.utc(2026, 11, 28, 18, 0);
  const readMail = ConnectorScope(
    id: 'gmail.readonly',
    toolId: 'gmail.list_messages',
    label: 'Read mail',
  );
  const readCalendar = ConnectorScope(
    id: 'calendar.readonly',
    toolId: 'calendar.list_events',
    label: 'Read calendar',
  );
  const sendMail = ConnectorScope(
    id: 'gmail.send',
    toolId: 'gmail.send',
    label: 'Send mail',
  );

  ConnectorAccount unlinked() {
    return const ConnectorAccount(
      id: 'acct-1',
      providerId: 'google-workspace',
      alias: '',
      status: ConnectionStatus.inactive,
    );
  }

  ConnectOperation operation({
    DateTime? at,
    List<ConnectorScope> scopes = const [readMail],
  }) {
    final issued = at ?? issuedAt;
    return ConnectOperation(
      id: 'op-1',
      providerId: 'google-workspace',
      accountId: 'acct-1',
      alias: 'Work mailbox',
      issuedAt: issued,
      expiresAt: issued.add(ConnectorStateMachine.connectLinkTtl),
      requestedScopes: scopes,
      link: Uri.parse('pistisai-local://connector/google-workspace/op-1'),
      status: ConnectionStatus.pending,
    );
  }

  group('wire status', () {
    test('recognizes the six account states and breaks on anything else', () {
      expect(
        machine.parseStatus('pending').status,
        ConnectionStatus.pending,
      );
      expect(
        machine.parseStatus(vendorStatusInitializing).status,
        ConnectionStatus.pending,
      );
      expect(
        machine.parseStatus(vendorStatusInitiated).status,
        ConnectionStatus.pending,
      );
      expect(machine.parseStatus('active').status, ConnectionStatus.active);
      expect(machine.parseStatus('failed').status, ConnectionStatus.failed);
      expect(machine.parseStatus('expired').status, ConnectionStatus.expired);
      expect(machine.parseStatus('revoked').status, ConnectionStatus.revoked);
      expect(machine.parseStatus('inactive').status, ConnectionStatus.inactive);

      for (final unknown in [
        null,
        '',
        'connected',
        'unlinked',
        'degraded',
        'ACTIVE',
        'error',
      ]) {
        final parsed = machine.parseStatus(unknown);
        expect(parsed.contractBreak, isTrue, reason: '$unknown');
        expect(parsed.status, isNull, reason: '$unknown');
        expect(
          machine
              .toolsAuthorizedFor(parsed.status, const ['gmail.list_messages']),
          isFalse,
          reason: '$unknown',
        );
      }
    });

    test('tools stay closed unless the account is active with scopes', () {
      expect(
        machine.toolsAuthorizedFor(
          ConnectionStatus.active,
          const ['gmail.list_messages'],
        ),
        isTrue,
      );
      expect(
        machine.toolsAuthorizedFor(ConnectionStatus.active, const []),
        isFalse,
      );
      for (final status in ConnectionStatus.values) {
        if (status == ConnectionStatus.active) continue;
        expect(
          machine.toolsAuthorizedFor(status, const ['gmail.list_messages']),
          isFalse,
          reason: status.name,
        );
      }
    });

    test('the connect link lives 600 seconds and ignores config', () {
      expect(OPERATION_DEADLINE_SECONDS, 600.0);
      expect(
        ConnectorStateMachine.connectLinkTtl.inSeconds.toDouble(),
        OPERATION_DEADLINE_SECONDS,
      );
      expect(
        operationDeadlineSeconds(
          <String, Object?>{'OPERATION_DEADLINE_SECONDS': 1, 'wait': 5},
        ),
        600.0,
      );
    });
  });

  group('connect link', () {
    test('issues a ten-minute link and does not grant tools', () {
      final step = machine.issueLink(
        account: unlinked(),
        providerId: 'google-workspace',
        accountId: 'acct-1',
        operationId: 'op-1',
        alias: 'Work mailbox',
        requestedScopes: const [readMail, readCalendar],
        link: Uri.parse('pistisai-local://connector/google-workspace/op-1'),
        now: issuedAt,
      );

      expect(step.applied, isTrue);
      expect(step.errorCode, isNull);
      expect(step.account.status, ConnectionStatus.pending);
      expect(step.account.alias, 'Work mailbox');
      expect(step.account.grantedTools, isEmpty);
      expect(step.account.health, ConnectorHealth.unknown);
      expect(step.account.pendingOperationId, 'op-1');
      expect(machine.toolsAuthorized(step.account), isFalse);

      final link = step.operation!;
      expect(link.expiresAt.difference(link.issuedAt),
          ConnectorStateMachine.connectLinkTtl);
      expect(link.issuedAt, issuedAt);
      expect(link.link.scheme, 'pistisai-local');
      expect(link.requestedScopes, [readMail, readCalendar]);
    });

    test('rejects an empty alias and a second live link', () {
      final blank = machine.issueLink(
        account: unlinked(),
        providerId: 'google-workspace',
        accountId: 'acct-1',
        operationId: 'op-1',
        alias: '   ',
        requestedScopes: const [readMail],
        link: Uri.parse('pistisai-local://connector/google-workspace/op-1'),
        now: issuedAt,
      );
      expect(blank.applied, isFalse);
      expect(blank.errorCode, 'ALIAS_REQUIRED');
      expect(blank.account.status, ConnectionStatus.inactive);
      expect(machine.toolsAuthorized(blank.account), isFalse);

      final first = machine.issueLink(
        account: unlinked(),
        providerId: 'google-workspace',
        accountId: 'acct-1',
        operationId: 'op-1',
        alias: 'Work mailbox',
        requestedScopes: const [readMail],
        link: Uri.parse('pistisai-local://connector/google-workspace/op-1'),
        now: issuedAt,
      );
      final second = machine.issueLink(
        account: first.account,
        providerId: 'google-workspace',
        accountId: 'acct-1',
        operationId: 'op-2',
        alias: 'Other',
        requestedScopes: const [readMail],
        link: Uri.parse('pistisai-local://connector/google-workspace/op-2'),
        now: issuedAt.add(const Duration(minutes: 1)),
      );
      expect(second.applied, isFalse);
      expect(second.errorCode, isNull);
      expect(second.account.pendingOperationId, 'op-1');
      expect(second.account.alias, 'Work mailbox');
    });

    test('a new link replaces one that has already expired', () {
      final pending = unlinked().copyWith(
        status: ConnectionStatus.pending,
        alias: 'Work mailbox',
        pendingOperationId: 'op-old',
        pendingLinkExpiresAt: issuedAt.subtract(const Duration(seconds: 1)),
      );
      final step = machine.issueLink(
        account: pending,
        providerId: 'google-workspace',
        accountId: 'acct-1',
        operationId: 'op-new',
        alias: 'Work mailbox',
        requestedScopes: const [readMail],
        link: Uri.parse('pistisai-local://connector/google-workspace/op-new'),
        now: issuedAt,
      );

      expect(step.applied, isTrue);
      expect(step.account.pendingOperationId, 'op-new');
      expect(step.account.status, ConnectionStatus.pending);
      expect(machine.toolsAuthorized(step.account), isFalse);
    });
  });

  group('complete, health, revoke', () {
    test('completing inside the window grants only the requested read scopes',
        () {
      final pending = machine.issueLink(
        account: unlinked(),
        providerId: 'google-workspace',
        accountId: 'acct-1',
        operationId: 'op-1',
        alias: 'Work mailbox',
        requestedScopes: const [readMail],
        link: Uri.parse('pistisai-local://connector/google-workspace/op-1'),
        now: issuedAt,
      );

      final done = machine.complete(
        account: pending.account,
        operation: pending.operation!,
        grantedScopes: const [readMail],
        offeredScopes: const [readMail, readCalendar],
        now: issuedAt.add(const Duration(minutes: 10)).subtract(
              const Duration(milliseconds: 1),
            ),
      );

      expect(done.applied, isTrue);
      expect(done.account.status, ConnectionStatus.active);
      expect(done.account.grantedTools, [readMail.tool]);
      expect(done.account.pendingOperationId, isNull);
      expect(done.account.health, ConnectorHealth.unknown);
      expect(machine.toolsAuthorized(done.account), isTrue);

      final synced = machine.recordSuccessfulSync(
        account: done.account,
        at: issuedAt.add(const Duration(minutes: 11)),
      );
      expect(synced.applied, isTrue);
      expect(synced.account.lastSuccessfulSync,
          issuedAt.add(const Duration(minutes: 11)));
      expect(synced.account.health, ConnectorHealth.healthy);
    });

    test('an expired link or a scope outside the offer closes the account', () {
      final pending = machine.issueLink(
        account: unlinked(),
        providerId: 'google-workspace',
        accountId: 'acct-1',
        operationId: 'op-1',
        alias: 'Work mailbox',
        requestedScopes: const [readMail],
        link: Uri.parse('pistisai-local://connector/google-workspace/op-1'),
        now: issuedAt,
      );

      final expired = machine.complete(
        account: pending.account,
        operation: pending.operation!,
        grantedScopes: const [readMail],
        offeredScopes: const [readMail],
        now: pending.operation!.expiresAt,
      );
      expect(expired.applied, isFalse);
      expect(expired.errorCode, 'CONNECTION_EXPIRED');
      expect(expired.account.status, ConnectionStatus.expired);
      expect(expired.account.grantedTools, isEmpty);
      expect(machine.toolsAuthorized(expired.account), isFalse);

      final denied = machine.complete(
        account: pending.account,
        operation: pending.operation!,
        grantedScopes: const [readMail, sendMail],
        offeredScopes: const [readMail, readCalendar],
        now: issuedAt.add(const Duration(minutes: 1)),
      );
      expect(denied.applied, isFalse);
      expect(denied.errorCode, 'TOOL_NOT_ALLOWED');
      expect(denied.account.status, ConnectionStatus.failed);
      expect(machine.toolsAuthorized(denied.account), isFalse);

      final emptyGrant = machine.complete(
        account: pending.account,
        operation: pending.operation!,
        grantedScopes: const [],
        offeredScopes: const [readMail],
        now: issuedAt.add(const Duration(minutes: 1)),
      );
      expect(emptyGrant.errorCode, 'INVALID_ARGUMENTS');
      expect(machine.toolsAuthorized(emptyGrant.account), isFalse);
    });

    test('degrade and revoke close tools; revoke is idempotent', () {
      final connected = const ConnectorAccount(
        id: 'acct-1',
        providerId: 'google-workspace',
        alias: 'Work mailbox',
        status: ConnectionStatus.active,
        grantedTools: [
          ConnectorTool(id: 'gmail.list_messages', label: 'Read mail'),
        ],
        lastSuccessfulSync: null,
      ).copyWith(lastSuccessfulSync: issuedAt);

      final inactive = machine.markInactive(account: connected, now: issuedAt);
      expect(inactive.applied, isTrue);
      expect(inactive.account.status, ConnectionStatus.inactive);
      expect(inactive.account.health, ConnectorHealth.unknown);
      expect(machine.toolsAuthorized(inactive.account), isFalse);

      final blockedSync = machine.recordSuccessfulSync(
        account: inactive.account,
        at: issuedAt,
      );
      expect(blockedSync.applied, isFalse);
      expect(blockedSync.errorCode, 'CONNECTION_REQUIRED');
      expect(
          blockedSync.account.lastSuccessfulSync, connected.lastSuccessfulSync);

      final revoked = machine.revoke(account: connected, now: issuedAt);
      expect(revoked.applied, isTrue);
      expect(revoked.account.status, ConnectionStatus.revoked);
      expect(revoked.account.grantedTools, isEmpty);
      expect(machine.toolsAuthorized(revoked.account), isFalse);

      final again = machine.revoke(account: revoked.account, now: issuedAt);
      expect(again.applied, isTrue);
      expect(again.account.status, ConnectionStatus.revoked);

      final revokedInactive =
          machine.revoke(account: unlinked(), now: issuedAt);
      expect(revokedInactive.applied, isTrue);
      expect(revokedInactive.account.status, ConnectionStatus.revoked);
      expect(machine.toolsAuthorized(revokedInactive.account), isFalse);
    });

    test('reconnect from a connected account closes tools until complete', () {
      final connected = ConnectorAccount(
        id: 'acct-1',
        providerId: 'google-workspace',
        alias: 'Work mailbox',
        status: ConnectionStatus.active,
        grantedTools: const [
          ConnectorTool(id: 'gmail.list_messages', label: 'Read mail'),
        ],
        lastSuccessfulSync: issuedAt,
      );
      final step = machine.beginReconnect(
        account: connected,
        operationId: 'op-2',
        requestedScopes: const [readMail],
        link: Uri.parse('pistisai-local://connector/google-workspace/op-2'),
        now: issuedAt.add(const Duration(hours: 1)),
      );

      expect(step.applied, isTrue);
      expect(step.account.status, ConnectionStatus.pending);
      expect(step.account.grantedTools, isEmpty);
      expect(step.account.health, ConnectorHealth.unknown);
      expect(machine.toolsAuthorized(step.account), isFalse);
      expect(
        step.operation!.expiresAt.difference(step.operation!.issuedAt),
        ConnectorStateMachine.connectLinkTtl,
      );
    });

    test('a provider failure while a link is pending leaves tools closed', () {
      final pending = machine.issueLink(
        account: unlinked(),
        providerId: 'google-workspace',
        accountId: 'acct-1',
        operationId: 'op-1',
        alias: 'Work mailbox',
        requestedScopes: const [readMail],
        link: Uri.parse('pistisai-local://connector/google-workspace/op-1'),
        now: issuedAt,
      );
      final failed = machine.fail(
        account: pending.account,
        operation: pending.operation!,
        errorCode: 'PROVIDER_ERROR',
        now: issuedAt.add(const Duration(minutes: 1)),
      );
      expect(failed.applied, isTrue);
      expect(failed.account.status, ConnectionStatus.failed);
      expect(failed.account.errorCode, 'PROVIDER_ERROR');
      expect(renderConnectorErrorCode(failed.account.errorCode!),
          'PROVIDER_ERROR');
      expect(machine.toolsAuthorized(failed.account), isFalse);

      final unknown = machine.fail(
        account: pending.account,
        operation: operation(),
        errorCode: 'FUTURE_GATEWAY_CODE',
        now: issuedAt,
      );
      expect(unknown.account.status, ConnectionStatus.failed);
      expect(unknown.account.errorCode, 'FUTURE_GATEWAY_CODE');
      expect(
        renderConnectorErrorCode(unknown.account.errorCode!),
        'FUTURE_GATEWAY_CODE',
      );
      expect(singleCallExecuteFailures.containsKey('FUTURE_GATEWAY_CODE'),
          isFalse);
    });
  });
}
