import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pistisai/brand/brand.dart';
import 'package:pistisai/brand/brand_config.dart';
import 'package:pistisai/brand/brand_copy.dart';
import 'package:pistisai/brand/brand_localizations.dart';
import 'package:pistisai/brand/brand_yaml.dart';
import 'package:pistisai/components/welcome_screen.dart';
import 'package:pistisai/config/app_config.dart';
import 'package:pistisai/config/theme.dart';
import 'package:pistisai/config/theme_config.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/onboarding/steps/welcome_step.dart';
import 'package:pistisai/screens/settings/about_settings_screen.dart';

import '../../tool/brand_emit.dart';

void main() {
  final pistisai = _load('pistisai');
  final example = _load('example');

  tearDown(() {
    Brand.debugOverride(null);
  });

  test('default brand file is the Pistisai product', () {
    expect(pistisai.productName, 'Pistisai');
    expect(pistisai.packageTitle, 'PistisAI package');
    expect(pistisai.primaryArgb, 0xFFFFD700);
    expect(pistisai.backgroundArgb, 0xFF181A20);
    expect(pistisai.lockLocale, isFalse);
    expect(pistisai.websiteUrl, 'https://pistisai.app');
  });

  test('example brand endpoints never point at the upstream backend', () {
    final endpoints = [
      example.apiBaseUrl,
      example.wsEndpoint,
      example.tunnelSshUrl,
      example.streamingBaseUrl,
      example.adminCenterUrl,
      example.appUrl,
      example.websiteUrl,
      example.releasesUrl,
      example.repositoryUrl,
      example.urlScheme,
      example.accessTeamDomain,
    ];
    for (final value in endpoints) {
      expect(value.toLowerCase(), isNot(contains('pistisai')),
          reason: 'brand/example/brand.yaml endpoint fields must use the '
              "brand's own hosts: $value");
    }
  });

  test('AppConfig backend URLs follow the active brand', () {
    Brand.debugOverride(example);
    expect(AppConfig.apiBaseUrl, example.apiBaseUrl);
    expect(AppConfig.cloudGatewayUrl, '${example.apiBaseUrl}/v1');
    expect(AppConfig.tunnelSshUrl, example.tunnelSshUrl);
    expect(AppConfig.adminCenterUrl, example.adminCenterUrl);
    expect(AppConfig.bridgePollingUrl, startsWith(example.apiBaseUrl));
    expect(AppConfig.devModeUser, endsWith('@${example.websiteDomain}'));
    expect(example.apiHost, 'api.example.com');
    expect(example.isCallbackUrl('example://callback'), isTrue);
    expect(example.isCallbackUrl('pistisai://callback'), isFalse);
  });

  test('web CSP lists the brand hosts, not the upstream ones', () {
    final index = File('web/index.html').readAsStringSync();
    final baked = applyWebIndex(index, example);
    expect(baked, contains('https://*.example.com'));
    expect(baked, contains('wss://*.example.com'));
    expect(baked, isNot(contains('pistisai.app')));
    expect(applyWebIndex(baked, example), baked);
  });

  test('installer scripts render with the brand release source', () {
    for (final name in ['install.sh', 'install.ps1']) {
      final template = File('tool/brand/templates/$name').readAsStringSync();
      final rendered = renderTemplate(template, example);
      expect(rendered.toLowerCase(), isNot(contains('pistisai')),
          reason: name);
      expect(renderTemplate(template, pistisai),
          File('web/$name').readAsStringSync(),
          reason: 'web/$name must match the pistisai bake');
    }
  });

  test('baked brand matches brand/pistisai/brand.yaml', () {
    expect(Brand.current.id, pistisai.id);
    expect(Brand.current.productName, pistisai.productName);
    expect(Brand.current.windowTitle, pistisai.windowTitle);
    expect(Brand.current.primaryArgb, pistisai.primaryArgb);
    expect(Brand.current.legalLine, pistisai.legalLine);
    expect(Brand.current.aboutText, pistisai.aboutText);
    expect(Brand.current.defaultLocale, 'en');
    expect(Brand.current.lockLocale, isFalse);
  });

  test('example brand copy does not name the upstream product', () {
    Brand.debugOverride(example);
    for (final sample in BrandCopy.routedSamples()) {
      expect(
        sample.toLowerCase().contains('pistisai'),
        isFalse,
        reason: sample,
      );
    }
    expect(example.defaultLocale, 'fr');
    expect(example.lockLocale, isTrue);
    expect(example.materialLocale, const Locale('fr'));
  });

  testWidgets('baked brand renders Pistisai', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const WelcomeStep(),
      ),
    );

    expect(find.text('Welcome to Pistisai'), findsOneWidget);
  });

  testWidgets('baked about copy names Pistisai', (tester) async {
    await _pumpAbout(tester);
    final visible = _visibleText(tester);
    expect(visible, contains('About Pistisai'));
    expect(visible, contains(pistisai.aboutText));
  });

  test('example brand copy does not contain the upstream product name', () {
    Brand.debugOverride(example);
    for (final sample in BrandCopy.routedSamples()) {
      expect(
        sample.toLowerCase().contains('pistisai'),
        isFalse,
        reason: sample,
      );
    }
    expect(example.defaultLocale, 'fr');
    expect(example.lockLocale, isTrue);
    expect(example.materialLocale, const Locale('fr'));
  });

  testWidgets('non-default brand does not render Pistisai', (tester) async {
    Brand.debugOverride(example);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: const WelcomeStep(),
      ),
    );
    expect(_visibleText(tester).toLowerCase().contains('pistisai'), isFalse);
    expect(find.text('Welcome to Example'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: WelcomeScreen(onNewChat: () {}),
      ),
    );
    expect(_visibleText(tester).toLowerCase().contains('pistisai'), isFalse);
    expect(find.text('Example'), findsOneWidget);

    await _pumpAbout(tester);
    final about = _visibleText(tester);
    expect(about.toLowerCase().contains('pistisai'), isFalse);
    expect(about, contains('About Example'));
    expect(about, contains(example.aboutText));
  });

  test('example theme primary comes from the brand file', () {
    Brand.debugOverride(example);
    final theme = ThemeConfig.loadThemeConfiguration(ThemeMode.dark, null);
    expect(theme.colorScheme.primary, example.primary);
    expect(theme.colorScheme.primary, isNot(const Color(0xFFFFD700)));
  });

  test('baked theme primary comes from the Pistisai brand file', () {
    final theme = ThemeConfig.loadThemeConfiguration(ThemeMode.dark, null);
    expect(theme.colorScheme.primary, pistisai.primary);
    expect(ThemeConfig.primaryColor, pistisai.primary);
  });

  testWidgets('locked French example brand renders a Material screen', (
    tester,
  ) async {
    expect(example.lockLocale, isTrue);
    expect(example.materialLocale, const Locale('fr'));
    Brand.debugOverride(example);

    await tester.pumpWidget(
      MaterialApp(
        locale: example.materialLocale,
        localizationsDelegates: brandLocalizationsDelegates,
        supportedLocales: lockedBrandLocales(example),
        home: Scaffold(
          appBar: AppBar(title: Text(example.productName)),
          body: Builder(
            builder: (context) {
              MaterialLocalizations.of(context);
              return const Text('ready');
            },
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Example'), findsOneWidget);
    expect(find.text('ready'), findsOneWidget);
    expect(lockedBrandLocales(example), contains(const Locale('fr')));
    expect(lockedBrandLocales(example), contains(const Locale('en')));
  });

  test('launch instructions name the binaries the build still emits', () {
    Brand.debugOverride(example);
    expect(BrandCopy.exeDoubleClick, contains(BrandCopy.shippedWindowsExe));
    expect(
        BrandCopy.exeDoubleClick.toLowerCase(), isNot(contains('example.exe')));
    expect(BrandCopy.shippedLinuxBinary, 'pistisai');
    expect(BrandCopy.landingNarrative.toLowerCase(), isNot(contains('pistis')));
  });

  test('unlocked default brand does not force a locale', () {
    expect(pistisai.lockLocale, isFalse);
    expect(pistisai.materialLocale, isNull);
  });

  test(
      'linux window-title header follows the brand and keeps the binary id out',
      () {
    final header = renderLinuxHeader(example);
    expect(header, contains('BRAND_WINDOW_TITLE "Example"'));
    expect(header.toLowerCase().contains('pistisai'), isFalse);
    final pistisaiHeader = renderLinuxHeader(pistisai);
    expect(pistisaiHeader, contains('BRAND_WINDOW_TITLE "Pistisai"'));
  });

  // #1586: the Linux build reads BINARY_NAME / APPLICATION_ID /
  // BRAND_DESKTOP_FILE_NAME from the bake so a white-label install carries
  // the brand, not the upstream product name.
  test('linux header exposes the brand binary name, app id, and desktop file',
      () {
    final header = renderLinuxHeader(example);
    expect(header, contains('#define BRAND_BINARY_NAME "example"'));
    expect(header, contains('#define BRAND_APPLICATION_ID "app.example.sample"'));
    expect(header, contains('#define BRAND_DESKTOP_FILE_NAME "example.desktop"'));
    // For upstream the literals match the previous CMake values, so the
    // installed artifacts keep shipping under the upstream names.
    final upstream = renderLinuxHeader(pistisai);
    expect(upstream, contains('#define BRAND_BINARY_NAME "pistisai"'));
    expect(upstream,
        contains('#define BRAND_APPLICATION_ID "app.pistisai.pistisai"'));
    expect(upstream,
        contains('#define BRAND_DESKTOP_FILE_NAME "pistisai.desktop"'));
  });

  test('linux cmake include drives BINARY_NAME, APPLICATION_ID and the install RENAME',
      () {
    final cmake = renderLinuxConfig(example);
    expect(cmake, contains('set(BRAND_BINARY_NAME "example")'));
    expect(cmake,
        contains('set(BRAND_APPLICATION_ID "app.example.sample")'));
    expect(cmake,
        contains('set(BRAND_DESKTOP_FILE_NAME "example.desktop")'));
    final upstream = renderLinuxConfig(pistisai);
    expect(upstream, contains('set(BRAND_BINARY_NAME "pistisai")'));
    expect(upstream,
        contains('set(BRAND_APPLICATION_ID "app.pistisai.pistisai")'));
    expect(upstream,
        contains('set(BRAND_DESKTOP_FILE_NAME "pistisai.desktop")'));
  });

  // The Flutter tool finds the Linux executable by matching the literal
  // `set(BINARY_NAME "...")` line in linux/CMakeLists.txt; it never expands
  // CMake variables. A `${BRAND_BINARY_NAME}` reference there made
  // `flutter test -d linux` try to launch the unexpanded path.
  test('linux CMakeLists keeps a literal BINARY_NAME the Flutter tool can read',
      () {
    final cmake = File('linux/CMakeLists.txt').readAsStringSync();
    final match = RegExp(r'set\(BINARY_NAME "(.*)"\)').firstMatch(cmake);
    expect(match, isNotNull);
    // The tool takes the first match, so exactly one such line may exist
    // (a commented copy of it would be read instead).
    expect(RegExp(r'set\(BINARY_NAME ').allMatches(cmake).length, 1);
    expect(match!.group(1), isNot(contains(r'$')));
    expect(match.group(1), pistisai.executableName);
  });

  test('applyLinuxCMake rewrites the literal BINARY_NAME for a brand', () {
    final source = File('linux/CMakeLists.txt').readAsStringSync();
    final rewritten = applyLinuxCMake(source, example);
    expect(rewritten, contains('set(BINARY_NAME "example")'));
    expect(rewritten, isNot(contains('set(BINARY_NAME "pistisai")')));
    expect(applyLinuxCMake(source, pistisai), source);
  });

  test('windows header exposes BRAND_EXE_NAME so the installer reads it',
      () {
    final header = renderWindowsHeader(example);
    expect(header, contains('#define BRAND_EXE_NAME "example.exe"'));
    final upstream = renderWindowsHeader(pistisai);
    expect(upstream, contains('#define BRAND_EXE_NAME "pistisai.exe"'));
  });

  test('windows brand.iss include carries the executable name', () {
    final iss = renderWindowsIss(example);
    expect(iss, contains('#define BRAND_EXE_NAME "example.exe"'));
    final upstream = renderWindowsIss(pistisai);
    expect(upstream, contains('#define BRAND_EXE_NAME "pistisai.exe"'));
  });

  test('applyInstaller rewrites MyAppExeName so the installer uses the brand binary',
      () {
    final template = File('windows/installer/Pistisai.iss').readAsStringSync();
    final rewritten = applyInstaller(template, example);
    expect(rewritten, contains('#define MyAppExeName BRAND_EXE_NAME'));
    // Upstream bake still rewrites the same line.
    final upstream = applyInstaller(template, pistisai);
    expect(upstream, contains('#define MyAppExeName BRAND_EXE_NAME'));
  });

  test('applyMetainfo rewrites id, launchable and binary so AppStream matches the brand',
      () {
    final template =
        File('linux/com.Pistisai.Pistisai.metainfo.xml').readAsStringSync();
    final rewritten = applyMetainfo(template, example);
    // AppStream component id follows linux_application_id, not the legacy
    // `com.<Product>.<Product>` literal — a whitelabel AppImage previously
    // shipped with the upstream id and was rejected by AppStream validators
    // (#1586).
    expect(rewritten, contains('<id>app.example.sample</id>'));
    // <launchable> matches the desktop file id, also derived from
    // linux_application_id.
    expect(rewritten,
        contains('<launchable type="desktop-id">app.example.sample.desktop</launchable>'));
    // <binary> is the basename the AppImage launches — the brand's
    // executable_name, not a hardcoded product literal.
    expect(rewritten, contains('<binary>example</binary>'));
    // Upstream brand also uses the linux_application_id, so the existing
    // legacy `com.Pistisai.Pistisai` literals go away too.
    final upstream = applyMetainfo(template, pistisai);
    expect(upstream, contains('<id>app.pistisai.pistisai</id>'));
    expect(upstream, contains('<binary>pistisai</binary>'));
  });

  test('renderLinuxConfig exposes product name and artifact prefix so packaging scripts can read them',
      () {
    final cmake = renderLinuxConfig(example);
    expect(cmake, contains('set(BRAND_BINARY_NAME "example")'));
    expect(cmake, contains('set(BRAND_PRODUCT_NAME "Example")'));
    expect(cmake, contains('set(BRAND_ARTIFACT_PREFIX "Example")'));
    // Upstream bake is byte-identical with the existing linux config so
    // existing CI doesn't notice the new fields.
    expect(renderLinuxConfig(pistisai),
        contains('set(BRAND_PRODUCT_NAME "Pistisai")'));
    expect(renderLinuxConfig(pistisai),
        contains('set(BRAND_ARTIFACT_PREFIX "Pistisai")'));
  });

  test('applyInstallerTemplate rewrites the user-facing installer so desktop entry and AppImage name match the brand',
      () {
    final template =
        File('scripts/packaging/installer-template.sh').readAsStringSync();
    final rewritten = applyInstallerTemplate(template, example);
    // The installer's help banner names the brand product.
    expect(rewritten, contains('# Example Linux Installer'));
    expect(rewritten, contains('Example Linux Installer'));
    // Default install dirs follow executable_name so the AppImage lands
    // under /opt/example and $HOME/.local/share/example, matching what
    // `flutter build linux --dart-define=BRAND=example` emits.
    expect(rewritten, contains('install_dir="/opt/example"'));
    expect(rewritten, contains(r'install_dir="$HOME/.local/share/example"'));
    // The desktop entry the installer writes points at the brand binary.
    expect(rewritten, contains(r'${desktop_dir}/example.desktop'));
    expect(rewritten, contains('Name=Example'));
    expect(rewritten, contains('Icon=example'));
    expect(rewritten, contains(r'Exec=${install_dir}/Example %u'));
    expect(rewritten, contains('StartupWMClass=Example'));
    expect(rewritten, contains('x-scheme-handler/example;'));
    // AppImage artifact name follows artifact_prefix.
    expect(rewritten, contains(r'Example-Linux-${version}-x86_64.AppImage'));
    // Update-daemon unit filenames follow executable_name.
    expect(rewritten, contains('example-updated.service'));
    // Upstream bake is byte-identical for upstream pistisai.
    final upstream = applyInstallerTemplate(template, pistisai);
    expect(upstream, template,
        reason: 'upstream pistisai bake must produce a byte-identical installer');
  });

  test(
      'applyDesktopName rewrites MimeType=x-scheme-handler/<scheme>; so the '
      'launcher registers the brand URL scheme, not the upstream one (#1598)',
      () {
    // The linux/CMakeLists.txt install rule ships `linux/app.pistisai.desktop`
    // renamed to `<brand>.desktop` into the bundle's
    // `share/applications/`. Without this rewrite a baked brand keeps
    // advertising `x-scheme-handler/pistisai;` so `<brand>://...` URLs do
    // not open the app while `pistisai://...` still does.
    final template = File('linux/app.pistisai.desktop').readAsStringSync();
    final rewritten = applyDesktopName(template, example);
    expect(rewritten, contains('MimeType=x-scheme-handler/example;'),
        reason: 'example brand must register its own URL scheme');
    expect(rewritten, isNot(contains('x-scheme-handler/pistisai;')),
        reason: 'a baked brand must not advertise the upstream URL scheme');
    // Upstream bake must keep the line byte-identical so existing CI that
    // diffs against origin/main does not flag a clean pistisai bake.
    final upstream = applyDesktopName(template, pistisai);
    expect(upstream, template,
        reason: 'upstream pistisai bake must produce a byte-identical desktop entry');
  });

  test(
      'renderLinuxConfig exposes BRAND_URL_SCHEME so the AppImage script '
      'can bind the brand URL scheme without a Dart round-trip (#1598)',
      () {
    final cmake = renderLinuxConfig(example);
    expect(cmake, contains('set(BRAND_URL_SCHEME "example")'));
    final upstream = renderLinuxConfig(pistisai);
    expect(upstream, contains('set(BRAND_URL_SCHEME "pistisai")'));
  });

  group('legal page rendering', () {
    test(
        'locked French brand with no body ships French chrome with the '
        'upstream English prose and emits a warning', () {
      // example is the issue's reproducer: fr, lock_locale: true, no body.
      // After #1603, the page is no longer pure English: it carries French
      // chrome (the "translation pending" notice) at the top, the body
      // prose is still the upstream English, and the bake still warns so
      // the gap is not silent. (#1603 acceptance #3 mechanism.)
      expect(example.lockLocale, isTrue);
      expect(example.defaultLocale, 'fr');
      expect(example.privacyBody, isEmpty);
      expect(example.termsBody, isEmpty);
      expect(checkLegalBodyWarnings(example), hasLength(2));

      final rendered = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.privacy,
        brand: example,
      );
      expect(rendered, contains('lang="fr"'));
      // French chrome is rendered.
      expect(rendered, contains('Cette page est en cours de traduction'));
      // Upstream English prose is still present (legal text is
      // owner-owned; translation is a follow-up).
      expect(rendered, contains('Privacy Policy'));
      expect(rendered, contains('Local-first summary'));
    });

    test('brand with privacy_body renders Markdown into the page shell', () {
      const frenchBody = '''
## 1. Qui nous sommes

{{product_name}} est un compagnon IA local-first pour bureau et web.

## 2. Données que nous collectons

L'application est conçue pour garder vos données sur votre appareil.
''';
      final branded = example.copyWith(
        privacyBody: frenchBody,
        termsBody: '# Conditions',
      );
      final rendered = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.privacy,
        brand: branded,
      );
      expect(rendered, contains('lang="fr"'));
      // Markdown rendered to HTML — the GitHub extension set wraps headers
      // with anchor ids, so check for the visible heading text plus a
      // <h2>-shaped element rather than the exact string.
      expect(rendered, contains('1. Qui nous sommes'));
      expect(rendered, contains('<h2'));
      expect(
          rendered,
          contains(
              'compagnon IA local-first pour bureau et web.'));
      // Upstream English fallback must NOT appear when a brand body is set.
      expect(rendered, isNot(contains('Local-first summary')));
      // No placeholder leaked through.
      expect(rendered, isNot(contains('{{')));
    });

    test('pistisai brand keeps the upstream English privacy body', () {
      final rendered = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.privacy,
        brand: pistisai,
      );
      expect(rendered, contains('lang="en"'));
      // A known phrase from the upstream English body.
      expect(rendered, contains('Local-first summary'));
      expect(rendered, contains('Last updated: 4 December 2026'));
      expect(rendered, isNot(contains('{{')));
    });

    test('pistisai brand keeps the upstream English terms body', () {
      final rendered = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.terms,
        brand: pistisai,
      );
      expect(rendered, contains('Acceptance of Terms'));
      expect(rendered, contains('Last updated: September 4, 2026'));
    });

    test('terms page renders brand body Markdown when supplied', () {
      const frenchTerms = '''
## 1. Acceptation

En utilisant {{product_name}}, vous acceptez les présentes conditions.
''';
      final branded = example.copyWith(termsBody: frenchTerms);
      final rendered = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.terms,
        brand: branded,
      );
      expect(rendered, contains('<h2'));
      expect(rendered, contains('1. Acceptation'));
      expect(
          rendered,
          contains(
              'vous acceptez les présentes conditions.'));
      expect(rendered, isNot(contains('Acceptance of Terms')));
    });

    test('renderLegalPage is idempotent for a given brand', () {
      final first = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.privacy,
        brand: example,
      );
      final second = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.privacy,
        brand: example,
      );
      expect(second, first);
    });

    test('html lang attribute follows the brand locale, including non-en', () {
      final fr = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.privacy,
        brand: example,
      );
      expect(fr, contains('lang="fr"'));
      final en = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.privacy,
        brand: pistisai,
      );
      expect(en, contains('lang="en"'));
    });

    // #1676: an unlocked pistisai brand (default en, no legal bodies) must
    // render a full French page when the runtime locale is French, not an
    // English shell with a French notice inside it. The body stays the
    // upstream English prose — legal text is owner-owned pending review.
    test('unlocked en brand with runtime fr renders a full French privacy page', () {
      final rendered = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.privacy,
        brand: pistisai,
        runtimeLocale: 'fr',
      );
      expect(rendered, contains('lang="fr"'));
      expect(rendered, contains('<title>Politique de confidentialité — Pistisai</title>'));
      expect(rendered, contains('<h1>Politique de confidentialité</h1>'));
      expect(rendered, contains('Dernière mise à jour : 4 décembre 2026'));
      expect(rendered, contains('Conditions d\'utilisation'));
      expect(rendered, contains('Retour à pistisai.app'));
      expect(rendered, contains('L\'IA qui respecte votre vie privée.'));
      // The English body fallback is still spliced in (#1604): the prose is
      // owner-owned, but it is not the English shell around it.
      expect(rendered, contains('Local-first summary'));
      expect(rendered, isNot(contains('<h1>Privacy Policy</h1>')));
    });

    test('unlocked en brand with runtime fr renders a full French terms page', () {
      final rendered = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.terms,
        brand: pistisai,
        runtimeLocale: 'fr',
      );
      expect(rendered, contains('lang="fr"'));
      expect(rendered, contains('<title>Conditions d\'utilisation — Pistisai</title>'));
      expect(rendered, contains('<h1>Conditions d\'utilisation</h1>'));
      expect(rendered, contains('Dernière mise à jour : 4 septembre 2026'));
      // The English body fallback is still present, as in the privacy page.
      expect(rendered, contains('Acceptance of Terms'));
      expect(rendered, isNot(contains('<h1>Terms of Service</h1>')));
    });

    test('unlocked en brand with runtime en equals the default English page', () {
      final runtimeEn = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.privacy,
        brand: pistisai,
        runtimeLocale: 'en',
      );
      final defaultEn = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.privacy,
        brand: pistisai,
      );
      expect(runtimeEn, defaultEn);
    });

    test('default pistisai legal pages match the checked-in web files', () {
      // Guards the generated web artifacts: a chrome or body change must be
      // baked in, not left stale in web/.
      expect(
        renderLegalPage(
          Directory.current.path,
          kind: LegalPageKind.privacy,
          brand: pistisai,
        ),
        File('web/privacy.html').readAsStringSync(),
      );
      expect(
        renderLegalPage(
          Directory.current.path,
          kind: LegalPageKind.terms,
          brand: pistisai,
        ),
        File('web/terms.html').readAsStringSync(),
      );
    });

    test('locked fr brand ignores runtime en and keeps its French page', () {
      final runtimeEn = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.privacy,
        brand: example,
        runtimeLocale: 'en',
      );
      final defaultFr = renderLegalPage(
        Directory.current.path,
        kind: LegalPageKind.privacy,
        brand: example,
      );
      expect(runtimeEn, defaultFr);
      expect(runtimeEn, contains('lang="fr"'));
      expect(runtimeEn, contains('<title>Politique de confidentialité — Example</title>'));
    });
  });

  group('checkLegalBodyWarnings', () {
    test('warns for a locked non-English brand with no body', () {
      final warnings = checkLegalBodyWarnings(example);
      expect(warnings, hasLength(2));
      expect(warnings.any((w) => w.contains('privacy_body')), isTrue);
      expect(warnings.any((w) => w.contains('terms_body')), isTrue);
      expect(warnings.every((w) => w.contains('example')), isTrue);
    });

    test('is silent for an unlocked brand', () {
      expect(checkLegalBodyWarnings(pistisai), isEmpty);
    });

    test('is silent when the locked locale is English', () {
      final enLocked = pistisai.copyWith(
        lockLocale: true,
        // lockLocale alone does not change defaultLocale; pistisai is en.
      );
      expect(checkLegalBodyWarnings(enLocked), isEmpty);
    });

    test('is silent when a brand supplies both bodies', () {
      final branded = example.copyWith(
        privacyBody: '# Politique',
        termsBody: '# Conditions',
      );
      expect(checkLegalBodyWarnings(branded), isEmpty);
    });

    test('warns only for the missing body when one is supplied', () {
      final branded = example.copyWith(
        privacyBody: '# Politique',
        // termsBody still empty.
      );
      final warnings = checkLegalBodyWarnings(branded);
      expect(warnings, hasLength(1));
      expect(warnings.single, contains('terms_body'));
    });
  });
}

BrandConfig _load(String id) {
  final file = File('brand/$id/brand.yaml');
  return parseBrandYaml(file.readAsStringSync());
}

Future<void> _pumpAbout(WidgetTester tester) async {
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
  await tester.pumpWidget(
    MaterialApp.router(
      theme: AppTheme.darkTheme,
      routerConfig: router,
    ),
  );
  await tester.pumpAndSettle();
}

String _visibleText(WidgetTester tester) {
  final buffer = StringBuffer();
  for (final widget in tester.allWidgets) {
    if (widget is Text) {
      buffer.writeln(widget.data ?? '');
      final span = widget.textSpan;
      if (span != null) {
        buffer.writeln(span.toPlainText());
      }
    }
  }
  return buffer.toString();
}
