import 'dart:async';

import 'package:flutter/foundation.dart';

import '../agent_action_audit_service.dart';
import '../approval_gate_service.dart';
import 'harness_approval_sink.dart';
import 'harness_event.dart';

/// Tool categories the Pistisai Hermes plugin sends to a person, mirrored here
/// so the audit log never calls such a tool "auto allowed" (#1188).
///
/// Names only. The plugin also looks at arguments (a file write inside the
/// workspace passes), which this side cannot see.
abstract final class CriticalTools {
  static const Set<String> shell = {'terminal', 'execute_code'};
  static const Set<String> fileWrite = {'write_file', 'patch'};
  static const Set<String> _send = {
    'send',
    'reply',
    'forward',
    'deliver',
    'post'
  };
  static const Set<String> _mail = {
    'mail', 'email', 'emails', 'gmail', 'smtp', 'message', 'messages', 'sms',
    'invoice', 'invoices', 'estimate', 'estimates', 'reminder', //
  };
  static const Set<String> _payment = {
    'pay', 'payment', 'payments', 'charge', 'refund', 'transfer', 'payout',
    'checkout', 'purchase', 'buy', 'wire', //
  };
  static const Set<String> _delete = {
    'delete', 'remove', 'destroy', 'purge', 'trash', 'erase', 'wipe', 'drop', //
  };

  /// The plugin's category slug for [toolName], or null for a tool that never
  /// needs approval by name. `file_write` is returned for tools that need
  /// approval only outside the workspace.
  static String? categorySlug(String toolName) {
    if (shell.contains(toolName)) return 'shell';
    if (fileWrite.contains(toolName)) return 'file_write';
    final tokens = toolName
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.isNotEmpty)
        .toSet();
    if (tokens.intersection(_delete).isNotEmpty) return 'delete';
    if (tokens.intersection(_payment).isNotEmpty) return 'payment';
    if (tokens.intersection(_send).isNotEmpty &&
        tokens.intersection(_mail).isNotEmpty) {
      return 'email_send';
    }
    return null;
  }

  static bool needsApproval(String toolName) => categorySlug(toolName) != null;

  static CriticalActionCategory categoryFor(String? slug) => switch (slug) {
        'file_write' => CriticalActionCategory.fileWrite,
        'email_send' => CriticalActionCategory.emailSend,
        'payment' => CriticalActionCategory.payment,
        'delete' => CriticalActionCategory.deletion,
        _ => CriticalActionCategory.shellCommand,
      };
}

/// Answers a pending approval on the harness. True when it resolved the request.
typedef ApprovalResponder = Future<bool> Function({
  required String runId,
  required String requestId,
  required bool approve,
});

/// What a person decided about one tool call, kept for the audit log.
@immutable
class ToolApprovalRecord {
  const ToolApprovalRecord({
    required this.tool,
    required this.approved,
    required this.delivered,
  });

  final String tool;
  final bool approved;

  /// The harness confirmed it resolved the request.
  final bool delivered;
}

/// Why a tool call was refused without a person pressing Deny.
enum ToolApprovalNoticeReason {
  /// Unattended request nobody answered within the timeout.
  timedOut('timed_out'),

  /// The request did not say what it is for, so it was denied without asking.
  notDescribed('not_described'),

  /// The run ended while the card waited, so nobody could answer any more.
  runEnded('run_ended');

  const ToolApprovalNoticeReason(this.slug);

  /// Stable value stored in message metadata.
  final String slug;
}

/// A refusal the chat must show, because no person pressed Deny (#1188).
@immutable
class ToolApprovalNotice {
  const ToolApprovalNotice({
    required this.channelId,
    required this.tool,
    required this.reason,
  });

  final String channelId;
  final String tool;
  final ToolApprovalNoticeReason reason;

  Map<String, dynamic> toJson() =>
      <String, dynamic>{'tool': tool, 'reason': reason.slug};
}

/// Puts a harness tool approval in front of a person and answers the harness
/// with the decision (#1188).
///
/// - Interactive requests (every run this app starts today) queue with no
///   timeout until the user decides. [HarnessApprovalRequested.attended]
///   false would auto-deny after [unattendedTimeout]; nothing sets it yet.
/// - A request the app cannot describe (no tool name or category) is denied
///   without asking, so nothing is approved blind.
/// - Only `once` or `deny` is ever sent; a decision never covers a later call.
/// - Every decision writes an audit row: `authorizedBy: user` for the person,
///   `none` for a refusal made without asking. Never `auto_allowed`.
class ToolApprovalCoordinator implements HarnessApprovalSink {
  ToolApprovalCoordinator({
    required ApprovalGateService gate,
    required ApprovalResponder respond,
    AgentActionAuditService? Function()? audit,
    String? Function()? agentName,
    void Function(ToolApprovalNotice notice)? onNotice,
    this.unattendedTimeout = const Duration(minutes: 5),
  })  : _gate = gate,
        _respond = respond,
        _audit = audit,
        _agentName = agentName,
        _onNotice = onNotice;

  final ApprovalGateService _gate;
  final ApprovalResponder _respond;
  final AgentActionAuditService? Function()? _audit;
  final String? Function()? _agentName;
  final void Function(ToolApprovalNotice notice)? _onNotice;
  final Duration unattendedTimeout;

  final Map<String, Set<String>> _pendingByChannel = <String, Set<String>>{};
  final Set<String> _endedActionIds = <String>{};
  final Map<String, List<ToolApprovalRecord>> _records =
      <String, List<ToolApprovalRecord>>{};

