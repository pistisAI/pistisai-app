import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../documents/pdf_text_extractor.dart';
import '../vision/ocr_engine_service.dart';
import 'bookkeeping_csv_exporter.dart';
import 'bookkeeping_entry.dart';
import 'chart_of_accounts.dart';
import 'local_category_model.dart';
import 'receipt_parser.dart';

/// Where bookkeeping state is kept on this device.
abstract class BookkeepingStorage {
  Future<String?> read();
  Future<void> write(String json);
}

/// Device-local storage in SharedPreferences. Nothing is sent anywhere.
class PreferencesBookkeepingStorage implements BookkeepingStorage {
  static const String _key = 'bookkeeping.v1';

  @override
  Future<String?> read() async =>
      (await SharedPreferences.getInstance()).getString(_key);

  @override
  Future<void> write(String json) async {
    await (await SharedPreferences.getInstance()).setString(_key, json);
  }
}

/// In-memory storage for tests.
class MemoryBookkeepingStorage implements BookkeepingStorage {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String json) async => value = json;
}

/// Reads text from a receipt image with the on-device OCR engine.
abstract class ReceiptTextReader {
  /// True when this device can run OCR. Checked before each image import.
  Future<bool> isAvailable();

  /// Text found in the image at [path]; empty when none.
  Future<String> readImage(String path);
}

/// [ReceiptTextReader] backed by [OcrEngineService] (local Tesseract).
/// It reads images only; PDFs go through the PDF text extractor.
class OcrEngineReceiptReader implements ReceiptTextReader {
  OcrEngineReceiptReader(this._engine);
  final OcrEngineService _engine;

  @override
  Future<bool> isAvailable() => _engine.initialize();

  @override
  Future<String> readImage(String path) => _engine.extractText(path);
}

/// Why a file was not turned into a draft.
enum ImportSkipReason {
  /// PDF text cannot be read on this platform (web).
  pdfNotSupported,

  /// PDF without a text layer (a scan). Scanned PDFs are not read: OCR is
  /// only done on images.
  pdfNoTextLayer,

  /// PDF that is password protected, damaged or could not be opened.
  pdfUnreadable,

  /// PDF with more pages than a receipt should have; not read.
  pdfTooManyPages,

  /// No OCR engine on this platform.
  ocrUnavailable,

  /// OCR ran but returned no text.
  noText,

  /// Not an image, PDF or CSV the importer understands.
  unsupportedFile,

  /// A CSV whose columns were not recognised.
  unrecognisedCsv,
}

class ImportSkip {
  const ImportSkip(this.name, this.reason);
  final String name;
  final ImportSkipReason reason;
}

/// Outcome of one import call.
class ImportReport {
  const ImportReport({
    this.added = 0,
    this.skipped = const <ImportSkip>[],
    this.skippedCredits = 0,
    this.skippedUnreadableRows = 0,
  });
  final int added;
  final List<ImportSkip> skipped;

  /// Bank CSV rows that were deposits or refunds, not expenses.
  final int skippedCredits;

  /// Bank CSV rows without a readable date or amount.
  final int skippedUnreadableRows;
}

const Set<String> receiptImageExtensions = <String>{
  'png',
  'jpg',
  'jpeg',
  'bmp',
  'tif',
  'tiff',
  'webp',
};

String _extension(String name) {
  final int dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}

String baseName(String path) {
  final List<String> parts = path.split(RegExp(r'[\\/]'));
  return parts.isEmpty ? path : parts.last;
}

/// Most pages a PDF receipt or invoice may have to be read.
const int maxReceiptPdfPages = 10;

/// Most drafts in one import that are sent to the local model; the rest use
/// the keyword rules. Drafts go to the model one at a time.
const int maxModelSuggestionsPerImport = 50;

/// Per-import state for model suggestions.
class _ModelBatch {
  bool? available;
  bool failed = false;
  int calls = 0;
}

class _Suggestion {
  const _Suggestion(this.account, this.source);
  final BookkeepingAccount account;
  final CategorySource source;
}

