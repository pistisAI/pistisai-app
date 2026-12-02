import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../di/locator.dart' as di;
import '../../l10n/app_localizations.dart';
import '../../models/machine_info.dart';
import '../../services/machine_info_service.dart';

/// "This machine" in the IT section (#1122): a label the user chose, the hub
/// role and the health of the local router. It never shows an address (no IP,
/// MAC, host name or port), and the label field refuses one.
class MachineInfoCard extends StatefulWidget {
  const MachineInfoCard({super.key});

  @override
  State<MachineInfoCard> createState() => _MachineInfoCardState();
}

class _MachineInfoCardState extends State<MachineInfoCard> {
  MachineInfo? _info;

  MachineInfoService get _service =>
      di.serviceLocator.get<MachineInfoService>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final info = await _service.load();
    if (!mounted) return;
    setState(() => _info = info);
  }

  Future<void> _editLabel(AppLocalizations l10n, String? current) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _LabelDialog(service: _service, initial: current ?? ''),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final info = _info;
    return Card(
      child: Padding(
        padding: EdgeInsets.all(AppTheme.spacingL),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.adminMachineTitle,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: AppTheme.spacingS),
            if (info == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              _row(
                context,
                l10n.adminMachineLabel,
                info.label ?? l10n.adminMachineLabelNotSet,
                key: const Key('machine-label'),
                trailing: IconButton(
                  key: const Key('machine-label-edit'),
                  tooltip: l10n.adminMachineEditLabel,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _editLabel(l10n, info.label),
                ),
              ),
              _row(
                context,
                l10n.adminMachineRole,
                info.role == MachineRole.hub
                    ? l10n.adminMachineRoleHub
                    : l10n.adminMachineNotAvailable,
                key: const Key('machine-role'),
              ),
              _row(context, l10n.adminMachineHealth, switch (info.health) {
                MachineHealth.running => l10n.adminMachineHealthRunning,
                MachineHealth.stopped => l10n.adminMachineHealthStopped,
                MachineHealth.unknown => l10n.adminMachineNotAvailable,
              }, key: const Key('machine-health')),
              Padding(
                padding: EdgeInsets.only(top: AppTheme.spacingS),
                child: Text(
                  l10n.adminMachineNote,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    required Key key,
    Widget? trailing,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: AppTheme.spacingXS),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(flex: 2, child: Text(label)),
          Expanded(
            flex: 3,
            child: Text(
              value,
              key: key,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _LabelDialog extends StatefulWidget {
  const _LabelDialog({required this.service, required this.initial});

  final MachineInfoService service;
  final String initial;

  @override
  State<_LabelDialog> createState() => _LabelDialogState();
}

class _LabelDialogState extends State<_LabelDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );
  MachineLabelError? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final error = await widget.service.setLabel(_controller.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final errorText = switch (_error) {
      MachineLabelError.empty => l10n.adminMachineErrorEmpty,
      MachineLabelError.tooLong => l10n.adminMachineErrorTooLong,
      MachineLabelError.looksLikeAddress => l10n.adminMachineErrorAddress,
      null => null,
    };
    return AlertDialog(
      title: Text(l10n.adminMachineEditLabel),
      content: TextField(
        key: const Key('machine-label-field'),
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(
          hintText: l10n.adminMachineLabelHint,
          errorText: errorText,
        ),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.adminMachineCancel),
        ),
        TextButton(
          key: const Key('machine-label-save'),
          onPressed: _save,
          child: Text(l10n.adminMachineSave),
        ),
      ],
    );
  }
}
