// Locale provider and runtime wiring tests for the brand-independent
// language picker. (#1603)
//
// These tests live in `test/services/` rather than `test/l10n/` because the
// provider is a service (parallel to ThemeProvider) and the test machinery
// it needs (`SharedPreferences` mock, ChangeNotifier wiring) belongs with
// other service tests.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/locale_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('LocaleProvider', () {
    test('starts with no preference and follows the device', () async {
      final provider = LocaleProvider();
      // Give the async _loadPreference() a tick to run.
      await Future<void>.delayed(Duration.zero);
      expect(provider.locale, isNull);
      expect(provider.hasUserPreference, isFalse);
    });

    test('setLocale persists the language code and notifies listeners',
        () async {
      int notifications = 0;
      final provider = LocaleProvider(skipLoad: true);
      provider.addListener(() => notifications++);

      await provider.setLocale(const Locale('fr'));
      expect(provider.locale, const Locale('fr'));
      expect(provider.hasUserPreference, isTrue);
      expect(notifications, 1);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('app_locale'), 'fr');
    });

    test('setLocale(null) clears the preference and goes back to system',
        () async {
      final provider = LocaleProvider(skipLoad: true);
      await provider.setLocale(const Locale('fr'));
      expect(provider.locale, const Locale('fr'));

      await provider.setLocale(null);
      expect(provider.locale, isNull);
      expect(provider.hasUserPreference, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('app_locale'), isFalse);
    });

    test('refuses an unsupported locale and keeps the previous value',
        () async {
      final provider = LocaleProvider(skipLoad: true);
      await provider.setLocale(const Locale('fr'));
      expect(provider.locale, const Locale('fr'));

      // German is not in kSupportedAppLocales; the call must be a no-op.
      await provider.setLocale(const Locale('de'));
      expect(provider.locale, const Locale('fr'),
          reason: 'unsupported locale must not silently change the app language');
    });

    test('load restores a previously saved preference', () async {
      SharedPreferences.setMockInitialValues({'app_locale': 'fr'});
      final provider = LocaleProvider();
      await Future<void>.delayed(Duration.zero);
      expect(provider.locale, const Locale('fr'));
      expect(provider.hasUserPreference, isTrue);
    });

    test('load falls back to English when the stored code is unknown',
        () async {
      SharedPreferences.setMockInitialValues({'app_locale': 'zz'});
      final provider = LocaleProvider();
      await Future<void>.delayed(Duration.zero);
      // The safe fallback is English (always-shipped ARB); never null
      // and never the stored garbage code.
      expect(provider.locale, const Locale('en'));
    });
  });

  group('kSupportedAppLocales', () {
    test('matches the ARB files the project ships today', () {
      // Add a new language only when both:
      //   - the ARB file is added (lib/l10n/app_<code>.arb)
      //   - AppLocalizations.delegate supports it
      // The supported list is the runtime source of truth.
      expect(kSupportedAppLocales, contains(const Locale('en')));
      expect(kSupportedAppLocales, contains(const Locale('fr')));
      expect(kSupportedAppLocales.length, 2);
    });
  });
}
