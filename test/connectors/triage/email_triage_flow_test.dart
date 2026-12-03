// End-to-end email triage flow (#1281, acceptance for #1282).
//
// The real IMAP client talks to the loopback fake IMAP server used by the
// adapter tests. Flow under test, owner decision Q11 J3: mailbox connected ->
// triaged -> draft written -> a person sends it; the agent never sends. Only
// the model is replaced (keyword rules), because no model runs in CI.
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/connector_models.dart';
import 'package:pistisai/connectors/connector_runtime.dart';
import 'package:pistisai/connectors/imap/enough_mail_session.dart';
import 'package:pistisai/connectors/imap/imap_connection_settings.dart';
import 'package:pistisai/connectors/imap/imap_connector_adapter.dart';
import 'package:pistisai/connectors/imap/imap_connector_client.dart';
import 'package:pistisai/connectors/imap/imap_connector_controller.dart';
import 'package:pistisai/connectors/triage/email_triage_classifier.dart';
import 'package:pistisai/connectors/triage/email_triage_controller.dart';
import 'package:pistisai/connectors/triage/email_triage_models.dart';
import 'package:pistisai/connectors/triage/email_triage_service.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/agent_action_audit_service.dart';
import 'package:pistisai/services/approval_gate_service.dart';

import '../imap/fake_imap_server.dart';

const String _password = 'app-password-SECRET-123';

class _Vault implements ConnectorCredentialVault {
  final Map<String, String> data = {};
  @override
  Future<void> delete(String accountId) async => data.remove(accountId);
  @override
  Future<String?> read(String accountId) async => data[accountId];
  @override
  Future<void> write(String accountId, String secret) async =>
      data[accountId] = secret;
}

class _Store implements ConnectorAccountStore {
  final Map<String, ConnectorAccount> accounts = {};
  final Map<String, bool> writes = {};
  @override
  Future<ConnectorAccount?> load(String id) async => accounts[id];
  @override
  Future<void> save(ConnectorAccount a) async => accounts[a.id] = a;
  @override
  Future<bool> writesEnabled(String id) async => writes[id] ?? false;
  @override
  Future<void> setWritesEnabled(String id, bool v) async => writes[id] = v;
}

/// Runs [hook] while a message is being classified.
class _HookClassifier implements EmailTriageClassifier {
  _HookClassifier(this.hook);
  final Future<void> Function(MailboxMessage m) hook;
  static const _rules = KeywordRuleClassifier();
  @override
  Future<void> prepare() async {}
  @override
  Future<TriageClassification> classify(MailboxMessage m) async {
    final result = _rules.classifyNow(m);
    await hook(m);
    return result;
  }
}

