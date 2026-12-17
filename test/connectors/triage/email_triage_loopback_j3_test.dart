// J3 loopback proof (#1625, refs #1334): the real triage + drafting path
// against an in-process fake IMAP server on 127.0.0.1.
//
// Unlike email_triage_real_imap_test.dart (GreenMail container, self-skips
// without PISTISAI_IMAP_TEST_HOST) this needs no container and never skips,
// so the required smoke script runs it on every PR. It drives the production
// IMAP stack (EnoughMailSession -> ImapConnectorClient -> ConnectorService ->
// EmailTriageController) over a real TCP socket; only the mail server is fake.
import 'dart:convert';
import 'dart:io';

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

const String _password = 'loopback-test-pw';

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

typedef _Mail = (String from, String subject, String body);

/// A tiny read-only IMAP4rev1 server: just enough for the app's read path
/// (LOGIN, EXAMINE INBOX, UID SEARCH ALL, UID FETCH, LOGOUT). Mailboxes are
/// keyed by username. Every command line is recorded so tests can prove the
/// app never wrote to the server.
class _FakeImapServer {
  _FakeImapServer(this.mailboxes);

  final Map<String, List<_Mail>> mailboxes;
  final List<String> commands = [];
  late ServerSocket _server;
  final List<Socket> _sockets = [];

  int get port => _server.port;

  Future<void> start() async {
    _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((socket) {
      _sockets.add(socket);
      _serve(socket);
    });
  }

  Future<void> stop() async {
    for (final s in _sockets) {
      s.destroy();
    }
    await _server.close();
  }

  String _raw(String user, int uid) {
    final m = mailboxes[user]![uid - 1];
    return 'From: ${m.$1}\r\nTo: $user@example.com\r\nSubject: ${m.$2}\r\n'
        'Date: Tue, 01 Dec 2026 12:00:00 +0000\r\n'
        'Message-ID: <$uid.$user@example.com>\r\n'
        'Content-Type: text/plain; charset=utf-8\r\n\r\n${m.$3}\r\n';
  }

  void _serve(Socket socket) {
    String? user;
    socket.write('* OK IMAP4rev1 loopback ready\r\n');
    utf8.decoder.bind(socket).transform(const LineSplitter()).listen((line) {
      commands.add(
        line.replaceFirst(RegExp(r'LOGIN (\S+) .*'), r'LOGIN $1 ***'),
      );
      final parts = line.split(' ');
      if (parts.length < 2) return;
      final tag = parts[0];
      final cmd = parts[1].toUpperCase();
      void ok(String text) => socket.write('$tag OK $text\r\n');
      switch (cmd) {
        case 'CAPABILITY':
          socket.write('* CAPABILITY IMAP4rev1\r\n');
          ok('CAPABILITY done');
        case 'LOGIN':
          final name = parts[2].replaceAll('"', '');
          if (mailboxes.containsKey(name) &&
              parts[3].replaceAll('"', '') == _password) {
            user = name;
            ok('LOGIN done');
          } else {
            socket.write('$tag NO [AUTHENTICATIONFAILED] bad login\r\n');
          }
        case 'EXAMINE':
          final n = mailboxes[user]!.length;
          socket.write(
            '* $n EXISTS\r\n* 0 RECENT\r\n'
            '* OK [UIDVALIDITY 1] ok\r\n* OK [UIDNEXT ${n + 1}] ok\r\n'
            '* FLAGS (\\Seen)\r\n',
          );
          ok('[READ-ONLY] EXAMINE done');
        case 'UID':
          final sub = parts[2].toUpperCase();
          if (sub == 'SEARCH') {
            final n = mailboxes[user]!.length;
            socket.write(
              '* SEARCH ${[for (var i = 1; i <= n; i++) i].join(' ')}\r\n',
            );
            ok('SEARCH done');
          } else if (sub == 'FETCH') {
            final uid = int.parse(parts[3]);
            final raw = _raw(user!, uid);
            if (line.contains('RFC822.SIZE')) {
              socket.write(
                '* $uid FETCH (UID $uid RFC822.SIZE ${raw.length})\r\n',
              );
            } else {
              socket.write(
                '* $uid FETCH (UID $uid BODY[] {${raw.length}}\r\n$raw)\r\n',
              );
            }
            ok('FETCH done');
          } else {
            socket.write('$tag BAD unsupported\r\n');
          }
        case 'LOGOUT':
          socket.write('* BYE bye\r\n');
          ok('LOGOUT done');
          socket.close();
        case 'NOOP':
          ok('NOOP done');
        default:
          socket.write('$tag BAD unsupported $cmd\r\n');
      }
    });
  }
}

