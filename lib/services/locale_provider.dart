/// Locale provider service
///
/// Manages the user's app language independently of the brand lock. A brand
/// may still force a locale (IAClé pins French via `lock_locale: true`); on
/// an unlocked brand this provider controls what `MaterialApp.locale`
/// receives and falls back to the platform locale when nothing is set.
///
/// Values persisted to `SharedPreferences`:
/// - absent / empty -> use the system locale (`null`)
/// - `en`           -> `Locale('en')`
/// - `fr`           -> `Locale('fr')`
///
/// The provider is intentionally narrow: it picks one of two supported
/// locales, never an arbitrary one. Adding a third language means adding a
/// new entry in `_known`, the `AppLocalizations` delegate, and the ARB
/// files — in that order.
library;

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The two locales the runtime ships ARB files for today. Anything outside
/// this set falls back to the system locale.
const List<Locale> kSupportedAppLocales = <Locale>[Locale('en'), Locale('fr')];

/// User-selected language for the app. `null` means "follow the device".
class LocaleProvider extends ChangeNotifier {
  static const String _preferenceKey = 'app_locale';

  /// `null` while no preference is stored (use the system locale). Never
  /// `null` once [setLocale] has run successfully.
  Locale? _locale;

  LocaleProvider({bool skipLoad = false}) {
    if (!skipLoad) {
      _loadPreference();
    }
  }

  /// `null` when the app should follow the device locale. Otherwise the
  /// language the user chose in Settings.
  Locale? get locale => _locale;

  /// True when the user has chosen a specific language (not "follow device").
  bool get hasUserPreference => _locale != null;

  /// Choose the app language.
  ///
  /// [locale] of `null` returns to "follow the device" and clears the
  /// persisted preference. Any other value must be one of
  /// [kSupportedAppLocales] — otherwise the call is ignored and the existing
  /// preference is kept, so a broken value cannot make the app pick a
  /// language whose ARB file does not exist.
  Future<void> setLocale(Locale? locale) async {
    if (locale != null && !kSupportedAppLocales.contains(locale)) {
      debugPrint(
        '[LocaleProvider] Refusing unsupported locale "$locale"; '
        'supported: $kSupportedAppLocales',
      );
      return;
    }
    if (_locale == locale) return;
    _locale = locale;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      if (locale == null) {
        await prefs.remove(_preferenceKey);
      } else {
        await prefs.setString(_preferenceKey, locale.languageCode);
      }
    } catch (e) {
      debugPrint('[LocaleProvider] Failed to persist locale "$locale": $e');
    }
  }

  Future<void> _loadPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getString(_preferenceKey);
      if (value == null || value.isEmpty) {
        _locale = null;
      } else {
        final match = kSupportedAppLocales.firstWhere(
          (l) => l.languageCode == value,
          orElse: () => const Locale('en'),
        );
        // `en` is the safe fallback when the stored code is unrecognized
        // (e.g. an ARB was removed between releases).
        _locale = match.languageCode == value ? match : const Locale('en');
      }
      notifyListeners();
    } catch (e) {
      debugPrint('[LocaleProvider] Failed to load preference: $e');
      _locale = null;
    }
  }
}
