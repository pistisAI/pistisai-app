import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/screens/onboarding/steps/welcome_step.dart';
import 'package:pistisai/l10n/app_localizations.dart';

void main() {
  testWidgets('WelcomeStep shows full info message in compact wizard viewport',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: SizedBox(
            key: Key('welcome_viewport'),
            height: 520,
            width: 1280,
            child: WelcomeStep(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('We\'ll set up your local AI'), findsOneWidget);

    final infoTextFinder = find.textContaining('We\'ll set up your local AI');
    final infoBoxRect = tester.getRect(infoTextFinder);
    final viewportBottom =
        tester.getBottomLeft(find.byKey(const Key('welcome_viewport'))).dy;

    expect(
      infoBoxRect.bottom,
      lessThanOrEqualTo(viewportBottom + 1),
      reason: 'Info message should fit within the welcome step viewport',
    );
  });

  testWidgets('WelcomeStep does not promote the experimental avatar (#1227)',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: WelcomeStep()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Avatar'), findsNothing);
    expect(find.textContaining('avatar'), findsNothing);
    expect(find.byIcon(Icons.face_outlined), findsNothing);
    // The remaining feature cards are still shown.
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('Agent Runtimes'), findsOneWidget);
  });
}
