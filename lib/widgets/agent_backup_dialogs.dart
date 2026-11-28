import 'package:flutter/material.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/services/agent_backup_service.dart';

/// Asks for a new passphrase (with confirmation), then runs [create] with it
/// while the dialog shows progress. Returns the encrypted backup content, or
/// null when the person cancelled. The passphrase lives only in the text
/// fields and in the [create] call; it is never stored or logged.
Future<String?> showAgentBackupCreateDialog(
  BuildContext context, {
  required Future<String> Function(String passphrase) create,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CreateDialog(create: create),
  );
}

/// Asks for the passphrase of an encrypted backup and opens it with [open].
/// A wrong passphrase keeps the dialog open with an error. Returns the opened
/// backup, or null when the person cancelled.
Future<AgentBackupOpened?> showAgentBackupUnlockDialog(
  BuildContext context, {
  required Future<AgentBackupOpened> Function(String passphrase) open,
}) {
  return showDialog<AgentBackupOpened>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UnlockDialog(open: open),
  );
}

class _CreateDialog extends StatefulWidget {
  const _CreateDialog({required this.create});
  final Future<String> Function(String passphrase) create;

  @override
  State<_CreateDialog> createState() => _CreateDialogState();
}

class _CreateDialogState extends State<_CreateDialog> {
  final _pass = TextEditingController();
  final _confirm = TextEditingController();
  bool _show = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pass.clear();
    _confirm.clear();
    _pass.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit(AppLocalizations l10n) async {
    final pass = _pass.text;
    if (pass.length < AgentBackupService.minPassphraseLength) {
      setState(() => _error = l10n.configAgentBackupPassphraseTooShort(
          AgentBackupService.minPassphraseLength));
      return;
    }
    if (pass != _confirm.text) {
      setState(() => _error = l10n.configAgentBackupPassphraseMismatch);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final content = await widget.create(pass);
      if (mounted) Navigator.pop(context, content);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(l10n.configAgentBackupPassphraseTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.configAgentBackupPassphraseIntro),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded,
                      color: scheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.configAgentBackupPassphraseWarning,
                      style: TextStyle(
                        color: scheme.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pass,
              obscureText: !_show,
              enabled: !_busy,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l10n.configAgentBackupPassphraseLabel,
                suffixIcon: IconButton(
                  tooltip: _show
                      ? l10n.configAgentBackupPassphraseHide
                      : l10n.configAgentBackupPassphraseShow,
                  icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _show = !_show),
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _confirm,
              obscureText: !_show,
              enabled: !_busy,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l10n.configAgentBackupPassphraseConfirmLabel,
              ),
              onSubmitted: (_) => _submit(l10n),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: scheme.error)),
            ],
            if (_busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
              const SizedBox(height: 4),
              Text(l10n.configAgentBackupWorking),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: _busy ? null : () => _submit(l10n),
          child: Text(l10n.configAgentBackupCreateAction),
        ),
      ],
    );
  }
}

class _UnlockDialog extends StatefulWidget {
  const _UnlockDialog({required this.open});
  final Future<AgentBackupOpened> Function(String passphrase) open;

  @override
  State<_UnlockDialog> createState() => _UnlockDialogState();
}

class _UnlockDialogState extends State<_UnlockDialog> {
  final _pass = TextEditingController();
  bool _show = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pass.clear();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit(AppLocalizations l10n) async {
    if (_pass.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final opened = await widget.open(_pass.text);
      if (mounted) Navigator.pop(context, opened);
    } on AgentBackupWrongPassphraseException {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = l10n.configAgentBackupWrongPassphrase;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(l10n.configAgentBackupRestorePassphraseTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.configAgentBackupRestorePassphraseHelp),
            const SizedBox(height: 12),
            TextField(
              controller: _pass,
              obscureText: !_show,
              enabled: !_busy,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l10n.configAgentBackupPassphraseLabel,
                suffixIcon: IconButton(
                  tooltip: _show
                      ? l10n.configAgentBackupPassphraseHide
                      : l10n.configAgentBackupPassphraseShow,
                  icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _show = !_show),
                ),
              ),
              onSubmitted: (_) => _submit(l10n),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: scheme.error)),
            ],
            if (_busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
              const SizedBox(height: 4),
              Text(l10n.configAgentBackupWorking),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: _busy ? null : () => _submit(l10n),
          child: Text(l10n.configAgentBackupUnlockAction),
        ),
      ],
    );
  }
}
