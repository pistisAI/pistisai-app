import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/connector_models.dart';
import 'package:pistisai/connectors/triage/slack_triage_notifier.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/connectors/connector_account_detail_screen.dart';
import 'package:pistisai/screens/connectors/email_triage_settings_card.dart';

// Obviously fake: not a real webhook.
const String _webhook = 'https://hooks.slack.com/services/T000/B000/XXXX';

class _Store implements SlackTriageSettingsStore {
  _Store({this.enabled = false, this.webhook, this.failWrites = false});
  bool enabled;
  String? webhook;
  bool failWrites;
  int writes = 0;

  @override
  Future<bool> readEnabled() async => enabled;
  @override
  Future<String?> readWebhook() async => webhook;
  @override
  Future<bool> writeEnabled(bool v) async {
    if (failWrites) return false;
    writes++;
    enabled = v;
    return true;
  }

  @override
  Future<bool> writeWebhook(String? url) async {
    if (failWrites) return false;
    writes++;
    webhook = url;
    if (url == null) enabled = false;
    return true;
  }
}

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Locale locale = const Locale('en'),
    bool scroll = true,
  }) async {
    tester.view.physicalSize = const Size(1000, 1600);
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

  bool toggleValue(WidgetTester tester) => tester
      .widget<SwitchListTile>(
        find.byKey(const Key('email-triage-slack-toggle')),
      )
      .value;

  Function? toggleHandler(WidgetTester tester) => tester
      .widget<SwitchListTile>(
        find.byKey(const Key('email-triage-slack-toggle')),
      )
      .onChanged;

  testWidgets('says triage is not available, and starts off', (tester) async {
    final store = _Store();
    await pump(tester, EmailTriageSettingsCard(store: store));

    expect(find.byKey(const Key('email-triage-unavailable')), findsOneWidget);
    expect(find.textContaining('no mailbox connector yet'), findsOneWidget);
    expect(toggleValue(tester), isFalse);
    // Cannot be turned on until a webhook is saved.
    expect(toggleHandler(tester), isNull);
    expect(store.writes, 0);
  });

  testWidgets('the webhook field is masked', (tester) async {
    await pump(tester, EmailTriageSettingsCard(store: _Store()));
    final field = tester.widget<TextField>(
      find.byKey(const Key('email-triage-webhook-field')),
    );
    expect(field.obscureText, isTrue);
  });

  testWidgets('an address outside hooks.slack.com is refused and not saved', (
    tester,
  ) async {
    final store = _Store();
    await pump(tester, EmailTriageSettingsCard(store: store));
    await tester.enterText(
      find.byKey(const Key('email-triage-webhook-field')),
      'https://example.com/services/T000/B000/XXXX',
    );
    await tester.tap(find.byKey(const Key('email-triage-webhook-save')));
    await tester.pumpAndSettle();

    expect(store.webhook, isNull);
    expect(store.writes, 0);
    expect(find.textContaining('hooks.slack.com/services'), findsWidgets);
    expect(
      tester.widget<Text>(find.byKey(const Key('email-triage-message'))).data,
      startsWith('Only https://hooks.slack.com'),
    );
  });

  testWidgets('save, turn on, then remove turns it off again', (tester) async {
    final store = _Store();
    await pump(tester, EmailTriageSettingsCard(store: store));

    await tester.enterText(
      find.byKey(const Key('email-triage-webhook-field')),
      _webhook,
    );
    await tester.tap(find.byKey(const Key('email-triage-webhook-save')));
    await tester.pumpAndSettle();
    expect(store.webhook, _webhook);
    expect(store.enabled, isFalse, reason: 'saving does not opt in');
    expect(find.text('Webhook saved on this device.'), findsOneWidget);
    // The field is cleared: the saved secret is not shown again.
    expect(
      tester
          .widget<TextField>(
            find.byKey(const Key('email-triage-webhook-field')),
          )
          .controller!
          .text,
      isEmpty,
    );

    await tester.tap(find.byKey(const Key('email-triage-slack-toggle')));
    await tester.pumpAndSettle();
    expect(store.enabled, isTrue);
    expect(toggleValue(tester), isTrue);

    await tester.tap(find.byKey(const Key('email-triage-webhook-remove')));
    await tester.pumpAndSettle();
    expect(store.webhook, isNull);
    expect(store.enabled, isFalse);
    expect(toggleValue(tester), isFalse);
  });

  testWidgets('a saved opt-in is shown on load', (tester) async {
    await pump(
      tester,
      EmailTriageSettingsCard(store: _Store(enabled: true, webhook: _webhook)),
    );
    expect(toggleValue(tester), isTrue);
  });

  testWidgets('a failed save is reported and the switch does not move', (
    tester,
  ) async {
    final store = _Store(webhook: _webhook, failWrites: true);
    await pump(tester, EmailTriageSettingsCard(store: store));
    await tester.tap(find.byKey(const Key('email-triage-slack-toggle')));
    await tester.pumpAndSettle();
    expect(toggleValue(tester), isFalse);
    expect(find.textContaining('The change was not saved'), findsOneWidget);
  });

  testWidgets('the preview is the exact text that would be posted', (
    tester,
  ) async {
    await pump(tester, EmailTriageSettingsCard(store: _Store()));
    final preview = tester
        .widget<Text>(find.byKey(const Key('email-triage-preview')))
        .data!;
    expect(
      preview,
      startsWith('Email triage: Urgent (decided by keyword rules)'),
    );
    expect(preview, isNot(contains('@')));
  });

  testWidgets('renders in French', (tester) async {
    await pump(
      tester,
      EmailTriageSettingsCard(store: _Store()),
      locale: const Locale('fr'),
    );
    expect(find.text('Tri des courriels'), findsOneWidget);
    expect(find.textContaining('Tri des courriels : Urgent'), findsOneWidget);
  });

  testWidgets('shows on the connector detail screen', (tester) async {
    await pump(
      tester,
      ConnectorAccountDetailScreen(
        item: ConnectorSnapshot.doorItems.first,
        triageStore: _Store(),
      ),
      scroll: false,
    );
    expect(find.byKey(const Key('email-triage-card')), findsOneWidget);
  });
}
