// "Triage inbox now" card (#1281). The mail server is a fake session, so no
// network is used; the audit journal is an in-memory database.
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/connector_models.dart';
import 'package:pistisai/connectors/connector_runtime.dart';
import 'package:pistisai/connectors/imap/imap_connection_settings.dart';
import 'package:pistisai/connectors/imap/imap_connector_adapter.dart';
import 'package:pistisai/connectors/imap/imap_connector_client.dart';
import 'package:pistisai/connectors/imap/imap_connector_controller.dart';
import 'package:pistisai/connectors/imap/imap_mail_session.dart';
import 'package:pistisai/connectors/triage/email_triage_classifier.dart';
import 'package:pistisai/connectors/triage/email_triage_controller.dart';
import 'package:pistisai/connectors/triage/email_triage_models.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/connectors/connector_account_detail_screen.dart';
import 'package:pistisai/screens/connectors/email_triage_card.dart';
import 'package:pistisai/services/agent_action_audit_service.dart';
import 'package:pistisai/services/approval_gate_service.dart';

class _World {
  int opens = 0;

  /// Mail of the second mailbox, which signs in as `work@example.org`.
  final Map<String, ImapMessageContent> second = {
    '9-2': const ImapMessageContent(
      id: '9-2',
      from: 'news@example.org',
      subject: 'Monthly digest',
      body: 'Digest.',
    ),
    '9-1': const ImapMessageContent(
      id: '9-1',
      from: 'Client <client@example.org>',
      subject: 'URGENT: invoice overdue',
      body: 'Pay now.',
    ),
  };
  final Map<String, ImapMessageContent> messages = {
    '7-3': const ImapMessageContent(
      id: '7-3',
      from: 'Promo <promo@example.com>',
      subject: 'You have won a free gift',
      body: 'Click here.',
    ),
    '7-2': const ImapMessageContent(
      id: '7-2',
      from: 'team@example.com',
      subject: 'Weekly notes',
      body: 'Notes.',
    ),
    '7-1': const ImapMessageContent(
      id: '7-1',
      from: 'Boss Example <boss@example.com>',
      subject: 'URGENT: contract deadline today',
      body: 'Sign now.',
    ),
  };
}

class _Session implements ImapMailSession {
  _Session(this.world);
  final _World world;
  Map<String, ImapMessageContent> _mail = const {};
  @override
  Future<void> open(ImapConnectionSettings settings) async {
    world.opens++;
    _mail = settings.username == 'work@example.org'
        ? world.second
        : world.messages;
  }

  @override
  Future<List<String>> listRecent(int limit) async =>
      _mail.keys.take(limit).toList();
  @override
  Future<ImapMessageContent> read(String id) async =>
      _mail[id] ?? (throw const ImapSessionException(ImapFailure.notFound));
  @override
  Future<void> close() async {}
}

