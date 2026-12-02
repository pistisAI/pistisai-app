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
  late _Vault vault;
  late _Store store;
  late ApprovalGateService gate;
  late ImapConnectorClient client;
  late ImapConnectorController imap;
  late LocalBrain db;
  late AgentActionAuditService audit;
  var ops = 0;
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
    );
    db = LocalBrain.withExecutor(NativeDatabase.memory());
    audit = AgentActionAuditService(database: db);
  });

  tearDown(() async {
    gate.dispose();
    await server.stop();
    await db.close();
  });

  ImapConnectionSettings settings() => ImapConnectionSettings(
    host: '127.0.0.1',
    port: server.port,
    username: 'me@example.com',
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

  int logins() => server.commands.where((c) => c == 'LOGIN').length;

  Future<List<Map<String, dynamic>>> auditDetails(String action) async => [
    for (final r in await audit.list())
      if (r.action == action)
        jsonDecode(r.detailsJson!) as Map<String, dynamic>,
  ];

  void expectNoMailboxWrites() {
    final all = server.commands.join('\n').toUpperCase();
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
}
