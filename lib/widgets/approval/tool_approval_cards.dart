import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/theme.dart';
import '../../l10n/app_localizations.dart';
import '../../services/approval_gate_service.dart';
import 'approval_request_panel.dart' show approvalCategoryLabel;

/// Approve or deny cards for agent tool calls that are paused until a person
/// decides (#1188). Shown in the chat next to the tool cards.
///
/// Reads [ApprovalGateService] and shows only requests marked
/// [CriticalAction.inline]. Renders nothing when the service is not provided.
class ToolApprovalCards extends StatelessWidget {
  const ToolApprovalCards({super.key});

  @override
  Widget build(BuildContext context) {
    final ApprovalGateService gate;
    try {
      gate = Provider.of<ApprovalGateService>(context);
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }
    final pending = gate.pendingRequests.where((a) => a.inline).toList();
    if (pending.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final action in pending)
          ToolApprovalCard(
            key: ValueKey<String>('tool-approval-${action.id}'),
            action: action,
            onApprove: () => gate.resolve(action.id, ApprovalVerdict.approved),
            onDeny: () => gate.resolve(
              action.id,
              ApprovalVerdict.denied,
              note: 'denied by user',
            ),
          ),
      ],
    );
  }
}

/// One paused tool call: what it is, and Deny / Approve once.
class ToolApprovalCard extends StatelessWidget {
  const ToolApprovalCard({
    required this.action,
    required this.onApprove,
    required this.onDeny,
    super.key,
  });

  final CriticalAction action;
  final VoidCallback onApprove;
  final VoidCallback onDeny;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    final tool = action.details['tool'];
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.warning.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.gpp_maybe_outlined, size: 16, color: colors.warning),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  approvalCategoryLabel(l10n, action.category),
                  style: theme.textTheme.labelLarge,
                ),
              ),
            ],
          ),
          if (tool is String && tool.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                l10n.approvalToolLine(tool),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            ),
          if (action.summary.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: SelectableText(
                action.summary,
                maxLines: 6,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              l10n.approvalPausedNotice,
              style: theme.textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                key: const ValueKey<String>('tool-approval-deny'),
                onPressed: onDeny,
                child: Text(l10n.approvalDeny),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const ValueKey<String>('tool-approval-approve'),
                onPressed: onApprove,
                child: Text(l10n.approvalApproveOnce),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
