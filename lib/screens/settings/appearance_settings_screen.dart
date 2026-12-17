import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../brand/brand.dart';
import '../../config/theme.dart';
import '../../l10n/app_localizations.dart';
import '../../../services/theme_provider.dart';
import '../../../services/locale_provider.dart';
import 'package:provider/provider.dart';
import '../../widgets/navigation/breadcrumb_bar.dart';

/// Appearance Settings Screen - Theme and visual customization
class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spacing = AppTheme.spacingOf(context);
    final themeProvider = context.watch<ThemeProvider>();
    // Brand.lockLocale makes the picker a no-op for that brand (the brand
    // pin still wins); UI stays visible so the user sees why their choice is
    // greyed out, rather than a hidden control.
    final localeProvider = context.watch<LocaleProvider>();
    final localeLocked = Brand.current.lockLocale;
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appearanceScreenTitle),
        elevation: 0,
        leading: BackButton(
          onPressed: () {
            context.go('/config');
          },
        ),
      ),
      body: Column(
        children: [
          const AutoBreadcrumbBar(),
          Expanded(
            child: ListView(
              padding: EdgeInsets.all(spacing.l),
              children: [
                Text(l10n.settingsAppearanceTitle,
                    style: theme.textTheme.headlineMedium),
                const SizedBox(height: 16),
                Text(l10n.appearanceDescription),
                const SizedBox(height: 32),

                // Theme Mode
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.light_mode),
                        title: Text(l10n.appearanceThemeMode),
                        subtitle: Text(
                          switch (themeProvider.themeMode) {
                            ThemeMode.system => l10n.themeSystem,
                            ThemeMode.light => l10n.themeLight,
                            ThemeMode.dark => l10n.themeDark,
                          },
                        ),
                      ),
                      OverflowBar(
                        children: [
                          TextButton(
                            onPressed: () =>
                                themeProvider.setThemeMode(ThemeMode.light),
                            child: Text(l10n.themeLight),
                          ),
                          TextButton(
                            onPressed: () =>
                                themeProvider.setThemeMode(ThemeMode.dark),
                            child: Text(l10n.themeDark),
                          ),
                          TextButton(
                            onPressed: () =>
                                themeProvider.setThemeMode(ThemeMode.system),
                            child: Text(l10n.themeSystem),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Accent Color
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.color_lens),
                    title: Text(l10n.appearanceAccentColor),
                    subtitle: Text(Brand.current.accentLabel),
                    trailing: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: AppTheme.colorsOf(context).accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // App language. Independent of brand lock: an unlocked brand
                // honours the user's choice, a locked brand shows the picker
                // disabled and keeps its baked locale. (#1603)
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.translate),
                        title: Text(l10n.appearanceLanguage),
                        subtitle: Text(
                          _languageLabel(localeProvider.locale, l10n),
                        ),
                      ),
                      OverflowBar(
                        children: [
                          TextButton(
                            onPressed: localeLocked
                                ? null
                                : () => localeProvider.setLocale(null),
                            child: Text(l10n.appearanceLanguageSystem),
                          ),
                          TextButton(
                            onPressed: localeLocked
                                ? null
                                : () =>
                                    localeProvider.setLocale(const Locale('en')),
                            child: Text(l10n.appearanceLanguageEnglish),
                          ),
                          TextButton(
                            onPressed: localeLocked
                                ? null
                                : () =>
                                    localeProvider.setLocale(const Locale('fr')),
                            child: Text(l10n.appearanceLanguageFrench),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Human-readable label for the currently-selected language. `null` means
  /// "follow the device" — that case is the [AppLocalizations.appearanceLanguageSystem]
  /// string, translated by the caller's locale so the picker always reads in
  /// the language the picker is *about to switch to* (not the one currently
  /// active), which matches how every language picker on every OS behaves.
  static String _languageLabel(Locale? locale, AppLocalizations l10n) {
    if (locale == null) return l10n.appearanceLanguageSystem;
    switch (locale.languageCode) {
      case 'fr':
        return l10n.appearanceLanguageFrench;
      case 'en':
      default:
        return l10n.appearanceLanguageEnglish;
    }
  }
}
