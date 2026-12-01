// Email triage over the connector runtime (#1281, tests for #1282).
//
// Everything is faked: the mailbox client, the Slack HTTP client, the local
// model endpoint and the settings store. No real mailbox, model or network is
// used, and every test that sends something checks which hosts were reached.
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/connectors/connector_models.dart';
import 'package:pistisai/connectors/connector_provider_adapter.dart';
import 'package:pistisai/connectors/connector_runtime.dart';
import 'package:pistisai/connectors/connector_state_machine.dart';
import 'package:pistisai/connectors/triage/email_triage_classifier.dart';
import 'package:pistisai/connectors/triage/email_triage_models.dart';
import 'package:pistisai/connectors/triage/email_triage_service.dart';
import 'package:pistisai/connectors/triage/slack_triage_notifier.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/services/agent_action_audit_service.dart';
import 'package:pistisai/services/approval_gate_service.dart';
import 'package:pistisai/services/bookkeeping/local_category_model.dart';
import 'package:pistisai/services/hardware/local_model_capability.dart';
import 'package:pistisai/services/hardware/local_model_harness.dart';

// Obviously fake: not a real webhook.
const String _webhook = 'https://hooks.slack.com/services/T000/B000/XXXX';

const _listScope = ConnectorScope(
  id: 'mail.list',
  toolId: 'mail.list',
  label: 'List mail',
);
const _readScope = ConnectorScope(
  id: 'mail.read',
  toolId: 'mail.read',
  label: 'Read mail',
);
const _writeScope = ConnectorScope(
  id: 'mail.label',
  toolId: 'mail.label',
  label: 'Label mail',
  access: ConnectorAccess.write,
);
const _sendScope = ConnectorScope(
  id: 'mail.send',
  toolId: 'mail.send',
  label: 'Send mail',
  access: ConnectorAccess.send,
);

class _Adapter implements ConnectorProviderAdapter {
  @override
  String get providerId => 'fake-mail';
  @override
  String get displayName => 'Fake mail';
  @override
  bool get readOnly => false;
  @override
  bool get canSend => true;
  @override
  List<ConnectorScope> get offeredScopes => const [
    _listScope,
    _readScope,
    _writeScope,
    _sendScope,
  ];

  @override
  ConnectorStep beginConnect({
    required ConnectorStateMachine machine,
    ConnectorAccount? existing,
    required String accountId,
    required String operationId,
    required String alias,
    required DateTime now,
    Set<ConnectorScope>? scopes,
  }) {
    return machine.issueLink(
      account: existing,
      providerId: providerId,
      accountId: accountId,
      operationId: operationId,
      alias: alias,
      requestedScopes: [
        for (final s in offeredScopes)
          if (scopes == null || scopes.contains(s)) s,
      ],
      link: Uri(
        scheme: 'pistisai-local',
        host: 'connector',
        path: '/$operationId',
      ),
      now: now,
    );
  }

  @override
  ConnectorStep revoke({
    required ConnectorStateMachine machine,
    required ConnectorAccount account,
    required DateTime now,
  }) => machine.revoke(account: account, now: now);
}

class _Mailbox implements ConnectorClient {
  _Mailbox(this.messages);

  final List<Map<String, Object?>> messages;
  final List<ConnectorRequest> calls = [];

  /// Listed by the provider but failing when read.
  final List<String> ghostIds = [];

  int get reads => calls.length;

  @override
  Uri authorizationLink(String operationId, List<ConnectorScope> scopes) => Uri(
    scheme: 'pistisai-local',
    host: 'connector',
    path: '/re/$operationId',
  );

  @override
  Future<bool> revokeRemote(String accountId, String credential) async => true;

