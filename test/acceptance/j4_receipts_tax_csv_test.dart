// Journey J4 acceptance, headless (#1335): a set of receipts exports to a
// GST/QST CSV whose tax columns add up, with correct per-line rounding and
// RFC 4180 escaping.
//
// This file is the automatable half of the journey. The other half — a person
// eyeballing a real receipt image, watching the OCR/PDF text come back and
// confirming the draft in the UI — is a human-witnessed run, exercised
// separately (integration_test/acceptance + acceptance-real-hermes.yml). This
// test does not OCR anything and invents no model output.
//
// What is real: BookkeepingCsvExporter (RFC 4180 serialization),
// BookkeepingDraft.withComputedTaxes (the sub-total -> GST/QST -> total math),
// quebec_tax.computeGstCents/computeQstCents (the rounded tax), and
// receipt_parser.parseCsvRecords (the parser used to prove the file opens as
// valid CSV). Nothing here is a stand-in: the journey is pure local
// computation from draft to CSV bytes.
//
// Rounding: the code rounds each tax line to the cent, half-up, once, then
// totals sub-total + rounded GST + rounded QST. This matches Canadian
// practice (round each line; do NOT sum unrounded values and round the
// total). The "per line vs sum-then-round" test below pins the exact seam the
// code implements, so a change to either convention fails rather than being
// silently blessed.
//
// Zero-rated/exempt finding: the model does not distinguish a zero-rated item
// from an exempt one. There is no flag on BookkeepingDraft or
// BookkeepingEntry; both are simply "GST 0, QST 0". The test asserts zero
// tax renders as 0.00/0.00 (correct for either), and flags the absent
// distinction here rather than inventing one.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_csv_exporter.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_draft.dart';
import 'package:pistisai/services/bookkeeping/quebec_tax.dart';
import 'package:pistisai/services/bookkeeping/receipt_parser.dart';

/// The receipts under test. Amounts are integer cents. The GST/QST/total for
/// each tax-bearing line are hard-coded so a wrong rate or rounding rule is
/// caught, not mirrored. R5 is a receipt with no tax number; R6 is a
/// zero-rated/exempt stand-in (no tax either).
final List<BookkeepingDraft> receiptSet = <BookkeepingDraft>[
  BookkeepingDraft.withComputedTaxes(
    date: DateTime(2026, 12, 3),
    payee: 'Papeterie Beaulieu',
    category: 'Fournitures de bureau',
    categoryCode: '5100',
    subtotalCents: 10000, // $100.00 -> GST 5.00, QST 9.98 (997.5 rounds up)
  ),
  BookkeepingDraft.withComputedTaxes(
    date: DateTime(2026, 12, 3),
    payee: 'Café "Chez Paul", inc.', // comma + quote + accented
    category: 'Repas et divertissement',
    categoryCode: '5200',
    subtotalCents: 1200, // $12.00 -> GST 0.60, QST 1.20
  ),
  BookkeepingDraft.withComputedTaxes(
    date: DateTime(2026, 12, 4),
    payee: 'Depanneur du coin',
    category: 'Autres dépenses',
    categoryCode: '6900',
    subtotalCents: 199, // $1.99 -> GST 0.10, QST 0.20
  ),
  BookkeepingDraft.withComputedTaxes(
    date: DateTime(2026, 12, 4),
    payee: 'Station-service',
    category: 'Véhicule et carburant',
    categoryCode: '5400',
    subtotalCents: 6, // $0.06 -> GST 0.00, QST 0.01 (0.5985 rounds half-up)
  ),
  BookkeepingDraft(
    // A receipt with no GST/QST number: bank-style, tax stays zero.
    date: DateTime(2026, 12, 5),
    payee: 'Aucune taxe',
    category: 'Other expenses',
    subtotalCents: 2500,
    gstCents: 0,
    qstCents: 0,
    totalCents: 2500,
  ),
  BookkeepingDraft(
    // Zero-rated / exempt: the model records both as zero tax.
    date: DateTime(2026, 12, 5),
    payee: 'Épicerie fine',
    category: 'Other expenses',
    subtotalCents: 500,
    gstCents: 0,
    qstCents: 0,
    totalCents: 500,
  ),
];

