// IMAP connector over the connector runtime (#1124).
//
// The mail server is a fake session, so these tests check the rules around it:
// scopes, read-only default, revoke, no send path, credentials kept out of
// results, logs and audit rows. The real protocol client is covered against a
// loopback server in enough_mail_session_test.dart.
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/connector_models.dart';
import 'package:pistisai/connectors/connector_runtime.dart';
import 'package:pistisai/connectors/connector_secure_storage.dart';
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

ImapConnectionSettings _settings({
  String host = 'mail.example.com',
  int port = 993,
  String password = _password,
  ImapSecurity security = ImapSecurity.tls,
}) => ImapConnectionSettings(
  host: host,
  port: port,
  username: _user,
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

  setUp(() {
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
        vault.data[ImapConnectorController.accountId],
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
        ImapConnectorController.accountId,
        'mail.list',
        params: {'limit': 50},
      );
      expect(listed.ok, isTrue);
      expect(listed.data, [
        {'id': '7-3'},
        {'id': '7-2'},
      ]);
      final read = await service.read(
        ImapConnectorController.accountId,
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
        ImapConnectorController.accountId,
        'mail.list',
        params: {'limit': 100000},
      );
      await service.read(
        ImapConnectorController.accountId,
        'mail.list',
        params: {'limit': -5},
      );
      expect(world.listLimits, [100, 1]);
      final bad = await service.read(
        ImapConnectorController.accountId,
        'mail.read',
        params: {'id': ''},
      );
      expect(bad.errorCode, 'INVALID_ARGUMENTS');
      final missing = await service.read(
        ImapConnectorController.accountId,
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
          ImapConnectorController.accountId,
          'mail.list',
        );
        expect(result.ok, isFalse);
        expect(result.errorCode, entry.value, reason: entry.key.name);
      }
    });

    test('a damaged stored credential reads as CONNECTION_REQUIRED', () async {
      await controller.connect(_settings());
      vault.data[ImapConnectorController.accountId] = 'garbage';
      final result = await service.read(
        ImapConnectorController.accountId,
        'mail.list',
      );
      expect(result.errorCode, 'CONNECTION_REQUIRED');
    });
  });

  group('drafts', () {
    test('are refused while read-only, and nothing is stored', () async {
      await controller.connect(_settings());
      final result = await service.write(
        ImapConnectorController.accountId,
        'mail.draft',
        params: {'to': 'a@example.com', 'subject': 's', 'body': 'b'},
      );
      expect(result.ok, isFalse);
      expect(result.errorCode, isIn(['TOOL_NOT_ALLOWED', 'READ_ONLY']));
      expect(
        await client.drafts.list(ImapConnectorController.accountId),
        isEmpty,
      );
    });

    test('stay in the app when allowed: no connection, nothing sent', () async {
      await controller.connect(_settings(), allowDrafts: true);
      expect(await controller.draftsEnabled(), isTrue);
      final opened = world.opened.length;
      final result = await service.write(
        ImapConnectorController.accountId,
        'mail.draft',
        params: {'to': 'a@example.com', 'subject': 'Hi', 'body': 'Draft text'},
      );
      expect(result.ok, isTrue);
      expect((result.data as Map)['draftId'], isNotEmpty);
      final drafts = await client.drafts.list(
        ImapConnectorController.accountId,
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
          vault.data[ImapConnectorController.accountId],
          _settings().toCredential(),
        );
        expect(await controller.setDraftsAllowed(false), isTrue);
        final refused = await service.write(
          ImapConnectorController.accountId,
          'mail.draft',
          params: {'to': 'a@example.com', 'subject': 's', 'body': 'b'},
        );
        expect(refused.errorCode, 'READ_ONLY');
      },
    );

    test('invalid draft arguments are rejected', () async {
      await controller.connect(_settings(), allowDrafts: true);
      final result = await service.write(
        ImapConnectorController.accountId,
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
          ImapConnectorController.accountId,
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
        ImapConnectorController.accountId,
        'mail.draft',
        params: {'to': 'a@example.com', 'subject': 's', 'body': 'b'},
      );
      final opened = world.opened.length;

      await controller.revoke();

      expect(vault.data, isEmpty);
      expect(
        store.accounts[ImapConnectorController.accountId]!.status,
        ConnectionStatus.revoked,
      );
      expect(await controller.draftsEnabled(), isFalse);
      expect(
        await client.drafts.list(ImapConnectorController.accountId),
        isEmpty,
      );
      final after = await service.read(
        ImapConnectorController.accountId,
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
      final outcome = await service.revoke(ImapConnectorController.accountId);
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
          ImapConnectorController.accountId,
          tool,
          params: {'id': '7-3'},
        );
        seen.write('${out.ok} ${out.errorCode} ${jsonEncode(out.data)}');
      }
      world.failure = ImapFailure.authFailed;
      final failed = await service.read(
        ImapConnectorController.accountId,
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
          accountId: ImapConnectorController.accountId,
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
        accountId: ImapConnectorController.accountId,
        classifier: const KeywordRuleClassifier(),
        audit: audit,
      );
      final opened = world.opened.length;
      final run = await triage.run();
      expect(run.status, TriageRunStatus.stoppedRevoked);
      expect(world.opened.length, opened);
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
