import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';

/// Localized texts of the system tray menu.
///
/// The tray has no `BuildContext`, so the UI layer builds these once and hands
/// them to the tray service, which holds no user-facing literal of its own.
@immutable
class TrayLabels {
  const TrayLabels({
    required this.show,
    required this.hide,
    required this.settings,
    required this.quit,
    required this.statusConnected,
    required this.statusPartiallyConnected,
    required this.statusConnecting,
    required this.statusDisconnected,
    required this.statusLine,
    required this.tooltip,
  });

  /// Labels for [l10n] and [productName] (the brand's product name).
  factory TrayLabels.fromL10n(AppLocalizations l10n, String productName) {
    return TrayLabels(
      show: l10n.trayShow(productName),
      hide: l10n.trayHide,
      settings: l10n.traySettings,
      quit: l10n.trayQuit,
      statusConnected: l10n.trayStatusConnected,
      statusPartiallyConnected: l10n.trayStatusPartiallyConnected,
      statusConnecting: l10n.trayStatusConnecting,
      statusDisconnected: l10n.trayStatusDisconnected,
      statusLine: (status) => l10n.trayStatusLine(status),
      tooltip: (status) => l10n.trayTooltip(productName, status),
    );
  }

  /// Labels for [locale] without a widget tree. Falls back to English when the
  /// app has no strings for [locale].
  factory TrayLabels.forLocale(Locale locale, String productName) {
    final supported = AppLocalizations.supportedLocales
        .any((l) => l.languageCode == locale.languageCode);
    return TrayLabels.fromL10n(
      lookupAppLocalizations(supported ? locale : const Locale('en')),
      productName,
    );
  }

  final String show;
  final String hide;
  final String settings;
  final String quit;
  final String statusConnected;
  final String statusPartiallyConnected;
  final String statusConnecting;
  final String statusDisconnected;

  /// The disabled status line, for an already localized status label.
  final String Function(String status) statusLine;

  /// The icon tooltip, for an already localized status label.
  final String Function(String status) tooltip;
}
