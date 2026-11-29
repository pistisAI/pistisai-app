import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/onboarding/setup_wizard_screen.dart';
import 'package:pistisai/services/auth_service.dart';
import 'package:pistisai/services/onboarding/setup_wizard_service.dart';
import 'package:pistisai/services/provider_configuration_manager.dart';
import 'package:pistisai/services/provider_discovery_service.dart';
import 'package:pistisai/services/setup_status_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The setup wizard must fit the window it opens in (#1225): no overflow, and
/// the action buttons stay reachable at desktop sizes and on a narrow width.
void main() {
  const sizes = <String, Size>{
    '1280x720': Size(1280, 720),
    '1280x692': Size(1280, 692),
    '1200x800': Size(1200, 800),
    '1024x768': Size(1024, 768),
    '900x600': Size(900, 600),
    '800x600': Size(800, 600),
    '390x844 (narrow)': Size(390, 844),
    '360x640 (narrow, short)': Size(360, 640),
  };

  late SetupWizardService wizard;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    wizard = SetupWizardService(
      ProviderDiscoveryService(),
      SetupStatusService(
        authService: _FakeAuthService(),
        storage: InMemorySetupStatusStorage(),
      ),
      ProviderConfigurationManager(),
    );
  });

  Future<void> pumpWizard(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<SetupWizardService>.value(
        value: wizard,
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SetupWizardScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void expectOnScreen(WidgetTester tester, Finder finder, Size size) {
    expect(finder, findsOneWidget);
    final rect = tester.getRect(finder);
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(size.width));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(size.height));
  }

  for (final entry in sizes.entries) {
    final size = entry.value;

    testWidgets('welcome step fits ${entry.key} with its buttons reachable',
        (tester) async {
      await pumpWizard(tester, size);

      expect(tester.takeException(), isNull);
      expectOnScreen(tester, find.widgetWithText(FilledButton, 'Next'), size);
      expectOnScreen(
          tester, find.widgetWithText(TextButton, 'Set up later'), size);

      // Every card is reachable by scrolling and never wider than the window.
      final scrollable = find.descendant(
        of: find.byType(PageView),
        matching: find.byType(Scrollable),
      );
      expect(scrollable, findsWidgets);
      await tester.scrollUntilVisible(
        find.textContaining("We'll set up your local AI"),
        200,
        scrollable: scrollable.first,
      );
      expect(tester.takeException(), isNull);
      for (final title in ['Chat', 'Agent Runtimes']) {
        final rect = tester.getRect(find.text(title));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
      }
    });

    testWidgets('second step shows Back and Next at ${entry.key}',
        (tester) async {
      await pumpWizard(tester, size);
      wizard.goToStep(1);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expectOnScreen(tester, find.widgetWithText(FilledButton, 'Next'), size);
      expectOnScreen(tester, find.widgetWithText(OutlinedButton, 'Back'), size);
    });
  }

  testWidgets('feature cards stack in one column on a narrow width',
      (tester) async {
    await pumpWizard(tester, const Size(390, 844));
    final chat = tester.getRect(find.text('Chat'));
    final runtimes = tester.getRect(find.text('Agent Runtimes'));
    expect(runtimes.top, greaterThan(chat.bottom));
  });

  testWidgets('feature cards sit side by side on a wide window',
      (tester) async {
    await pumpWizard(tester, const Size(1280, 720));
    final chat = tester.getRect(find.text('Chat'));
    final runtimes = tester.getRect(find.text('Agent Runtimes'));
    expect((runtimes.top - chat.top).abs(), lessThan(8));
    expect(runtimes.left, greaterThan(chat.right));
  });
}

class _FakeAuthService extends ChangeNotifier implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
