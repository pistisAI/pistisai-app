import 'dart:convert';

import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../di/locator.dart' as di;
import '../../l10n/app_localizations.dart';
import '../../services/bookkeeping/bookkeeping_csv_exporter.dart';
import '../../services/bookkeeping/bookkeeping_entry.dart';
import '../../services/bookkeeping/bookkeeping_service.dart';
import '../../services/bookkeeping/chart_of_accounts.dart';
import '../../services/bookkeeping/local_category_model.dart';
import '../../services/bookkeeping/receipt_parser.dart';
import '../../services/documents/pdf_text_extractor.dart';
import '../../services/vision/ocr_engine_service.dart';
import '../../utils/file_download_helper.dart';

/// Local bookkeeping: import receipts and a bank CSV, review and confirm each
/// draft, then export the confirmed ones as CSV. Nothing leaves the device.
/// File extensions offered by the receipt picker. PDF is left out on web,
/// where PDF text cannot be read, so the control does not promise it.
@visibleForTesting
List<String> receiptPickerExtensions({bool web = kIsWeb}) => <String>[
      ...receiptImageExtensions,
      if (!web) 'pdf',
    ];

class BookkeepingScreen extends StatefulWidget {
  const BookkeepingScreen({super.key, this.service, this.pickFiles});

  /// Injected in tests; the app builds a device-local service.
  final BookkeepingService? service;

  /// Injected in tests; defaults to the file_selector open dialog. Returns
  /// display name to local path (web has no usable path, so receipts there
  /// are reported as unavailable by the OCR check).
  final Future<List<file_selector.XFile>> Function(
    List<file_selector.XTypeGroup> groups,
    bool multiple,
  )? pickFiles;

  @override
  State<BookkeepingScreen> createState() => _BookkeepingScreenState();
}

class _BookkeepingScreenState extends State<BookkeepingScreen> {
  BookkeepingService? _service;
  bool _busy = false;

  BookkeepingService _build(bool french) {
    ReceiptTextReader? reader;
    try {
      reader = OcrEngineReceiptReader(di.serviceLocator<OcrEngineService>());
    } catch (_) {
      reader = null; // OCR service not registered: images report unavailable.
    }
    return BookkeepingService(
      storage: PreferencesBookkeepingStorage(),
      reader: kIsWeb ? null : reader,
      // Loopback-only; the web build has no local model path.
      categoryModel: kIsWeb ? null : LoopbackCategoryModel(),
      // Local, in-memory PDF text; unsupported (and not offered) on web.
      pdfExtractor: PdfTextExtractor.create(),
      french: french,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_service == null) {
      final BookkeepingService s = widget.service ??
          _build(Localizations.localeOf(context).languageCode == 'fr');
      _service = s;
      s.addListener(_onChange);
      if (!s.loaded) s.load();
    }
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _service?.removeListener(_onChange);
    if (widget.service == null) _service?.dispose();
    super.dispose();
  }

