import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart'
    show getApplicationSupportDirectory;

import '../../l10n/app_localizations.dart';
import '../../services/agent_policy/agent_action_consent_service.dart';
import '../../services/agent_policy/agent_action_consent_store.dart';

/// Settings switches for the irreversible agent actions (#1541): send email,
/// payments, delete. All off by default. Turning one on needs a confirm that
/// names the consequence; turning it off is immediate. A failed save leaves
/// the switch as it was.
class AgentActionsTile extends StatefulWidget {
  const AgentActionsTile({super.key, this.service});

  /// Injected in tests.
  final AgentActionConsentService? service;

  @override
  State<AgentActionsTile> createState() => _AgentActionsTileState();
}

class _AgentActionsTileState extends State<AgentActionsTile> {
  late final AgentActionConsentService _service = widget.service ??
      AgentActionConsentService(
        store: FileAgentActionConsentStore(
          supportDir: () async => (await getApplicationSupportDirectory()).path,
        ),
      );
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _service.addListener(_onService);
    _service.load();
  }

  @override
  void dispose() {
    _service.removeListener(_onService);
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  void _onService() {
    if (mounted) setState(() {});
  }

  Future<void> _toggle({
    required bool want,
    required String title,
    required String body,
    required Future<bool> Function(bool) apply,
  }) async {
    if (_busy) return;
    if (want) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => _AgentActionConfirmDialog(title: title, body: body),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await apply(want);
    if (mounted) {
      setState(() {
        _busy = false;
        _failed = !ok;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final c = _service.current;
    Widget row(String key, String label, bool value, String title, String body,
        Future<bool> Function(bool) apply) {
      return SwitchListTile(
        key: Key(key),
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: value,
        onChanged: _busy
            ? null
            : (v) => _toggle(want: v, title: title, body: body, apply: apply),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.shield_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(l10n.agentActionsTitle,
                      style: textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(l10n.agentActionsNote),
            row(
              'agent_actions_email_switch',
              l10n.agentActionsEmailLabel,
              c.emailSend,
              l10n.agentActionsConfirmEmailTitle,
              l10n.agentActionsConfirmEmailBody,
              _service.setEmailSend,
            ),
            row(
              'agent_actions_payment_switch',
              l10n.agentActionsPaymentLabel,
              c.payment,
              l10n.agentActionsConfirmPaymentTitle,
              l10n.agentActionsConfirmPaymentBody,
              _service.setPayment,
            ),
            row(
              'agent_actions_delete_switch',
              l10n.agentActionsDeleteLabel,
              c.delete_,
              l10n.agentActionsConfirmDeleteTitle,
              l10n.agentActionsConfirmDeleteBody,
              _service.setDelete,
            ),
            if (_failed)
              Text(
                l10n.agentActionsFailed,
                key: const Key('agent_actions_failed'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    );
  }
}

class _AgentActionConfirmDialog extends StatelessWidget {
  const _AgentActionConfirmDialog({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          key: const Key('agent_actions_cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.agentActionsConfirmCancel),
        ),
        FilledButton(
          key: const Key('agent_actions_confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.agentActionsConfirmAction),
        ),
      ],
    );
  }
}