class _Vault implements ConnectorCredentialVault {
  final Map<String, String> data = {};
  @override
  Future<void> delete(String id) async => data.remove(id);
  @override
  Future<String?> read(String id) async => data[id];
  @override
  Future<void> write(String id, String s) async => data[id] = s;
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

class _HookClassifier implements EmailTriageClassifier {
  _HookClassifier(this.hook);
  final Future<void> Function() hook;
  @override
  Future<void> prepare() async {}
  @override
  Future<TriageClassification> classify(MailboxMessage m) async {
    await hook();
    return const KeywordRuleClassifier().classifyNow(m);
  }
}

void main() {
  late _World world;
  late ApprovalGateService gate;
  late ImapConnectorClient client;
  late ImapConnectorController imap;
  late LocalBrain db;
  late AgentActionAuditService audit;
  var ops = 0;
  var accounts = 0;

  setUp(() {
    accounts = 0;
    world = _World();
    gate = ApprovalGateService();
    client = ImapConnectorClient(sessionFactory: () => _Session(world));
    final vault = _Vault();
    imap = ImapConnectorController(
      service: ConnectorService(
        adapter: const ImapConnectorAdapter(),
        client: client,
        vault: vault,
        store: _Store(),
        gate: gate,
      ),
      client: client,
      vault: vault,
      operationId: () => 'op-${++ops}',
      newAccountId: () => 'imap-${++accounts}',
    );
    db = LocalBrain.withExecutor(NativeDatabase.memory());
    audit = AgentActionAuditService(database: db);
  });

  tearDown(() async {
    gate.dispose();
    await db.close();
  });

  const settings = ImapConnectionSettings(
    host: 'mail.example.com',
    port: 993,
    username: 'me@example.com',
    password: 'app-pass',
  );

  EmailTriageController controllerWith([EmailTriageClassifier? classifier]) =>
      EmailTriageController(
        imap: imap,
        audit: audit,
        classifierFactory: () => classifier ?? const KeywordRuleClassifier(),
      );

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Locale locale = const Locale('en'),
    bool scroll = true,
  }) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: scroll
            ? Scaffold(body: SingleChildScrollView(child: child))
            : child,
      ),
    );
    await tester.pumpAndSettle();
  }

  FilledButton runButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byKey(const Key('email-triage-run')));

  Future<void> run(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('email-triage-run')));
    await tester.pumpAndSettle();
  }

  String? connectedAccountId;

  Future<void> connect({bool drafts = false}) async {
    final result = await imap.connect(settings, allowDrafts: drafts);
    expect(result.outcome, ImapConnectOutcome.connected);
    connectedAccountId = result.accountId;
  }

  testWidgets('no controller: disabled, with the desktop-only reason', (
    tester,
  ) async {
    await pump(tester, const EmailTriageCard());
    expect(runButton(tester).onPressed, isNull);
    expect(
      find.text('Triage is available in the desktop app only.'),
      findsOneWidget,
    );
  });

  testWidgets('no mailbox connected: disabled, says why, reads nothing', (
    tester,
  ) async {
    await pump(tester, EmailTriageCard(controller: controllerWith()));
    expect(runButton(tester).onPressed, isNull);
    expect(
      find.text('Connect an IMAP mailbox above to triage it.'),
      findsOneWidget,
    );
    expect(world.opens, 0);
  });

  testWidgets('opening the card reads nothing; the button runs triage', (
    tester,
  ) async {
    await connect();
    final opensAfterConnect = world.opens;
    await pump(tester, EmailTriageCard(controller: controllerWith()));
    expect(runButton(tester).onPressed, isNotNull);
    expect(world.opens, opensAfterConnect, reason: 'nothing read yet');

    await run(tester);
    expect(find.text('Triaged 3 messages.'), findsOneWidget);
    expect(find.text('You have won a free gift'), findsOneWidget);
    expect(find.text('Weekly notes'), findsOneWidget);
    expect(find.text('URGENT: contract deadline today'), findsOneWidget);
    // One category chip per message, and how it was decided.
    expect(find.text('Spam'), findsOneWidget);
    expect(find.text('Routine'), findsOneWidget);
    expect(find.text('Urgent'), findsOneWidget);
    expect(find.textContaining('Decided by keyword rules'), findsNWidgets(3));
    // Read-only account: drafts are off, and the card says so.
    expect(find.byKey(const Key('email-triage-drafts-off')), findsOneWidget);
    for (final button in tester.widgetList<TextButton>(
      find.widgetWithText(TextButton, 'Create draft reply'),
    )) {
      expect(button.onPressed, isNull);
    }
    expect(await client.drafts.list(connectedAccountId!), isEmpty);
  });

  testWidgets('create a draft reply: it stays in the app and is not sent', (
    tester,
  ) async {
    await connect(drafts: true);
    await pump(tester, EmailTriageCard(controller: controllerWith()));
    await run(tester);
    expect(find.byKey(const Key('email-triage-drafts-off')), findsNothing);

    await tester.tap(
      find.widgetWithText(TextButton, 'Create draft reply').last,
    );
    await tester.pumpAndSettle();
    expect(find.text('To: boss@example.com'), findsOneWidget);
    expect(
      find.text('Subject: Re: URGENT: contract deadline today'),
      findsOneWidget,
    );
    // An empty reply cannot be saved.
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('email-triage-draft-save')),
          )
          .onPressed,
      isNull,
    );
    await tester.enterText(
      find.byKey(const Key('email-triage-draft-body')),
      'Signed and returned.',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('email-triage-draft-save')));
    await tester.pumpAndSettle();

    expect(
      find.text('Draft saved in the app. Nothing was sent.'),
      findsOneWidget,
    );
    expect(find.text('Draft saved in the app (not sent).'), findsOneWidget);
    final drafts = await client.drafts.list(connectedAccountId!);
    expect(drafts.single.to, 'boss@example.com');
    expect(drafts.single.body, 'Signed and returned.');
  });

  testWidgets('cancelling the draft dialog saves nothing', (tester) async {
    await connect(drafts: true);
    await pump(tester, EmailTriageCard(controller: controllerWith()));
    await run(tester);
    await tester.tap(
      find.widgetWithText(TextButton, 'Create draft reply').first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('email-triage-draft-cancel')));
    await tester.pumpAndSettle();
    expect(await client.drafts.list(connectedAccountId!), isEmpty);
    expect(find.byKey(const Key('email-triage-draft-message')), findsNothing);
  });

  testWidgets('a message without a reply address cannot get a draft', (
    tester,
  ) async {
    world.messages
      ..clear()
      ..['7-1'] = const ImapMessageContent(
        id: '7-1',
        from: 'undisclosed recipients',
        subject: 'Hello',
        body: 'Hi',
      );
    await connect(drafts: true);
    await pump(tester, EmailTriageCard(controller: controllerWith()));
    await run(tester);
    expect(
      tester
          .widget<TextButton>(
            find.widgetWithText(TextButton, 'Create draft reply'),
          )
          .onPressed,
      isNull,
    );
    expect(
      find.text(
        'This message has no reply address, so no draft can be created.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('revoked during the run: stops, says so, clears the results', (
    tester,
  ) async {
    await connect(drafts: true);
    final classifier = _HookClassifier(() => imap.revoke());
    await pump(tester, EmailTriageCard(controller: controllerWith(classifier)));
    await run(tester);

    expect(find.textContaining('Triage stopped'), findsOneWidget);
    expect(find.text('Weekly notes'), findsNothing);
    expect(runButton(tester).onPressed, isNull);
    expect(
      find.text('Connect an IMAP mailbox above to triage it.'),
      findsOneWidget,
    );
  });

  testWidgets('an empty mailbox is reported as such', (tester) async {
    world.messages.clear();
    await connect();
    await pump(tester, EmailTriageCard(controller: controllerWith()));
    await run(tester);
    expect(find.text('No messages were found in the mailbox.'), findsOneWidget);
  });

  testWidgets('renders in French', (tester) async {
    await connect();
    await pump(
      tester,
      EmailTriageCard(controller: controllerWith()),
      locale: const Locale('fr'),
    );
    expect(find.text('Tri des courriels'), findsOneWidget);
    expect(find.text('Trier la boîte maintenant'), findsOneWidget);
    await run(tester);
    expect(find.text('3 messages triés.'), findsOneWidget);
    expect(find.text('Pourriel'), findsOneWidget);
    expect(
      find.textContaining('Décidé par : règles par mots-clés'),
      findsNWidgets(3),
    );
  });

  const settingsB = ImapConnectionSettings(
    host: 'mail.example.org',
    port: 993,
    username: 'work@example.org',
    password: 'app-pass-b',
  );

  testWidgets('one mailbox: no mailbox picker and no group headings', (
    tester,
  ) async {
    await imap.connect(settings);
    await pump(tester, EmailTriageCard(controller: controllerWith()));
    expect(find.byKey(const Key('email-triage-account')), findsNothing);
    await run(tester);
    expect(find.byKey(const Key('email-triage-group-imap-1')), findsNothing);
  });

  testWidgets('two mailboxes: all are triaged and grouped by alias', (
    tester,
  ) async {
    await imap.connect(settings);
    await imap.connect(settingsB);
    await pump(tester, EmailTriageCard(controller: controllerWith()));
    expect(find.byKey(const Key('email-triage-account')), findsOneWidget);
    expect(find.text('All mailboxes'), findsOneWidget);

    await run(tester);
    expect(find.text('Triaged 5 messages.'), findsOneWidget);
    final first = tester.getTopLeft(
      find.byKey(const Key('email-triage-group-imap-1')),
    );
    final second = tester.getTopLeft(
      find.byKey(const Key('email-triage-group-imap-2')),
    );
    expect(first.dy, lessThan(second.dy));
    expect(
      find.descendant(
        of: find.byKey(const Key('email-triage-group-imap-1')),
        matching: find.text('me@example.com'),
      ),
      findsOneWidget,
    );
    expect(find.text('Weekly notes'), findsOneWidget);
    expect(find.text('Monthly digest'), findsOneWidget);
  });

  testWidgets('choosing one mailbox triages only that mailbox', (tester) async {
    await imap.connect(settings);
    await imap.connect(settingsB);
    await pump(tester, EmailTriageCard(controller: controllerWith()));
    final opens = world.opens;
    await tester.tap(find.byKey(const Key('email-triage-account')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('work@example.org').last);
    await tester.pumpAndSettle();
    expect(world.opens, opens, reason: 'choosing reads nothing');

    await run(tester);
    expect(find.text('Triaged 2 messages.'), findsOneWidget);
    expect(find.text('Monthly digest'), findsOneWidget);
    expect(find.text('Weekly notes'), findsNothing);
  });

  testWidgets('a draft is written under the mailbox of its message', (
    tester,
  ) async {
    await imap.connect(settings, allowDrafts: true);
    await imap.connect(settingsB, allowDrafts: true);
    await pump(tester, EmailTriageCard(controller: controllerWith()));
    await run(tester);
    final row = find.ancestor(
      of: find.text('URGENT: invoice overdue'),
      matching: find.byType(Padding),
    );
    await tester.tap(
      find.descendant(
        of: row.first,
        matching: find.widgetWithText(TextButton, 'Create draft reply'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mailbox: work@example.org'), findsOneWidget);
    expect(find.text('To: client@example.org'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('email-triage-draft-body')),
      'Paying today.',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('email-triage-draft-save')));
    await tester.pumpAndSettle();
    expect(await client.drafts.list('imap-1'), isEmpty);
    expect(
      (await client.drafts.list('imap-2')).single.to,
      'client@example.org',
    );
  });

  testWidgets('disconnecting a mailbox removes its results from the screen', (
    tester,
  ) async {
    await imap.connect(settings, allowDrafts: true);
    await imap.connect(settingsB, allowDrafts: true);
    final controller = controllerWith();
    await pump(tester, EmailTriageCard(controller: controller));
    await run(tester);
    expect(find.text('Weekly notes'), findsOneWidget);
    expect(find.text('Monthly digest'), findsOneWidget);

    await imap.revoke(id: 'imap-1');
    await pump(
      tester,
      EmailTriageCard(controller: controller, accountToken: Object()),
    );
    expect(find.text('Weekly notes'), findsNothing);
    expect(find.byKey(const Key('email-triage-group-imap-1')), findsNothing);
    expect(find.text('Monthly digest'), findsOneWidget);
    // One mailbox is left, so the picker is gone and triage still works.
    expect(find.byKey(const Key('email-triage-account')), findsNothing);
    expect(runButton(tester).onPressed, isNotNull);
  });

  testWidgets('shows on the IMAP detail screen only', (tester) async {
    await pump(
      tester,
      ConnectorAccountDetailScreen(
        item: ConnectorSnapshot.doorItems.last,
        imapController: imap,
        triageController: controllerWith(),
      ),
      scroll: false,
    );
    expect(find.byKey(const Key('email-triage-card')), findsOneWidget);
    expect(find.byKey(const Key('email-triage-run')), findsOneWidget);

    await pump(
      tester,
      ConnectorAccountDetailScreen(item: ConnectorSnapshot.doorItems.first),
      scroll: false,
    );
    expect(find.byKey(const Key('email-triage-card')), findsNothing);
  });

  testWidgets('no Slack control exists', (tester) async {
    await pump(tester, EmailTriageCard(controller: controllerWith()));
    expect(find.textContaining('Slack'), findsNothing);
    expect(find.textContaining('webhook'), findsNothing);
  });
}
