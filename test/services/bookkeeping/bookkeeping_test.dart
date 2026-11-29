import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_csv_exporter.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_draft.dart';
import 'package:pistisai/services/bookkeeping/quebec_tax.dart';

BookkeepingDraft draft({
  String payee = 'Acme',
  String category = 'Office',
  String? code,
  String ref = 'doc-1',
  int subtotal = 10000,
  int gst = 500,
  int qst = 998,
  int total = 11498,
}) =>
    BookkeepingDraft(
      date: DateTime(2026, 3, 7),
      payee: payee,
      category: category,
      categoryCode: code,
      subtotalCents: subtotal,
      gstCents: gst,
      qstCents: qst,
      totalCents: total,
      sourceReference: ref,
    );

void main() {
  const exporter = BookkeepingCsvExporter();

  group('tax', () {
    test('rates are the Quebec constants', () {
      expect(gstRateMicros / taxRateScale, 0.05);
      expect(qstRateMicros / taxRateScale, 0.09975);
    });
    test('basic computation', () {
      expect(computeGstCents(10000), 500);
      expect(computeQstCents(10000), 998); // 997.5 rounds half up
    });
    test('round half up boundaries', () {
      expect(computeGstCents(10), 1); // 0.5 -> 1
      expect(computeGstCents(9), 0); // 0.45 -> 0
      expect(computeQstCents(5), 0); // 0.49875 -> 0
      expect(computeQstCents(6), 1); // 0.5985 -> 1
      expect(computeQstCents(0), 0);
    });
    test('refunds round symmetrically', () {
      expect(computeGstCents(-10), -1);
      expect(computeQstCents(-10000), -998);
    });
    test('withComputedTaxes sums and validates', () {
      final d = BookkeepingDraft.withComputedTaxes(
        date: DateTime(2026, 1, 1),
        payee: 'x',
        category: 'y',
        subtotalCents: 10000,
      );
      expect(d.totalCents, 11498);
      expect(d.status, BookkeepingStatus.draft);
      expect(d.currency, 'CAD');
      expect(validateDrafts([d]), isEmpty);
    });
  });

  group('validator', () {
    test('flags mismatch without fixing it', () {
      final bad = draft(total: 11000);
      final issues = validateDrafts([draft(), bad]);
      expect(issues, hasLength(1));
      expect(issues.single.index, 1);
      expect(issues.single.expectedTotalCents, 11498);
      expect(issues.single.differenceCents, -498);
      expect(bad.totalCents, 11000);
    });
    test('empty list', () => expect(validateDrafts([]), isEmpty));
  });

  group('csv', () {
    test('empty list yields header only, CRLF', () {
      expect(
        exporter.export([]),
        'Date,Payee,Category,Subtotal,GST,QST,Total,Currency,Reference\r\n',
      );
    });
    test('row formatting', () {
      final csv = exporter.export([draft(code: '5100')]);
      expect(
        csv.split('\r\n')[1],
        '2026-03-07,Acme,5100 - Office,100.00,5.00,9.98,114.98,CAD,doc-1',
      );
      expect(csv.endsWith('\r\n'), isTrue);
    });
    test('amounts: no thousands separator, negatives, small values', () {
      expect(BookkeepingCsvExporter.formatCents(123456789), '1234567.89');
      expect(BookkeepingCsvExporter.formatCents(5), '0.05');
      expect(BookkeepingCsvExporter.formatCents(-5), '-0.05');
      expect(BookkeepingCsvExporter.formatCents(0), '0.00');
      final csv = exporter.export([
        draft(subtotal: -500, gst: -25, qst: -50, total: -575),
      ]);
      expect(csv, contains(',-5.00,-0.25,-0.50,-5.75,'));
    });
    test('quoting and escaping', () {
      final csv = exporter.export([
        draft(payee: 'Smith, "Bob" & Co', ref: 'line1\nline2'),
      ]);
      expect(csv, contains('"Smith, ""Bob"" & Co"'));
      expect(csv, contains('"line1\nline2"'));
    });
    test('formula injection is neutralized', () {
      for (final p in ['=SUM(A1)', '+1', '-1', '@cmd']) {
        final csv = exporter.export([draft(payee: p, ref: p)]);
        expect(csv, contains(",'$p,"));
        expect(csv, contains(",'$p\r\n"));
      }
      final tab = exporter.export([draft(payee: '\tx')]);
      expect(tab, contains(",'\tx,"));
      final comma = exporter.export([draft(payee: '=1+1,2')]);
      expect(comma, contains('"\'=1+1,2"'));
      // Numeric columns stay numeric even when negative.
      final neg = exporter.export([
        draft(subtotal: -100, gst: -5, qst: -10, total: -115),
      ]);
      expect(neg, isNot(contains("'-1.00")));
    });
    test('BOM on and off', () {
      expect(exporter.export([]).startsWith('﻿'), isFalse);
      expect(exporter.export([], withBom: true).startsWith('﻿'), isTrue);
    });
    test('French header set', () {
      final csv = exporter.export([], locale: BookkeepingCsvLocale.fr);
      expect(
        csv,
        'Date,Fournisseur,Catégorie,Sous-total,TPS,TVQ,Total,Devise,Référence\r\n',
      );
    });
  });
}