/// Local bookkeeping: imports receipts and bank CSV into reviewable drafts,
/// keeps the chart of accounts, and exports confirmed drafts only.
///
/// Everything runs on this device: OCR is local, and category suggestions
/// come from a model on a loopback address when one is found, otherwise from
/// keyword rules. No cloud provider is ever used.
class BookkeepingService extends ChangeNotifier {
  BookkeepingService({
    required this._storage,
    this._reader,
    this._categoryModel,
    PdfTextExtractor? pdfExtractor,
    DateTime Function()? now,
    this._french = false,
  })  : _pdf = pdfExtractor,
        _now = now ?? DateTime.now;

  final BookkeepingStorage _storage;
  final ReceiptTextReader? _reader;
  final LocalCategoryModel? _categoryModel;
  final PdfTextExtractor? _pdf;
  final DateTime Function() _now;
  final bool _french;

  List<BookkeepingAccount> _accounts = <BookkeepingAccount>[];
  List<BookkeepingEntry> _entries = <BookkeepingEntry>[];
  int _idCounter = 0;
  bool _loaded = false;

  List<BookkeepingAccount> get accounts =>
      List<BookkeepingAccount>.unmodifiable(_accounts);
  List<BookkeepingEntry> get entries =>
      List<BookkeepingEntry>.unmodifiable(_entries);
  bool get loaded => _loaded;
  int get confirmedCount => _entries.where((e) => e.confirmed).length;

