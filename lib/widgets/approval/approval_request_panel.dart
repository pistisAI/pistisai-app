import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../services/approval_gate_service.dart';
import '../../services/desktop_control/desktop_control_models.dart';

/// Host that surfaces pending critical-action approvals as a modal dialog.
///
/// Mount from [MaterialApp.router]'s builder so prompts show on every route
/// (including `/settings/device-mesh` and `/admin-center`). On dispose, any
/// still-pending requests are denied so callers do not hang.
class ApprovalGateHost extends StatefulWidget {
  const ApprovalGateHost({required this.child, super.key});

  final Widget child;

  @override
  State<ApprovalGateHost> createState() => _ApprovalGateHostState();
}

class _ApprovalGateHostState extends State<ApprovalGateHost> {
  ApprovalGateService? _gate;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _gate = Provider.of<ApprovalGateService>(context, listen: false);
  }

  @override
  void dispose() {
    _gate?.cancelAllPending(note: 'denied (host disposed)');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ApprovalGateService>(
      builder: (context, gate, _) {
        // Requests shown inline in the chat do not also open this dialog.
        final pending = gate.pendingRequests
            .where((a) => !a.inline)
            .toList(growable: false);
        return Stack(
          children: [
            widget.child,
            if (pending.isNotEmpty)
              ModalBarrier(dismissible: false, color: Colors.black54),
            if (pending.isNotEmpty)
              Center(
                child: ApprovalRequestPanel(
                  action: pending.first,
                  onApprove: () =>
                      gate.resolve(pending.first.id, ApprovalVerdict.approved),
                  onDeny: () => gate.resolve(
                    pending.first.id,
                    ApprovalVerdict.denied,
                    note: 'denied by user',
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Localized name of a critical-action category.
String approvalCategoryLabel(
  AppLocalizations l10n,
  CriticalActionCategory category,
) {
  switch (category) {
    case CriticalActionCategory.dataExport:
      return l10n.approvalCategoryDataExport;
    case CriticalActionCategory.integrationCall:
      return l10n.approvalCategoryIntegrationCall;
    case CriticalActionCategory.custom:
      return l10n.approvalCategoryCustom;
    case CriticalActionCategory.shellCommand:
      return l10n.approvalCategoryShell;
    case CriticalActionCategory.fileWrite:
      return l10n.approvalCategoryFileWrite;
    case CriticalActionCategory.emailSend:
      return l10n.approvalCategoryEmailSend;
    case CriticalActionCategory.payment:
      return l10n.approvalCategoryPayment;
    case CriticalActionCategory.deletion:
      return l10n.approvalCategoryDeletion;
    case CriticalActionCategory.desktopInput:
      return l10n.approvalCategoryDesktopInput;
  }
}

/// Clear summary of a pending critical action with Approve / Deny controls.
class ApprovalRequestPanel extends StatelessWidget {
  const ApprovalRequestPanel({
    required this.action,
    required this.onApprove,
    required this.onDeny,
    super.key,
  });

  final CriticalAction action;
  final VoidCallback onApprove;
  final VoidCallback onDeny;

  String _categoryLabel(AppLocalizations l10n) =>
      approvalCategoryLabel(l10n, action.category);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final detailEntries = action.details.entries.toList();
    final desktop = action.category == CriticalActionCategory.desktopInput;

    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Scrolls on a short window so Approve and Deny stay in reach.
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.approvalTitle,
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.approvalSubtitle,
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 16),
                      if (desktop)
                        DesktopInputApprovalDetails(details: action.details)
                      else ...[
                        Text(action.title, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 4),
                        Text(
                          _categoryLabel(l10n),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.secondary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(action.summary, style: theme.textTheme.bodyLarge),
                        if (action.workflowId != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            l10n.approvalWorkflow(action.workflowId!),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                        if (detailEntries.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            l10n.approvalDetailsHeading,
                            style: theme.textTheme.labelLarge,
                          ),
                          const SizedBox(height: 4),
                          ...detailEntries.map(
                            (e) => Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text(
                                '${e.key}: ${e.value}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: onDeny, child: Text(l10n.approvalDeny)),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: onApprove,
                    child: Text(
                      desktop ? l10n.approvalApproveOnce : l10n.approvalApprove,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The card body for one desktop act: the application, the window, the kind
/// of act, the target element, the full text to type and any key chord.
/// The typed text is shown whole, never shortened.
class DesktopInputApprovalDetails extends StatelessWidget {
  const DesktopInputApprovalDetails({required this.details, super.key});

  final Map<String, dynamic> details;

  String _value(String key) => (details[key] as String?) ?? '';

  String _kindLabel(AppLocalizations l10n, String kind) {
    switch (kind) {
      case 'click':
        return l10n.desktopInputKindClick;
      case 'typeText':
        return l10n.desktopInputKindTypeText;
      case 'keyChord':
        return l10n.desktopInputKindKeyChord;
      case 'scroll':
        return l10n.desktopInputKindScroll;
      default:
        return kind;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    String shown(String key) {
      final v = _value(key);
      return v.trim().isEmpty ? l10n.desktopInputNotReported : v;
    }

    final role = _value(DesktopInputApprovalKeys.targetRole);
    final name = _value(DesktopInputApprovalKeys.targetName);
    final target = role.isNotEmpty && name.isNotEmpty
        ? l10n.desktopInputTargetValue(role, name)
        : (role.isNotEmpty ? role : shown(DesktopInputApprovalKeys.targetName));
    final text = details[DesktopInputApprovalKeys.text] as String?;
    final keys = details[DesktopInputApprovalKeys.keys] as String?;

    Widget row(String label, String value, {bool mono = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelMedium),
          SelectableText(
            value,
            style: mono
                ? theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace')
                : theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          l10n.desktopInputApprovalHeading(
            shown(DesktopInputApprovalKeys.requester),
          ),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        row(l10n.desktopInputApp, shown(DesktopInputApprovalKeys.app)),
        row(l10n.desktopInputWindow, shown(DesktopInputApprovalKeys.window)),
        row(
          l10n.desktopInputAction,
          _kindLabel(l10n, _value(DesktopInputApprovalKeys.actKind)),
        ),
        row(l10n.desktopInputTarget, target),
        if (keys != null) row(l10n.desktopInputKeys, keys, mono: true),
        if (text != null)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: SingleChildScrollView(
              child: row(l10n.desktopInputText, text, mono: true),
            ),
          ),
        Text(l10n.desktopInputOnceNotice, style: theme.textTheme.bodySmall),
      ],
    );
  }
}
