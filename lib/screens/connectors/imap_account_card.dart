/// Add, test and revoke the IMAP mailbox (#1124). Desktop only.
///
/// Nothing contacts a mail server until a person presses "Test connection" or
/// "Connect". Connect stays off until a test with the same values worked.
/// The new account is read-only; drafts are a separate switch, and there is
/// no send control because the connector cannot send.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../brand/brand.dart';
import '../../connectors/connector_models.dart';
import '../../connectors/imap/imap_connection_settings.dart';
import '../../connectors/imap/imap_connector_controller.dart';
import '../../connectors/imap/imap_mail_session.dart';
import '../../l10n/app_localizations.dart';

class ImapAccountCard extends StatefulWidget {
  /// Null when the connector is not available on this platform.
  final ImapConnectorController? controller;

  /// Called after a connect or a revoke so the catalog can refresh.
  final VoidCallback? onChanged;

  const ImapAccountCard({super.key, required this.controller, this.onChanged});

  @override
  State<ImapAccountCard> createState() => _ImapAccountCardState();
}

enum _Step { idle, testing, connecting }

class _ImapAccountCardState extends State<ImapAccountCard> {
  final TextEditingController _host = TextEditingController();
  final TextEditingController _port = TextEditingController(text: '993');
  final TextEditingController _user = TextEditingController();
  final TextEditingController _password = TextEditingController();

  ImapSecurity _security = ImapSecurity.tls;
  bool _allowDrafts = false;
  bool _loaded = false;
  _Step _step = _Step.idle;

  ConnectorAccount? _account;
  bool _draftsOn = false;

