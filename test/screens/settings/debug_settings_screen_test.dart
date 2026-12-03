import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/settings/debug_settings_screen.dart';
import 'package:go_router/go_router.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';

class MockGoRouter extends Mock implements GoRouter {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DebugSettingsScreen', () {
    testWidgets('renders debug settings screen with export logs option',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: DebugSettingsScreen(),
          ),
        ),
      );
      
      await tester.pumpAndSettle();

      // Verify the screen title
      expect(find.text('Debug Settings'), findsOneWidget);
      
      // Verify the export logs option is present
      expect(find.text('Export Logs'), findsOneWidget);
      expect(find.text('Export application logs and diagnostics for troubleshooting'), 
             findsOneWidget);
      
      // Verify the download icon is present
      expect(find.byIcon(Icons.download), findsOneWidget);
    });
  });
}