  /// Loads saved state, seeding the generic default chart of accounts the
  /// first time.
  Future<void> load() async {
    final String? raw = await _storage.read();
    if (raw != null) {
      try {
        final Map<String, dynamic> json =
            jsonDecode(raw) as Map<String, dynamic>;
        _accounts = ((json['accounts'] as List<dynamic>?) ?? <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .map(BookkeepingAccount.fromJson)
            .toList();
        _entries = ((json['entries'] as List<dynamic>?) ?? <dynamic>[])
            .whereType<Map<String, dynamic>>()
            .map(BookkeepingEntry.fromJson)
            .toList();
      } on FormatException {
        _accounts = <BookkeepingAccount>[];
        _entries = <BookkeepingEntry>[];
      }
    }
    if (_accounts.isEmpty) {
      _accounts = defaultChartOfAccounts(french: _french);
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    await _storage.write(jsonEncode(<String, dynamic>{
      'accounts': _accounts.map((a) => a.toJson()).toList(),
      'entries': _entries.map((e) => e.toJson()).toList(),
    }));
    notifyListeners();
  }

  String _newId() => '${_now().microsecondsSinceEpoch}-${_idCounter++}';

  /// Asks the local model for a category code, one draft at a time. Any
  /// failure (no model, timeout, error, a code not in the chart) returns
  /// null so the caller uses the keyword rules. After a transport failure the
  /// rest of the import skips the model.
  Future<_Suggestion?> _askModel(
    _ModelBatch batch, {
    required String payee,
    required String description,
    required int totalCents,
    required int gstCents,
    required int qstCents,
  }) async {
    final LocalCategoryModel? model = _categoryModel;
    if (model == null ||
        batch.failed ||
        _accounts.isEmpty ||
        batch.calls >= maxModelSuggestionsPerImport) {
      return null;
    }
    String? answer;
    try {
      batch.available ??= await model.isAvailable();
      if (batch.available != true) return null;
      batch.calls++;
      answer = await model.complete(buildCategoryPrompt(
        vendor: payee,
        description: description,
        totalCents: totalCents,
        gstCents: gstCents,
        qstCents: qstCents,
        accounts: _accounts,
      ));
    } catch (_) {
      answer = null;
    }
    if (answer == null) {
      batch.failed = true;
      return null;
    }
    final BookkeepingAccount? a = parseCategoryAnswer(answer, _accounts);
    return a == null ? null : _Suggestion(a, CategorySource.localModel);
  }

  Future<BookkeepingEntry> _build(
    _ModelBatch batch, {
    required DateTime date,
    required String payee,
    required int totalCents,
    int gstCents = 0,
    int qstCents = 0,
    required String source,
    required String suggestionText,
  }) async {
    _Suggestion? s = await _askModel(
      batch,
      payee: payee,
      description: suggestionText,
      totalCents: totalCents,
      gstCents: gstCents,
      qstCents: qstCents,
    );
    if (s == null) {
      final CategorySuggestion? r = suggestCategory(suggestionText, _accounts);
      s = r == null ? null : _Suggestion(r.account, CategorySource.rules);
    }
    return BookkeepingEntry(
      id: _newId(),
      date: date,
      payee: payee,
      totalCents: totalCents,
      gstCents: gstCents,
      qstCents: qstCents,
      accountCode: s?.account.code,
      categorySuggested: s != null,
      categorySource: s?.source,
      sourceReference: source,
    );
  }

  /// Turns receipt files into drafts. [files] maps display name to the local
  /// path. Images are read with local OCR. PDFs are read in memory with the
  /// local PDF text extractor, through [readBytes]; a PDF without a text layer
  /// is skipped and reported (scans are not OCR'd).
  Future<ImportReport> importReceipts(
    Map<String, String> files, {
    Future<Uint8List> Function(String path)? readBytes,
  }) async {
    final List<ImportSkip> skipped = <ImportSkip>[];
    int added = 0;
    bool? ocrOk;
    final _ModelBatch batch = _ModelBatch();
    for (final MapEntry<String, String> f in files.entries) {
      final String ext = _extension(f.key);
      if (ext == 'pdf') {
        final String? pdfText = await _readPdf(f, readBytes, skipped);
        if (pdfText != null) {
          await _addReceipt(batch, f.key, pdfText);
          added++;
        }
        continue;
      }
      if (!receiptImageExtensions.contains(ext)) {
        skipped.add(ImportSkip(f.key, ImportSkipReason.unsupportedFile));
        continue;
      }
      final ReceiptTextReader? reader = _reader;
      ocrOk ??= reader != null && await reader.isAvailable();
      if (!ocrOk || reader == null) {
        skipped.add(ImportSkip(f.key, ImportSkipReason.ocrUnavailable));
        continue;
      }
      final String text = await reader.readImage(f.value);
      if (text.trim().isEmpty) {
        skipped.add(ImportSkip(f.key, ImportSkipReason.noText));
        continue;
      }
      await _addReceipt(batch, f.key, text);
      added++;
    }
    if (added > 0) await _save();
    return ImportReport(added: added, skipped: skipped);
  }

  /// Text layer of a PDF, or null after adding the reason to [skipped].
  Future<String?> _readPdf(
    MapEntry<String, String> f,
    Future<Uint8List> Function(String path)? readBytes,
    List<ImportSkip> skipped,
  ) async {
    final PdfTextExtractor? pdf = _pdf;
    if (pdf == null || !pdf.isSupported) {
      skipped.add(ImportSkip(f.key, ImportSkipReason.pdfNotSupported));
      return null;
    }
    PdfTextExtraction r;
    try {
      if (readBytes == null) throw StateError('no reader');
      r = await pdf.extract(
        await readBytes(f.value),
        maxPages: maxReceiptPdfPages,
      );
    } catch (_) {
      skipped.add(ImportSkip(f.key, ImportSkipReason.pdfUnreadable));
      return null;
    }
    switch (r.status) {
      case PdfExtractionStatus.text:
        if (r.text.trim().isNotEmpty) return r.text;
        skipped.add(ImportSkip(f.key, ImportSkipReason.pdfNoTextLayer));
      case PdfExtractionStatus.noTextLayer:
        skipped.add(ImportSkip(f.key, ImportSkipReason.pdfNoTextLayer));
      case PdfExtractionStatus.unreadable:
        skipped.add(ImportSkip(f.key, ImportSkipReason.pdfUnreadable));
      case PdfExtractionStatus.tooManyPages:
        skipped.add(ImportSkip(f.key, ImportSkipReason.pdfTooManyPages));
      case PdfExtractionStatus.unsupported:
        skipped.add(ImportSkip(f.key, ImportSkipReason.pdfNotSupported));
    }
    return null;
  }

  /// Parses receipt [text] (from OCR or a PDF) into one draft.
  Future<void> _addReceipt(_ModelBatch batch, String name, String text) async {
    final ParsedReceipt p = parseReceiptText(text);
    _entries.add(await _build(
      batch,
      date: p.date ?? _now(),
      payee: p.vendor ?? '',
      totalCents: p.totalCents ?? 0,
      gstCents: p.gstCents ?? 0,
      qstCents: p.qstCents ?? 0,
      source: baseName(name),
      suggestionText: '${p.vendor ?? ''}\n$text',
    ));
  }

  /// Turns bank CSV text into drafts, one per expense row. Deposits are
  /// skipped. Bank rows carry no tax split, so GST and QST start at zero for
  /// the person to fill in.
  Future<ImportReport> importBankCsv(String name, String csvText) async {
    final BankCsvResult? r = parseBankCsv(csvText);
    if (r == null) {
      return ImportReport(skipped: <ImportSkip>[
        ImportSkip(name, ImportSkipReason.unrecognisedCsv),
      ]);
    }
    final _ModelBatch batch = _ModelBatch();
    for (final ParsedBankRow row in r.expenses) {
      _entries.add(await _build(
        batch,
        date: row.date,
        payee: row.description,
        totalCents: row.amountCents,
        source: baseName(name),
        suggestionText: row.description,
      ));
    }
    if (r.expenses.isNotEmpty) await _save();
    return ImportReport(
      added: r.expenses.length,
      skippedCredits: r.skippedCredits,
      skippedUnreadableRows: r.skippedUnreadable,
    );
  }

  /// Replaces the entry with the same id. Any edit un-confirms it, so a
  /// person always confirms the final values.
  Future<void> updateEntry(BookkeepingEntry edited) async {
    final int i = _entries.indexWhere((e) => e.id == edited.id);
    if (i < 0) return;
    _entries[i] = edited.copyWith(confirmed: false);
    await _save();
  }

  /// Confirms an entry. Needs an account and a non-zero amount; returns false
  /// (and changes nothing) otherwise.
  Future<bool> confirm(String id) async {
    final int i = _entries.indexWhere((e) => e.id == id);
    if (i < 0) return false;
    final BookkeepingEntry e = _entries[i];
    if (e.accountCode == null || e.totalCents == 0) return false;
    _entries[i] = e.copyWith(confirmed: true, categorySuggested: false);
    await _save();
    return true;
  }

  Future<void> unconfirm(String id) async {
    final int i = _entries.indexWhere((e) => e.id == id);
    if (i < 0) return;
    _entries[i] = _entries[i].copyWith(confirmed: false);
    await _save();
  }

  Future<void> deleteEntry(String id) async {
    _entries.removeWhere((e) => e.id == id);
    await _save();
  }

  /// Adds or replaces the account with the same code.
  Future<void> upsertAccount(BookkeepingAccount account) async {
    final int i = _accounts.indexWhere((a) => a.code == account.code);
    if (i < 0) {
      _accounts.add(account);
    } else {
      _accounts[i] = account;
    }
    await _save();
  }

  /// Removes an account. Entries that used it become uncategorised and
  /// unconfirmed.
  Future<void> removeAccount(String code) async {
    _accounts.removeWhere((a) => a.code == code);
    _entries = _entries
        .map((e) => e.accountCode == code
            ? e.copyWith(
                clearAccount: true,
                categorySuggested: false,
                confirmed: false,
              )
            : e)
        .toList();
    await _save();
  }

  /// CSV text of the confirmed entries only, through
  /// [BookkeepingCsvExporter]. Pure; the caller chooses where to save it.
  String exportConfirmedCsv({
    BookkeepingCsvLocale locale = BookkeepingCsvLocale.en,
    bool withBom = true,
  }) {
    final drafts = _entries
        .where((e) => e.confirmed)
        .map((e) => e.toDraft(_accounts))
        .toList();
    return const BookkeepingCsvExporter()
        .export(drafts, locale: locale, withBom: withBom);
  }
}