  @override
  Future<ConnectorResult> execute(
    String accountId,
    String credential,
    ConnectorRequest request,
  ) async {
    calls.add(request);
    if (request.toolId == 'mail.list') {
      return ConnectorResult.success([
        for (final m in messages) {'id': m['id']},
        for (final id in ghostIds) {'id': id},
      ]);
    }
    if (request.toolId == 'mail.read') {
      final id = request.params['id'];
      if (ghostIds.contains(id)) {
        return const ConnectorResult.failure('NOT_FOUND');
      }
      return ConnectorResult.success(messages.firstWhere((m) => m['id'] == id));
    }
    return const ConnectorResult.failure('TOOL_NOT_ALLOWED');
  }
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

/// Claims the account is always active, as a stale cache would. Used to prove
/// the runtime's own refusal also stops a run.
class _StaleStore extends _Store {
  _StaleStore(this.account);
  final ConnectorAccount account;
  @override
  Future<ConnectorAccount?> load(String id) async => account;
}

class _Settings implements SlackTriageSettingsStore {
  _Settings({this.enabled = false, this.webhook});
  bool enabled;
  String? webhook;
  @override
  Future<bool> readEnabled() async => enabled;
  @override
  Future<String?> readWebhook() async => webhook;
  @override
  Future<bool> writeEnabled(bool v) async {
    enabled = v;
    return true;
  }

