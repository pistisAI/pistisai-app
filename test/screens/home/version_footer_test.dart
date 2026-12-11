// Footer identity (#1563). The bottom-left of the home shell used to render
// a bare counter the user could not interpret; this test pins the human-
// readable string ("v1.6.53 (773)") so any future change that drops the
// version, the build, or the format turns the test red.
//
// The widget accepts version and buildNumber directly so the test never has
// to mutate the static AppConfig state — it exercises the same code path
// the real home shell does (VersionFooter.fromAppConfig → same constructor),
// just with a hand-rolled source instead of the bundled asset.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/config/app_config.dart';
import 'package:pistisai/config/theme.dart';
import 'package:pistisai/screens/home/version_footer.dart';

Future<void> _pumpFooter(
  WidgetTester tester, {
  required String version,
  required String buildNumber,
  required bool assetAvailable,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.darkTheme,
      home: Scaffold(
        body: VersionFooter(
          version: version,
          buildNumber: buildNumber,
          assetAvailable: assetAvailable,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The asset read happens in a real-time zone; reset the flag so a previous
  // success run cannot leak into an "asset missing" case below.
  tearDown(() {
    AppConfig.versionAssetAvailable = false;
  });

  testWidgets(
    'renders the human-readable version-and-build string when the asset is available',
    (tester) async {
      const version = '1.6.53';
      const buildNumber = '773';
      await _pumpFooter(
        tester,
        version: version,
        buildNumber: buildNumber,
        assetAvailable: true,
      );

      // Single Text widget renders the label — no decoration, no extra row.
      final textFinder = find.byKey(const Key('version-footer-label'));
      expect(textFinder, findsOneWidget);
      expect(tester.widget<Text>(textFinder).data, 'v$version ($buildNumber)');
    },
  );

  testWidgets(
    'renders the asset-missing hint when AppConfig could not read version.json',
    (tester) async {
      await _pumpFooter(
        tester,
        // AppConfig falls back to "unknown" / "0" when the asset read fails;
        // the footer must not pretend those are real values.
        version: 'unknown',
        buildNumber: '0',
        assetAvailable: false,
      );

      final textFinder = find.byKey(const Key('version-footer-label'));
      expect(textFinder, findsOneWidget);
      expect(
        tester.widget<Text>(textFinder).data,
        'version unavailable (asset missing)',
      );
      // The "unknown" / "0" fallbacks must NOT appear in the rendered tree —
      // a user opening the app after a broken build would otherwise see a
      // counter that looks like a real build identifier.
      expect(find.text('unknown'), findsNothing);
      expect(find.text('0'), findsNothing);
    },
  );

  testWidgets(
    'label getter agrees with the rendered text and matches the asset format',
    (tester) async {
      // Round-trip the bundled asset so the test fails if the release
      // pipeline ever writes a non-string version or build_number.
      final data = jsonDecode(File('assets/version.json').readAsStringSync())
          as Map<String, dynamic>;
      final version = data['version'] as String;
      final buildNumber = data['build_number'] as String;

      await _pumpFooter(
        tester,
        version: version,
        buildNumber: buildNumber,
        assetAvailable: true,
      );

      final footer = tester.widget<VersionFooter>(
        find.byType(VersionFooter),
      );
      expect(footer.label, 'v$version ($buildNumber)');
      expect(
        find.text('v$version ($buildNumber)'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'VersionFooter.fromAppConfig renders AppConfig.appBuildIdentifier shape',
    (tester) async {
      // The fromAppConfig factory reads AppConfig statically, so the test
      // must first make AppConfig look like a successful asset read. The
      // asset itself is bundled in the repo, so this is the same path the
      // real app takes on startup (loadVersionInfo is awaited in main()).
      await tester.runAsync(() async {
        await AppConfig.loadVersionInfo();
      });
      expect(AppConfig.versionAssetAvailable, isTrue);

      final data = jsonDecode(File('assets/version.json').readAsStringSync())
          as Map<String, dynamic>;
      final expectedVersion = data['version'] as String;
      final expectedBuildNumber = data['build_number'] as String;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: VersionFooter.fromAppConfig(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('v$expectedVersion ($expectedBuildNumber)'),
        findsOneWidget,
      );
    },
  );
}