  /// Takes the oldest recorded decision for [tool], so the tool's own audit
  /// row can say who authorized it. Null when no approval was recorded.
  ToolApprovalRecord? takeRecord(String tool) {
    final list = _records[tool];
    if (list == null || list.isEmpty) return null;
    final record = list.removeAt(0);
    if (list.isEmpty) _records.remove(tool);
    return record;
  }

  void _notify(String channelId, String tool, ToolApprovalNoticeReason r) {
    try {
      _onNotice?.call(
        ToolApprovalNotice(channelId: channelId, tool: tool, reason: r),
      );
    } catch (e) {
      debugPrint('[ToolApproval] notice skipped: $e');
    }
  }

  @override
  Future<void> onApprovalRequested(HarnessApprovalRequested request) async {
    final tool = request.toolName ?? 'terminal';
    final category = ToolApprovalCoordinator._categoryOf(request);
    final mode = request.attended ? 'interactive' : 'unattended';

    if (!request.describesAction || !request.canApproveOnce) {
      _notify(request.channelId, tool, ToolApprovalNoticeReason.notDescribed);
      await _refuse(request, tool, category, mode);
      return;
    }

    final action = CriticalAction(
      category: CriticalTools.categoryFor(category),
      title: tool,
      summary: request.preview.isEmpty ? request.command : request.preview,
      details: <String, dynamic>{
        'tool': tool,
        'run_id': request.runId,
        'request_id': request.requestId,
        'channel': request.channelId,
        'mode': mode,
      },
      requiresApproval: true,
      inline: true,
    );
    _pendingByChannel
        .putIfAbsent(request.channelId, () => <String>{})
        .add(action.id);

    final ApprovalDecision decision;
    try {
      decision = await _gate.requestApproval(
        action,
        // Interactive: wait for the person. Unattended: auto-deny.
        timeout: request.attended ? Duration.zero : unattendedTimeout,
      );
    } finally {
      _pendingByChannel[request.channelId]?.remove(action.id);
    }

    final approved = decision.verdict == ApprovalVerdict.approved;
    if (_endedActionIds.remove(action.id)) {
      // The run ended while the card waited; Hermes already failed it closed.
      _notify(request.channelId, tool, ToolApprovalNoticeReason.runEnded);
      await _record(
        request: request,
        tool: tool,
        category: category,
        mode: mode,
        authorization: AgentAuditAuthorization.denied,
        outcome: AgentAuditOutcome.blocked,
        authorizedBy: 'none',
        note: decision.note,
        delivered: false,
      );
      return;
    }

    if (!approved && decision.note == 'denied (timed out)') {
      _notify(request.channelId, tool, ToolApprovalNoticeReason.timedOut);
    }
    var delivered = false;
    try {
      delivered = await _respond(
        runId: request.runId,
        requestId: request.requestId,
        approve: approved,
      );
    } catch (_) {
      delivered = false;
    }
    final byUser = decision.note == null || decision.note == 'denied by user';
    _records.putIfAbsent(tool, () => <ToolApprovalRecord>[]).add(
          ToolApprovalRecord(
            tool: tool,
            approved: approved,
            delivered: delivered,
          ),
        );
    await _record(
      request: request,
      tool: tool,
      category: category,
      mode: mode,
      authorization: approved
          ? AgentAuditAuthorization.authorized
          : AgentAuditAuthorization.denied,
      outcome: !delivered
          ? AgentAuditOutcome.failure
          : approved
              ? AgentAuditOutcome.success
              : AgentAuditOutcome.blocked,
      authorizedBy: approved || byUser ? 'user' : 'none',
      note: decision.note,
      delivered: delivered,
    );
  }

  @override
  void onRunEnded(String channelId) {
    final ids = _pendingByChannel.remove(channelId);
    if (ids == null) return;
    for (final id in ids) {
      _endedActionIds.add(id);
      _gate.resolve(id, ApprovalVerdict.denied, note: 'denied (run ended)');
    }
  }

  static String? _categoryOf(HarnessApprovalRequested request) =>
      request.categorySlug ?? (request.toolName == null ? 'shell' : null);

  Future<void> _refuse(
    HarnessApprovalRequested request,
    String tool,
    String? category,
    String mode,
  ) async {
    var delivered = false;
    try {
      delivered = await _respond(
        runId: request.runId,
        requestId: request.requestId,
        approve: false,
      );
    } catch (_) {
      delivered = false;
    }
    await _record(
      request: request,
      tool: tool,
      category: category,
      mode: mode,
      authorization: AgentAuditAuthorization.denied,
      outcome:
          delivered ? AgentAuditOutcome.blocked : AgentAuditOutcome.failure,
      authorizedBy: 'none',
      note: 'denied without asking: the request did not say what it is for',
      delivered: delivered,
    );
  }

  Future<void> _record({
    required HarnessApprovalRequested request,
    required String tool,
    required String? category,
    required String mode,
    required String authorization,
    required String outcome,
    required String authorizedBy,
    required String? note,
    required bool delivered,
  }) async {
    try {
      final audit = _audit?.call();
      if (audit == null) return;
      await audit.record(
        action: 'tool.approval',
        dataTouched: 'tool:$tool',
        authorizationStatus: authorization,
        outcome: outcome,
        agentId: _agentName?.call(),
        authorizedBy: authorizedBy,
        details: <String, dynamic>{
          'tool': tool,
          if (category != null) 'category': category,
          'mode': mode,
          'run_id': request.runId,
          'request_id': request.requestId,
          'delivered': delivered,
          if (note != null) 'note': note,
        },
      );
    } catch (e) {
      debugPrint('[ToolApproval] audit skipped: $e');
    }
  }
}
