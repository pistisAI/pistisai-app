/// List, add, test and revoke IMAP mailboxes (#1124). Desktop only.
///
/// Nothing contacts a mail server until a person presses "Test connection" or
/// "Connect". Connect stays off until a test with the same values worked.
/// Each mailbox is its own account: read-only on connect, a drafts switch and
/// a disconnect button per mailbox. Disconnecting one deletes only that
/// mailbox's password and drafts. Adding stops at the account limit. There is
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

  List<ConnectorAccount> _accounts = const [];
  final Set<String> _draftsOn = {};
  bool _limitReached = false;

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

  Future<void> _load() async {
    final controller = widget.controller;
    if (controller == null) {
      setState(() => _loaded = true);
      return;
    }
    await _reload(controller);
    if (!mounted) return;
    setState(() => _loaded = true);
  }

  Future<void> _reload(ImapConnectorController controller) async {
    final accounts = await controller.accounts();
    final drafts = <String>{
      for (final a in accounts)
        if (await controller.draftsEnabled(a.id)) a.id,
    };
    final limit = await controller.limitReached();
    if (!mounted) return;
    setState(() {
      _accounts = accounts;
      _draftsOn
        ..clear()
        ..addAll(drafts);
      _limitReached = limit;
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
      _host.clear();
      _user.clear();
      await _reload(controller);
      if (!mounted) return;
      setState(() {
        _step = _Step.idle;
        _allowDrafts = false;
        _testedCredential = null;
        _message = l10n.imapConnectedOk;
        _messageIsError = false;
      });
      widget.onChanged?.call();
      return;
    }
    setState(() => _step = _Step.idle);
    if (result.outcome == ImapConnectOutcome.limitReached) {
      await _reload(controller);
    }
    if (!mounted) return;
    _show(
      result.outcome == ImapConnectOutcome.limitReached
          ? l10n.imapLimitReached(controller.accountLimit)
          : result.outcome == ImapConnectOutcome.alreadyConnected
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

  Future<void> _toggleDrafts(String id, bool value) async {
    final controller = widget.controller;
    if (controller == null) return;
    final done = await controller.setDraftsAllowed(value, id: id);
    await _reload(controller);
    if (!mounted) return;
    if (!done) _show(AppLocalizations.of(context).imapErrGeneric, error: true);
    widget.onChanged?.call();
  }

  Future<void> _revoke(String id) async {
    final controller = widget.controller;
    if (controller == null) return;
    await controller.revoke(id: id);
    await _reload(controller);
    if (!mounted) return;
    setState(() {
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
        for (final account in _accounts) ..._accountView(l10n, account),
        if (_limitReached)
          Text(
            l10n.imapLimitReached(widget.controller!.accountLimit),
            key: const Key('imap-limit'),
          )
        else ...[
          if (_accounts.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              l10n.imapAddAnother,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
          ],
          ..._form(l10n),
        ],
        if (_message != null) ...[
          const SizedBox(height: 12),
          Text(
            _message!,
            key: const Key('imap-message'),
            style: TextStyle(
              color:
                  _messageIsError ? Theme.of(context).colorScheme.error : null,
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _accountView(AppLocalizations l10n, ConnectorAccount account) {
    final id = account.id;
    final draftsOn = _draftsOn.contains(id);
    return [
      Container(
        key: Key('imap-account-$id'),
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.imapConnectedAs(account.alias),
              key: Key('imap-connected-as-$id'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              draftsOn ? l10n.imapAccessDrafts : l10n.imapAccessReadOnly,
              key: Key('imap-access-$id'),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              key: Key('imap-drafts-switch-$id'),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.imapDraftsToggle),
              subtitle: Text(l10n.imapDraftsExplain(Brand.current.productName)),
              value: draftsOn,
              onChanged: (value) => _toggleDrafts(id, value),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              key: Key('imap-revoke-$id'),
              onPressed: () => _revoke(id),
              child: Text(l10n.imapRevokeButton),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _form(AppLocalizations l10n) {
    final busy = _step != _Step.idle;
    final canConnect = !busy &&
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
        onChanged:
            busy ? null : (value) => setState(() => _allowDrafts = value),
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
