// Builds identity (#1489). About shows version+build, short commit, build
// date from assets/version.json; when the asset read fails it shows a
// single "version unavailable (asset missing)" row instead of `unknown`.
//
// The tests read the bundled assets/version.json the way the real app does
// on startup, so reverting the AppConfig changes turns the success test red
// and reverting the About rendering turns the failure test red.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pistisai/config/app_config.dart';
import 'package:pistisai/config/theme.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/settings/about_settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpAbout(WidgetTester tester) async {
    final router = GoRouter(
      initialLocation: '/settings/about',
      routes: [
        GoRoute(
          path: '/settings/about',
          builder: (context, state) => const AboutSettingsScreen(),
        ),
        GoRoute(
          path: '/config',
          builder: (context, state) => const SizedBox.shrink(),
        ),
      ],
    );
    // The screen has a tall scroll body. The window is sized so the whole
    // ListView fits in viewport, which lets us assert without scrolling.
    tester.view.physicalSize = const Size(1280, 8000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.darkTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    await tester.pumpAndSettle();
  }

  tearDown(() {
    // Each test resets the static asset flag so a previous success does not
    // leak into a later "asset missing" run.
    AppConfig.versionAssetAvailable = false;
  });

  testWidgets(
    'about renders version, build, commit and build date from the bundled asset',
    (tester) async {
      final data = jsonDecode(File('assets/version.json').readAsStringSync())
          as Map<String, dynamic>;

      await AppConfig.loadVersionInfo();
      expect(AppConfig.versionAssetAvailable, isTrue);
      // ignore: avoid_print
      print('DEBUG: versionAssetAvailable=${AppConfig.versionAssetAvailable} '
          'appVersion=${AppConfig.appVersion} '
          'appBuildNumber=${AppConfig.appBuildNumber} '
          'appGitCommit=${AppConfig.appGitCommit} '
          'appBuildDate=${AppConfig.appBuildDate}');

      await pumpAbout(tester);

      // ignore: avoid_print
      print('DEBUG: rendered ${tester.allWidgets.length} widgets');
      // ignore: avoid_print
      for (final widget in tester.allWidgets) {
        if (widget is Text && widget.data != null && widget.data!.isNotEmpty) {
          // ignore: avoid_print
          print('TEXT: ${widget.data}');
        }
      }

      // All four identity fields must reach the rendered tree, each pulled
      // from the asset directly (not a hard-coded literal) so a future asset
      // update that drops or renames a field turns this test red.
      expect(find.text(data['version'] as String), findsOneWidget);
      expect(find.text(data['build_number'] as String), findsOneWidget);
      expect(find.text(data['git_commit'] as String), findsOneWidget);
      expect(find.text(data['build_date'] as String), findsOneWidget);

      // The failure row must NOT appear when the asset loaded.
      expect(
        find.text('version unavailable (asset missing)'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'about renders the asset-missing row when versionAssetAvailable is false',
    (tester) async {
      // Simulate the asset-read failure path without patching rootBundle: the
      // flag is false until loadVersionInfo() succeeds, so a user opening
      // About with a missing or unparseable asset sees the same text they
      // would in the broken-build case.
      AppConfig.versionAssetAvailable = false;

      await pumpAbout(tester);

      expect(
        find.text('version unavailable (asset missing)'),
        findsOneWidget,
      );

      // The four identity rows must NOT appear in the failure path —
      // showing them would let a user mistake the placeholder for a real
      // build hash.
      expect(find.text('Commit'), findsNothing);
      expect(find.text('Build date'), findsNothing);
    },
  );

  testWidgets('appBuildIdentifier formats version and build with parentheses',
      (tester) async {
    await AppConfig.loadVersionInfo();
    final data = jsonDecode(File('assets/version.json').readAsStringSync())
        as Map<String, dynamic>;
    // Window-title form: "1.6.44 (764)" — visible in every screenshot of
    // the running app and used by the About screen so there is one source
    // of truth.
    expect(
      AppConfig.appBuildIdentifier,
      '${data['version']} (${data['build_number']})',
    );
  });

  testWidgets(
    'appBuildIdentifier reports a missing asset instead of inventing one',
    (tester) async {
      AppConfig.versionAssetAvailable = false;
      expect(
        AppConfig.appBuildIdentifier,
        'version unavailable (asset missing)',
      );
    },
  );
}
