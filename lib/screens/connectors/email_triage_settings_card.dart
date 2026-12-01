/// Email triage settings shown on a connector's detail screen (#1281).
///
/// Triage does not run yet: nothing calls the mailbox from here. The card says so, and
/// only offers the one setting that is real today, the opt-in to post triage
/// results to a Slack incoming webhook. Both the switch and the webhook are
/// off until a person sets them, and every control reports what was saved.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../brand/brand.dart';
import '../../connectors/triage/email_triage_models.dart';
import '../../connectors/triage/slack_triage_notifier.dart';
import '../../l10n/app_localizations.dart';

class EmailTriageSettingsCard extends StatefulWidget {
  final SlackTriageSettingsStore? store;

  const EmailTriageSettingsCard({super.key, this.store});

  @override
  State<EmailTriageSettingsCard> createState() =>
      _EmailTriageSettingsCardState();
}

class _EmailTriageSettingsCardState extends State<EmailTriageSettingsCard> {
  late final SlackTriageSettingsStore _store =
      widget.store ?? SecureSlackTriageSettingsStore();
  final TextEditingController _controller = TextEditingController();

  bool _loaded = false;
  bool _enabled = false;
  bool _hasWebhook = false;

  /// Result of the last save or remove, shown under the field.
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final enabled = await _store.readEnabled();
    final webhook = parseSlackWebhookUrl(await _store.readWebhook());
    if (!mounted) return;
    setState(() {
      _hasWebhook = webhook != null;
      // On only when a valid webhook is also saved.
      _enabled = enabled && webhook != null;
      _loaded = true;
    });
  }

  Future<void> _toggle(bool value) async {
    final l10n = AppLocalizations.of(context);
    final saved = await _store.writeEnabled(value);
    if (!mounted) return;
    setState(() {
      if (saved) {
        _enabled = value;
        _message = null;
      } else {
        _message = l10n.emailTriageSaveFailed;
        _messageIsError = true;
      }
    });
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final uri = parseSlackWebhookUrl(_controller.text);
    if (uri == null) {
      setState(() {
        _message = l10n.emailTriageWebhookInvalid;
        _messageIsError = true;
      });
      return;
    }
    final saved = await _store.writeWebhook(uri.toString());
    if (!mounted) return;
    setState(() {
      if (saved) {
        _hasWebhook = true;
        _controller.clear();
        _message = l10n.emailTriageWebhookSaved;
        _messageIsError = false;
      } else {
        _message = l10n.emailTriageSaveFailed;
        _messageIsError = true;
      }
    });
  }

  Future<void> _remove() async {
    final l10n = AppLocalizations.of(context);
    final saved = await _store.writeWebhook(null);
    if (!mounted) return;
    setState(() {
      if (saved) {
        _hasWebhook = false;
        _enabled = false;
        _controller.clear();
        _message = l10n.emailTriageWebhookRemoved;
        _messageIsError = false;
      } else {
        _message = l10n.emailTriageSaveFailed;
        _messageIsError = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      key: const Key('email-triage-card'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.emailTriageTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Text(
          l10n.emailTriageUnavailable(Brand.current.productName),
          key: const Key('email-triage-unavailable'),
        ),
        // The web build cannot reach Slack (its content policy only allows
        // this origin), so the opt-in is not offered there.
        if (!kIsWeb) ..._slackControls(l10n, theme),
      ],
    );
  }

  List<Widget> _slackControls(AppLocalizations l10n, ThemeData theme) {
    const sample = TriageDecision(
      messageIdHash:
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
      category: TriageCategory.urgent,
      source: TriageSource.rules,
      accountAlias: '',
    );
    return [
      const SizedBox(height: 12),
      SwitchListTile(
        key: const Key('email-triage-slack-toggle'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.emailTriageSlackToggle),
        subtitle: Text(
          _hasWebhook
              ? l10n.emailTriageSlackOffHint
              : l10n.emailTriageSlackNeedsWebhook,
        ),
        value: _enabled,
        onChanged: _loaded && _hasWebhook ? _toggle : null,
      ),
      Text(l10n.emailTriageSlackExplain),
      const SizedBox(height: 12),
      TextField(
        key: const Key('email-triage-webhook-field'),
        controller: _controller,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: l10n.emailTriageWebhookLabel,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          FilledButton(
            key: const Key('email-triage-webhook-save'),
            onPressed: _loaded ? _save : null,
            child: Text(l10n.emailTriageWebhookSave),
          ),
          TextButton(
            key: const Key('email-triage-webhook-remove'),
            onPressed: _loaded && _hasWebhook ? _remove : null,
            child: Text(l10n.emailTriageWebhookRemove),
          ),
        ],
      ),
      if (_message != null) ...[
        const SizedBox(height: 8),
        Text(
          _message!,
          key: const Key('email-triage-message'),
          style: TextStyle(
            color: _messageIsError ? theme.colorScheme.error : null,
          ),
        ),
      ],
      const SizedBox(height: 12),
      Text(l10n.emailTriagePreviewTitle, style: theme.textTheme.labelLarge),
      const SizedBox(height: 4),
      Text(
        slackTriageText(sample, l10n),
        key: const Key('email-triage-preview'),
      ),
    ];
  }
}
