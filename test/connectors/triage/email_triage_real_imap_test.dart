// Email triage against a REAL IMAP server over the wire (#1281).
//
// Skipped unless PISTISAI_IMAP_TEST_HOST is set. CI starts a disposable
// GreenMail container on loopback (.github/workflows/triage-real-imap.yml).
// Locally: run the same pinned image with the options from that workflow,
// publish ports 3025 (SMTP) and 3143 (IMAP) on 127.0.0.1, then set
// PISTISAI_IMAP_TEST_HOST=127.0.0.1.
//
// This is a throwaway server with a throwaway account. It is not a live
// provider account: that check stays open on the issue.
import 'dart:async';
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

const String _user = 'triage';
const String _password = 'throwaway-test-pw';
const String _address = 'triage@example.com';

String? _env(String name) {
  final value = Platform.environment[name];
  return value == null || value.isEmpty ? null : value;
}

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
  @override
  Future<ConnectorAccount?> load(String id) async => accounts[id];
  @override
  Future<void> save(ConnectorAccount a) async => accounts[a.id] = a;
  @override
  Future<bool> writesEnabled(String id) async => false;
  @override
  Future<void> setWritesEnabled(String id, bool v) async {}
}

/// Minimal SMTP delivery into the container (no auth; GreenMail accepts it).
Future<void> _deliver(
  String host,
  int port, {
  required String from,
  required String subject,
  required String body,
}) async {
  final socket = await Socket.connect(host, port);
  final lines = StreamIterator(
    utf8.decoder.bind(socket).transform(const LineSplitter()),
  );
  Future<void> expectCode(String code) async {
    while (await lines.moveNext().timeout(const Duration(seconds: 10))) {
      final line = lines.current;
      if (line.length >= 4 && line[3] == '-') continue;
      if (!line.startsWith(code)) {
        throw StateError('SMTP expected $code, got "$line"');
      }
      return;
    }
    throw StateError('SMTP closed before $code');
  }

  Future<void> send(String line, String code) async {
    socket.write('$line\r\n');
    await expectCode(code);
  }

  await expectCode('220');
  await send('HELO localhost', '250');
  await send('MAIL FROM:<$from>', '250');
  await send('RCPT TO:<$_address>', '250');
  await send('DATA', '354');
  socket.write(
    'From: $from\r\nTo: $_address\r\nSubject: $subject\r\n'
    'Date: Tue, 01 Dec 2026 12:00:00 +0000\r\n'
    'Content-Type: text/plain; charset=utf-8\r\n\r\n$body\r\n.\r\n',
  );
  await expectCode('250');
  await send('QUIT', '221');
  await lines.cancel();
  await socket.close();
}

Future<void> _waitForPort(String host, int port) async {
  final deadline = DateTime.now().add(const Duration(seconds: 90));
  while (true) {
    try {
      (await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 2),
      ))
          .destroy();
      return;
    } catch (_) {
      if (DateTime.now().isAfter(deadline)) rethrow;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }
}

void main() {
  final host = _env('PISTISAI_IMAP_TEST_HOST');
  final imapPort = int.tryParse(_env('PISTISAI_IMAP_TEST_PORT') ?? '') ?? 3143;
  final smtpPort =
      int.tryParse(_env('PISTISAI_IMAP_TEST_SMTP_PORT') ?? '') ?? 3025;
  final Object skip = host == null
      ? 'set PISTISAI_IMAP_TEST_HOST to run against a disposable IMAP server'
      : false;

  test(
    'triage over a real IMAP server: categories, audit rows, revocation',
    () async {
      final server = host!;
      await _waitForPort(server, imapPort);
      await _waitForPort(server, smtpPort);
      const mails = [
        (
          'boss@example.com',
          'URGENT: contract deadline today',
          'Please sign immediately.',
        ),
        ('team@example.com', 'Weekly notes', 'Notes from the meeting.'),
        (
          'promo@example.com',
          'You have won a free gift',
          'Click here to claim. Unsubscribe any time.',
        ),
      ];
      for (final m in mails) {
        await _deliver(
          server,
          smtpPort,
          from: m.$1,
          subject: m.$2,
          body: m.$3,
        );
      }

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
        newAccountId: () => 'imap-1',
      );
      EmailTriageController triage() => EmailTriageController(
            imap: imap,
            audit: audit,
            classifierFactory: () => const KeywordRuleClassifier(),
          );

      final connected = await imap.connect(
        ImapConnectionSettings(
          host: server,
          port: imapPort,
          username: _user,
          password: _password,
          security: ImapSecurity.none,
        ),
      );
      expect(connected.outcome, ImapConnectOutcome.connected);

      final result = await triage().run();
      expect(result.status, TriageRunStatus.completed);
      expect(
        {for (final i in result.items) i.subject: i.decision.category},
        {
          'URGENT: contract deadline today': TriageCategory.urgent,
          'Weekly notes': TriageCategory.routine,
          'You have won a free gift': TriageCategory.spam,
        },
      );

      List<Map<String, dynamic>> decisions(
        List<dynamic> all,
      ) =>
          [
            for (final r in all)
              if (r.action == EmailTriageService.decisionAction)
                jsonDecode(r.detailsJson! as String) as Map<String, dynamic>,
          ];
      final rows = decisions(await audit.list());
      expect(rows, hasLength(3));
      expect(
        rows.map((r) => r['category']),
        unorderedEquals(['urgent', 'routine', 'spam']),
      );
      final everything = (await audit.list())
          .map((r) => '${r.action}|${r.dataTouched}|${r.detailsJson}')
          .join('\n')
          .toLowerCase();
      for (final text in ['contract deadline', 'free gift', _password]) {
        expect(everything, isNot(contains(text)), reason: text);
      }

      // Revocation: the credential is deleted and triage no longer reads.
      await imap.revoke();
      expect(vault.data, isEmpty);
      final after = await triage().run();
      expect(after.status, TriageRunStatus.stoppedRevoked);
      expect(after.items, isEmpty);
      expect(await triage().availability(), TriageAvailability.notConnected);
      expect(
        decisions(await audit.list()),
        hasLength(3),
        reason: 'no new decisions after revoke',
      );
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
