import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/components/message_input.dart';
import 'package:pistisai/l10n/app_localizations.dart';

/// The stop button replaces the spinner while a reply is written (#1185).
void main() {
  Future<void> pump(
    WidgetTester tester, {
    required bool isLoading,
    VoidCallback? onStop,
    bool stopCancelsRuntime = false,
    void Function(String)? onSend,
    Locale locale = const Locale('en'),
  }) {
    return tester.pumpWidget(MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: MessageInput(
          onSendMessage: onSend ?? (_) {},
          isLoading: isLoading,
          onStop: onStop,
          stopCancelsRuntime: stopCancelsRuntime,
        ),
      ),
    ));
  }

  const stopKey = ValueKey('message-input-stop');

  testWidgets('the stop button is visible while loading, no spinner',
      (tester) async {
    var stops = 0;
    await pump(tester, isLoading: true, onStop: () => stops++);
    expect(find.byKey(stopKey), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.byKey(stopKey));
    expect(stops, 1);
  });

  testWidgets('no stop button when idle', (tester) async {
    await pump(tester, isLoading: false, onStop: () {});
    expect(find.byKey(stopKey), findsNothing);
    expect(find.byIcon(Icons.send), findsOneWidget);
  });

  testWidgets('says Stop only when the runtime really cancels',
      (tester) async {
    await pump(tester,
        isLoading: true, onStop: () {}, stopCancelsRuntime: true);
    expect(find.byTooltip('Stop'), findsOneWidget);
    expect(find.byTooltip('Stop showing reply'), findsNothing);

    await pump(tester, isLoading: true, onStop: () {});
    await tester.pump();
    expect(find.byTooltip('Stop showing reply'), findsOneWidget);
    expect(find.byTooltip('Stop'), findsNothing);
  });

  testWidgets('labels are translated in French', (tester) async {
    await pump(tester,
        isLoading: true,
        onStop: () {},
        stopCancelsRuntime: true,
        locale: const Locale('fr'));
    expect(find.byTooltip('Arrêter'), findsOneWidget);
    await pump(tester,
        isLoading: true, onStop: () {}, locale: const Locale('fr'));
    await tester.pump();
    expect(find.byTooltip("Arrêter l'affichage de la réponse"), findsOneWidget);
  });

  testWidgets('the field stays editable while loading, but nothing is sent',
      (tester) async {
    final sent = <String>[];
    await pump(tester, isLoading: true, onStop: () {}, onSend: sent.add);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.enabled, isNot(false));
    await tester.enterText(find.byType(TextField), 'next question');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(sent, isEmpty);
    expect(find.text('next question'), findsOneWidget);
  });

  testWidgets('without a stop handler the spinner stays', (tester) async {
    await pump(tester, isLoading: true);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byKey(stopKey), findsNothing);
  });
}