  Future<List<file_selector.XFile>> _pick(
    List<file_selector.XTypeGroup> groups,
    bool multiple,
  ) {
    final custom = widget.pickFiles;
    if (custom != null) return custom(groups, multiple);
    return multiple
        ? file_selector.openFiles(acceptedTypeGroups: groups)
        : file_selector
            .openFile(acceptedTypeGroups: groups)
            .then((f) => f == null ? <file_selector.XFile>[] : [f]);
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  String _skipText(AppLocalizations l10n, ImportSkip s) {
    switch (s.reason) {
      case ImportSkipReason.pdfNotSupported:
        return l10n.bookkeepingSkippedPdf(s.name);
      case ImportSkipReason.pdfNoTextLayer:
        return l10n.bookkeepingSkippedPdfNoText(s.name);
      case ImportSkipReason.pdfUnreadable:
        return l10n.bookkeepingSkippedPdfUnreadable(s.name);
      case ImportSkipReason.pdfTooManyPages:
        return l10n.bookkeepingSkippedPdfTooLong(s.name);
      case ImportSkipReason.ocrUnavailable:
        return l10n.bookkeepingSkippedOcr(s.name);
      case ImportSkipReason.noText:
        return l10n.bookkeepingSkippedNoText(s.name);
      case ImportSkipReason.unsupportedFile:
        return l10n.bookkeepingSkippedUnsupported(s.name);
      case ImportSkipReason.unrecognisedCsv:
        return l10n.bookkeepingSkippedCsv(s.name);
    }
  }

  void _report(AppLocalizations l10n, ImportReport r) {
    final List<String> lines = <String>[
      if (r.added > 0) l10n.bookkeepingImported(r.added),
      for (final ImportSkip s in r.skipped) _skipText(l10n, s),
      if (r.skippedCredits > 0 || r.skippedUnreadableRows > 0)
        l10n.bookkeepingCsvSkipped(r.skippedCredits, r.skippedUnreadableRows),
    ];
    if (lines.isNotEmpty) _snack(lines.join('\n'));
  }

  Future<void> _importReceipts() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      final files = await _pick(<file_selector.XTypeGroup>[
        file_selector.XTypeGroup(
          label: 'Receipts',
          extensions: receiptPickerExtensions(),
        ),
      ], true);
      if (files.isEmpty) return;
      final byPath = <String, file_selector.XFile>{
        for (final f in files) f.path: f,
      };
      final report = await _service!.importReceipts(
        <String, String>{for (final f in files) f.name: f.path},
        readBytes: (path) => byPath[path]!.readAsBytes(),
      );
      if (mounted) _report(l10n, report);
    } catch (e) {
      if (mounted) _snack(l10n.bookkeepingImportFailed('$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importCsv() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      final files = await _pick(<file_selector.XTypeGroup>[
        const file_selector.XTypeGroup(
          label: 'CSV',
          extensions: <String>['csv'],
        ),
      ], false);
      if (files.isEmpty) return;
      final text = await files.first.readAsString();
      final report = await _service!.importBankCsv(files.first.name, text);
      if (mounted) _report(l10n, report);
    } catch (e) {
      if (mounted) _snack(l10n.bookkeepingImportFailed('$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final BookkeepingService s = _service!;
    final int count = s.confirmedCount;
    if (count == 0) {
      _snack(l10n.bookkeepingExportNone);
      return;
    }
    final bool fr = Localizations.localeOf(context).languageCode == 'fr';
    try {
      final String csv = s.exportConfirmedCsv(
        locale: fr ? BookkeepingCsvLocale.fr : BookkeepingCsvLocale.en,
      );
      const String filename = 'bookkeeping-confirmed.csv';
      final bytes = utf8.encode(csv);
      if (kIsWeb) {
        downloadFile(bytes, filename, 'text/csv');
      } else {
        final loc = await file_selector.getSaveLocation(
          acceptedTypeGroups: <file_selector.XTypeGroup>[
            const file_selector.XTypeGroup(
                label: 'CSV', extensions: <String>['csv']),
          ],
          suggestedName: filename,
        );
        if (loc == null) return;
        await file_selector.XFile.fromData(bytes,
                mimeType: 'text/csv', name: filename)
            .saveTo(loc.path);
      }
      if (mounted) _snack(l10n.bookkeepingExported(count, filename));
    } catch (e) {
      if (mounted) _snack(l10n.bookkeepingExportFailed('$e'));
    }
  }

  String _money(int cents) => BookkeepingCsvExporter.formatCents(cents);

  Future<void> _confirm(BookkeepingEntry e) async {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final bool ok = await _service!.confirm(e.id);
    if (!ok && mounted) _snack(l10n.bookkeepingNeedsCategory);
  }

  Future<void> _edit(BookkeepingEntry e) async {
    final BookkeepingEntry? edited = await showDialog<BookkeepingEntry>(
      context: context,
      builder: (_) => _EntryDialog(entry: e, accounts: _service!.accounts),
    );
    if (edited != null) await _service!.updateEntry(edited);
  }

  Future<void> _chart() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ChartDialog(service: _service!),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final BookkeepingService s = _service!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.bookkeepingTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(l10n.bookkeepingLocalNote),
          const SizedBox(height: 8),
          Text(l10n.bookkeepingOcrNote,
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton.icon(
                key: const Key('bookkeeping-import-receipts'),
                onPressed: _busy ? null : _importReceipts,
                icon: const Icon(Icons.receipt_long_outlined),
                label: Text(l10n.bookkeepingImportReceipts),
              ),
              FilledButton.icon(
                key: const Key('bookkeeping-import-csv'),
                onPressed: _busy ? null : _importCsv,
                icon: const Icon(Icons.table_chart_outlined),
                label: Text(l10n.bookkeepingImportBankCsv),
              ),
              OutlinedButton.icon(
                key: const Key('bookkeeping-chart'),
                onPressed: s.loaded ? _chart : null,
                icon: const Icon(Icons.account_tree_outlined),
                label: Text(l10n.bookkeepingChartOfAccounts),
              ),
              OutlinedButton.icon(
                key: const Key('bookkeeping-export'),
                onPressed: s.confirmedCount == 0 ? null : _export,
                icon: const Icon(Icons.download_outlined),
                label: Text(l10n.bookkeepingExportConfirmed(s.confirmedCount)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (s.entries.isEmpty)
            Text(l10n.bookkeepingEmpty)
          else
            for (final BookkeepingEntry e in s.entries) _entryCard(l10n, s, e),
        ],
      ),
    );
  }

  String _suggestedLabel(AppLocalizations l10n, CategorySource? source) {
    switch (source) {
      case CategorySource.localModel:
        return l10n.bookkeepingSuggestedByModel;
      case CategorySource.rules:
        return l10n.bookkeepingSuggestedByRules;
      case null:
        return l10n.bookkeepingSuggested;
    }
  }

  Widget _entryCard(
      AppLocalizations l10n, BookkeepingService s, BookkeepingEntry e) {
    String category = l10n.bookkeepingUncategorised;
    for (final BookkeepingAccount a in s.accounts) {
      if (a.code == e.accountCode) category = '${a.code} ${a.name}';
    }
    return Card(
      key: Key('bookkeeping-entry-${e.id}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(e.payee.isEmpty ? '—' : e.payee,
                style: Theme.of(context).textTheme.titleMedium),
            Text('${BookkeepingCsvExporter.formatDate(e.date)}  ·  '
                '${_money(e.totalCents)} ${e.currency}  '
                '(GST ${_money(e.gstCents)}, QST ${_money(e.qstCents)})'),
            Text(category +
                (e.categorySuggested
                    ? '  (${_suggestedLabel(l10n, e.categorySource)})'
                    : '')),
            Text(e.sourceReference,
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Chip(
                  label: Text(e.confirmed
                      ? l10n.bookkeepingConfirmed
                      : l10n.bookkeepingNeedsReview),
                ),
                TextButton(
                  onPressed: () => _edit(e),
                  child: Text(l10n.bookkeepingEdit),
                ),
                if (e.confirmed)
                  TextButton(
                    onPressed: () => s.unconfirm(e.id),
                    child: Text(l10n.bookkeepingReopen),
                  )
                else
                  FilledButton(
                    key: Key('bookkeeping-confirm-${e.id}'),
                    onPressed: () => _confirm(e),
                    child: Text(l10n.bookkeepingConfirm),
                  ),
                TextButton(
                  onPressed: () => s.deleteEntry(e.id),
                  child: Text(l10n.bookkeepingDelete),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryDialog extends StatefulWidget {
  const _EntryDialog({required this.entry, required this.accounts});
  final BookkeepingEntry entry;
  final List<BookkeepingAccount> accounts;

  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  late final TextEditingController _vendor =
      TextEditingController(text: widget.entry.payee);
  late final TextEditingController _date = TextEditingController(
      text: BookkeepingCsvExporter.formatDate(widget.entry.date));
  late final TextEditingController _total = TextEditingController(
      text: BookkeepingCsvExporter.formatCents(widget.entry.totalCents));
  late final TextEditingController _gst = TextEditingController(
      text: BookkeepingCsvExporter.formatCents(widget.entry.gstCents));
  late final TextEditingController _qst = TextEditingController(
      text: BookkeepingCsvExporter.formatCents(widget.entry.qstCents));
  late String? _code = widget.entry.accountCode;
  bool _invalid = false;

  @override
  void dispose() {
    for (final c in <TextEditingController>[
      _vendor,
      _date,
      _total,
      _gst,
      _qst
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final DateTime? d = parseDate(_date.text);
    final int? total = parseAmountToCents(_total.text);
    final int? gst = parseAmountToCents(_gst.text);
    final int? qst = parseAmountToCents(_qst.text);
    if (d == null || total == null || gst == null || qst == null) {
      setState(() => _invalid = true);
      return;
    }
    final bool changedCode = _code != widget.entry.accountCode;
    Navigator.of(context).pop(widget.entry.copyWith(
      date: d,
      payee: _vendor.text.trim(),
      totalCents: total,
      gstCents: gst,
      qstCents: qst,
      accountCode: _code,
      clearAccount: _code == null,
      // A category picked here is the person's own choice, not a suggestion.
      categorySuggested: changedCode ? false : widget.entry.categorySuggested,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.bookkeepingEdit),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              key: const Key('bookkeeping-field-vendor'),
              controller: _vendor,
              decoration:
                  InputDecoration(labelText: l10n.bookkeepingFieldVendor),
            ),
            TextField(
              key: const Key('bookkeeping-field-date'),
              controller: _date,
              decoration: InputDecoration(labelText: l10n.bookkeepingFieldDate),
            ),
            TextField(
              key: const Key('bookkeeping-field-total'),
              controller: _total,
              decoration:
                  InputDecoration(labelText: l10n.bookkeepingFieldTotal),
            ),
            TextField(
              key: const Key('bookkeeping-field-gst'),
              controller: _gst,
              decoration: InputDecoration(labelText: l10n.bookkeepingFieldGst),
            ),
            TextField(
              key: const Key('bookkeeping-field-qst'),
              controller: _qst,
              decoration: InputDecoration(labelText: l10n.bookkeepingFieldQst),
            ),
            DropdownButtonFormField<String?>(
              key: const Key('bookkeeping-field-category'),
              initialValue:
                  widget.accounts.any((a) => a.code == _code) ? _code : null,
              isExpanded: true,
              decoration:
                  InputDecoration(labelText: l10n.bookkeepingFieldCategory),
              items: <DropdownMenuItem<String?>>[
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(l10n.bookkeepingUncategorised),
                ),
                for (final BookkeepingAccount a in widget.accounts)
                  DropdownMenuItem<String?>(
                    value: a.code,
                    child: Text('${a.code} ${a.name}'),
                  ),
              ],
              onChanged: (String? v) => setState(() => _code = v),
            ),
            if (_invalid)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(l10n.bookkeepingInvalidValue,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.bookkeepingCancel),
        ),
        FilledButton(
          key: const Key('bookkeeping-save'),
          onPressed: _save,
          child: Text(l10n.bookkeepingSave),
        ),
      ],
    );
  }
}

class _ChartDialog extends StatefulWidget {
  const _ChartDialog({required this.service});
  final BookkeepingService service;

  @override
  State<_ChartDialog> createState() => _ChartDialogState();
}

class _ChartDialogState extends State<_ChartDialog> {
  @override
  void initState() {
    super.initState();
    widget.service.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.service.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _editAccount(BookkeepingAccount? existing) async {
    final BookkeepingAccount? result = await showDialog<BookkeepingAccount>(
      context: context,
      builder: (_) => _AccountDialog(
        existing: existing,
        takenCodes: widget.service.accounts
            .map((a) => a.code)
            .where((c) => c != existing?.code)
            .toSet(),
      ),
    );
    if (result == null) return;
    await widget.service.upsertAccount(result);
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.bookkeepingChartOfAccounts),
      content: SizedBox(
        width: 420,
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            for (final BookkeepingAccount a in widget.service.accounts)
              ListTile(
                title: Text('${a.code} ${a.name}'),
                subtitle:
                    a.keywords.isEmpty ? null : Text(a.keywords.join(', ')),
                onTap: () => _editAccount(a),
                trailing: IconButton(
                  tooltip: l10n.bookkeepingDelete,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => widget.service.removeAccount(a.code),
                ),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('bookkeeping-add-account'),
          onPressed: () => _editAccount(null),
          child: Text(l10n.bookkeepingAddAccount),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.bookkeepingSave),
        ),
      ],
    );
  }
}

class _AccountDialog extends StatefulWidget {
  const _AccountDialog({required this.existing, required this.takenCodes});
  final BookkeepingAccount? existing;
  final Set<String> takenCodes;

  @override
  State<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<_AccountDialog> {
  late final TextEditingController _code =
      TextEditingController(text: widget.existing?.code ?? '');
  late final TextEditingController _name =
      TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _keywords = TextEditingController(
      text: (widget.existing?.keywords ?? const <String>[]).join(', '));
  bool _taken = false;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _keywords.dispose();
    super.dispose();
  }

  void _save() {
    final String code = _code.text.trim();
    final String name = _name.text.trim();
    if (code.isEmpty || name.isEmpty) return;
    if (widget.takenCodes.contains(code)) {
      setState(() => _taken = true);
      return;
    }
    Navigator.of(context).pop(BookkeepingAccount(
      code: code,
      name: name,
      keywords: _keywords.text
          .split(',')
          .map((String k) => k.trim().toLowerCase())
          .where((String k) => k.isNotEmpty)
          .toList(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.bookkeepingChartOfAccounts),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(
            key: const Key('bookkeeping-account-code'),
            controller: _code,
            // The code links entries to the account, so it is fixed once set.
            enabled: widget.existing == null,
            decoration: InputDecoration(labelText: l10n.bookkeepingAccountCode),
          ),
          TextField(
            key: const Key('bookkeeping-account-name'),
            controller: _name,
            decoration: InputDecoration(labelText: l10n.bookkeepingAccountName),
          ),
          TextField(
            key: const Key('bookkeeping-account-keywords'),
            controller: _keywords,
            decoration:
                InputDecoration(labelText: l10n.bookkeepingAccountKeywords),
          ),
          if (_taken)
            Text(l10n.bookkeepingAccountCodeTaken,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.bookkeepingCancel),
        ),
        FilledButton(
          key: const Key('bookkeeping-account-save'),
          onPressed: _save,
          child: Text(l10n.bookkeepingSave),
        ),
      ],
    );
  }
}
