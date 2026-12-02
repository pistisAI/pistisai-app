/// "Triage inbox now" for the connected IMAP mailboxes (#1281). Desktop only.
///
/// With several mailboxes connected, a person picks one, or all of them, and
/// the results are grouped by mailbox. A draft is stored under the mailbox its
/// message came from. Disconnecting a mailbox removes its results from the
/// screen.
///
/// Nothing is read until a person presses the button. The run only reads the
/// mailbox, shows each message's category here, and writes decisions (without
/// subject, sender or body) to the local audit journal. A person can write an
/// in-app draft reply for a message; nothing is sent and nothing is written
/// to the mailbox. Results and drafts live in memory and stay on this device.
library;

import 'package:flutter/material.dart';

import '../../brand/brand.dart';
import '../../connectors/connector_models.dart';
import '../../connectors/triage/email_triage_controller.dart';
import '../../connectors/triage/email_triage_models.dart';
import '../../connectors/triage/email_triage_service.dart';
import '../../l10n/app_localizations.dart';

class EmailTriageCard extends StatefulWidget {
  /// Null when there is no mailbox connector on this platform.
  final EmailTriageController? controller;

  /// The connected account, as the screen last read it. A change reloads
  /// whether triage can run.
  final Object? accountToken;

  const EmailTriageCard({super.key, this.controller, this.accountToken});

  @override
  State<EmailTriageCard> createState() => _EmailTriageCardState();
}

class _EmailTriageCardState extends State<EmailTriageCard> {
  /// Value of the mailbox picker meaning "every mailbox".
  static const String _all = '';

  TriageAvailability? _availability;
  List<ConnectorAccount> _accounts = const [];

  /// [_all], or the id of the one mailbox to triage.
  String _selected = _all;

  /// Account ids that currently allow drafts.
  Set<String> _draftsOn = const {};
  bool _running = false;

  /// Bumped on every refresh and run, so a slow answer from before a revoke
  /// cannot put results back on screen.
  int _generation = 0;

  List<TriagedMessage> _items = const [];
  String? _summary;
  bool _summaryIsError = false;