void main() {
  test(
    'J3 loopback: two mailboxes triaged over IMAP, drafts stay in the app',
    () async {
      const seeded = <String, List<_Mail>>{
        'boxa': [
          (
            'boss@example.com',
            'URGENT: contract deadline today',
            'Please sign immediately.',
          ),
          ('team@example.com', 'Weekly notes', 'Notes from the meeting.'),
        ],
        'boxb': [
          (
            'promo@example.com',
            'You have won a free gift',
            'Click here to claim. Unsubscribe any time.',
          ),
          (
            'boss@example.com',
            'URGENT: invoice overdue',
            'Final notice, pay immediately.',
          ),
        ],
      };
      final server = _FakeImapServer(seeded);
      await server.start();
      addTearDown(server.stop);

      final vault = _Vault();
      final gate = ApprovalGateService();
      final db = LocalBrain.withExecutor(NativeDatabase.memory());
      addTearDown(() async {
        gate.dispose();
        await db.close();
      });
      final audit = AgentActionAuditService(database: db);
      final client = ImapConnectorClient(sessionFactory: EnoughMailSession.new);
      var ops = 0;
      var ids = 0;
      final imap = ImapConnectorController(
        service: ConnectorService(
          adapter: const ImapConnectorAdapter(),
          client: client,
          vault: vault,
          store: _Store(),
          gate: gate,
          clock: () => DateTime.utc(2026, 12, 1, 12),
        ),
        client: client,
        vault: vault,
        operationId: () => 'op-${++ops}',
        newAccountId: () => 'imap-loop-${++ids}',
      );
      final triage = EmailTriageController(
        imap: imap,
        audit: audit,
        classifierFactory: () => const KeywordRuleClassifier(),
      );

      final accountIds = <String, String>{};
      for (final user in seeded.keys) {
        final connected = await imap.connect(
          ImapConnectionSettings(
            host: '127.0.0.1',
            port: server.port,
            username: user,
            password: _password,
            security: ImapSecurity.none,
          ),
          allowDrafts: true,
        );
        expect(
          connected.outcome,
          ImapConnectOutcome.connected,
          reason: '$user ${connected.failure}',
        );
        accountIds[user] = connected.accountId!;
      }
      expect((await imap.accounts()).map((a) => a.alias), ['boxa', 'boxb']);

      final runs = await triage.runAll();
      expect(runs.map((r) => r.alias), ['boxa', 'boxb']);
      for (final run in runs) {
        expect(run.result.status, TriageRunStatus.completed, reason: run.alias);
      }
      Map<String, TriageCategory> bySubject(String user) => {
        for (final i in runs.firstWhere((r) => r.alias == user).result.items)
          i.subject: i.decision.category,
      };
      expect(bySubject('boxa'), {
        'URGENT: contract deadline today': TriageCategory.urgent,
        'Weekly notes': TriageCategory.routine,
      });
      expect(bySubject('boxb'), {
        'You have won a free gift': TriageCategory.spam,
        'URGENT: invoice overdue': TriageCategory.urgent,
      });

      for (final run in runs) {
        for (final item in run.result.items) {
          expect(item.accountId, run.accountId);
          expect(
            await triage.createDraft(item, body: 'Draft reply, not sent.'),
            DraftOutcome.saved,
            reason: item.subject,
          );
        }
      }
      for (final user in seeded.keys) {
        final drafts = await client.drafts.list(accountIds[user]!);
        expect(drafts.map((d) => d.subject).toSet(), {
          for (final m in seeded[user]!) 'Re: ${m.$2}',
        }, reason: 'drafts of $user');
        expect(drafts, hasLength(2));
      }

      // Nothing was written to or sent through the server: only read commands.
      const readOnly = {
        'CAPABILITY',
        'LOGIN',
        'EXAMINE',
        'UID',
        'LOGOUT',
        'NOOP',
        'ID',
      };
      final verbs = server.commands
          .map((c) => c.split(' ').skip(1).take(1).join().toUpperCase())
          .toSet();
      expect(verbs.difference(readOnly), isEmpty, reason: '$verbs');
      expect(
        server.commands.where(
          (c) =>
              RegExp(r'APPEND|STORE|SELECT|COPY|EXPUNGE|DELETE|CREATE')
                  .hasMatch(c.split(' ').skip(1).take(1).join().toUpperCase()),
        ),
        isEmpty,
      );
      expect(server.commands.join('\n'), isNot(contains(_password)));
      expect(gate.pendingRequests, isEmpty);
      expect(gate.auditTrail, isEmpty);
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );
}
