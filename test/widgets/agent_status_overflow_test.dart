import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/components/agent_status_widget.dart';
import 'package:pistisai/l10n/app_localizations.dart';

/// Regression for #1637: a full-width centered Column with
/// `mainAxisSize: max` inside a fixed-height container overflowed the bottom
/// (84px at 1216x799) and threw while the parent disposed it mid-overflow.
/// The loading/error/empty states now size to content (min), so they never
/// overflow no matter how tall the content is.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'AgentStatusWidget error state never overflows a short height (1216 surface)',
    (tester) async {
      tester.view.physicalSize = const Size(1216, 799);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 1216,
                height: 80,
                child: const AgentStatusWidget(
                  // null service -> error state (icon + title + detail + retry)
                  showDetails: false,
                  width: 1216,
                  height: 80,
                ),
              ),
            ),
          ),
        ),
      );

      expect(
        tester.takeException(),
        isNull,
        reason: 'AgentStatusWidget error state must not overflow its height',
      );
    },
  );

  testWidgets(
    'AgentStatusWidget loading state fits the 1216x799 surface without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(1216, 799);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 1216,
                height: 799,
                child: const AgentStatusWidget(
                  showDetails: false,
                  width: 1216,
                  height: 799,
                ),
              ),
            ),
          ),
        ),
      );

      expect(
        tester.takeException(),
        isNull,
        reason: 'AgentStatusWidget must not overflow the 1216x799 surface',
      );
    },
  );
}