// Import, parse, suggest, confirm and export for local bookkeeping drafts.
// Fixtures under test/fixtures/bookkeeping are synthetic.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_entry.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_service.dart';
import 'package:pistisai/services/bookkeeping/chart_of_accounts.dart';
import 'package:pistisai/services/bookkeeping/receipt_parser.dart';
import 'package:pistisai/services/documents/pdf_text_extractor.dart';

import '../../helpers/minimal_pdf.dart';

const String _dir = 'test/fixtures/bookkeeping';

/// Pretends to be OCR: the "image" at a path is the fixture text file.
class FakeReader implements ReceiptTextReader {
  FakeReader({this.available = true});
  final bool available;
  int reads = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<String> readImage(String path) async {
    reads++;
    return File(path).readAsStringSync();
  }
}

BookkeepingService make(
        {ReceiptTextReader? reader, MemoryBookkeepingStorage? s}) =>
    BookkeepingService(
      storage: s ?? MemoryBookkeepingStorage(),
      reader: reader,
      now: () => DateTime(2026, 11, 29),
    );

Map<String, String> receiptFiles() => <String, String>{
      for (int i = 1; i <= 10; i++)
        'receipt_${i.toString().padLeft(2, '0')}.png':
            '$_dir/receipt_${i.toString().padLeft(2, '0')}.txt',
    };

