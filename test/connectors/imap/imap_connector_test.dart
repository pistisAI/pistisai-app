// IMAP connector over the connector runtime (#1124).
//
// The mail server is a fake session, so these tests check the rules around it:
// scopes, read-only default, revoke, no send path, credentials kept out of
// results, logs and audit rows. The real protocol client is covered against a
// loopback server in enough_mail_session_test.dart.
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/connector_models.dart';
import 'package:pistisai/connectors/connector_runtime.dart';
import 'package:pistisai/connectors/connector_secure_storage.dart';
import 'package:pistisai/connectors/imap/imap_account_index.dart';
import 'package:pistisai/connectors/imap/imap_connection_settings.dart';
import 'package:pistisai/connectors/imap/imap_connector_adapter.dart';
import 'package:pistisai/connectors/imap/imap_connector_client.dart';
import 'package:pistisai/connectors/imap/imap_connector_controller.dart';
import 'package:pistisai/connectors/imap/imap_mail_session.dart';
import 'package:pistisai/connectors/triage/email_triage_classifier.dart';
import 'package:pistisai/connectors/triage/email_triage_service.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/agent_action_audit_service.dart';
import 'package:pistisai/services/approval_gate_service.dart';

const String _password = 'app-password-SECRET-123';
const String _user = 'me@example.com';

/// The id the test controller gives the first account it creates.
const String firstId = 'imap-test-1';

ImapConnectionSettings _settings({
  String user = _user,
  String host = 'mail.example.com',
  int port = 993,
  String password = _password,
  ImapSecurity security = ImapSecurity.tls,
}) => ImapConnectionSettings(
  host: host,
  port: port,
  username: user,
  password: password,
  security: security,
);

class _FakeSession implements ImapMailSession {
  _FakeSession(this.world);
  final _World world;

  @override
  Future<void> open(ImapConnectionSettings settings) async {
    world.opened.add(settings);
    if (world.failure != null) throw ImapSessionException(world.failure!);
    if (!settings.isValid) {
      throw const ImapSessionException(ImapFailure.invalidSettings);
    }
  }

  @override
  Future<List<String>> listRecent(int limit) async {
    world.listLimits.add(limit);
    return world.messages.keys.take(limit).toList();
  }

  @override
  Future<ImapMessageContent> read(String id) async {
    final message = world.messages[id];
    if (message == null) {
      throw const ImapSessionException(ImapFailure.notFound);
    }
    return message;
  }

  @override
  Future<void> close() async => world.closed++;
}

