// The IMAP form in Connector Center (#1124): add, test and revoke a mailbox.
// The mail server is a fake session; no network is used.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/connector_models.dart';
import 'package:pistisai/connectors/connector_runtime.dart';
import 'package:pistisai/connectors/imap/imap_connection_settings.dart';
import 'package:pistisai/connectors/imap/imap_connector_adapter.dart';
import 'package:pistisai/connectors/imap/imap_connector_client.dart';
import 'package:pistisai/connectors/imap/imap_connector_controller.dart';
import 'package:pistisai/connectors/imap/imap_mail_session.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/connectors/imap_account_card.dart';
import 'package:pistisai/services/approval_gate_service.dart';

class _Session implements ImapMailSession {
  _Session(this.world);
  final _World world;
  @override
  Future<void> open(ImapConnectionSettings settings) async {
    world.opens++;
    if (world.failure != null) throw ImapSessionException(world.failure!);
  }

  @override
  Future<List<String>> listRecent(int limit) async => const [];
  @override
  Future<ImapMessageContent> read(String id) =>
      Future.error(const ImapSessionException(ImapFailure.notFound));
  @override
  Future<void> close() async {}
}

class _World {
  int opens = 0;
  ImapFailure? failure;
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

void main() {
  late _World world;
  late _Vault vault;
  late ApprovalGateService gate;
  late ImapConnectorController controller;
  var ops = 0;
  var ids = 0;

  setUp(() {
    ids = 0;
    world = _World();
    vault = _Vault();
    gate = ApprovalGateService();
    final client = ImapConnectorClient(sessionFactory: () => _Session(world));
    controller = ImapConnectorController(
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
      newAccountId: () => 'acct-${++ids}',
    );
  });

  tearDown(() => gate.dispose());

  Future<void> pump(
    WidgetTester tester, {
    ImapConnectorController? withController,
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = const Size(1000, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ImapAccountCard(controller: withController),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(
      find.byKey(const Key('imap-host')),
      'mail.example.com',
    );
    await tester.enterText(
      find.byKey(const Key('imap-username')),
      'me@example.com',
    );
    await tester.enterText(find.byKey(const Key('imap-password')), 'app-pass');
    await tester.pump();
  }

  FilledButton connectButton(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byKey(const Key('imap-connect')));

  testWidgets('no controller shows the desktop-only note and no form', (
    tester,
  ) async {
    await pump(tester);
    expect(find.byKey(const Key('imap-desktop-only')), findsOneWidget);
    expect(find.byKey(const Key('imap-host')), findsNothing);
    expect(find.byKey(const Key('imap-test')), findsNothing);
  });

  testWidgets(
    'opening the form contacts nothing; Connect is off until a test',
    (tester) async {
      await pump(tester, withController: controller);
      expect(find.byKey(const Key('imap-host')), findsOneWidget);
      expect(world.opens, 0);
      await fill(tester);
      expect(world.opens, 0, reason: 'typing does not connect');
      expect(connectButton(tester).onPressed, isNull);
      expect(find.text('Connect (read-only)'), findsNothing);
    },
  );

  testWidgets('a failed test says why, truthfully, and keeps Connect off', (
    tester,
  ) async {
    world.failure = ImapFailure.authFailed;
    await pump(tester, withController: controller);
    await fill(tester);
    await tester.tap(find.byKey(const Key('imap-test')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('refused the username or password'),
      findsOneWidget,
    );
    expect(connectButton(tester).onPressed, isNull);
    expect(vault.data, isEmpty);
  });

  testWidgets('test, connect, then revoke deletes the password', (
    tester,
  ) async {
    await pump(tester, withController: controller);
    await fill(tester);
    await tester.tap(find.byKey(const Key('imap-test')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Signed in to the mail server'), findsOneWidget);
    expect(connectButton(tester).onPressed, isNotNull);

    // Editing a field after the test turns Connect off again.
    await tester.enterText(
      find.byKey(const Key('imap-host')),
      'other.example.com',
    );
    await tester.pump();
    expect(connectButton(tester).onPressed, isNull);
    await tester.enterText(
      find.byKey(const Key('imap-host')),
      'mail.example.com',
    );
    await tester.pump();
    expect(
      connectButton(tester).onPressed,
      isNull,
      reason: 'an edited form must be tested again',
    );
    await tester.tap(find.byKey(const Key('imap-test')));
    await tester.pumpAndSettle();
    expect(connectButton(tester).onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('imap-connect')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('imap-connected-as-acct-1')), findsOneWidget);
    expect(find.text('Connected as me@example.com'), findsOneWidget);
    expect(find.text('Access: read-only'), findsOneWidget);
    expect(vault.data, isNotEmpty);
    expect(find.text('app-pass'), findsNothing);

    await tester.tap(find.byKey(const Key('imap-revoke-acct-1')));
    await tester.pumpAndSettle();
    expect(vault.data, isEmpty);
    expect(find.byKey(const Key('imap-host')), findsOneWidget);
    expect(find.textContaining('saved password was deleted'), findsOneWidget);
  });

  testWidgets('drafts are off by default and there is no send control', (
    tester,
  ) async {
    await pump(tester, withController: controller);
    final toggle = tester.widget<SwitchListTile>(
      find.byKey(const Key('imap-allow-drafts')),
    );
    expect(toggle.value, isFalse);
    expect(find.textContaining('Nothing is sent'), findsWidgets);
    expect(find.widgetWithText(ElevatedButton, 'Send'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Send'), findsNothing);
  });

  testWidgets('several mailboxes: add three, the limit is shown, revoking one '
      'keeps the others', (tester) async {
    await pump(tester, withController: controller);
    Future<void> add(String user, String host) async {
      await tester.enterText(find.byKey(const Key('imap-host')), host);
      await tester.enterText(find.byKey(const Key('imap-username')), user);
      await tester.enterText(
        find.byKey(const Key('imap-password')),
        'app-pass',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('imap-test')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('imap-connect')));
      await tester.pumpAndSettle();
    }

    await add('a@example.com', 'mail.example.com');
    expect(find.byKey(const Key('imap-host')), findsOneWidget);
    expect(find.text('Add another mailbox'), findsOneWidget);
    await add('b@example.com', 'imap.example.com');
    await add('c@example.com', 'mx.example.com');

    expect(find.text('Connected as a@example.com'), findsOneWidget);
    expect(find.text('Connected as b@example.com'), findsOneWidget);
    expect(find.text('Connected as c@example.com'), findsOneWidget);
    expect(find.text('Access: read-only'), findsNWidgets(3));
    expect(find.byKey(const Key('imap-host')), findsNothing);
    expect(
      find.text(
        'You can connect up to 3 mailboxes. Disconnect one to add another.',
      ),
      findsOneWidget,
    );
    expect(vault.data.keys.toSet(), {'acct-1', 'acct-2', 'acct-3'});

    await tester.ensureVisible(find.byKey(const Key('imap-revoke-acct-2')));
    await tester.tap(find.byKey(const Key('imap-revoke-acct-2')));
    await tester.pumpAndSettle();
    expect(vault.data.keys.toSet(), {'acct-1', 'acct-3'});
    expect(find.text('Connected as b@example.com'), findsNothing);
    expect(find.text('Connected as a@example.com'), findsOneWidget);
    expect(find.text('Connected as c@example.com'), findsOneWidget);
    expect(find.byKey(const Key('imap-host')), findsOneWidget);
  });

  testWidgets('French strings render', (tester) async {
    await pump(tester, withController: controller, locale: const Locale('fr'));
    expect(find.text('Tester la connexion'), findsOneWidget);
    expect(find.text('Connecter'), findsOneWidget);
  });
}
