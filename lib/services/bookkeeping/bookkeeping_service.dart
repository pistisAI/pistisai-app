import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../vision/ocr_engine_service.dart';
import 'bookkeeping_csv_exporter.dart';
import 'bookkeeping_entry.dart';
import 'chart_of_accounts.dart';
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
/// It reads images only; PDFs are not supported.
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
  /// PDF: no local PDF text extraction exists in the app yet.
  pdfNotSupported,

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

/// Local bookkeeping: imports receipts and bank CSV into reviewable drafts,
/// keeps the chart of accounts, and exports confirmed drafts only.
///
/// Everything runs on this device: OCR is local, category suggestions are
/// keyword rules, and no network call is made.
class BookkeepingService extends ChangeNotifier {
  BookkeepingService({
    required BookkeepingStorage storage,
    ReceiptTextReader? reader,
    DateTime Function()? now,
    bool french = false,
  })  : _storage = storage,
        _reader = reader,
        _now = now ?? DateTime.now,
        _french = french;

  final BookkeepingStorage _storage;
  final ReceiptTextReader? _reader;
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

  BookkeepingEntry _build({
    required DateTime date,
    required String payee,
    required int totalCents,
    int gstCents = 0,
    int qstCents = 0,
    required String source,
    required String suggestionText,
  }) {
    final CategorySuggestion? s = suggestCategory(suggestionText, _accounts);
    return BookkeepingEntry(
      id: _newId(),
      date: date,
      payee: payee,
      totalCents: totalCents,
      gstCents: gstCents,
      qstCents: qstCents,
      accountCode: s?.account.code,
      categorySuggested: s != null,
      sourceReference: source,
    );
  }

  /// Turns receipt files into drafts. [files] maps display name to the local
  /// path. PDFs are skipped: the app has no local PDF text extraction yet.
  Future<ImportReport> importReceipts(Map<String, String> files) async {
    final List<ImportSkip> skipped = <ImportSkip>[];
    int added = 0;
    bool? ocrOk;
    for (final MapEntry<String, String> f in files.entries) {
      final String ext = _extension(f.key);
      if (ext == 'pdf') {
        skipped.add(ImportSkip(f.key, ImportSkipReason.pdfNotSupported));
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
      final ParsedReceipt p = parseReceiptText(text);
      _entries.add(_build(
        date: p.date ?? _now(),
        payee: p.vendor ?? '',
        totalCents: p.totalCents ?? 0,
        gstCents: p.gstCents ?? 0,
        qstCents: p.qstCents ?? 0,
        source: baseName(f.key),
        suggestionText: '${p.vendor ?? ''}\n$text',
      ));
      added++;
    }
    if (added > 0) await _save();
    return ImportReport(added: added, skipped: skipped);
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
    for (final ParsedBankRow row in r.expenses) {
      _entries.add(_build(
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