  @override
  Future<bool> writeWebhook(String? url) async {
    webhook = url;
    if (url == null) enabled = false;
    return true;
  }
}

class _FakeModel implements LocalCategoryModel {
  _FakeModel({this.available = true, this.answer, this.throws = false});
  final bool available;
  final String? Function(String prompt)? answer;
  final bool throws;
  final List<String> prompts = [];
  @override
  Future<bool> isAvailable() async => available;
  @override
  Future<String?> complete(String prompt) async {
    prompts.add(prompt);
    if (throws) throw StateError('model failed');
    return answer?.call(prompt);
  }
}

class _FailingAudit extends AgentActionAuditService {
  _FailingAudit(LocalBrain db) : super(database: db);
  @override
  Future<int> record({
    required String action,
    required String dataTouched,
    required String authorizationStatus,
    required String outcome,
    String? agentId,
    String? authorizedBy,
    Map<String, dynamic>? details,
    DateTime? timestamp,
  }) => throw StateError('disk full');
}

/// Runs [hook] while it classifies, to revoke the account at that moment.
class _HookClassifier implements EmailTriageClassifier {
  _HookClassifier(this.inner, this.hook);
  final EmailTriageClassifier inner;
  final Future<void> Function(MailboxMessage m) hook;
  @override
  Future<void> prepare() => inner.prepare();
  @override
  Future<TriageClassification> classify(MailboxMessage m) async {
    final r = await inner.classify(m);
    await hook(m);
    return r;
  }
}

const _urgentMail = {
  'id': 'm-1',
  'from': 'boss@example.com',
  'subject': 'URGENT: contract deadline today',
  'body': 'Please sign immediately.',
};
const _routineMail = {
  'id': 'm-2',
  'from': 'team@example.com',
  'subject': 'Weekly notes',
  'body': 'Notes from the meeting are attached.',
};
const _spamMail = {
  'id': 'm-3',
  'from': 'promo@example.com',
  'subject': 'You have won a free gift',
  'body': 'Click here to claim. Unsubscribe any time.',
};

LocalModelHarnessDetection _ollamaAt(String base) => LocalModelHarnessDetection(
  kind: LocalModelHarnessKind.ollama,
  baseUrl: base,
);

void main() {
  final now = DateTime.utc(2026, 11, 30, 12);
  late _Mailbox mailbox;
  late _Vault vault;
  late _Store store;
  late ApprovalGateService gate;
  late ConnectorService connector;
  late LocalBrain db;
  late AgentActionAuditService audit;
  late AppLocalizations l10n;

  setUp(() {
    mailbox = _Mailbox([_urgentMail, _routineMail, _spamMail]);
    vault = _Vault();
    store = _Store();
    gate = ApprovalGateService();
    connector = ConnectorService(
      adapter: _Adapter(),
      client: mailbox,
      vault: vault,
      store: store,
      gate: gate,
      clock: () => now,
    );
    db = LocalBrain.withExecutor(NativeDatabase.memory());
    audit = AgentActionAuditService(database: db);
    l10n = lookupAppLocalizations(const Locale('en'));
  });

  tearDown(() async {
    gate.dispose();
    await db.close();
  });

  Future<void> connect({String op = 'op-1'}) async {
    final begun = await connector.beginConnect(
      accountId: 'a1',
      operationId: op,
      alias: 'Work',
    );
    expect(begun.applied, isTrue, reason: begun.errorCode);
    final done = await connector.completeConnect(
      accountId: 'a1',
      operation: begun.operation!,
      grantedScopes: begun.operation!.requestedScopes,
      credential: 'secret-token',
    );
    expect(done.account.status, ConnectionStatus.active);
  }

  /// Slack side: records every request and answers [status].
  late List<http.BaseRequest> slackRequests;
  late List<String> slackBodies;
  MockClient slackClient({int status = 200, Future<void> Function()? after}) {
    slackRequests = [];
    slackBodies = [];
    return MockClient((request) async {
      slackRequests.add(request);
      slackBodies.add(request.body);
      await after?.call();
      return http.Response('ok', status);
    });
  }

  SlackTriageNotifier notifierFor(
    SlackTriageSettingsStore settings,
    http.Client client,
  ) => SlackTriageNotifier(
    store: settings,
    client: client,
    formatText: (d) => slackTriageText(d, l10n),
  );

  EmailTriageService serviceWith({
    EmailTriageClassifier classifier = const KeywordRuleClassifier(),
    SlackTriageNotifier? notifier,
    ConnectorAccountStore? accountStore,
  }) => EmailTriageService(
    connector: connector,
    accountStore: accountStore ?? store,
    accountId: 'a1',
    classifier: classifier,
    audit: audit,
    notifier: notifier,
  );

  Future<List<Map<String, dynamic>>> auditDetails(String action) async {
    final rows = await audit.list();
    return [
      for (final r in rows)
        if (r.action == action)
          jsonDecode(r.detailsJson!) as Map<String, dynamic>,
    ];
  }

  group('rules classifier', () {
    const rules = KeywordRuleClassifier();

    Future<TriageCategory> category(String subject, [String body = '']) async =>
        (await rules.classify(
          MailboxMessage(id: 'x', subject: subject, body: body),
        )).category;

    test('urgent, routine and spam, in English and French', () async {
      expect(await category('URGENT: sign today'), TriageCategory.urgent);
      expect(
        await category('Action requise avant la date limite'),
        TriageCategory.urgent,
      );
      expect(await category('Lunch on Friday?'), TriageCategory.routine);
      expect(await category('You have won a lottery'), TriageCategory.spam);
      expect(await category('Vous avez gagné !'), TriageCategory.spam);
    });

    test('spam wins over urgent; one weak spam word is not enough', () async {
      expect(await category('Urgent: you have won'), TriageCategory.spam);
      expect(
        await category('Newsletter', 'Unsubscribe at the bottom.'),
        TriageCategory.routine,
      );
      expect(
        await category('Offer', 'Click here. Unsubscribe.'),
        TriageCategory.spam,
      );
    });

    test('the source is rules', () async {
      final r = await rules.classify(const MailboxMessage(id: 'x'));
      expect(r.source, TriageSource.rules);
    });
  });

  group('model classifier', () {
    test('uses the model answer when it is exactly one category', () async {
      final model = _FakeModel(answer: (_) => 'Urgent.');
      final c = ModelEmailTriageClassifier(model: model);
      await c.prepare();
      final r = await c.classify(
        const MailboxMessage(id: 'x', subject: 'Lunch', body: 'noon'),
      );
      expect(r.category, TriageCategory.urgent);
      expect(r.source, TriageSource.model);
      expect(model.prompts.single, contains('Subject: Lunch'));
    });

    test(
      'falls back to the rules when the answer is not one category',
      () async {
        for (final answer in <String?>[
          'I think it is urgent',
          'important',
          '',
          null,
        ]) {
          final c = ModelEmailTriageClassifier(
            model: _FakeModel(answer: (_) => answer),
          );
          await c.prepare();
          final r = await c.classify(
            const MailboxMessage(id: 'x', subject: 'You have won a lottery'),
          );
          expect(r.category, TriageCategory.spam, reason: '$answer');
          expect(r.source, TriageSource.rules, reason: '$answer');
        }
      },
    );

    test('falls back when the model is unavailable or throws', () async {
      for (final model in [
        _FakeModel(available: false, answer: (_) => 'urgent'),
        _FakeModel(throws: true),
      ]) {
        final c = ModelEmailTriageClassifier(model: model);
        await c.prepare();
        final r = await c.classify(const MailboxMessage(id: 'x'));
        expect(r.source, TriageSource.rules);
        expect(r.category, TriageCategory.routine);
      }
    });

    test(
      'a non-loopback model endpoint is rejected and never contacted',
      () async {
        final requests = <Uri>[];
        final client = MockClient((r) async {
          requests.add(r.url);
          return http.Response('{}', 200);
        });
        final model = LoopbackCategoryModel(
          client: client,
          detect: () async => _ollamaAt('http://192.0.2.10:11434'),
        );
        final c = ModelEmailTriageClassifier(model: model);
        await c.prepare();
        final r = await c.classify(
          const MailboxMessage(id: 'x', subject: 'Hi'),
        );
        expect(r.source, TriageSource.rules);
        expect(requests, isEmpty);
      },
    );

    test('a loopback Ollama is used, and only loopback is contacted', () async {
      final requests = <Uri>[];
      final client = MockClient((r) async {
        requests.add(r.url);
        if (r.url.path == '/api/ps') {
          return http.Response(
            jsonEncode({
              'models': [
                {'name': 'tiny:1b'},
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'message': {'content': 'spam'},
          }),
          200,
        );
      });
      final model = LoopbackCategoryModel(
        client: client,
        detect: () async => _ollamaAt('http://127.0.0.1:11434'),
      );
      final c = ModelEmailTriageClassifier(model: model);
      await c.prepare();
      final r = await c.classify(const MailboxMessage(id: 'x', subject: 'Hi'));
      expect(r.category, TriageCategory.spam);
      expect(r.source, TriageSource.model);
      expect(requests, isNotEmpty);
      expect(requests.every((u) => u.host == '127.0.0.1'), isTrue);
    });
  });

  group('slack webhook url', () {
    test('accepts only https hooks.slack.com services urls', () {
      expect(parseSlackWebhookUrl(_webhook), isNotNull);
      expect(parseSlackWebhookUrl('  $_webhook  '), isNotNull);
      for (final bad in [
        '',
        'not a url',
        'http://hooks.slack.com/services/T000/B000/XXXX',
        'https://example.com/services/T000/B000/XXXX',
        'https://hooks.slack.com.example.com/services/T000/B000/XXXX',
        'https://hooks.slack.com@example.com/services/T000/B000/XXXX',
        'https://user:pw@hooks.slack.com/services/T000/B000/XXXX',
        'https://hooks.slack.com:8443/services/T000/B000/XXXX',
        'https://hooks.slack.com/services/T000/B000/XXXX?x=1',
        'https://hooks.slack.com/services/T000/B000/XXXX#frag',
        'https://hooks.slack.com/other/T000/B000/XXXX',
        'https://hooks.slack.com/services/T000',
        'https://hooks.slack.com/',
      ]) {
        expect(parseSlackWebhookUrl(bad), isNull, reason: bad);
      }
      expect(parseSlackWebhookUrl(null), isNull);
    });
  });

  group('slack notifier', () {
    final decision = TriageDecision(
      messageIdHash: TriageDecision.hashMessageId('m-1'),
      category: TriageCategory.urgent,
      source: TriageSource.rules,
      accountAlias: 'Work',
    );

    test(
      'off by default: nothing is sent and the webhook is not used',
      () async {
        final client = slackClient();
        final status = await notifierFor(
          _Settings(webhook: _webhook),
          client,
        ).notify(decision);
        expect(status, SlackNotifyStatus.disabled);
        expect(slackRequests, isEmpty);
      },
    );

    test('enabled without a valid webhook sends nothing', () async {
      for (final hook in <String?>[
        null,
        'https://example.com/services/T000/B000/XXXX',
        'http://hooks.slack.com/services/T000/B000/XXXX',
      ]) {
        final client = slackClient();
        final status = await notifierFor(
          _Settings(enabled: true, webhook: hook),
          client,
        ).notify(decision);
        expect(status, SlackNotifyStatus.notConfigured, reason: '$hook');
        expect(slackRequests, isEmpty, reason: '$hook');
      }
    });

    test('posts one minimal message to hooks.slack.com over https', () async {
      final client = slackClient();
      final status = await notifierFor(
        _Settings(enabled: true, webhook: _webhook),
        client,
      ).notify(decision);
      expect(status, SlackNotifyStatus.sent);
      final request = slackRequests.single as http.Request;
      expect(request.method, 'POST');
      expect(request.url.scheme, 'https');
      expect(request.url.host, 'hooks.slack.com');
      expect(request.followRedirects, isFalse);
      final text = (jsonDecode(slackBodies.single) as Map)['text'] as String;
      expect(text, slackTriageText(decision, l10n));
      expect(text, contains('Urgent'));
      expect(text, contains(decision.shortRef));
      expect(text, isNot(contains('m-1')));
      expect(text, isNot(contains('Work')));
      expect(jsonDecode(slackBodies.single), hasLength(1));
    });

    test(
      'a failing or throwing endpoint reports failure without the url',
      () async {
        final bad = slackClient(status: 500);
        expect(
          await notifierFor(
            _Settings(enabled: true, webhook: _webhook),
            bad,
          ).notify(decision),
          SlackNotifyStatus.failed,
        );
        final thrower = MockClient((_) async => throw StateError(_webhook));
        expect(
          await notifierFor(
            _Settings(enabled: true, webhook: _webhook),
            thrower,
          ).notify(decision),
          SlackNotifyStatus.failed,
        );
      },
    );
  });

  group('triage run (#1282)', () {
    test('a test email is classified, notified to Slack and logged', () async {
      await connect();
      final settings = _Settings(enabled: true, webhook: _webhook);
      final result = await serviceWith(
        notifier: notifierFor(settings, slackClient()),
      ).run();

      expect(result.status, TriageRunStatus.completed);
      expect(
        [for (final d in result.decisions) d.category],
        [TriageCategory.urgent, TriageCategory.routine, TriageCategory.spam],
      );

      // Slack: one post per decision, only to hooks.slack.com.
      expect(slackRequests, hasLength(3));
      expect(
        slackRequests.every(
          (r) => r.url.scheme == 'https' && r.url.host == 'hooks.slack.com',
        ),
        isTrue,
      );
      expect(slackBodies[0], contains('Urgent'));
      expect(slackBodies[1], contains('Routine'));
      expect(slackBodies[2], contains('Spam'));

      // Audit: one decision row each, with only allowlisted details.
      final rows = await auditDetails(EmailTriageService.decisionAction);
      expect(rows, hasLength(3));
      for (final row in rows) {
        expect(row.keys.toSet(), {
          'issue',
          'messageIdHash',
          'category',
          'source',
          'accountAlias',
          'slack',
        });
        expect(row['issue'], '#1281');
        expect(row['source'], 'rules');
        expect(row['accountAlias'], 'Work');
        expect(row['slack'], 'sent');
      }
      expect(
        rows.map((r) => r['category']),
        unorderedEquals(['urgent', 'routine', 'spam']),
      );
    });

    test(
      'audit rows hold no subject, sender, body or raw message id',
      () async {
        await connect();
        await serviceWith().run();
        final everything = (await audit.list())
            .map(
              (r) =>
                  '${r.action}|${r.dataTouched}|${r.agentId}|${r.detailsJson}',
            )
            .join('\n')
            .toLowerCase();
        for (final secret in [
          'urgent: contract',
          'deadline today',
          'boss@example.com',
          'team@example.com',
          'promo@example.com',
          'weekly notes',
          'sign immediately',
          'free gift',
          'm-1',
          'm-2',
          'm-3',
          'secret-token',
        ]) {
          expect(everything, isNot(contains(secret)), reason: secret);
        }
      },
    );

    test('Slack off (default): triage still logs and nothing leaves', () async {
      await connect();
      final client = slackClient();
      final result = await serviceWith(
        notifier: notifierFor(_Settings(webhook: _webhook), client),
      ).run();
      expect(result.decisions, hasLength(3));
      expect(slackRequests, isEmpty);
      final rows = await auditDetails(EmailTriageService.decisionAction);
      expect(rows.every((r) => r['slack'] == 'disabled'), isTrue);
    });

    test(
      'uses the model when available, and records the model as source',
      () async {
        await connect();
        final model = _FakeModel(answer: (_) => 'routine');
        final result = await serviceWith(
          classifier: ModelEmailTriageClassifier(model: model),
        ).run();
        expect(
          result.decisions.map((d) => d.category),
          everyElement(TriageCategory.routine),
        );
        expect(
          result.decisions.map((d) => d.source),
          everyElement(TriageSource.model),
        );
        expect(model.prompts, hasLength(3));
      },
    );

    test('only reads: no write, no send, writes stay off', () async {
      await connect();
      await serviceWith().run();
      expect(mailbox.calls, isNotEmpty);
      expect(
        mailbox.calls.map((c) => c.access),
        everyElement(ConnectorAccess.read),
      );
      expect(mailbox.calls.map((c) => c.toolId).toSet(), {
        'mail.list',
        'mail.read',
      });
      expect(await store.writesEnabled('a1'), isFalse);
    });

    test('not connected: no read, no notification, a blocked row', () async {
      final client = slackClient();
      final result = await serviceWith(
        notifier: notifierFor(
          _Settings(enabled: true, webhook: _webhook),
          client,
        ),
      ).run();
      expect(result.status, TriageRunStatus.stoppedRevoked);
      expect(result.errorCode, 'CONNECTION_REQUIRED');
      expect(mailbox.reads, 0);
      expect(slackRequests, isEmpty);
      final stopped = await auditDetails(EmailTriageService.stoppedAction);
      expect(stopped.single['reason'], 'CONNECTION_REQUIRED');
    });

    test(
      'revoked while a message is being classified: stops at once',
      () async {
        await connect();
        final client = slackClient();
        final classifier = _HookClassifier(const KeywordRuleClassifier(), (
          m,
        ) async {
          if (m.id == 'm-1') await connector.revoke('a1');
        });
        final result = await serviceWith(
          classifier: classifier,
          notifier: notifierFor(
            _Settings(enabled: true, webhook: _webhook),
            client,
          ),
        ).run();

        expect(result.status, TriageRunStatus.stoppedRevoked);
        expect(result.decisions, isEmpty);
        // list + the one message read; nothing after the revoke.
        expect(mailbox.reads, 2);
        expect(slackRequests, isEmpty);
        expect(await auditDetails(EmailTriageService.decisionAction), isEmpty);
        expect(
          await auditDetails(EmailTriageService.stoppedAction),
          hasLength(1),
        );
        expect(vault.data, isEmpty);
      },
    );

    test(
      'revoked after the first message: no further reads or posts',
      () async {
        await connect();
        final client = slackClient(
          after: () async {
            await connector.revoke('a1');
          },
        );
        final result = await serviceWith(
          notifier: notifierFor(
            _Settings(enabled: true, webhook: _webhook),
            client,
          ),
        ).run();

        expect(result.status, TriageRunStatus.stoppedRevoked);
        expect(result.decisions, hasLength(1));
        expect(mailbox.reads, 2, reason: 'list + first message only');
        expect(slackRequests, hasLength(1));
        final decisions = await auditDetails(EmailTriageService.decisionAction);
        expect(decisions, hasLength(1));
        final stopped = await auditDetails(EmailTriageService.stoppedAction);
        expect(stopped.single['processed'], 1);
      },
    );

    test('the runtime refusing a read also stops the run', () async {
      await connect();
      await connector.revoke('a1');
      final stale = _StaleStore(
        ConnectorAccount(
          id: 'a1',
          providerId: 'fake-mail',
          alias: 'Work',
          status: ConnectionStatus.active,
          grantedTools: const [
            ConnectorTool(id: 'mail.list', label: 'List mail'),
            ConnectorTool(id: 'mail.read', label: 'Read mail'),
          ],
        ),
      );
      final before = mailbox.reads;
      final result = await serviceWith(accountStore: stale).run();
      expect(result.status, TriageRunStatus.stoppedRevoked);
      expect(result.errorCode, 'CONNECTION_REQUIRED');
      expect(mailbox.reads, before, reason: 'the client was never reached');
    });

    test(
      'revocation is reversible: after reconnecting, triage works again',
      () async {
        await connect();
        expect((await serviceWith().run()).decisions, hasLength(3));

        await connector.revoke('a1');
        final calls = mailbox.reads;
        final blocked = await serviceWith().run();
        expect(blocked.status, TriageRunStatus.stoppedRevoked);
        expect(mailbox.reads, calls);

        await connect(op: 'op-2');
        final again = await serviceWith().run();
        expect(again.status, TriageRunStatus.completed);
        expect(again.decisions, hasLength(3));
      },
    );

    test('a read-scope-less account is refused', () async {
      final begun = await connector.beginConnect(
        accountId: 'a1',
        operationId: 'op-1',
        alias: 'Work',
        scopes: {_listScope},
      );
      await connector.completeConnect(
        accountId: 'a1',
        operation: begun.operation!,
        grantedScopes: begun.operation!.requestedScopes,
        credential: 'secret-token',
      );
      final result = await serviceWith().run();
      expect(result.status, TriageRunStatus.stoppedRevoked);
      expect(mailbox.reads, 0);
    });

    test('a decision that cannot be logged ends the run', () async {
      await connect();
      final failing = _FailingAudit(db);
      final result = await EmailTriageService(
        connector: connector,
        accountStore: store,
        accountId: 'a1',
        classifier: const KeywordRuleClassifier(),
        audit: failing,
      ).run();
      expect(result.status, TriageRunStatus.failed);
      expect(result.errorCode, 'AUDIT_FAILED');
      expect(result.decisions, isEmpty);
      expect(mailbox.reads, 2, reason: 'list + first message, then stop');
    });

    test(
      'a message that fails to read is skipped and the run continues',
      () async {
        await connect();
        mailbox.ghostIds.add('m-ghost');
        final result = await serviceWith().run();
        expect(result.status, TriageRunStatus.completed);
        expect(result.decisions, hasLength(3));
        expect(mailbox.reads, 5, reason: 'list + 4 message reads');
      },
    );
  });

  group('no unexpected network', () {
    test('triage code has no http client except the Slack notifier', () {
      final dir = Directory('lib/connectors/triage');
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();
      expect(files, isNotEmpty);
      for (final f in files) {
        final name = f.uri.pathSegments.last;
        final text = f.readAsStringSync();
        expect(text, isNot(contains('dart:io')), reason: name);
        expect(text, isNot(contains('HttpClient')), reason: name);
        expect(text, isNot(contains('WebSocket')), reason: name);
        if (name != 'slack_triage_notifier.dart') {
          expect(text, isNot(contains('package:http/')), reason: name);
        }
      }
    });

    test('the only hardcoded host is hooks.slack.com', () {
      final text = File('lib/connectors/triage/slack_triage_notifier.dart')
          .readAsStringSync();
      final hosts = RegExp(r'https?://([a-z0-9.-]+)')
          .allMatches(text)
          .map((m) => m.group(1))
          .toSet();
      expect(hosts.difference({'hooks.slack.com'}), isEmpty);
      expect(slackWebhookHost, 'hooks.slack.com');
    });
  });
}
