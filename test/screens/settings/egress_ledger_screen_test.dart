import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/settings/egress_ledger_screen.dart';
import 'package:pistisai/services/egress_guard.dart';
import 'package:pistisai/services/egress_ledger_service.dart';

Future<void> _pump(WidgetTester tester, EgressLedgerService ledger) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: EgressLedgerScreen(ledger: ledger),
    ),
  );
  // The in-memory database answers on real time, not fake time.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pumpAndSettle();
}

void main() {
  late LocalBrain db;
  late EgressLedgerService ledger;

  setUp(() {
    db = LocalBrain.withExecutor(NativeDatabase.memory());
    ledger = EgressLedgerService(database: db);
  });
  tearDown(() => db.close());

  Future<void> seed(WidgetTester tester) => tester.runAsync(() async {
    final t = DateTime.utc(2026, 12, 1, 10);
    ledger
      ..record(
        const EgressDecision('first.example.com', EgressReason.registered),
        at: t,
      )
      ..record(
        const EgressDecision('blocked.example.com', EgressReason.unregistered),
        at: t.add(const Duration(minutes: 1)),
      )
      ..record(
        const EgressDecision('127.0.0.1', EgressReason.local),
        at: t.add(const Duration(minutes: 2)),
      );
    await ledger.flush();
  });

  testWidgets('lists rows newest first with host and reason', (tester) async {
    await seed(tester);
    await _pump(tester, ledger);

    final hosts = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((t) => (t.title! as Text).data)
        .toList();
    expect(hosts, ['127.0.0.1', 'blocked.example.com', 'first.example.com']);
    expect(find.textContaining('Registered host'), findsOneWidget);
    expect(find.textContaining('Not registered, so refused'), findsOneWidget);
    expect(
      find.textContaining('This computer or local network'),
      findsOneWidget,
    );
  });

  testWidgets('says the list stays on this device and offers no export', (
    tester,
  ) async {
    await seed(tester);
    await _pump(tester, ledger);

    expect(find.textContaining('stored only on this device'), findsOneWidget);
    // Only the refresh action exists: no share, copy or upload control.
    expect(find.byType(IconButton), findsNWidgets(2)); // back + refresh
    expect(find.byIcon(Icons.share), findsNothing);
    expect(find.byIcon(Icons.download), findsNothing);
    expect(find.byIcon(Icons.copy), findsNothing);
  });

  testWidgets('filter shows only blocked or only allowed rows', (tester) async {
    await seed(tester);
    await _pump(tester, ledger);

    await tester.tap(find.text('Blocked').first);
    await tester.pumpAndSettle();
    expect(find.text('blocked.example.com'), findsOneWidget);
    expect(find.text('127.0.0.1'), findsNothing);
    expect(find.text('first.example.com'), findsNothing);

    await tester.tap(find.text('Allowed').first);
    await tester.pumpAndSettle();
    expect(find.text('blocked.example.com'), findsNothing);
    expect(find.text('127.0.0.1'), findsOneWidget);
    expect(find.text('first.example.com'), findsOneWidget);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNWidgets(3));
  });

  testWidgets('shows an empty state when nothing was recorded', (tester) async {
    await _pump(tester, ledger);

    expect(
      find.text('No network activity has been recorded yet.'),
      findsOneWidget,
    );
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('filter with no match shows a filtered empty state', (
    tester,
  ) async {
    await tester.runAsync(() async {
      ledger.record(
        const EgressDecision('a.example.com', EgressReason.registered),
      );
      await ledger.flush();
    });
    await _pump(tester, ledger);

    await tester.tap(find.text('Blocked').first);
    await tester.pumpAndSettle();
    expect(find.text('No entries match this filter.'), findsOneWidget);
  });
}