class _World {
  final Map<String, ImapMessageContent> messages = {
    '7-3': const ImapMessageContent(
      id: '7-3',
      from: 'Alex Example <alex@example.com>',
      subject: 'URGENT: invoice overdue',
      body: 'Action required: please pay.',
    ),
    '7-2': const ImapMessageContent(
      id: '7-2',
      from: 'news@example.com',
      subject: 'Weekly newsletter',
      body: 'Hello',
    ),
  };
  final List<ImapConnectionSettings> opened = [];
  final List<int> listLimits = [];
  int closed = 0;
  ImapFailure? failure;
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

class _ThrowingIndex implements ImapAccountIndex {
  int writes = 0;
  @override
  Future<List<String>?> read() async => throw StateError('storage locked');
  @override
  Future<void> write(List<String> accountIds) async => writes++;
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

void main() {
  late _World world;
  late _Vault vault;
  late _Store store;
  late ApprovalGateService gate;
  late ImapConnectorClient client;
  late ConnectorService service;
  late ImapConnectorController controller;
  late List<String> printed;
  var ops = 0;
  var accountCounter = 0;

  setUp(() {
    accountCounter = 0;
    world = _World();
    vault = _Vault();
    store = _Store();
    gate = ApprovalGateService();
    client = ImapConnectorClient(sessionFactory: () => _FakeSession(world));
    service = ConnectorService(
      adapter: const ImapConnectorAdapter(),
      client: client,
      vault: vault,
      store: store,
      gate: gate,
      clock: () => DateTime.utc(2026, 12, 1, 12),
    );
    controller = ImapConnectorController(
      service: service,
      client: client,
      vault: vault,
      operationId: () => 'op-${++ops}',
      newAccountId: () => 'imap-test-${++accountCounter}',
    );
    printed = [];
  });

  tearDown(() => gate.dispose());

  group('settings', () {
    test('TLS and STARTTLS are accepted for any host', () {
      expect(_settings().isValid, isTrue);
      expect(
        _settings(port: 143, security: ImapSecurity.startTls).isValid,
        isTrue,
      );
    });

    test('plaintext is refused unless the host is loopback', () {
      expect(
        _settings(security: ImapSecurity.none).issue,
        ImapSettingsIssue.plaintextNotAllowed,
      );
      for (final host in ['localhost', '127.0.0.1', '127.1.2.3', '[::1]']) {
        expect(
          _settings(host: host, security: ImapSecurity.none).isValid,
          isTrue,
          reason: host,
        );
      }
      for (final host in ['127.0.0.1.example.com', '128.0.0.1', '10.0.0.5']) {
        expect(
          _settings(host: host, security: ImapSecurity.none).issue,
          ImapSettingsIssue.plaintextNotAllowed,
          reason: host,
        );
      }
    });

    test('hosts with a scheme, path, credentials or spaces are refused', () {
      for (final host in [
        '',
        'imaps://mail.example.com',
        'mail.example.com/x',
        'me@mail.example.com',
        'mail example.com',
        'mail.example.com:993',
      ]) {
        expect(
          _settings(host: host).issue,
          ImapSettingsIssue.hostInvalid,
          reason: host,
        );
      }
      expect(_settings(port: 0).issue, ImapSettingsIssue.portInvalid);
      expect(_settings(port: 70000).issue, ImapSettingsIssue.portInvalid);
      expect(_settings(password: '').issue, ImapSettingsIssue.passwordEmpty);
    });

    test('the credential round-trips and toString hides secrets', () {
      final parsed = ImapConnectionSettings.tryParse(
        _settings().toCredential(),
      );
      expect(parsed?.password, _password);
      expect(parsed?.host, 'mail.example.com');
      expect(_settings().toString(), isNot(contains(_password)));
      expect(_settings().toString(), isNot(contains(_user)));
      expect(ImapConnectionSettings.tryParse('not json'), isNull);
      expect(ImapConnectionSettings.tryParse(null), isNull);
    });
  });

  group('adapter', () {
    test('has no send scope and cannot send', () {
      const adapter = ImapConnectorAdapter();
      expect(adapter.canSend, isFalse);
      expect(
        adapter.offeredScopes.where((s) => s.access == ConnectorAccess.send),
        isEmpty,
      );
      expect(adapter.offeredScopes.map((s) => s.toolId), [
        'mail.list',
        'mail.read',
        'mail.draft',
      ]);
      final all = adapter.offeredScopes
          .map((s) => '${s.id} ${s.toolId}'.toLowerCase())
          .join(' ');
      expect(all, isNot(contains('send')));
    });

    test('a client has no send tool: it answers TOOL_NOT_FOUND', () async {
      for (final tool in ['mail.send', 'smtp.send', 'mail.reply']) {
        final result = await client.execute(
          'a',
          _settings().toCredential(),
          ConnectorRequest(toolId: tool, access: ConnectorAccess.read),
        );
        expect(result.ok, isFalse);
        expect(result.errorCode, 'TOOL_NOT_FOUND');
      }
      expect(world.opened, isEmpty);
    });
  });

  group('connect and read', () {
    test('connect stores the credential, read-only by default', () async {
      final result = await controller.connect(_settings());
      expect(result.outcome, ImapConnectOutcome.connected);
      expect(
        vault.data[firstId],
        _settings().toCredential(),
      );
      final account = (await controller.account())!;
      expect(account.status, ConnectionStatus.active);
      expect(account.grantedTools.map((t) => t.id), ['mail.list', 'mail.read']);
      expect(await controller.draftsEnabled(), isFalse);
      expect(world.opened, hasLength(1), reason: 'one test sign-in only');
    });

    test('a failed test connection stores nothing', () async {
      world.failure = ImapFailure.authFailed;
      final result = await controller.connect(_settings());
      expect(result.outcome, ImapConnectOutcome.failed);
      expect(result.failure, ImapFailure.authFailed);
      expect(vault.data, isEmpty);
      expect(store.accounts, isEmpty);
    });

    test('invalid or plaintext settings never reach the network', () async {
      final result = await controller.connect(
        _settings(security: ImapSecurity.none),
      );
      expect(result.outcome, ImapConnectOutcome.invalidSettings);
      expect(world.opened, isEmpty);
      final test = await client.test(_settings(security: ImapSecurity.none));
      expect(test.ok, isFalse);
      expect(test.failure, ImapFailure.invalidSettings);
      expect(world.opened, isEmpty);
    });

    test('list and read follow the triage contract', () async {
      await controller.connect(_settings());
      final listed = await service.read(
        firstId,
        'mail.list',
        params: {'limit': 50},
      );
      expect(listed.ok, isTrue);
      expect(listed.data, [
        {'id': '7-3'},
        {'id': '7-2'},
      ]);
      final read = await service.read(
        firstId,
        'mail.read',
        params: {'id': '7-3'},
      );
      expect(read.data, {
        'id': '7-3',
        'from': 'Alex Example <alex@example.com>',
        'subject': 'URGENT: invoice overdue',
        'body': 'Action required: please pay.',
      });
      expect(world.closed, world.opened.length, reason: 'sessions closed');
    });

    test('the list limit is clamped and a bad id is rejected', () async {
      await controller.connect(_settings());
      await service.read(
        firstId,
        'mail.list',
        params: {'limit': 100000},
      );
      await service.read(
        firstId,
        'mail.list',
        params: {'limit': -5},
      );
      expect(world.listLimits, [100, 1]);
      final bad = await service.read(
        firstId,
        'mail.read',
        params: {'id': ''},
      );
      expect(bad.errorCode, 'INVALID_ARGUMENTS');
      final missing = await service.read(
        firstId,
        'mail.read',
        params: {'id': '7-99'},
      );
      expect(missing.errorCode, 'INVALID_ARGUMENTS');
    });

    test('server failures map to the wire vocabulary', () async {
      await controller.connect(_settings());
      for (final entry in {
        ImapFailure.authFailed: 'CONNECTION_REQUIRED',
        ImapFailure.unreachable: 'PROVIDER_ERROR',
        ImapFailure.timeout: 'PROVIDER_ERROR',
        ImapFailure.tlsFailed: 'PROVIDER_ERROR',
      }.entries) {
        world.failure = entry.key;
        final result = await service.read(
          firstId,
          'mail.list',
        );
        expect(result.ok, isFalse);
        expect(result.errorCode, entry.value, reason: entry.key.name);
      }
    });

    test('a damaged stored credential reads as CONNECTION_REQUIRED', () async {
      await controller.connect(_settings());
      vault.data[firstId] = 'garbage';
      final result = await service.read(
        firstId,
        'mail.list',
      );
      expect(result.errorCode, 'CONNECTION_REQUIRED');
    });
  });

  group('drafts', () {
    test('are refused while read-only, and nothing is stored', () async {
      await controller.connect(_settings());
      final result = await service.write(
        firstId,
        'mail.draft',
        params: {'to': 'a@example.com', 'subject': 's', 'body': 'b'},
      );
      expect(result.ok, isFalse);
      expect(result.errorCode, isIn(['TOOL_NOT_ALLOWED', 'READ_ONLY']));
      expect(
        await client.drafts.list(firstId),
        isEmpty,
      );
    });

    test('stay in the app when allowed: no connection, nothing sent', () async {
      await controller.connect(_settings(), allowDrafts: true);
      expect(await controller.draftsEnabled(), isTrue);
      final opened = world.opened.length;
      final result = await service.write(
        firstId,
        'mail.draft',
        params: {'to': 'a@example.com', 'subject': 'Hi', 'body': 'Draft text'},
      );
      expect(result.ok, isTrue);
      expect((result.data as Map)['draftId'], isNotEmpty);
      final drafts = await client.drafts.list(
        firstId,
      );
      expect(drafts.single.subject, 'Hi');
      expect(world.opened.length, opened, reason: 'no mail server contact');
    });

    test(
      'turning drafts off applies at the next call; on needs no password',
      () async {
        await controller.connect(_settings());
        expect(await controller.setDraftsAllowed(true), isTrue);
        expect(await controller.draftsEnabled(), isTrue);
        expect(
          vault.data[firstId],
          _settings().toCredential(),
        );
        expect(await controller.setDraftsAllowed(false), isTrue);
        final refused = await service.write(
          firstId,
          'mail.draft',
          params: {'to': 'a@example.com', 'subject': 's', 'body': 'b'},
        );
        expect(refused.errorCode, 'READ_ONLY');
      },
    );

    test('invalid draft arguments are rejected', () async {
      await controller.connect(_settings(), allowDrafts: true);
      final result = await service.write(
        firstId,
        'mail.draft',
        params: {'subject': 's', 'body': 'b'},
      );
      expect(result.errorCode, 'INVALID_ARGUMENTS');
    });

    test(
      'a send call is refused and never asks the gate or the server',
      () async {
        await controller.connect(_settings(), allowDrafts: true);
        final opened = world.opened.length;
        final result = await service.send(
          firstId,
          'mail.send',
          summary: 'Send mail to a@example.com',
          params: {'to': 'a@example.com'},
        );
        expect(result.ok, isFalse);
        expect(result.errorCode, 'TOOL_NOT_ALLOWED');
        expect(world.opened.length, opened);
      },
    );
  });

  group('revoke', () {
    test('deletes credentials, stops reads and clears drafts', () async {
      await controller.connect(_settings(), allowDrafts: true);
      await service.write(
        firstId,
        'mail.draft',
        params: {'to': 'a@example.com', 'subject': 's', 'body': 'b'},
      );
      final opened = world.opened.length;

      await controller.revoke();

      expect(vault.data, isEmpty);
      expect(
        store.accounts[firstId]!.status,
        ConnectionStatus.revoked,
      );
      expect(await controller.draftsEnabled(), isFalse);
      expect(
        await client.drafts.list(firstId),
        isEmpty,
      );
      final after = await service.read(
        firstId,
        'mail.list',
      );
      expect(after.ok, isFalse);
      expect(after.errorCode, 'CONNECTION_REQUIRED');
      expect(world.opened.length, opened, reason: 'no read after revoke');
    });

    test('works while the server is unreachable and never claims the server '
        'forgot the password', () async {
      await controller.connect(_settings());
      world.failure = ImapFailure.unreachable;
      await controller.revoke();
      expect(vault.data, isEmpty);
      final outcome = await service.revoke(firstId);
      expect(outcome.remoteRevoked, isFalse);
    });

    test('a revoked mailbox can be connected again', () async {
      await controller.connect(_settings());
      await controller.revoke();
      final again = await controller.connect(_settings());
      expect(again.outcome, ImapConnectOutcome.connected);
    });

    test('connecting twice without revoking is refused', () async {
      await controller.connect(_settings());
      final again = await controller.connect(_settings());
      expect(again.outcome, ImapConnectOutcome.alreadyConnected);
    });
  });

  group('credentials stay out of results, logs and audit rows', () {
    test('no result, error or toString holds the password', () async {
      final previous = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) =>
          printed.add(message ?? '');
      addTearDown(() => debugPrint = previous);
      final seen = StringBuffer();
      final connect = await controller.connect(_settings());
      seen.write('${connect.outcome} ${connect.failure}');
      for (final tool in ['mail.list', 'mail.read']) {
        final out = await service.read(
          firstId,
          tool,
          params: {'id': '7-3'},
        );
        seen.write('${out.ok} ${out.errorCode} ${jsonEncode(out.data)}');
      }
      world.failure = ImapFailure.authFailed;
      final failed = await service.read(
        firstId,
        'mail.list',
      );
      seen.write('${failed.errorCode}');
      final account = (await controller.account())!;
      seen
        ..write(account.alias)
        ..write(SecureConnectorAccountStore.encodeAccount(account));
      expect(seen.toString(), isNot(contains(_password)));
      expect(printed.join(), isNot(contains(_password)));
    });

    test(
      'a full triage run audits no credential, host or mailbox text',
      () async {
        final db = LocalBrain.withExecutor(NativeDatabase.memory());
        addTearDown(db.close);
        final audit = AgentActionAuditService(database: db);
        await controller.connect(_settings());
        final triage = EmailTriageService(
          connector: service,
          accountStore: store,
          accountId: firstId,
          classifier: const KeywordRuleClassifier(),
          audit: audit,
        );
        final run = await triage.run();
        expect(run.status, TriageRunStatus.completed);
        expect(run.decisions, hasLength(2));

        final rows = await audit.list();
        expect(rows, isNotEmpty);
        final dump = rows.map((r) => r.toString()).join('\n');
        expect(dump, isNot(contains(_password)));
        expect(dump, isNot(contains('mail.example.com')));
        expect(dump, isNot(contains('invoice')));
        expect(dump, isNot(contains('Action required')));
      },
    );

    test('triage stops at once after revoke', () async {
      final db = LocalBrain.withExecutor(NativeDatabase.memory());
      addTearDown(db.close);
      final audit = AgentActionAuditService(database: db);
      await controller.connect(_settings());
      await controller.revoke();
      final triage = EmailTriageService(
        connector: service,
        accountStore: store,
        accountId: firstId,
        classifier: const KeywordRuleClassifier(),
        audit: audit,
      );
      final opened = world.opened.length;
      final run = await triage.run();
      expect(run.status, TriageRunStatus.stoppedRevoked);
      expect(world.opened.length, opened);
    });
  });