void main() {
  late FakeImapServer server;
  late FakeImapServer serverB;
  late _Vault vault;
  late _Store store;
  late ApprovalGateService gate;
  late ImapConnectorClient client;
  late ImapConnectorController imap;
  late LocalBrain db;
  late AgentActionAuditService audit;
  var ops = 0;
  var accountIds = 0;
  late String accountId;

  setUp(() async {
    server = await FakeImapServer.start(
      messages: {
        1: sampleMessage(
          from: 'Boss Example <boss@example.com>',
          subject: 'URGENT: contract deadline today',
          body: 'Please sign immediately.\r\n',
        ),
        2: sampleMessage(
          from: 'team@example.com',
          subject: 'Weekly notes',
          body: 'Notes from the meeting.\r\n',
        ),
        3: sampleMessage(
          from: 'Promo <promo@example.com>',
          subject: 'You have won a free gift',
          body: 'Click here to claim. Unsubscribe any time.\r\n',
        ),
      },
    );
    serverB = await FakeImapServer.start(
      messages: {
        1: sampleMessage(
          from: 'Client Example <client@example.org>',
          subject: 'URGENT: invoice overdue',
          body: 'Please pay immediately.\r\n',
        ),
        2: sampleMessage(
          from: 'news@example.org',
          subject: 'Monthly digest',
          body: 'Your digest.\r\n',
        ),
      },
    );
    accountIds = 0;
    vault = _Vault();
    store = _Store();
    gate = ApprovalGateService();
    client = ImapConnectorClient(sessionFactory: EnoughMailSession.new);
    imap = ImapConnectorController(
      service: ConnectorService(
        adapter: const ImapConnectorAdapter(),
        client: client,
        vault: vault,
        store: store,
        gate: gate,
        clock: () => DateTime.utc(2026, 12, 1, 12),
      ),
      client: client,
      vault: vault,
      operationId: () => 'op-${++ops}',
      newAccountId: () => 'imap-${++accountIds}',
    );
    db = LocalBrain.withExecutor(NativeDatabase.memory());
    audit = AgentActionAuditService(database: db);
  });

  tearDown(() async {
    gate.dispose();
    await server.stop();
    await serverB.stop();
    await db.close();
  });

  ImapConnectionSettings settings() => ImapConnectionSettings(
    host: '127.0.0.1',
    port: server.port,
    username: 'me@example.com',
    password: _password,
    security: ImapSecurity.none,
  );

  ImapConnectionSettings settingsB() => ImapConnectionSettings(
    host: '127.0.0.1',
    port: serverB.port,
    username: 'work@example.org',
    password: _password,
    security: ImapSecurity.none,
  );

  EmailTriageController triage([EmailTriageClassifier? classifier]) =>
      EmailTriageController(
        imap: imap,
        audit: audit,
        classifierFactory: () => classifier ?? const KeywordRuleClassifier(),
      );

  Future<void> connect({bool drafts = false}) async {
    final result = await imap.connect(settings(), allowDrafts: drafts);
    expect(result.outcome, ImapConnectOutcome.connected);
    accountId = result.accountId!;
  }

  Future<void> connectBoth({bool drafts = false}) async {
    await connect(drafts: drafts);
    final result = await imap.connect(settingsB(), allowDrafts: drafts);
    expect(result.outcome, ImapConnectOutcome.connected);
    expect(result.accountId, 'imap-2');
  }

  int logins() => server.commands.where((c) => c == 'LOGIN').length;

  Future<List<Map<String, dynamic>>> auditDetails(String action) async => [
    for (final r in await audit.list())
      if (r.action == action)
        jsonDecode(r.detailsJson!) as Map<String, dynamic>,
  ];

  void expectNoMailboxWrites([FakeImapServer? which]) {
    final all = (which ?? server).commands.join('\n').toUpperCase();
    expect(all, contains('EXAMINE'));
    expect(all, isNot(contains('SELECT')));
    expect(all, contains('BODY.PEEK[]'));
    for (final forbidden in [
      'STORE',
      'APPEND',
      'EXPUNGE',
      'COPY',
      'DELETE',
      'CREATE',
      'RENAME',
      'MOVE',
      'SMTP',
      'SUBMIT',
    ]) {
      expect(all, isNot(contains(forbidden)), reason: forbidden);
    }
  }

  test(
    'not connected: triage is unavailable and the server is not used',
    () async {
      final controller = triage();
      expect(await controller.availability(), TriageAvailability.notConnected);
      final result = await controller.run();
      expect(result.status, TriageRunStatus.stoppedRevoked);
      expect(result.errorCode, 'CONNECTION_REQUIRED');
      expect(server.commands, isEmpty, reason: 'no connection was opened');
    },
  );

  test('connected account is read-only and ready for triage', () async {
    await connect();
    final controller = triage();
    expect(await controller.availability(), TriageAvailability.ready);
    expect(await controller.draftsEnabled(), isFalse);
    final account = (await imap.account())!;
    expect(
      {for (final t in account.grantedTools) t.id},
      {ImapConnectorAdapter.listTool, ImapConnectorAdapter.readTool},
    );
  });

  test(
    'triage classifies the mailbox, writes audit rows, changes nothing',
    () async {
      await connect();
      final shown = <TriagedMessage>[];
      final result = await triage().run(onItem: shown.add);

      expect(result.status, TriageRunStatus.completed);
      expect(shown, hasLength(3));
      // Newest first, as the mailbox lists them.
      expect(
        [for (final i in result.items) (i.subject, i.decision.category)],
        [
          ('You have won a free gift', TriageCategory.spam),
          ('Weekly notes', TriageCategory.routine),
          ('URGENT: contract deadline today', TriageCategory.urgent),
        ],
      );
      expect(
        result.items.map((i) => i.decision.source),
        everyElement(TriageSource.rules),
      );

      // Read only: read tools exclusively, no write of any kind on the wire.
      expectNoMailboxWrites();
      expect(await store.writesEnabled(accountId), isFalse);
      expect(await client.drafts.list(accountId), isEmpty);

      // Audit: one decision row per message, allowlisted details only.
      final rows = await auditDetails(EmailTriageService.decisionAction);
      expect(rows, hasLength(3));
      for (final row in rows) {
        expect(row.keys.toSet(), {
          'issue',
          'messageIdHash',
          'category',
          'source',
          'accountAlias',
          'accountId',
        });
        expect(row['issue'], '#1281');
      }
      expect(
        rows.map((r) => r['category']),
        unorderedEquals(['spam', 'routine', 'urgent']),
      );
      final everything = (await audit.list())
          .map((r) => '${r.action}|${r.dataTouched}|${r.detailsJson}')
          .join('\n')
          .toLowerCase();
      for (final text in [
        'contract deadline',
        'weekly notes',
        'free gift',
        'sign immediately',
        'boss@example.com',
        'team@example.com',
        'promo@example.com',
        'click here',
        _password.toLowerCase(),
      ]) {
        expect(everything, isNot(contains(text)), reason: text);
      }
    },
  );

  test(
    'drafts are off by default: a draft is refused and nothing is stored',
    () async {
      await connect();
      final controller = triage();
      final result = await controller.run();
      final item = result.items.first;
      expect(
        await controller.createDraft(item, body: 'Thanks, noted.'),
        DraftOutcome.draftsOff,
      );
      expect(await client.drafts.list(accountId), isEmpty);
      expect(await auditDetails(EmailTriageService.draftAction), isEmpty);
    },
  );

  test(
    'a draft reply stays in the app: no APPEND, no send, no mailbox change',
    () async {
      await connect(drafts: true);
      final controller = triage();
      expect(await controller.draftsEnabled(), isTrue);
      final result = await controller.run();
      final urgent = result.items.firstWhere(
        (i) => i.decision.category == TriageCategory.urgent,
      );

      final before = List<String>.of(server.commands);
      expect(
        await controller.createDraft(urgent, body: 'Signed and returned.'),
        DraftOutcome.saved,
      );
      expect(
        server.commands,
        before,
        reason: 'a draft does not touch the server',
      );

      final drafts = await client.drafts.list(accountId);
      expect(drafts, hasLength(1));
      expect(drafts.single.to, 'boss@example.com');
      expect(drafts.single.subject, 'Re: URGENT: contract deadline today');
      expect(drafts.single.body, 'Signed and returned.');
      expectNoMailboxWrites();

      // The audit row for the draft carries a reference, never the text.
      final rows = await auditDetails(EmailTriageService.draftAction);
      expect(rows, hasLength(1));
      expect(rows.single['messageIdHash'], urgent.decision.messageIdHash);
      expect(rows.single['issue'], EmailTriageService.issueReference);
      final journal = (await audit.list()).map((r) => r.detailsJson).join();
      expect(journal, isNot(contains('Signed and returned')));

      // The agent cannot send: no send tool exists and the connector says so.
      expect(const ImapConnectorAdapter().canSend, isFalse);
      expect(
        ImapConnectorAdapter.scopes.map((s) => s.access),
        isNot(contains(ConnectorAccess.send)),
      );
      final sent = await imap.service.send(
        accountId,
        'mail.send',
        summary: 'Send reply to boss@example.com',
      );
      expect(sent.ok, isFalse);
      expect(server.commands, before, reason: 'nothing was sent anywhere');
    },
  );

  test('a sender without an address cannot get a draft', () async {
    expect(
      replyAddressOf('Boss Example <boss@example.com>'),
      'boss@example.com',
    );
    expect(replyAddressOf('team@example.com'), 'team@example.com');
    expect(replyAddressOf('undisclosed recipients'), isNull);
    expect(replyAddressOf(''), isNull);
    expect(replySubjectOf('Re: Hello'), 'Re: Hello');
    expect(replySubjectOf('Hello'), 'Re: Hello');
  });

  test('revoked while triage runs: it stops at once and logs why', () async {
    await connect(drafts: true);
    var loginsAtRevoke = -1;
    final classifier = _HookClassifier((m) async {
      if (loginsAtRevoke < 0) {
        await imap.revoke();
        loginsAtRevoke = logins();
      }
    });
    final result = await triage(classifier).run();

    expect(result.status, TriageRunStatus.stoppedRevoked);
    expect(result.items, isEmpty);
    expect(loginsAtRevoke, greaterThan(0));
    expect(logins(), loginsAtRevoke, reason: 'no server contact after revoke');

    expect(await auditDetails(EmailTriageService.decisionAction), isEmpty);
    final stopped = await auditDetails(EmailTriageService.stoppedAction);
    expect(stopped, hasLength(1));
    expect(stopped.single['reason'], 'CONNECTION_REQUIRED');
    expect(stopped.single['issue'], EmailTriageService.issueReference);
    expect(vault.data, isEmpty, reason: 'the credential is deleted');
    expect(await client.drafts.list(accountId), isEmpty);

    final controller = triage();
    expect(await controller.availability(), TriageAvailability.notConnected);
    expectNoMailboxWrites();
  });

  test('revocation is reversible: reconnecting allows triage again', () async {
    await connect();
    expect((await triage().run()).items, hasLength(3));
    await imap.revoke();
    expect((await triage().run()).status, TriageRunStatus.stoppedRevoked);
    await connect();
    final again = await triage().run();
    expect(again.status, TriageRunStatus.completed);
    expect(again.items, hasLength(3));
  });
  group('two mailboxes', () {
    test('run for each mailbox: results and audit rows per account', () async {
      await connectBoth();
      final shown = <TriagedMessage>[];
      final runs = await triage().runAll(onItem: shown.add);

      expect([for (final r in runs) r.accountId], ['imap-1', 'imap-2']);
      expect(
        [for (final r in runs) r.alias],
        ['me@example.com', 'work@example.org'],
      );
      expect(
        runs.map((r) => r.result.status),
        everyElement(TriageRunStatus.completed),
      );
      expect(runs[0].result.items, hasLength(3));
      expect(runs[1].result.items, hasLength(2));
      expect(shown, hasLength(5));
      expect(
        runs[0].result.items.map((i) => i.accountId),
        everyElement('imap-1'),
      );
      expect(
        runs[1].result.items.map((i) => i.accountId),
        everyElement('imap-2'),
      );
      expect(
        [
          for (final i in runs[1].result.items)
            (i.subject, i.decision.category),
        ],
        [
          ('Monthly digest', TriageCategory.routine),
          ('URGENT: invoice overdue', TriageCategory.urgent),
        ],
      );

      // Every decision names the account it came from.
      final rows = await auditDetails(EmailTriageService.decisionAction);
      expect(rows, hasLength(5));
      final byAccount = <String, int>{};
      for (final row in rows) {
        byAccount.update(
          row['accountId'] as String,
          (n) => n + 1,
          ifAbsent: () => 1,
        );
        expect(
          row['accountAlias'],
          row['accountId'] == 'imap-1' ? 'me@example.com' : 'work@example.org',
        );
      }
      expect(byAccount, {'imap-1': 3, 'imap-2': 2});

      // Each mailbox was only read; `\Seen` is not set on either.
      expectNoMailboxWrites(server);
      expectNoMailboxWrites(serverB);
    });

    test('run for one chosen mailbox leaves the other untouched', () async {
      await connectBoth();
      final before = List<String>.of(server.commands);
      final result = await triage().run(accountId: 'imap-2');
      expect(result.status, TriageRunStatus.completed);
      expect(result.items, hasLength(2));
      expect(result.items.map((i) => i.accountId), everyElement('imap-2'));
      expect(server.commands, before, reason: 'mailbox 1 was not contacted');
      expect(await triage().availability('imap-2'), TriageAvailability.ready);
      expect(
        await triage().availability('imap-9'),
        TriageAvailability.notConnected,
      );
    });

    test('a draft is stored under the mailbox its message came from', () async {
      await connectBoth(drafts: true);
      final controller = triage();
      final runs = await controller.runAll();
      final fromB = runs[1].result.items.firstWhere(
        (i) => i.decision.category == TriageCategory.urgent,
      );
      final commands = (
        List<String>.of(server.commands),
        List<String>.of(serverB.commands),
      );
      expect(
        await controller.createDraft(fromB, body: 'Paying today.'),
        DraftOutcome.saved,
      );
      expect(await client.drafts.list('imap-1'), isEmpty);
      final drafts = await client.drafts.list('imap-2');
      expect(drafts, hasLength(1));
      expect(drafts.single.to, 'client@example.org');
      expect(server.commands, commands.$1);
      expect(serverB.commands, commands.$2, reason: 'drafts stay in the app');

      final rows = await auditDetails(EmailTriageService.draftAction);
      expect(rows, hasLength(1));
      expect(rows.single['accountId'], 'imap-2');
      expect(rows.single['accountAlias'], 'work@example.org');
      expectNoMailboxWrites(serverB);
    });

    test('drafts follow the account setting, not another account', () async {
      await connect(drafts: true);
      final second = await imap.connect(settingsB());
      expect(second.outcome, ImapConnectOutcome.connected);
      final controller = triage();
      expect(await controller.draftsEnabled('imap-1'), isTrue);
      expect(await controller.draftsEnabled('imap-2'), isFalse);
      final runs = await controller.runAll();
      expect(
        await controller.createDraft(
          runs[1].result.items.first,
          body: 'Thanks.',
        ),
        DraftOutcome.draftsOff,
      );
      expect(await client.drafts.list('imap-2'), isEmpty);
      expect(await client.drafts.list('imap-1'), isEmpty);
    });

    test('revoking one mailbox stops only its run and its drafts', () async {
      await connectBoth(drafts: true);
      final controller = triage(
        _HookClassifier((m) async {
          if (await imap.account('imap-1') != null) {
            await imap.revoke(id: 'imap-1');
          }
        }),
      );
      final runs = await controller.runAll();
      // The first mailbox lost access while it was being triaged; the run for
      // it stopped. The second mailbox is not affected by that revoke.
      expect(runs[0].result.status, TriageRunStatus.stoppedRevoked);
      expect(runs[0].result.items, isEmpty);
      expect(runs[1].result.status, TriageRunStatus.completed);
      expect(runs[1].result.items, hasLength(2));
      expect((await imap.accounts()).map((a) => a.id), ['imap-2']);
      expect(vault.data.keys, ['imap-2']);

      final stopped = await auditDetails(EmailTriageService.stoppedAction);
      expect(stopped, hasLength(1));
      expect(stopped.single['accountId'], 'imap-1');
      final decisions = await auditDetails(EmailTriageService.decisionAction);
      expect(decisions.map((d) => d['accountId']), everyElement('imap-2'));
    });

    test('a result of a revoked mailbox cannot get a draft', () async {
      await connectBoth(drafts: true);
      final controller = triage();
      final runs = await controller.runAll();
      final fromA = runs[0].result.items.first;
      final fromB = runs[1].result.items.first;
      await imap.revoke(id: 'imap-1');
      expect(
        await controller.createDraft(fromA, body: 'Hello'),
        DraftOutcome.draftsOff,
      );
      expect(await client.drafts.list('imap-1'), isEmpty);
      expect(
        await controller.createDraft(fromB, body: 'Hello'),
        DraftOutcome.saved,
      );
      // After the revoke, "all" means the one mailbox that is left.
      final again = await controller.runAll();
      expect([for (final r in again) r.accountId], ['imap-2']);
      expect(await controller.availability(), TriageAvailability.ready);
    });
  });
}
