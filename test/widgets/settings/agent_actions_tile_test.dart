import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/services/agent_policy/agent_action_consent_service.dart';
import 'package:pistisai/services/agent_policy/agent_action_consent_store.dart';
import 'package:pistisai/widgets/settings/agent_actions_tile.dart';

class _MemoryStore implements AgentActionConsentStore {
  _MemoryStore({this.failRead = false});

  final bool failRead;
  AgentActionConsent value = AgentActionConsent.off;
  int writes = 0;

  @override
  Future<AgentActionConsent> read() async {
    if (failRead) throw StateError('unreadable');
    return value;
  }

  @override
  Future<void> write(AgentActionConsent consent) async {
    writes++;
    value = consent;
  }
}

const _keys = [
  'agent_actions_email_switch',
  'agent_actions_payment_switch',
  'agent_actions_delete_switch',
];

Future<void> _pump(WidgetTester tester, _MemoryStore store) async {
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SingleChildScrollView(
        child: AgentActionsTile(
          service: AgentActionConsentService(store: store),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

bool _on(WidgetTester tester, String key) =>
    tester.widget<SwitchListTile>(find.byKey(Key(key))).value;

void main() {
  testWidgets('renders three switches, all off', (tester) async {
    final store = _MemoryStore();
    await _pump(tester, store);
    expect(find.byType(SwitchListTile), findsNWidgets(3));
    for (final k in _keys) {
      expect(_on(tester, k), isFalse);
    }
    expect(find.text('These actions are refused unless you turn them on here.'),
        findsOneWidget);
  });

  testWidgets('confirming the dialog writes true', (tester) async {
    final store = _MemoryStore();
    await _pump(tester, store);
    await tester.tap(find.byKey(const Key('agent_actions_email_switch')));
    await tester.pumpAndSettle();
    expect(find.textContaining('send email as you'), findsOneWidget);
    await tester.tap(find.byKey(const Key('agent_actions_confirm')));
    await tester.pumpAndSettle();
    expect(store.value.emailSend, isTrue);
    expect(store.value.payment, isFalse);
    expect(store.value.delete_, isFalse);
    expect(_on(tester, _keys[0]), isTrue);

    // Disabling is immediate, no dialog.
    await tester.tap(find.byKey(const Key('agent_actions_email_switch')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(store.value.emailSend, isFalse);
  });

  testWidgets('declining the dialog writes nothing', (tester) async {
    final store = _MemoryStore();
    await _pump(tester, store);
    for (final k in _keys) {
      await tester.tap(find.byKey(Key(k)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('agent_actions_cancel')));
      await tester.pumpAndSettle();
      expect(_on(tester, k), isFalse);
    }
    expect(store.writes, 0);
    expect(store.value, AgentActionConsent.off);
  });

  testWidgets('a store read failure leaves switches off', (tester) async {
    final store = _MemoryStore(failRead: true);
    await _pump(tester, store);
    for (final k in _keys) {
      expect(_on(tester, k), isFalse);
    }
    expect(store.writes, 0);
  });
}