  /// Draft text by account id and message hash, for the "draft saved" line.
  final Map<String, String> _drafts = {};
  String? _draftMessage;
  bool _draftMessageIsError = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(EmailTriageCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountToken != widget.accountToken ||
        oldWidget.controller != widget.controller) {
      _refresh();
    }
  }

  String _draftKey(TriagedMessage item) =>
      '${item.accountId}|${item.decision.messageIdHash}';

  Future<void> _refresh() async {
    final controller = widget.controller;
    final generation = ++_generation;
    if (controller == null) {
      setState(() => _availability = TriageAvailability.desktopOnly);
      return;
    }
    final accounts = await controller.accounts();
    final selected = accounts.any((a) => a.id == _selected) ? _selected : _all;
    final availability = await controller.availability(
      selected == _all ? null : selected,
    );
    final drafts = <String>{};
    for (final account in accounts) {
      if (await controller.draftsEnabled(account.id)) drafts.add(account.id);
    }
    if (!mounted || generation != _generation) return;
    final ids = {for (final a in accounts) a.id};
    setState(() {
      _accounts = accounts;
      _selected = selected;
      _availability = availability;
      _draftsOn = drafts;
      // A disconnected mailbox leaves no results or drafts behind on screen.
      final kept = [
        for (final item in _items)
          if (ids.contains(item.accountId)) item,
      ];
      final pruned = kept.length != _items.length;
      _items = kept;
      _drafts.removeWhere((key, _) => !ids.contains(key.split('|').first));
      if (_items.isEmpty &&
          (pruned || availability != TriageAvailability.ready)) {
        if (!_summaryIsError) _summary = null;
        _draftMessage = null;
      }
    });
  }

  Future<void> _run() async {
    final controller = widget.controller;
    if (controller == null || _running) return;
    final l10n = AppLocalizations.of(context);
    final generation = ++_generation;
    setState(() {
      _running = true;
      _items = const [];
      _drafts.clear();
      _summary = null;
      _draftMessage = null;
    });
    final progress = <TriagedMessage>[];
    void onItem(TriagedMessage item) {
      progress.add(item);
      if (!mounted || generation != _generation) return;
      setState(() => _items = List.of(progress));
    }

    final results = <TriageRunResult>[];
    if (_selected == _all && _accounts.length > 1) {
      for (final run in await controller.runAll(onItem: onItem)) {
        results.add(run.result);
      }
    } else {
      results.add(
        await controller.run(
          accountId: _selected == _all ? null : _selected,
          onItem: onItem,
        ),
      );
    }
    if (!mounted) return;
    final items = [for (final r in results) ...r.items];
    final stopped = results.any(
      (r) => r.status == TriageRunStatus.stoppedRevoked,
    );
    final failed = results.where((r) => r.status == TriageRunStatus.failed);
    setState(() {
      _running = false;
      _items = items;
      if (stopped) {
        _summary = l10n.emailTriageStopped(items.length);
        _summaryIsError = true;
      } else if (failed.isNotEmpty) {
        _summary = failed.any((r) => r.errorCode == 'AUDIT_FAILED')
            ? l10n.emailTriageAuditFailed
            : l10n.emailTriageListFailed;
        _summaryIsError = true;
      } else {
        _summary = l10n.emailTriageDone(items.length);
        _summaryIsError = false;
      }
    });
    // Re-read the accounts: a revoke during the run changes what is offered.
    await _refresh();
  }

  Future<void> _draft(TriagedMessage item) async {
    final controller = widget.controller;
    if (controller == null) return;
    final body = await showDialog<String>(
      context: context,
      builder: (context) =>
          _DraftDialog(item: item, showMailbox: _accounts.length > 1),
    );
    if (body == null || !mounted) return;
    final l10n = AppLocalizations.of(context);
    final outcome = await controller.createDraft(item, body: body);
    if (!mounted) return;
    setState(() {
      switch (outcome) {
        case DraftOutcome.saved:
          _drafts[_draftKey(item)] = body;
          _draftMessage = l10n.emailTriageDraftSaved;
          _draftMessageIsError = false;
        case DraftOutcome.draftsOff:
          _draftsOn = {..._draftsOn}..remove(item.accountId);
          _draftMessage = l10n.emailTriageDraftsOff;
          _draftMessageIsError = true;
        case DraftOutcome.noReplyAddress:
          _draftMessage = l10n.emailTriageNoReplyAddress;
          _draftMessageIsError = true;
        case DraftOutcome.failed:
          _draftMessage = l10n.emailTriageDraftFailed;
          _draftMessageIsError = true;
      }
    });
  }

  String _reason(AppLocalizations l10n, TriageAvailability availability) {
    switch (availability) {
      case TriageAvailability.desktopOnly:
        return l10n.emailTriageReasonDesktopOnly;
      case TriageAvailability.notConnected:
        return l10n.emailTriageReasonNotConnected;
      case TriageAvailability.readNotGranted:
        return l10n.emailTriageReasonNoReadAccess;
      case TriageAvailability.ready:
        return '';
    }
  }

  String _categoryLabel(AppLocalizations l10n, TriageCategory category) {
    switch (category) {
      case TriageCategory.urgent:
        return l10n.emailTriageCategoryUrgent;
      case TriageCategory.routine:
        return l10n.emailTriageCategoryRoutine;
      case TriageCategory.spam:
        return l10n.emailTriageCategorySpam;
    }
  }

  String _sourceLabel(AppLocalizations l10n, TriageSource source) {
    switch (source) {
      case TriageSource.model:
        return l10n.emailTriageSourceModel;
      case TriageSource.rules:
        return l10n.emailTriageSourceRules;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final availability = _availability;
    final ready = availability == TriageAvailability.ready;
    return Column(
      key: const Key('email-triage-card'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.emailTriageTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Text(l10n.emailTriageIntro(Brand.current.productName)),
        if (_accounts.length > 1) ...[
          const SizedBox(height: 12),
          _picker(l10n),
        ],
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('email-triage-run'),
          onPressed: ready && !_running ? _run : null,
          child: Text(
            _running ? l10n.emailTriageRunning : l10n.emailTriageRunButton,
          ),
        ),
        if (availability != null && !ready) ...[
          const SizedBox(height: 8),
          Text(
            _reason(l10n, availability),
            key: const Key('email-triage-reason'),
            style: theme.textTheme.bodySmall,
          ),
        ],
        if (_summary != null) ...[
          const SizedBox(height: 12),
          Text(
            _summary!,
            key: const Key('email-triage-summary'),
            style: TextStyle(
              color: _summaryIsError ? theme.colorScheme.error : null,
            ),
          ),
        ],
        if (_items.isNotEmpty) ...[
          const SizedBox(height: 8),
          ..._groups(l10n, theme),
          const SizedBox(height: 8),
          Text(l10n.emailTriageLocalNote, style: theme.textTheme.bodySmall),
        ],
        if (ready &&
            _items.any((item) => !_draftsOn.contains(item.accountId))) ...[
          const SizedBox(height: 4),
          Text(
            l10n.emailTriageDraftsOff,
            key: const Key('email-triage-drafts-off'),
            style: theme.textTheme.bodySmall,
          ),
        ],
        if (_draftMessage != null) ...[
          const SizedBox(height: 8),
          Text(
            _draftMessage!,
            key: const Key('email-triage-draft-message'),
            style: TextStyle(
              color: _draftMessageIsError ? theme.colorScheme.error : null,
            ),
          ),
        ],
      ],
    );
  }

  String _aliasOf(AppLocalizations l10n, String alias) =>
      alias.trim().isEmpty ? l10n.connectorsAliasEmpty : alias.trim();

  Widget _picker(AppLocalizations l10n) {
    return DropdownButtonFormField<String>(
      key: const Key('email-triage-account'),
      initialValue: _selected,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: l10n.emailTriageAccountLabel,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      items: [
        DropdownMenuItem(value: _all, child: Text(l10n.emailTriageAccountAll)),
        for (final account in _accounts)
          DropdownMenuItem(
            value: account.id,
            child: Text(_aliasOf(l10n, account.alias)),
          ),
      ],
      onChanged: _running
          ? null
          : (value) {
              setState(() {
                _selected = value ?? _all;
                _items = const [];
                _drafts.clear();
                _summary = null;
                _draftMessage = null;
              });
              _refresh();
            },
    );
  }

  /// The results, under a mailbox heading when more than one mailbox is
  /// connected.
  List<Widget> _groups(AppLocalizations l10n, ThemeData theme) {
    if (_accounts.length < 2) {
      return [for (final item in _items) _row(l10n, theme, item)];
    }
    final order = <String>[];
    final byAccount = <String, List<TriagedMessage>>{};
    for (final item in _items) {
      if (!byAccount.containsKey(item.accountId)) order.add(item.accountId);
      byAccount.putIfAbsent(item.accountId, () => []).add(item);
    }
    return [
      for (final id in order) ...[
        Padding(
          key: Key('email-triage-group-$id'),
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _aliasOf(l10n, byAccount[id]!.first.accountAlias),
            style: theme.textTheme.titleSmall,
          ),
        ),
        for (final item in byAccount[id]!) _row(l10n, theme, item),
      ],
    ];
  }

  Widget _row(AppLocalizations l10n, ThemeData theme, TriagedMessage item) {
    final ref = item.decision.shortRef;
    final subject = item.subject.trim().isEmpty
        ? l10n.emailTriageNoSubject
        : item.subject.trim();
    final hasAddress = replyAddressOf(item.from) != null;
    final draft = _drafts[_draftKey(item)];
    final canDraft =
        _draftsOn.contains(item.accountId) && hasAddress && !_running;
    return Padding(
      key: Key('email-triage-item-$ref'),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Chip(
                key: Key('email-triage-category-$ref'),
                label: Text(_categoryLabel(l10n, item.decision.category)),
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  subject,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          Text(
            '${item.from.trim()}  ·  '
            '${l10n.emailTriageDecidedBy(_sourceLabel(l10n, item.decision.source))}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
          if (draft != null)
            Text(
              l10n.emailTriageDraftInApp,
              key: Key('email-triage-drafted-$ref'),
              style: theme.textTheme.bodySmall,
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: Key('email-triage-draft-$ref'),
                onPressed: canDraft ? () => _draft(item) : null,
                child: Text(l10n.emailTriageDraftButton),
              ),
            ),
          if (!hasAddress && draft == null)
            Text(
              l10n.emailTriageNoReplyAddress,
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

class _DraftDialog extends StatefulWidget {
  final TriagedMessage item;
  final bool showMailbox;

  const _DraftDialog({required this.item, required this.showMailbox});

  @override
  State<_DraftDialog> createState() => _DraftDialogState();
}

class _DraftDialogState extends State<_DraftDialog> {
  final TextEditingController _body = TextEditingController();

  @override
  void initState() {
    super.initState();
    _body.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final to = replyAddressOf(widget.item.from) ?? '';
    return AlertDialog(
      title: Text(l10n.emailTriageDraftTitle),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.showMailbox)
              Text(
                l10n.emailTriageDraftMailbox(
                  widget.item.accountAlias.trim().isEmpty
                      ? l10n.connectorsAliasEmpty
                      : widget.item.accountAlias.trim(),
                ),
              ),
            Text(l10n.emailTriageDraftTo(to)),
            Text(
              l10n.emailTriageDraftSubject(replySubjectOf(widget.item.subject)),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('email-triage-draft-body'),
              controller: _body,
              minLines: 4,
              maxLines: 10,
              decoration: InputDecoration(
                labelText: l10n.emailTriageDraftBodyLabel,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.emailTriageDraftNotSent(Brand.current.productName),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('email-triage-draft-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.emailTriageDraftCancel),
        ),
        FilledButton(
          key: const Key('email-triage-draft-save'),
          onPressed: _body.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(_body.text),
          child: Text(l10n.emailTriageDraftSave),
        ),
      ],
    );
  }
}
