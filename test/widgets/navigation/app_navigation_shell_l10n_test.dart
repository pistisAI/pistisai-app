import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/services/approval_gate_service.dart';
import 'package:pistisai/services/connection_manager_service.dart';
import 'package:pistisai/services/hermes/hermes_streaming_service.dart';
import 'package:pistisai/services/native_tray_service.dart';
import 'package:pistisai/services/theme_provider.dart';
import 'package:pistisai/services/tray_labels.dart';
import 'package:pistisai/widgets/navigation/app_navigation_shell.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Navigation and tray texts come from the ARB files, so a French locale
/// renders French (#1192).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpShell(WidgetTester tester, Locale locale) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(2800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final connection = ConnectionManagerService(
      hermesStreamingService: HermesStreamingService(),
      autoDetectOnInitialize: false,
    );
    final approvals = ApprovalGateService();
    final theme = ThemeProvider();
    addTearDown(connection.dispose);
    addTearDown(approvals.dispose);
    addTearDown(theme.dispose);

    final router = GoRouter(
      initialLocation: '/overview',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) =>
              AppNavigationShell(navigationShell: shell),
          branches: [
            for (var i = 0; i <= 13; i++)
              StatefulShellBranch(routes: [
                GoRoute(
                  path: i == 0
                      ? '/home'
                      : i == 1
                          ? '/overview'
                          : '/branch$i',
                  builder: (context, state) => const SizedBox.shrink(),
                ),
              ]),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ConnectionManagerService>.value(
              value: connection),
          ChangeNotifierProvider<ApprovalGateService>.value(value: approvals),
          ChangeNotifierProvider<ThemeProvider>.value(value: theme),
        ],
        child: MaterialApp.router(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('sidebar and banner render in French', (tester) async {
    await pumpShell(tester, const Locale('fr'));

    // Management and Advanced start collapsed.
    await tester.tap(find.text('Gestion'));
    await tester.tap(find.text('Avancé'));
    await tester.pumpAndSettle();

    for (final label in [
      'Navigation',
      'Aperçu',
      'Canaux',
      'Sessions',
      'Environnements d\'exécution',
      'Utilisation',
      'Agents',
      'Compétences',
      'Connecteurs',
      'Nœuds',
      'Tâches planifiées',
      'Configuration',
      'Débogage',
      'Journaux',
      'Documentation',
      'Environnement hors ligne',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.byTooltip('Replier la barre latérale'), findsOneWidget);
    for (final english in [
      'Overview',
      'Channels',
      'Runtimes',
      'Usage',
      'Skills',
      'Nodes',
      'Cron Jobs',
      'Debug',
      'Logs',
      'Docs',
      'Runtime offline',
      'No agent runtime',
    ]) {
      expect(find.text(english), findsNothing, reason: english);
    }
  });

  testWidgets('sidebar renders in English', (tester) async {
    await pumpShell(tester, const Locale('en'));
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Channels'), findsOneWidget);
    expect(find.text('Docs'), findsOneWidget);
    expect(find.text('Runtime offline'), findsOneWidget);
  });

  group('tray menu', () {
    test('renders French labels', () {
      final labels = TrayLabels.forLocale(const Locale('fr'), 'Pistisai');
      final items = buildTrayMenuItems(
        labels,
        TrayConnectionStatus.disconnected,
      );
      final byKey = {
        for (final item in items)
          if (item.key != null) item.key!: item.label,
      };
      expect(byKey, {
        'show': 'Afficher Pistisai',
        'hide': 'Réduire dans la barre système',
        'status': 'État : Déconnecté',
        'settings': 'Paramètres',
        'quit': 'Quitter',
      });
      expect(labels.tooltip(labels.statusConnected), 'Pistisai - Connecté');
    });

    test('renders English labels', () {
      final labels = TrayLabels.forLocale(const Locale('en'), 'Pistisai');
      final items = buildTrayMenuItems(
        labels,
        TrayConnectionStatus.allConnected,
      );
      expect(items.first.label, 'Show Pistisai');
      expect(
        items.firstWhere((i) => i.key == 'status').label,
        'Status: Connected',
      );
    });

    test('falls back to English for a language without strings', () {
      final labels = TrayLabels.forLocale(const Locale('xx'), 'Pistisai');
      expect(labels.quit, 'Quit');
    });
  });
}