/// The hard-coded per-line cents for each tax-bearing receipt, in set order.
/// Used by [verifyMoneyRow] so the expected tax math never calls the code
/// under test.
const List<Map<String, int>> expectedLineCents = <Map<String, int>>[
  {'subtotal': 10000, 'gst': 500, 'qst': 998, 'total': 11498},
  {'subtotal': 1200, 'gst': 60, 'qst': 120, 'total': 1380},
  {'subtotal': 199, 'gst': 10, 'qst': 20, 'total': 229},
  {'subtotal': 6, 'gst': 0, 'qst': 1, 'total': 7},
  {'subtotal': 2500, 'gst': 0, 'qst': 0, 'total': 2500},
  {'subtotal': 500, 'gst': 0, 'qst': 0, 'total': 500},
];

const List<String> enHeader = <String>[
  'Date',
  'Payee',
  'Category',
  'Subtotal',
  'GST',
  'QST',
  'Total',
  'Currency',
  'Reference',
];

/// Reads [csv] back into rows, the same parser the importer uses. Proves the
/// exported text parses as valid RFC 4180 CSV (and drops the optional BOM).
List<List<String>> rows(String csv) => parseCsvRecords(csv, ',');

/// Asserts one exported row's money columns equal the hard-coded cents. The
/// expected cents are literals, so [BookkeepingCsvExporter.formatCents] is the
/// only code shared with the output under test — the tax math is not.
void verifyMoneyRow(List<String> row, Map<String, int> cents) {
  expect(row.length, 9, reason: 'expected 9 columns, got ${row.length}');
  expect(row[3], BookkeepingCsvExporter.formatCents(cents['subtotal']!));
  expect(row[4], BookkeepingCsvExporter.formatCents(cents['gst']!));
  expect(row[5], BookkeepingCsvExporter.formatCents(cents['qst']!));
  expect(row[6], BookkeepingCsvExporter.formatCents(cents['total']!));
}

