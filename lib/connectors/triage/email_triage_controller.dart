/// What the "Triage inbox now" screen drives (#1281).
///
/// Triage runs only when a person asks, over the connected IMAP account, and
/// reads through [ConnectorService.read] only. Drafts are written inside the
/// app through the connector's draft tool; there is no mailbox write and no
/// send here. Results are kept by the screen in memory, and only decisions
/// without subject, sender or body are written to the audit journal.
library;

import '../../services/agent_action_audit_service.dart';
import '../../services/bookkeeping/local_category_model.dart';
import '../connector_models.dart';
import '../imap/imap_connector_adapter.dart';
import '../imap/imap_connector_controller.dart';
import 'email_triage_classifier.dart';
import 'email_triage_service.dart';

/// Why triage can or cannot start right now.
enum TriageAvailability {
  ready,

  /// No mailbox connector on this platform (web, or not registered).
  desktopOnly,

  /// No active account.
  notConnected,

  /// Active, but the list or read scope is missing.
  readNotGranted,
}

enum DraftOutcome {
  saved,

  /// Drafts are off for the account, or the account is no longer active.
  draftsOff,

  /// The message has no usable reply address.
  noReplyAddress,
  failed,
}

/// The address to reply to from a `From` header value: the part inside `<>`,
/// or the whole value when it already is an address. Null when none.
String? replyAddressOf(String from) {
  final text = from.trim();
  if (text.isEmpty) return null;
  final angle = RegExp(r'<([^<>\s]+@[^<>\s]+)>').firstMatch(text);
  final candidate = angle?.group(1) ?? text;
  final ok = RegExp(r'^[^\s@<>,;"]+@[^\s@<>,;"]+\.[^\s@<>,;"]+$');
  return ok.hasMatch(candidate) ? candidate : null;
}

/// "Re: subject", without stacking "Re:" prefixes.
String replySubjectOf(String subject) {
  final text = subject.trim();
  if (text.isEmpty) return 'Re:';
  return RegExp(r'^re:', caseSensitive: false).hasMatch(text)
      ? text
      : 'Re: $text';
}

/// The outcome of triage for one mailbox.
class AccountTriageRun {
  final String accountId;
  final String alias;
  final TriageRunResult result;

  const AccountTriageRun({
    required this.accountId,
    required this.alias,
    required this.result,
  });
}

class EmailTriageController {
  EmailTriageController({
    required this.imap,
    required this.audit,
    EmailTriageClassifier Function()? classifierFactory,
    this.maxMessages = 20,
  }) : _classifierFactory = classifierFactory ??
            (() => ModelEmailTriageClassifier(model: LoopbackCategoryModel()));

  final ImapConnectorController imap;
  final AgentActionAuditService audit;
  final int maxMessages;
  final EmailTriageClassifier Function() _classifierFactory;

  /// Every connected mailbox, in the order they were added.
  Future<List<ConnectorAccount>> accounts() => imap.accounts();

  Future<ConnectorAccount?> account([String? id]) => imap.account(id);

  static TriageAvailability _availabilityOf(ConnectorAccount? current) {
    if (current == null || current.status != ConnectionStatus.active) {
      return TriageAvailability.notConnected;
    }
    final granted = {for (final t in current.grantedTools) t.id};
    return granted.contains(ImapConnectorAdapter.listTool) &&
            granted.contains(ImapConnectorAdapter.readTool)
        ? TriageAvailability.ready
        : TriageAvailability.readNotGranted;
  }

  /// Whether triage can run for one mailbox. With no [accountId], whether it
  /// can run for at least one.
  Future<TriageAvailability> availability([String? accountId]) async {
    if (accountId != null) {
      return _availabilityOf(await imap.account(accountId));
    }
    var best = TriageAvailability.notConnected;
    for (final current in await imap.accounts()) {
      final one = _availabilityOf(current);
      if (one == TriageAvailability.ready) return one;
      best = one;
    }
    return best;
  }

  Future<bool> draftsEnabled([String? accountId]) =>
      imap.draftsEnabled(accountId);

  /// Triage one mailbox once (the first one when [accountId] is null). The
  /// account id comes from the stored account, so a revoked mailbox stops the
  /// run through the connector layer.
  Future<TriageRunResult> run({
    String? accountId,
    void Function(TriagedMessage item)? onItem,
  }) async {
    final current = await imap.account(accountId);
    if (current == null) {
      return const TriageRunResult(
        status: TriageRunStatus.stoppedRevoked,
        errorCode: 'CONNECTION_REQUIRED',
      );
    }
    return EmailTriageService(
      connector: imap.service,
      accountStore: imap.service.store,
      accountId: current.id,
      classifier: _classifierFactory(),
      audit: audit,
      maxMessages: maxMessages,
    ).run(onItem: onItem);
  }

  /// Triage every connected mailbox, one after the other. A mailbox that
  /// stops or fails does not stop the others; each result says which mailbox
  /// it is for.
  Future<List<AccountTriageRun>> runAll({
    void Function(TriagedMessage item)? onItem,
  }) async {
    final runs = <AccountTriageRun>[];
    for (final current in await imap.accounts()) {
      runs.add(
        AccountTriageRun(
          accountId: current.id,
          alias: current.alias,
          result: await run(accountId: current.id, onItem: onItem),
        ),
      );
    }
    return runs;
  }

  /// Write an in-app draft reply to [item], under the mailbox the message was
  /// read from. Goes through the connector's draft tool, which keeps it inside
  /// the app: nothing is sent and nothing is written to the mailbox.
  Future<DraftOutcome> createDraft(
    TriagedMessage item, {
    required String body,
  }) async {
    final to = replyAddressOf(item.from);
    if (to == null) return DraftOutcome.noReplyAddress;
    final current = await imap.account(item.accountId);
    if (current == null || !await imap.draftsEnabled(current.id)) {
      return DraftOutcome.draftsOff;
    }
    final result = await imap.service.write(
      current.id,
      ImapConnectorAdapter.draftTool,
      params: {'to': to, 'subject': replySubjectOf(item.subject), 'body': body},
    );
    if (!result.ok) {
      return result.errorCode == 'CONNECTION_REQUIRED' ||
              result.errorCode == 'TOOL_NOT_ALLOWED' ||
              result.errorCode == 'READ_ONLY'
          ? DraftOutcome.draftsOff
          : DraftOutcome.failed;
    }
    try {
      await audit.record(
        action: EmailTriageService.draftAction,
        dataTouched: 'in-app draft for ${item.decision.shortRef}',
        authorizationStatus: AgentAuditAuthorization.authorized,
        outcome: AgentAuditOutcome.success,
        agentId: EmailTriageService.auditAgentId,
        authorizedBy: 'user',
        details: {
          'issue': EmailTriageService.issueReference,
          'messageIdHash': item.decision.messageIdHash,
          'accountAlias': current.alias,
          'accountId': current.id,
        },
      );
    } catch (_) {
      // The draft exists in the app; the journal write failing is not shown
      // as a draft failure.
    }
    return DraftOutcome.saved;
  }
}
