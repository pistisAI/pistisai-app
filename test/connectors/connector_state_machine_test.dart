import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/connector_models.dart';
import 'package:pistisai/connectors/connector_state_machine.dart';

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
      status: ConnectorAccountStatus.unlinked,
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
      status: ConnectorAccountStatus.linkPending,
    );
  }

  group('wire status', () {
    test('recognizes the six account states and fails closed otherwise', () {
      expect(
        machine.parseStatus(ConnectorWireStatus.unlinked),
        ConnectorAccountStatus.unlinked,
      );
      expect(
        machine.parseStatus(ConnectorWireStatus.linkPending),
        ConnectorAccountStatus.linkPending,
      );
      expect(
        machine.parseStatus(ConnectorWireStatus.connected),
        ConnectorAccountStatus.connected,
      );
      expect(
        machine.parseStatus(ConnectorWireStatus.degraded),
        ConnectorAccountStatus.degraded,
      );
      expect(
        machine.parseStatus(ConnectorWireStatus.expired),
        ConnectorAccountStatus.expired,
      );
      expect(
        machine.parseStatus(ConnectorWireStatus.revoked),
        ConnectorAccountStatus.revoked,
      );

      for (final unknown in [null, '', 'active', 'CONNECTED', 'error']) {
        final status = machine.parseStatus(unknown);
        expect(status, ConnectorAccountStatus.unlinked, reason: '$unknown');
        expect(
            machine.toolsAuthorizedFor(status, const ['gmail.list_messages']),
            isFalse);
      }
    });

    test('tools stay closed unless the account is connected with scopes', () {
      expect(
        machine.toolsAuthorizedFor(
          ConnectorAccountStatus.connected,
          const ['gmail.list_messages'],
        ),
        isTrue,
      );
      expect(
        machine.toolsAuthorizedFor(ConnectorAccountStatus.connected, const []),
        isFalse,
      );
      for (final status in ConnectorAccountStatus.values) {
        if (status == ConnectorAccountStatus.connected) continue;
        expect(
          machine.toolsAuthorizedFor(status, const ['gmail.list_messages']),
          isFalse,
          reason: status.name,
        );
      }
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
      expect(step.error, isNull);
      expect(step.account.status, ConnectorAccountStatus.linkPending);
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
      expect(blank.error, ConnectorWireError.invalidTransition);
      expect(blank.account.status, ConnectorAccountStatus.unlinked);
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
      expect(second.error, ConnectorWireError.alreadyPending);
      expect(second.account.pendingOperationId, 'op-1');
      expect(second.account.alias, 'Work mailbox');
    });

    test('a new link replaces one that has already expired', () {
      final pending = unlinked().copyWith(
        status: ConnectorAccountStatus.linkPending,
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
      expect(step.account.status, ConnectorAccountStatus.linkPending);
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
      expect(done.account.status, ConnectorAccountStatus.connected);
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
      expect(expired.error, ConnectorWireError.linkExpired);
      expect(expired.account.status, ConnectorAccountStatus.expired);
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
      expect(denied.error, ConnectorWireError.scopeDenied);
      expect(denied.account.status, ConnectorAccountStatus.unlinked);
      expect(machine.toolsAuthorized(denied.account), isFalse);

      final emptyGrant = machine.complete(
        account: pending.account,
        operation: pending.operation!,
        grantedScopes: const [],
        offeredScopes: const [readMail],
        now: issuedAt.add(const Duration(minutes: 1)),
      );
      expect(emptyGrant.error, ConnectorWireError.scopeDenied);
      expect(machine.toolsAuthorized(emptyGrant.account), isFalse);
    });

    test('degrade and revoke close tools; revoke is idempotent', () {
      final connected = const ConnectorAccount(
        id: 'acct-1',
        providerId: 'google-workspace',
        alias: 'Work mailbox',
        status: ConnectorAccountStatus.connected,
        grantedTools: [
          ConnectorTool(id: 'gmail.list_messages', label: 'Read mail'),
        ],
        lastSuccessfulSync: null,
      ).copyWith(lastSuccessfulSync: issuedAt);

      final degraded = machine.markDegraded(account: connected, now: issuedAt);
      expect(degraded.applied, isTrue);
      expect(degraded.account.status, ConnectorAccountStatus.degraded);
      expect(degraded.account.health, ConnectorHealth.degraded);
      expect(machine.toolsAuthorized(degraded.account), isFalse);

      final blockedSync = machine.recordSuccessfulSync(
        account: degraded.account,
        at: issuedAt,
      );
      expect(blockedSync.applied, isFalse);
      expect(blockedSync.error, ConnectorWireError.failClosed);
      expect(
          blockedSync.account.lastSuccessfulSync, connected.lastSuccessfulSync);

      final revoked = machine.revoke(account: connected, now: issuedAt);
      expect(revoked.applied, isTrue);
      expect(revoked.account.status, ConnectorAccountStatus.revoked);
      expect(revoked.account.grantedTools, isEmpty);
      expect(machine.toolsAuthorized(revoked.account), isFalse);

      final again = machine.revoke(account: revoked.account, now: issuedAt);
      expect(again.applied, isTrue);
      expect(again.account.status, ConnectorAccountStatus.revoked);

      final nothing = machine.revoke(account: unlinked(), now: issuedAt);
      expect(nothing.applied, isFalse);
      expect(nothing.error, ConnectorWireError.invalidTransition);
    });

    test('reconnect from a connected account closes tools until complete', () {
      final connected = ConnectorAccount(
        id: 'acct-1',
        providerId: 'google-workspace',
        alias: 'Work mailbox',
        status: ConnectorAccountStatus.connected,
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
      expect(step.account.status, ConnectorAccountStatus.linkPending);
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
        error: ConnectorWireError.providerUnavailable,
        now: issuedAt.add(const Duration(minutes: 1)),
      );
      expect(failed.applied, isTrue);
      expect(failed.account.status, ConnectorAccountStatus.unlinked);
      expect(failed.account.error, ConnectorWireError.providerUnavailable);
      expect(machine.toolsAuthorized(failed.account), isFalse);

      final unauthorized = machine.fail(
        account: pending.account,
        operation: operation(),
        error: ConnectorWireError.unauthorized,
        now: issuedAt,
      );
      expect(unauthorized.account.status, ConnectorAccountStatus.unlinked);
      expect(unauthorized.account.error, ConnectorWireError.unauthorized);
    });
  });
}