void main() {
  group('parsers', () {
    test('amounts in en and fr formats', () {
      expect(parseAmountToCents('12.34'), 1234);
      expect(parseAmountToCents('12,34'), 1234);
      expect(parseAmountToCents(r'$1,234.56'), 123456);
      expect(parseAmountToCents('1 234,56'), 123456);
      expect(parseAmountToCents('-5.00'), -500);
      expect(parseAmountToCents('abc'), isNull);
    });

    test('dates', () {
      expect(parseDate('2026-11-02 10:15'), DateTime(2026, 11, 2));
      expect(parseDate('28/10/2026'), DateTime(2026, 10, 28));
      expect(parseDate('10/28/2026'), DateTime(2026, 10, 28));
      expect(parseDate('Nov 5, 2026'), DateTime(2026, 11, 5));
      expect(parseDate('12 nov 2026'), DateTime(2026, 11, 12));
      expect(parseDate('no date'), isNull);
    });
  });

  test('10 sample receipts produce editable rows with the right values',
      () async {
    final s = make(reader: FakeReader());
    await s.load();
    final r = await s.importReceipts(receiptFiles());
    expect(r.added, 10);
    expect(r.skipped, isEmpty);
    final e = s.entries;
    expect(e, hasLength(10));
    // receipt_01: vendor, date, amounts, suggested category.
    expect(e[0].payee, 'Cafe Exemple');
    expect(e[0].date, DateTime(2026, 11, 2));
    expect(e[0].totalCents, 518);
    expect(e[0].gstCents, 23);
    expect(e[0].qstCents, 45);
    expect(e[0].subtotalCents, 450);
    expect(e[0].accountCode, '5200');
    expect(e[0].categorySuggested, isTrue);
    expect(e[0].confirmed, isFalse);
    expect(e[1].totalCents, 4829); // French format, TOTAL beats sous-total
    expect(e[1].date, DateTime(2026, 10, 28));
    expect(e[2].totalCents, 17246);
    expect(e[4].totalCents, 123456);
    expect(e[9].totalCents, 2000); // no label: largest amount
    // Every row has the four editable fields.
    for (final x in e) {
      expect(x.payee, isNotEmpty);
      expect(x.totalCents, greaterThan(0));
      expect(x.sourceReference, endsWith('.png'));
    }
  });

  test('PDF without an extractor and unsupported files are reported',
      () async {
    final s = make(reader: FakeReader());
    await s.load();
    final r = await s.importReceipts(<String, String>{
      'scan.pdf': 'x',
      'notes.docx': 'x',
    });
    expect(r.added, 0);
    expect(r.skipped.map((e) => e.reason), <ImportSkipReason>[
      ImportSkipReason.pdfNotSupported,
      ImportSkipReason.unsupportedFile,
    ]);
    expect(s.entries, isEmpty);
  });

  test('images are skipped with a reason when OCR is unavailable', () async {
    for (final reader in <ReceiptTextReader?>[
      FakeReader(available: false),
      null,
    ]) {
      final s = make(reader: reader);
      await s.load();
      final r = await s.importReceipts(
        <String, String>{'a.png': '$_dir/receipt_01.txt'},
      );
      expect(r.added, 0);
      expect(r.skipped.single.reason, ImportSkipReason.ocrUnavailable);
      expect(s.entries, isEmpty);
    }
  });

  test('bank CSV: debits become drafts, deposits and bad rows are skipped',
      () async {
    final s = make();
    await s.load();
    final r = await s.importBankCsv(
      'bank_debit_credit.csv',
      File('$_dir/bank_debit_credit.csv').readAsStringSync(),
    );
    expect(r.added, 3);
    expect(r.skippedCredits, 1);
    expect(r.skippedUnreadableRows, 1);
    expect(s.entries[1].payee, 'Cafe Exemple, Main St');
    expect(s.entries[1].totalCents, 518);
    expect(s.entries[0].accountCode, '6000'); // insurance keyword
    expect(s.entries[2].accountCode, '5900'); // rent keyword

    final fr = await s.importBankCsv(
      'bank_amount_fr.csv',
      File('$_dir/bank_amount_fr.csv').readAsStringSync(),
    );
    expect(fr.added, 1);
    expect(fr.skippedCredits, 1);
    expect(s.entries.last.totalCents, 2500);

    final bad = await s.importBankCsv(
      'bank_unknown.csv',
      File('$_dir/bank_unknown.csv').readAsStringSync(),
    );
    expect(bad.added, 0);
    expect(bad.skipped.single.reason, ImportSkipReason.unrecognisedCsv);
  });

  test('suggestions are rules only and unmatched text stays uncategorised',
      () async {
    final accounts = defaultChartOfAccounts();
    expect(suggestCategory('Example Insurance Co', accounts)?.account.code,
        '6000');
    expect(suggestCategory('zzz qqq', accounts), isNull);
  });

  test('confirm needs a category and amount; edits un-confirm', () async {
    final s = make();
    await s.load();
    await s.importBankCsv(
      'b.csv',
      'Date,Description,Amount\n2026-11-01,Mystery vendor,-10.00\n',
    );
    final e = s.entries.single;
    expect(e.accountCode, isNull);
    expect(await s.confirm(e.id), isFalse);
    expect(s.confirmedCount, 0);

    await s.updateEntry(e.copyWith(accountCode: '6900'));
    expect(await s.confirm(e.id), isTrue);
    expect(s.confirmedCount, 1);
    await s.updateEntry(s.entries.single.copyWith(payee: 'Edited'));
    expect(s.entries.single.confirmed, isFalse);
  });

  test('export contains only confirmed rows', () async {
    final s = make(reader: FakeReader());
    await s.load();
    await s.importReceipts(receiptFiles());
    expect(s.exportConfirmedCsv(withBom: false).trim().split('\r\n'),
        hasLength(1)); // header only

    await s.confirm(s.entries[0].id); // Cafe, suggested 5200
    await s.confirm(s.entries[3].id); // fuel
    final csv = s.exportConfirmedCsv(withBom: false);
    final lines = csv.trim().split('\r\n');
    expect(lines, hasLength(3));
    expect(lines[1],
        '2026-11-02,Cafe Exemple,5200 - Meals and entertainment,4.50,0.23,0.45,5.18,CAD,receipt_01.png');
    expect(csv, isNot(contains('Hotel')));
    expect(csv, isNot(contains('Bistro')));
  });

  test('chart of accounts is editable and persists with entries', () async {
    final storage = MemoryBookkeepingStorage();
    final s = make(reader: FakeReader(), s: storage);
    await s.load();
    expect(s.accounts.map((a) => a.code), contains('6900'));
    await s.upsertAccount(const BookkeepingAccount(
      code: '7000',
      name: 'Custom',
      keywords: <String>['zzz'],
    ));
    await s.importReceipts(<String, String>{'a.png': '$_dir/receipt_04.txt'});
    final id = s.entries.single.id;
    await s.confirm(id);
    await s.removeAccount('5400'); // fuel account used by the entry
    expect(s.entries.single.accountCode, isNull);
    expect(s.entries.single.confirmed, isFalse);

    final again = make(s: storage);
    await again.load();
    expect(again.entries, hasLength(1));
    expect(again.accounts.map((a) => a.code), contains('7000'));
    expect(again.accounts.map((a) => a.code), isNot(contains('5400')));
  });

  test('French default chart uses French names', () async {
    final s = BookkeepingService(
      storage: MemoryBookkeepingStorage(),
      french: true,
    );
    await s.load();
    expect(s.accounts.first.name, 'Fournitures de bureau');
  });

  test('whole flow makes no network call', () async {
    int attempts = 0;
    await HttpOverrides.runWithHttpOverrides(() async {
      final s = make(reader: FakeReader());
      await s.load();
      await s.importReceipts(receiptFiles());
      await s.importBankCsv(
        'bank.csv',
        File('$_dir/bank_debit_credit.csv').readAsStringSync(),
      );
      for (final e in List<BookkeepingEntry>.of(s.entries)) {
        await s.confirm(e.id);
      }
      expect(utf8.encode(s.exportConfirmedCsv()), isNotEmpty);
    }, _CountingOverrides(() => attempts++));
    expect(attempts, 0);
  });

  group('PDF receipts', () {
    final textOf = File('$_dir/receipt_01.txt').readAsStringSync();

    BookkeepingService makePdf(PdfTextExtractor x, {DateTime? now}) =>
        BookkeepingService(
          storage: MemoryBookkeepingStorage(),
          pdfExtractor: x,
          now: () => now ?? DateTime(2026, 11, 29),
        );

    test('PDF text goes through the receipt parser into an editable draft',
        () async {
      final s = makePdf(_FakePdf(PdfExtractionStatus.text, text: textOf));
      await s.load();
      final r = await s.importReceipts(
        <String, String>{'receipt.pdf': 'p'},
        readBytes: (_) async => Uint8List(1),
      );
      expect(r.added, 1);
      expect(r.skipped, isEmpty);
      final e = s.entries.single;
      expect(e.payee, 'Cafe Exemple');
      expect(e.date, DateTime(2026, 11, 2));
      expect(e.totalCents, 518);
      expect(e.gstCents, 23);
      expect(e.qstCents, 45);
      expect(e.sourceReference, 'receipt.pdf');
      expect(e.confirmed, isFalse);
      expect(e.accountCode, isNotNull); // category suggested, still a draft
    });

    test('a PDF with no text layer is reported, not imported or OCR-ed',
        () async {
      final reader = FakeReader();
      final s = BookkeepingService(
        storage: MemoryBookkeepingStorage(),
        reader: reader,
        pdfExtractor: PdfTextExtractor.create(), // real PDFium
      );
      await s.load();
      final r = await s.importReceipts(
        <String, String>{'scan.pdf': 'p'},
        readBytes: (_) async => buildMinimalPdf(<String?>[null]),
      );
      expect(r.added, 0);
      expect(r.skipped.single.reason, ImportSkipReason.pdfNoTextLayer);
      expect(reader.reads, 0);
      expect(s.entries, isEmpty);
    });

    test('a real text PDF produces a draft', () async {
      final s = BookkeepingService(
        storage: MemoryBookkeepingStorage(),
        pdfExtractor: PdfTextExtractor.create(),
        now: () => DateTime(2026, 11, 29),
      );
      await s.load();
      final r = await s.importReceipts(
        <String, String>{'invoice.pdf': 'p'},
        readBytes: (_) async =>
            buildMinimalPdf(<String?>['Cafe Exemple 2026-11-02 Total 5.18']),
      );
      expect(r.added, 1);
      expect(s.entries.single.totalCents, 518);
    });

    test('unsupported platform, unreadable, too many pages and read errors',
        () async {
      for (final c in <(PdfExtractionStatus, ImportSkipReason)>[
        (PdfExtractionStatus.unsupported, ImportSkipReason.pdfNotSupported),
        (PdfExtractionStatus.unreadable, ImportSkipReason.pdfUnreadable),
        (PdfExtractionStatus.tooManyPages, ImportSkipReason.pdfTooManyPages),
        (PdfExtractionStatus.noTextLayer, ImportSkipReason.pdfNoTextLayer),
      ]) {
        final s = makePdf(_FakePdf(c.$1));
        await s.load();
        final r = await s.importReceipts(
          <String, String>{'a.pdf': 'p'},
          readBytes: (_) async => Uint8List(1),
        );
        expect(r.added, 0);
        expect(r.skipped.single.reason, c.$2);
      }
      final s = makePdf(_FakePdf(PdfExtractionStatus.text, text: textOf));
      await s.load();
      final r = await s.importReceipts(
        <String, String>{'a.pdf': 'p'},
        readBytes: (_) async => throw const FileSystemException('gone'),
      );
      expect(r.skipped.single.reason, ImportSkipReason.pdfUnreadable);
    });

    test('a PDF import makes no network connection', () async {
      var created = 0;
      await HttpOverrides.runZoned(() async {
        final s = makePdf(_FakePdf(PdfExtractionStatus.text, text: textOf));
        await s.load();
        await s.importReceipts(
          <String, String>{'a.pdf': 'p'},
          readBytes: (_) async => Uint8List(1),
        );
      }, createHttpClient: (c) {
        created++;
        return HttpClient(context: c);
      });
      expect(created, 0);
    });
  });
}

class _CountingOverrides extends HttpOverrides {
  _CountingOverrides(this.onCreate);
  final void Function() onCreate;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    onCreate();
    return super.createHttpClient(context);
  }
}

class _FakePdf implements PdfTextExtractor {
  _FakePdf(this.status, {this.text = ''});
  final PdfExtractionStatus status;
  final String text;

  @override
  bool get isSupported => status != PdfExtractionStatus.unsupported;

  @override
  Future<PdfTextExtraction> extract(Uint8List bytes,
          {int maxPages = 200}) async =>
      PdfTextExtraction(status, text: text, pageCount: 1);
}