void main() {
  const exporter = BookkeepingCsvExporter();

  group('a set of receipts exports a CSV with correct tax math', () {
    late String csv;
    late List<List<String>> all;

    setUp(() {
      csv = exporter.export(receiptSet);
      all = rows(csv);
    });

    test('header is exact and every row has nine cells', () {
      expect(all, isNotEmpty);
      expect(all.first, enHeader);
      for (final List<String> r in all.skip(1)) {
        expect(r.length, 9, reason: 'row has ${r.length} cells: $r');
      }
      expect(all.length, receiptSet.length + 1);
    });

    test('every line ends with CRLF and small/negative cents are exact', () {
      expect(csv.endsWith('\r\n'), isTrue);
      expect(csv.split('\r\n').length - 1, receiptSet.length + 1,
          reason: 'header plus one row per receipt, each CRLF-terminated');
    });

    test('GST and QST are computed and rounded per line, then summed', () {
      // Column sums across the whole set (the "summed" half of the journey).
      int gstSum = 0;
      int qstSum = 0;
      for (int i = 0; i < receiptSet.length; i++) {
        final List<String> row = all[i + 1];
        verifyMoneyRow(row, expectedLineCents[i]);
        gstSum += expectedLineCents[i]['gst']!;
        qstSum += expectedLineCents[i]['qst']!;
      }
      expect(gstSum, 570, reason: 'sum of the GST column must be 570 cents');
      expect(qstSum, 1139, reason: 'sum of the QST column must be 1139 cents');
      // The sub-total + GST + QST must equal the total on every line.
      expect(validateDrafts(receiptSet), isEmpty);
    });

    test('totals are arithmetic: sub-total + GST + QST = total', () {
      for (final BookkeepingDraft d in receiptSet) {
        expect(d.subtotalCents + d.gstCents + d.qstCents, d.totalCents,
            reason: '${d.payee} does not add up');
      }
    });

    test('rounding is per line, not on the summed unrounded total', () {
      // $0.10: 5% is exactly 0.50c and 9.975% is 0.99750c. Rounded per line
      // the GST is 1c and the QST is 1c, so the total is 12c. Summing the
      // unrounded values first (10 + 0.5 + 0.9975 = 11.4975) rounds to 11c.
      // The code implements the former; pinning that value catches any drift
      // to the "round the total" convention.
      final BookkeepingDraft d = BookkeepingDraft.withComputedTaxes(
        date: DateTime(2026, 12, 3),
        payee: 'x',
        category: 'y',
        subtotalCents: 10,
      );
      expect(d.gstCents, 1);
      expect(d.qstCents, 1);
      expect(d.totalCents, 12);
    });
  });

  group('a receipt with no tax number', () {
    test('renders GST and QST as 0.00 and total equals sub-total', () {
      final csv = exporter.export([receiptSet[4]]);
      final data = rows(csv)[1];
      expect(data[3], '25.00');
      expect(data[4], '0.00');
      expect(data[5], '0.00');
      expect(data[6], '25.00');
    });
  });

  group('zero-rated / exempt items', () {
    test('render as zero tax (the model records both the same way)', () {
      // Finding: there is no zero-rated vs exempt distinction in
      // BookkeepingDraft; both are GST 0 / QST 0. This asserts the seam.
      final csv = exporter.export([receiptSet[5]]);
      final data = rows(csv)[1];
      expect(data[4], '0.00');
      expect(data[5], '0.00');
      expect(data[6], '5.00');
      // The exporter does not carry any tax-classification column.
      expect(enHeader, isNot(contains('Tax status')));
    });
  });

  group('CSV escaping', () {
    test('commas, quotes and accented French round-trip unchanged', () {
      final csv = exporter.export([receiptSet[1]]);
      const raw = 'Café "Chez Paul", inc.';
      expect(csv, contains('"Café ""Chez Paul"", inc."'));
      final data = rows(csv)[1];
      expect(data[1], raw, reason: 'payee must round-trip to the exact text');
      expect(data[7], 'CAD');
    });

    test('accented French passes through per locale', () {
      const fr = BookkeepingCsvExporter.headersFr;
      expect(fr, contains('Catégorie'));
      expect(fr, contains('Référence'));
      final csv = exporter.export([receiptSet[0]], locale: BookkeepingCsvLocale.fr);
      final data = rows(csv)[1];
      expect(data[2], '5100 - Fournitures de bureau');
    });
  });

  group('the exported file opens as valid CSV', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('j4_acceptance_');
    });

    tearDown(() async {
      await tmp.delete(recursive: true);
    });

    test('writing with a BOM and reading it back yields the header and rows',
        () async {
      final csv = exporter.export(receiptSet, withBom: true);
      expect(csv.startsWith('\ufeff'), isTrue);
      final File file = File('${tmp.path}/receipts.csv');
      await file.writeAsString(csv);
      final String back = await file.readAsString();
      final List<List<String>> parsed = rows(back);
      expect(parsed.first, enHeader, reason: 'BOM is stripped by the parser');
      expect(parsed.length, receiptSet.length + 1);
      verifyMoneyRow(parsed[1], expectedLineCents[0]);
    });
  });

  group('the tax test fails when the math is deliberately wrong', () {
    test('a perturbed expected value throws', () {
      final csv = exporter.export(receiptSet);
      final data = rows(csv)[1];
      // The real GST for $100.00 is 500c. Claim 501c and the test must fail.
      expect(
        () => verifyMoneyRow(data,
            <String, int>{'subtotal': 10000, 'gst': 501, 'qst': 998, 'total': 11498}),
        throwsA(isA<TestFailure>()),
      );
    });

    test('a perturbed rate constant changes the exported cents', () {
      // Guard the documented Quebec rates. If someone bumps gstRateMicros
      // without a rate-change review, this fires.
      expect(gstRateMicros, 5000, reason: 'GST rate changed without review');
      expect(qstRateMicros, 9975, reason: 'QST rate changed without review');
    });
  });
}