  /// Credential string of the last successful test. Connect needs it to match
  /// what is typed now, so editing a field turns Connect off again.
  String? _testedCredential;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_host, _port, _user, _password]) {
      c.addListener(_fieldChanged);
    }
    _load();
  }

  @override
  void dispose() {
    for (final c in [_host, _port, _user, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fieldChanged() {
    if (_testedCredential != null &&
        _testedCredential != _current().toCredential()) {
      setState(() => _testedCredential = null);
    } else {
      setState(() {});
    }
  }

  ImapConnectionSettings _current() => ImapConnectionSettings(
    host: _host.text,
    port: int.tryParse(_port.text.trim()) ?? 0,
    username: _user.text,
    password: _password.text,
    security: _security,
  );

  bool get _connected => _account?.status == ConnectionStatus.active;

  Future<void> _load() async {
    final controller = widget.controller;
    if (controller == null) {
      setState(() => _loaded = true);
      return;
    }
    final account = await controller.account();
    final drafts = await controller.draftsEnabled();
    if (!mounted) return;
    setState(() {
      _account = account;
      _draftsOn = drafts;
      _loaded = true;
    });
  }

  void _show(String text, {bool error = false}) {
    setState(() {
      _message = text;
      _messageIsError = error;
    });
  }

  String _failureText(AppLocalizations l10n, ImapFailure? failure) {
    switch (failure) {
      case ImapFailure.unreachable:
        return l10n.imapErrUnreachable;
      case ImapFailure.timeout:
        return l10n.imapErrTimeout;
      case ImapFailure.tlsFailed:
        return l10n.imapErrTls;
      case ImapFailure.authFailed:
        return l10n.imapErrAuth;
      case ImapFailure.invalidSettings:
        return l10n.imapErrInvalid;
      case ImapFailure.notFound:
      case ImapFailure.tooLarge:
      case ImapFailure.protocol:
      case null:
        return l10n.imapErrGeneric;
    }
  }

  Future<void> _test() async {
    final controller = widget.controller;
    if (controller == null || _step != _Step.idle) return;
    final l10n = AppLocalizations.of(context);
    final settings = _current();
    if (!settings.isValid) {
      _show(l10n.imapErrInvalid, error: true);
      return;
    }
    setState(() {
      _step = _Step.testing;
      _message = l10n.imapTesting;
      _messageIsError = false;
    });
    final result = await controller.test(settings);
    if (!mounted) return;
    setState(() {
      _step = _Step.idle;
      if (result.ok) {
        _testedCredential = settings.toCredential();
        _message = l10n.imapTestOk;
        _messageIsError = false;
      } else {
        _testedCredential = null;
        _message = _failureText(l10n, result.failure);
        _messageIsError = true;
      }
    });
  }

  Future<void> _connect() async {
    final controller = widget.controller;
    if (controller == null || _step != _Step.idle) return;
    final l10n = AppLocalizations.of(context);
    final settings = _current();
    if (_testedCredential != settings.toCredential()) {
      _show(l10n.imapNeedsTest, error: true);
      return;
    }
    setState(() => _step = _Step.connecting);
    final result = await controller.connect(
      settings,
      allowDrafts: _allowDrafts,
    );
    if (!mounted) return;
    if (result.outcome == ImapConnectOutcome.connected) {
      _password.clear();
      final account = await controller.account();
      final drafts = await controller.draftsEnabled();
      if (!mounted) return;
      setState(() {
        _step = _Step.idle;
        _account = account;
        _draftsOn = drafts;
        _testedCredential = null;
        _message = l10n.imapConnectedOk;
        _messageIsError = false;
      });
      widget.onChanged?.call();
      return;
    }
    setState(() => _step = _Step.idle);
    _show(
      result.outcome == ImapConnectOutcome.alreadyConnected
          ? l10n.imapAlreadyConnected
          : _failureText(
              l10n,
              result.outcome == ImapConnectOutcome.invalidSettings
                  ? ImapFailure.invalidSettings
                  : result.failure,
            ),
      error: true,
    );
  }

  Future<void> _toggleDrafts(bool value) async {
    final controller = widget.controller;
    if (controller == null) return;
    final done = await controller.setDraftsAllowed(value);
    final drafts = await controller.draftsEnabled();
    if (!mounted) return;
    setState(() => _draftsOn = drafts);
    if (!done) _show(AppLocalizations.of(context).imapErrGeneric, error: true);
    widget.onChanged?.call();
  }

  Future<void> _revoke() async {
    final controller = widget.controller;
    if (controller == null) return;
    await controller.revoke();
    final account = await controller.account();
    if (!mounted) return;
    setState(() {
      _account = account;
      _draftsOn = false;
      _testedCredential = null;
      _message = AppLocalizations.of(context).imapRevoked;
      _messageIsError = false;
    });
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (kIsWeb || widget.controller == null) {
      return Text(l10n.imapDesktopOnly, key: const Key('imap-desktop-only'));
    }
    if (!_loaded) return const SizedBox.shrink();
    return Column(
      key: const Key('imap-card'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_connected) ..._connectedView(l10n) else ..._form(l10n),
        if (_message != null) ...[
          const SizedBox(height: 12),
          Text(
            _message!,
            key: const Key('imap-message'),
            style: TextStyle(
              color: _messageIsError
                  ? Theme.of(context).colorScheme.error
                  : null,
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _connectedView(AppLocalizations l10n) {
    return [
      Text(
        l10n.imapConnectedAs(_account?.alias ?? ''),
        key: const Key('imap-connected-as'),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      const SizedBox(height: 4),
      Text(
        _draftsOn ? l10n.imapAccessDrafts : l10n.imapAccessReadOnly,
        key: const Key('imap-access'),
      ),
      const SizedBox(height: 12),
      SwitchListTile(
        key: const Key('imap-drafts-switch'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.imapDraftsToggle),
        subtitle: Text(l10n.imapDraftsExplain(Brand.current.productName)),
        value: _draftsOn,
        onChanged: _toggleDrafts,
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        key: const Key('imap-revoke'),
        onPressed: _revoke,
        child: Text(l10n.imapRevokeButton),
      ),
    ];
  }

  List<Widget> _form(AppLocalizations l10n) {
    final busy = _step != _Step.idle;
    final canConnect =
        !busy &&
        _testedCredential != null &&
        _testedCredential == _current().toCredential();
    return [
      Text(l10n.imapIntro(Brand.current.productName)),
      const SizedBox(height: 16),
      TextField(
        key: const Key('imap-host'),
        controller: _host,
        enabled: !busy,
        keyboardType: TextInputType.url,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: l10n.imapHostLabel,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          SizedBox(
            width: 120,
            child: TextField(
              key: const Key('imap-port'),
              controller: _port,
              enabled: !busy,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: l10n.imapPortLabel,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonFormField<ImapSecurity>(
              key: const Key('imap-security'),
              initialValue: _security,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l10n.imapSecurityLabel,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(
                  value: ImapSecurity.tls,
                  child: Text(l10n.imapSecurityTls),
                ),
                DropdownMenuItem(
                  value: ImapSecurity.startTls,
                  child: Text(l10n.imapSecurityStartTls),
                ),
              ],
              onChanged: busy
                  ? null
                  : (value) {
                      if (value == null) return;
                      setState(() {
                        _security = value;
                        _port.text = value == ImapSecurity.tls ? '993' : '143';
                        _testedCredential = null;
                      });
                    },
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('imap-username'),
        controller: _user,
        enabled: !busy,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: l10n.imapUsernameLabel,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const Key('imap-password'),
        controller: _password,
        enabled: !busy,
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: l10n.imapPasswordLabel,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
      const SizedBox(height: 12),
      SwitchListTile(
        key: const Key('imap-allow-drafts'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.imapDraftsToggle),
        subtitle: Text(l10n.imapDraftsExplain(Brand.current.productName)),
        value: _allowDrafts,
        onChanged: busy
            ? null
            : (value) => setState(() => _allowDrafts = value),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          OutlinedButton(
            key: const Key('imap-test'),
            onPressed: busy ? null : _test,
            child: Text(l10n.imapTestButton),
          ),
          FilledButton(
            key: const Key('imap-connect'),
            onPressed: canConnect ? _connect : null,
            child: Text(l10n.imapConnectButton),
          ),
        ],
      ),
      if (_testedCredential == null) ...[
        const SizedBox(height: 8),
        Text(l10n.imapNeedsTest, style: Theme.of(context).textTheme.bodySmall),
      ],
    ];
  }
}
