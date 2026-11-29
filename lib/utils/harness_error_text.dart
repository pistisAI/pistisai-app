import '../l10n/app_localizations.dart';
import '../services/agent_session/harness_event.dart';

/// Localized text for a [HarnessErrorCode]. Harness adapters emit the code;
/// the UI layer turns it into words in the user's language.
String harnessErrorText(AppLocalizations l10n, HarnessErrorCode code) {
  return switch (code) {
    HarnessErrorCode.sessionNotOpened => l10n.harnessErrorSessionNotOpened,
    HarnessErrorCode.turnNotAccepted => l10n.harnessErrorTurnNotAccepted,
    HarnessErrorCode.approvalUnreadable => l10n.harnessErrorApprovalUnreadable,
    HarnessErrorCode.unknown => l10n.harnessErrorUnknown,
  };
}
