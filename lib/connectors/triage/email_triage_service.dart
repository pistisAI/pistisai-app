/// Email triage over the connector runtime (#1281).
///
/// Reads messages through [ConnectorService.read] only. This service never
/// sends, never writes to the mailbox, and has no network client of its own:
/// the mailbox client belongs to a provider and the classifier talks to
/// loopback only. Results go to the app; nothing is posted anywhere else.
///
/// Fails closed on revocation. Account state is checked before every message
/// and again after classifying it; a revoked or read-scope-less account stops
/// the run at once, with no further reads, classification, notifications or
/// decisions logged.
library;

import '../../services/agent_action_audit_service.dart';
import '../connector_models.dart';
import '../connector_runtime.dart';
import '../connector_state_machine.dart';
import 'email_triage_classifier.dart';
import 'email_triage_models.dart';

enum TriageRunStatus {
  /// Every listed message was handled.
  completed,

  /// The account was revoked or lost its read scope during or before the run.
  stoppedRevoked,

  /// The run could not continue (list failed, audit could not be written).
  failed,
}

/// One triaged message as shown in the app. [from] and [subject] live only in
/// memory for the screen; they are never written to the audit journal.
class TriagedMessage {
  final TriageDecision decision;
  final String from;
  final String subject;

  /// The mailbox account this message was read from. A draft for it is
  /// written under this account, never another one.
  final String accountId;

  const TriagedMessage({
    required this.decision,
    required this.from,
    required this.subject,
    required this.accountId,
  });

  String get accountAlias => decision.accountAlias;
}

class TriageRunResult {
  final TriageRunStatus status;
  final String? errorCode;
  final List<TriageDecision> decisions;

  /// The same messages as [decisions], with what the screen needs to show.
  final List<TriagedMessage> items;

  const TriageRunResult({
    required this.status,
    this.errorCode,
    this.decisions = const [],
    this.items = const [],
  });
}

class EmailTriageService {
  EmailTriageService({
    required this.connector,
    required this.accountStore,
    required this.accountId,
    required this.classifier,
    required this.audit,
    this.machine = const ConnectorStateMachine(),
    this.listToolId = 'mail.list',
    this.readToolId = 'mail.read',
    this.maxMessages = 50,
  });

  /// Issue the audit rows refer to.
  static const String issueReference = '#1281';
  static const String auditAgentId = 'email-triage';
  static const String decisionAction = 'email_triage.decision';
  static const String stoppedAction = 'email_triage.stopped';
  static const String draftAction = 'email_triage.draft';

  /// Errors from the runtime that mean the account can no longer be read.
  static const Set<String> _closedCodes = {
    'CONNECTION_REQUIRED',
    'TOOL_NOT_ALLOWED',
    'READ_ONLY',
  };

  final ConnectorService connector;
  final ConnectorAccountStore accountStore;
  final String accountId;
  final EmailTriageClassifier classifier;
  final AgentActionAuditService audit;
  final ConnectorStateMachine machine;
  final String listToolId;
  final String readToolId;
  final int maxMessages;

  /// Triage the mailbox once. Sequential: one message at a time. [onItem] is
  /// called after each decision was logged, so a screen can show progress.
  Future<TriageRunResult> run({
    void Function(TriagedMessage item)? onItem,
  }) async {
    if (!await _canRead()) return _stop('CONNECTION_REQUIRED');
    await classifier.prepare();

    final listed = await connector.read(
      accountId,
      listToolId,
      params: {'limit': maxMessages},
    );
    if (!listed.ok) {
      final code = listed.errorCode ?? 'PROVIDER_ERROR';
      return _closedCodes.contains(code)
          ? _stop(code)
          : TriageRunResult(status: TriageRunStatus.failed, errorCode: code);
    }
    final ids = _ids(listed.data);

    final decisions = <TriageDecision>[];
    final items = <TriagedMessage>[];
    for (final id in ids) {
      if (!await _canRead()) {
        return _stop('CONNECTION_REQUIRED', decisions, items);
      }

      final fetched = await connector.read(
        accountId,
        readToolId,
        params: {'id': id},
      );
      if (!fetched.ok) {
        final code = fetched.errorCode ?? 'PROVIDER_ERROR';
        if (_closedCodes.contains(code)) return _stop(code, decisions, items);
        continue; // One unreadable message does not stop the run.
      }
      final message = MailboxMessage.tryParse(fetched.data);
      if (message == null) continue;

      final result = await classifier.classify(message);

      // The account may have been revoked while the model was thinking.
      if (!await _canRead()) {
        return _stop('CONNECTION_REQUIRED', decisions, items);
      }

      final decision = TriageDecision(
        messageIdHash: TriageDecision.hashMessageId(message.id),
        category: result.category,
        source: result.source,
        accountAlias: await _alias(),
      );
      try {
        await audit.record(
          action: decisionAction,
          dataTouched: 'mailbox message ${decision.shortRef}',
          authorizationStatus: AgentAuditAuthorization.authorized,
          outcome: AgentAuditOutcome.success,
          agentId: auditAgentId,
          authorizedBy: 'user',
          details: {
            'issue': issueReference,
            'messageIdHash': decision.messageIdHash,
            'category': decision.category.name,
            'source': decision.source.name,
            'accountAlias': decision.accountAlias,
            'accountId': accountId,
          },
        );
      } catch (_) {
        // A decision that cannot be logged ends the run.
        return TriageRunResult(
          status: TriageRunStatus.failed,
          errorCode: 'AUDIT_FAILED',
          decisions: decisions,
          items: items,
        );
      }
      decisions.add(decision);
      final item = TriagedMessage(
        decision: decision,
        from: message.from,
        subject: message.subject,
        accountId: accountId,
      );
      items.add(item);
      onItem?.call(item);
    }
    return TriageRunResult(
      status: TriageRunStatus.completed,
      decisions: decisions,
      items: items,
    );
  }

  List<String> _ids(Object? data) {
    if (data is! List) return const [];
    final ids = <String>[];
    for (final item in data) {
      final id = item is Map ? item['id'] : item;
      if (id is String && id.trim().isNotEmpty) {
        ids.add(id.trim());
      } else if (id is int) {
        ids.add(id.toString());
      }
      if (ids.length >= maxMessages) break;
    }
    return ids;
  }

  Future<String> _alias() async =>
      (await accountStore.load(accountId))?.alias ?? '';

  /// True while the account is active and both triage read tools are granted.
  Future<bool> _canRead() async {
    final account = await accountStore.load(accountId);
    if (account == null || !machine.toolsAuthorized(account)) return false;
    final granted = {for (final ConnectorTool t in account.grantedTools) t.id};
    return granted.contains(listToolId) && granted.contains(readToolId);
  }

  Future<TriageRunResult> _stop(
    String code, [
    List<TriageDecision> decisions = const [],
    List<TriagedMessage> items = const [],
  ]) async {
    try {
      await audit.record(
        action: stoppedAction,
        dataTouched: 'none',
        authorizationStatus: AgentAuditAuthorization.denied,
        outcome: AgentAuditOutcome.blocked,
        agentId: auditAgentId,
        details: {
          'issue': issueReference,
          'reason': code,
          'accountAlias': await _alias(),
          'accountId': accountId,
          'processed': decisions.length,
        },
      );
    } catch (_) {
      // Already stopping.
    }
    return TriageRunResult(
      status: TriageRunStatus.stoppedRevoked,
      errorCode: code,
      decisions: decisions,
      items: items,
    );
  }
}
