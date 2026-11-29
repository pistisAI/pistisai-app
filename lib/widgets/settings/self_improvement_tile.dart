import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/access_profiles/access_profile_wiring.dart';
import '../../services/self_improvement_consent_service.dart';

/// Settings switch for agent self-improvement (#1205).
///
/// The switch shows what the state file the Hermes plugin reads says, never a
/// remembered value. Turning it on shows the risks and needs explicit consent.
/// Any failure leaves it off.
class SelfImprovementTile extends StatefulWidget {
  const SelfImprovementTile({super.key, this.service});

  /// Injected in tests.
  final SelfImprovementConsentService? service;

  @override
  State<SelfImprovementTile> createState() => _SelfImprovementTileState();
}

class _SelfImprovementTileState extends State<SelfImprovementTile> {
  late final SelfImprovementConsentService _service =
      widget.service ?? buildSelfImprovementConsentService();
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

  Future<void> _toggle(bool want) async {
    if (_busy) return;
    if (want) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => const SelfImprovementConfirmDialog(),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await _service.setConsent(want);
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_fix_high),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.selfImprovementTitle,
                    style: textTheme.titleMedium,
                  ),
                ),
                Switch(
                  key: const Key('self_improvement_switch'),
                  value: _service.granted,
                  onChanged: (_service.available && !_busy) ? _toggle : null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(l10n.selfImprovementExplanation),
            if (!_service.available) ...[
              const SizedBox(height: 8),
              Text(
                l10n.selfImprovementUnavailable,
                key: const Key('self_improvement_unavailable'),
                style: textTheme.bodySmall,
              ),
            ],
            if (_failed) ...[
              const SizedBox(height: 8),
              Text(
                _service.auditFailed
                    ? l10n.selfImprovementAuditFailed
                    : l10n.selfImprovementFailed,
                key: const Key('self_improvement_failed'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shows exactly what turning self-improvement on allows. Pops true only on
/// an explicit confirm.
class SelfImprovementConfirmDialog extends StatelessWidget {
  const SelfImprovementConfirmDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.accessRiskSelfTitle),
      content: Text(l10n.accessRiskSelfBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.selfImprovementConfirmCancel),
        ),
        FilledButton(
          key: const Key('self_improvement_confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.selfImprovementConfirmAction),
        ),
      ],
    );
  }
}