  group('several mailboxes (#1124)', () {
    final alex = _settings(user: 'alex@example.com');
    final sam = _settings(user: 'sam@example.com', host: 'imap.example.com');
    final kim = _settings(user: 'kim@example.com', host: 'mx.example.com');
    final lee = _settings(user: 'lee@example.com', host: 'mail2.example.com');

    ImapConnectorController build({
      int? limit,
      ImapAccountIndex? index,
      String prefix = 'imap-test-',
    }) => ImapConnectorController(
      service: service,
      client: client,
      vault: vault,
      index: index,
      accountLimit: limit ?? ImapConnectorController.defaultAccountLimit,
      operationId: () => 'op-${++ops}',
      newAccountId: () => '$prefix${++accountCounter}',
    );

    test('three mailboxes get their own ids, credentials and read-only '
        'default', () async {
      final a = await controller.connect(alex);
      final b = await controller.connect(sam);
      final c = await controller.connect(kim, allowDrafts: true);
      expect(
        [a, b, c].map((r) => r.outcome),
        everyElement(ImapConnectOutcome.connected),
      );
      final ids = [a.accountId, b.accountId, c.accountId];
      expect(ids.toSet(), hasLength(3));
      expect((await controller.accounts()).map((x) => x.alias), [
        'alex@example.com',
        'sam@example.com',
        'kim@example.com',
      ]);
      expect(vault.data.keys.toSet(), ids.toSet());
      expect(
        ImapConnectionSettings.tryParse(vault.data[ids[1]])?.username,
        'sam@example.com',
      );
      expect(await controller.draftsEnabled(ids[0]), isFalse);
      expect(await controller.draftsEnabled(ids[1]), isFalse);
      expect(await controller.draftsEnabled(ids[2]), isTrue);
    });

    test(
      'mail.list and mail.read use the credential of the account asked',
      () async {
        final a = await controller.connect(alex);
        final b = await controller.connect(sam);
        await controller.listMail(b.accountId!);
        expect(world.opened.last.username, 'sam@example.com');
        final read = await controller.readMail(a.accountId!, '7-3');
        expect(read.ok, isTrue);
        expect(world.opened.last.username, 'alex@example.com');
        final other = await service.read(
          b.accountId!,
          'mail.read',
          params: {'id': '7-2'},
        );
        expect(other.ok, isTrue);
        expect(world.opened.last.host, 'imap.example.com');
      },
    );

    test('the limit defaults to 3 and the fourth is refused without '
        'contacting the server', () async {
      expect(ImapConnectorController.defaultAccountLimit, 3);
      expect(controller.accountLimit, 3);
      for (final settings in [alex, sam, kim]) {
        await controller.connect(settings);
      }
      expect(await controller.limitReached(), isTrue);
      final opened = world.opened.length;
      final fourth = await controller.connect(lee);
      expect(fourth.outcome, ImapConnectOutcome.limitReached);
      expect(world.opened.length, opened);
      expect(await controller.accounts(), hasLength(3));
      expect(vault.data, hasLength(3));
    });

    test('the limit is configurable', () async {
      final small = build(limit: 1, prefix: 'imap-small-');
      expect((await small.connect(alex)).outcome, ImapConnectOutcome.connected);
      expect(
        (await small.connect(sam)).outcome,
        ImapConnectOutcome.limitReached,
      );
    });

    test('two quick connects cannot both pass the limit', () async {
      final small = build(limit: 1, prefix: 'imap-small-');
      final results = await Future.wait([
        small.connect(alex),
        small.connect(sam),
      ]);
      expect(results.map((r) => r.outcome).toSet(), {
        ImapConnectOutcome.connected,
        ImapConnectOutcome.limitReached,
      });
    });

    test(
      'the same mailbox twice is refused; a freed slot can be reused',
      () async {
        await controller.connect(alex);
        final again = await controller.connect(
          _settings(user: 'ALEX@example.com'),
        );
        expect(again.outcome, ImapConnectOutcome.alreadyConnected);
        for (final settings in [sam, kim]) {
          await controller.connect(settings);
        }
        await controller.revoke(id: 'imap-test-2');
        final fourth = await controller.connect(lee);
        expect(fourth.outcome, ImapConnectOutcome.connected);
      },
    );

    test('revoking one deletes only its credential and drafts', () async {
      final a = await controller.connect(alex, allowDrafts: true);
      final b = await controller.connect(sam, allowDrafts: true);
      for (final id in [a.accountId!, b.accountId!]) {
        final out = await service.write(
          id,
          'mail.draft',
          params: {'to': 'x@example.com', 'subject': 's', 'body': 'b'},
        );
        expect(out.ok, isTrue);
      }
      await controller.revoke(id: a.accountId);

      expect(vault.data.keys, [b.accountId]);
      expect(await client.drafts.list(a.accountId!), isEmpty);
      expect(await client.drafts.list(b.accountId!), hasLength(1));
      expect(store.accounts[a.accountId]!.status, ConnectionStatus.revoked);
      expect(await controller.draftsEnabled(b.accountId), isTrue);
      expect((await controller.accounts()).map((x) => x.id), [b.accountId]);
      final still = await controller.listMail(b.accountId!);
      expect(still.ok, isTrue);
      final gone = await controller.listMail(a.accountId!);
      expect(gone.ok, isFalse);
      expect(gone.errorCode, 'CONNECTION_REQUIRED');
    });

    test('drafts are switched per account', () async {
      final a = await controller.connect(alex);
      final b = await controller.connect(sam);
      expect(await controller.setDraftsAllowed(true, id: a.accountId), isTrue);
      expect(await controller.draftsEnabled(a.accountId), isTrue);
      expect(await controller.draftsEnabled(b.accountId), isFalse);
      final refused = await service.write(
        b.accountId!,
        'mail.draft',
        params: {'to': 'x@example.com', 'subject': 's', 'body': 'b'},
      );
      expect(refused.ok, isFalse);
    });

    test('a failed sign-in stores no account and uses no slot', () async {
      world.failure = ImapFailure.authFailed;
      final failed = await controller.connect(alex);
      expect(failed.outcome, ImapConnectOutcome.failed);
      expect(await controller.accounts(), isEmpty);
      expect(vault.data, isEmpty);
    });

    group('migration of the single mailbox from the first release', () {
      Future<void> seedLegacy({bool drafts = false}) async {
        const id = ImapConnectorController.legacyAccountId;
        final settings = _settings(user: 'old@example.com');
        await service.setWritesEnabled(id, drafts);
        final begun = await service.beginConnect(
          accountId: id,
          operationId: 'legacy-op',
          alias: 'old@example.com',
          scopes: (drafts
                  ? ImapConnectorAdapter.scopes
                  : ImapConnectorAdapter.readScopes)
              .toSet(),
        );
        await service.completeConnect(
          accountId: id,
          operation: begun.operation!,
          grantedScopes: begun.operation!.requestedScopes,
          credential: settings.toCredential(),
        );
      }

      test('the legacy account is listed and keeps working', () async {
        await seedLegacy();
        final index = InMemoryImapAccountIndex();
        final migrated = build(index: index);
        final list = await migrated.accounts();
        expect(list.map((a) => a.id), ['imap-primary']);
        expect(list.single.alias, 'old@example.com');
        expect(await index.read(), ['imap-primary']);
        final out = await migrated.listMail('imap-primary');
        expect(out.ok, isTrue);
        expect(world.opened.last.username, 'old@example.com');
        // The single-account calls of the first release still work.
        expect((await migrated.account())!.id, 'imap-primary');
        expect(await migrated.draftsEnabled(), isFalse);
      });

      test(
        'it counts toward the limit and new accounts add beside it',
        () async {
          await seedLegacy(drafts: true);
          final migrated = build();
          expect(await migrated.draftsEnabled('imap-primary'), isTrue);
          expect(
            (await migrated.connect(alex)).outcome,
            ImapConnectOutcome.connected,
          );
          expect(
            (await migrated.connect(sam)).outcome,
            ImapConnectOutcome.connected,
          );
          expect(
            (await migrated.connect(kim)).outcome,
            ImapConnectOutcome.limitReached,
          );
          await migrated.revoke(id: 'imap-primary');
          expect(vault.data.containsKey('imap-primary'), isFalse);
          expect(await migrated.accounts(), hasLength(2));
        },
      );

      test('no legacy account: an empty index is written once', () async {
        final index = InMemoryImapAccountIndex();
        final fresh = build(index: index);
        expect(await fresh.accounts(), isEmpty);
        expect(await index.read(), isEmpty);
      });

      test('an unreadable index is not overwritten', () async {
        await seedLegacy();
        final broken = _ThrowingIndex();
        final c = build(index: broken);
        expect(await c.accounts(), isEmpty);
        expect(broken.writes, 0);
      });
    });

    test('the secure-storage index and keys migrate a stored legacy account',
        () async {
      FlutterSecureStorage.setMockInitialValues({});
      const storage = FlutterSecureStorage();
      final secureStore = SecureConnectorAccountStore(storage: storage);
      final secureVault = SecureConnectorCredentialVault(storage: storage);
      final secureIndex = SecureImapAccountIndex(storage: storage);
      // What the first release left behind: keyed account, credential and
      // writes flag, and no index.
      await secureStore.save(
        const ConnectorAccount(
          id: 'imap-primary',
          providerId: 'imap',
          alias: 'old@example.com',
          status: ConnectionStatus.active,
          grantedTools: [
            ConnectorTool(id: 'mail.list', label: 'List recent mail'),
            ConnectorTool(id: 'mail.read', label: 'Read a message'),
          ],
        ),
      );
      await secureVault.write(
        'imap-primary',
        _settings(user: 'old@example.com').toCredential(),
      );
      expect(await secureIndex.read(), isNull);
      final migrated = ImapConnectorController(
        service: ConnectorService(
          adapter: const ImapConnectorAdapter(),
          client: client,
          vault: secureVault,
          store: secureStore,
          gate: gate,
        ),
        client: client,
        vault: secureVault,
        index: secureIndex,
        newAccountId: () => 'imap-test-${++accountCounter}',
      );
      expect((await migrated.accounts()).single.id, 'imap-primary');
      expect(await secureIndex.read(), ['imap-primary']);
      expect((await migrated.listMail('imap-primary')).ok, isTrue);
      final added = await migrated.connect(_settings(user: 'new@example.com'));
      expect(await secureIndex.read(), ['imap-primary', added.accountId]);
      await migrated.revoke(id: 'imap-primary');
      expect(await secureVault.read('imap-primary'), isNull);
      expect(await secureVault.read(added.accountId!), isNotNull);
      expect(await secureIndex.read(), [added.accountId]);
    });

    test('no credential reaches results, errors or the printed log', () async {
      final previous = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) =>
          printed.add(message ?? '');
      addTearDown(() => debugPrint = previous);
      final seen = StringBuffer();
      for (final settings in [alex, sam]) {
        final r = await controller.connect(settings);
        seen.write('${r.outcome} ${r.accountId}');
      }
      final limited = build(limit: 2);
      final over = await limited.connect(kim);
      final dup = await controller.connect(alex);
      seen.write('${over.outcome} ${dup.outcome}');
      for (final account in await controller.accounts()) {
        final out = await controller.listMail(account.id);
        seen.write('${out.ok} ${jsonEncode(out.data)}');
        seen.write(SecureConnectorAccountStore.encodeAccount(account));
      }
      await controller.revoke(id: 'imap-test-1');
      expect(seen.toString(), isNot(contains(_password)));
      expect(printed.join(), isNot(contains(_password)));
    });
  });

  group('account store encoding', () {
    test('round-trips an account and rejects damaged records', () {
      final account = ConnectorAccount(
        id: 'imap-primary',
        providerId: 'imap',
        alias: _user,
        status: ConnectionStatus.active,
        grantedTools: const [
          ConnectorTool(id: 'mail.list', label: 'List recent mail'),
        ],
        lastSuccessfulSync: DateTime.utc(2026, 12, 1, 9),
      );
      final decoded = SecureConnectorAccountStore.decodeAccount(
        SecureConnectorAccountStore.encodeAccount(account),
      )!;
      expect(decoded.status, ConnectionStatus.active);
      expect(decoded.grantedTools.single.id, 'mail.list');
      expect(decoded.lastSuccessfulSync, DateTime.utc(2026, 12, 1, 9));
      expect(SecureConnectorAccountStore.decodeAccount('{}'), isNull);
      expect(SecureConnectorAccountStore.decodeAccount('nope'), isNull);
      expect(
        SecureConnectorAccountStore.decodeAccount(
          '{"id":"a","providerId":"imap","alias":"x","status":"bogus"}',
        ),
        isNull,
      );
    });
  });
}
