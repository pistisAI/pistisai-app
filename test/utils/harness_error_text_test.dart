import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/services/agent_session/harness_event.dart';
import 'package:pistisai/utils/harness_error_text.dart';

void main() {
  test('every harness error code has a localized text in each language', () {
    for (final locale in const [Locale('en'), Locale('fr')]) {
      final l10n = lookupAppLocalizations(locale);
      for (final code in HarnessErrorCode.values) {
        expect(harnessErrorText(l10n, code), isNotEmpty);
      }
    }
  });

  test('approvalUnreadable has its own text, not the generic one', () {
    final en = lookupAppLocalizations(const Locale('en'));
    expect(
      harnessErrorText(en, HarnessErrorCode.approvalUnreadable),
      isNot(harnessErrorText(en, HarnessErrorCode.unknown)),
    );
  });

  test('French text for the Hermes codes', () {
    final fr = lookupAppLocalizations(const Locale('fr'));
    expect(
      harnessErrorText(fr, HarnessErrorCode.sessionNotOpened),
      'Impossible d\'ouvrir une session Hermes pour ce chat.',
    );
    expect(
      harnessErrorText(fr, HarnessErrorCode.turnNotAccepted),
      'Hermes n\'a pas accepté ce message.',
    );
    expect(
      harnessErrorText(fr, HarnessErrorCode.approvalUnreadable),
      contains('n\'a pas été exécutée'),
    );
  });
}
