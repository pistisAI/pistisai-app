import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/connector_models.dart';
import 'package:pistisai/connectors/google_workspace_connector_adapter.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/connectors/connector_account_detail_screen.dart';
import 'package:pistisai/screens/connectors/connector_catalog_screen.dart';

void main() {
  final connected = ConnectorSnapshot(
    items: ConnectorSnapshot.doorItems,
    accounts: [
      ConnectorAccount(
        id: 'acct-work',
        providerId: 'google-workspace',
        alias: 'Work mailbox',
        status: ConnectorAccountStatus.connected,
        grantedTools: const [
          ConnectorTool(id: 'gmail.list_messages', label: 'Read mail'),
        ],
        lastSuccessfulSync: DateTime.utc(2026, 11, 28, 15, 4),
      ),
    ],
  );

  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(1200, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: screen,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the door shows both sections and connects nothing',
      (tester) async {
    await pump(tester, const ConnectorCatalogScreen());

    expect(find.text('Connectors'), findsOneWidget);
    expect(find.text('All (3)'), findsOneWidget);
    expect(find.text('Connected (0)'), findsOneWidget);
    expect(find.text('Available (3)'), findsOneWidget);
    expect(find.text('Google Workspace'), findsOneWidget);
    expect(find.text('Microsoft 365'), findsOneWidget);
    expect(find.text('IMAP mailbox'), findsOneWidget);
    expect(find.text('No connected accounts'), findsOneWidget);
    expect(find.byKey(const Key('connector-columns')), findsOneWidget);
    expect(find.byKey(const Key('connector-badge-google-workspace')),
        findsNothing);
    expect(find.text('Set up your connectors'), findsNothing);
  });

  testWidgets('search and the category menu narrow the available column',
      (tester) async {
    await pump(tester, const ConnectorCatalogScreen());

    await tester.enterText(find.byKey(const Key('connector-search')), 'imap');
    await tester.pumpAndSettle();
    expect(find.text('IMAP mailbox'), findsOneWidget);
    expect(find.text('Google Workspace'), findsNothing);
    expect(find.text('Available (1)'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('connector-search')), '');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('connector-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Email').last);
    await tester.pumpAndSettle();

    expect(find.text('IMAP mailbox'), findsOneWidget);
    expect(find.text('Microsoft 365'), findsNothing);
    expect(find.text('All (1)'), findsOneWidget);
  });

  testWidgets('the connected chip keeps the connected card only',
      (tester) async {
    await pump(
      tester,
      ConnectorCatalogScreen(snapshot: connected),
    );

    await tester.tap(find.byKey(const Key('connector-chip-connected')));
    await tester.pumpAndSettle();

    expect(find.text('Google Workspace'), findsOneWidget);
    expect(find.text('Microsoft 365'), findsNothing);
    expect(find.text('IMAP mailbox'), findsNothing);
    expect(find.byKey(const Key('connector-badge-google-workspace')),
        findsOneWidget);
    expect(find.text('Connected (1)'), findsOneWidget);
    expect(find.text('Available (2)'), findsOneWidget);
  });

  testWidgets('an available card opens a detail shell that grants nothing',
      (tester) async {
    await pump(tester, const ConnectorCatalogScreen());

    await tester.tap(find.byKey(const Key('connector-add-google-workspace')));
    await tester.pumpAndSettle();

    expect(find.text('Read mail'), findsOneWidget);
    expect(find.text('Read calendar'), findsOneWidget);
    expect(
      find.text('These tools are not granted until an account is connected.'),
      findsOneWidget,
    );
    expect(find.text('No alias'), findsOneWidget);
    expect(find.text('No successful sync'), findsOneWidget);
    expect(find.text('Unknown'), findsOneWidget);
    expect(find.text('Read-only. Nothing is sent.'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Revoke'))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Reconnect'))
          .onPressed,
      isNull,
    );
    expect(find.text('Not available yet'), findsOneWidget);
  });

  testWidgets('a connected account shows alias, sync, health, and tools',
      (tester) async {
    await pump(tester, ConnectorCatalogScreen(snapshot: connected));

    await tester.tap(find.byKey(const Key('connector-card-google-workspace')));
    await tester.pumpAndSettle();

    expect(find.text('Work mailbox'), findsOneWidget);
    expect(find.text('Read mail'), findsOneWidget);
    expect(find.text('Healthy'), findsOneWidget);
    expect(find.text('No successful sync'), findsNothing);
    expect(
      find.text('These tools are not granted until an account is connected.'),
      findsNothing,
    );
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Revoke'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a narrow door does not overflow', (tester) async {
    await pump(
      tester,
      const ConnectorCatalogScreen(),
      size: const Size(390, 800),
    );
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('connector-columns')), findsNothing);
    expect(find.text('Available (3)'), findsOneWidget);
  });

  testWidgets('detail can be opened with an injected account', (tester) async {
    await pump(
      tester,
      ConnectorAccountDetailScreen(
        item: ConnectorSnapshot.doorItems.first,
        account: connected.accounts.first,
        offeredScopes: GoogleWorkspaceConnectorAdapter.scopes,
      ),
    );
    expect(find.text('Scoped tools'), findsOneWidget);
    expect(find.text('Account alias'), findsOneWidget);
    expect(find.text('Last successful sync'), findsOneWidget);
    expect(find.text('Health'), findsOneWidget);
    expect(find.text('Work mailbox'), findsOneWidget);
  });
}
