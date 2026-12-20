// Journey J5 acceptance, headless (#1336), v1 scope (owner decision of
// 2026-12-20): a scanned invoice goes in, the app reads it (OCR) and turns it
// into a draft receipt marked "Needs review", a person confirms it (the one
// human approval), and only then does it appear in the CSV export. The real
// desktop action (typing or clicking in another application) is out of v1 and
// is not exercised here; `DesktopControlService` is still covered by its own
// tests.
//
// What is real, and what is not:
//   * REAL — the invoice fixture: a deterministic PNG generated here with
//     dart:ui, decoded back and checked for ink, then passed through the real
//     `OcrEngineService` code path (file check, platform-channel call, trim).
//     The parse into a receipt (`parseReceiptText`), the import into a
//     reviewable draft, confirm, edit, reopen and the CSV export
//     (`BookkeepingService` + `BookkeepingCsvExporter`) are the real code.
//   * STUBBED — Tesseract's pixel read. A headless `flutter test` has no
//     native Tesseract binary, so the `pistisai/ocr_engine` MethodChannel
//     returns the exact text rendered into the fixture. This test therefore
//     does not prove that Tesseract reads a real scan; that is the witnessed
//     run on the published build.
//   * NOT COVERED — the screen itself (file picker, buttons, save dialog).
//     The witnessed run presses them with a screenshot per step.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_csv_exporter.dart';
import 'package:pistisai/services/bookkeeping/bookkeeping_service.dart';
import 'package:pistisai/services/bookkeeping/receipt_parser.dart';
import 'package:pistisai/services/vision/ocr_engine_service.dart';

/// The invoice under test. Deterministic, and its numbers add up:
/// sub-total $40.00, GST 5% = $2.00, QST 9.975% = $3.99, total $45.99.
/// This single string is both what the fixture renders and what the OCR
/// channel returns, so the "read" is exactly the "rendered".
const String invoiceText = 'Boulangerie Soleil\n'
    '123 Rue Principale, Montréal QC\n'
    'Date: 2026-11-28\n'
    'Subtotal 40.00\n'
    'GST 2.00\n'
    'QST 3.99\n'
    'Total 45.99\n';

/// Hard-coded expected values, never re-derived from the code under test.
final DateTime invoiceDate = DateTime(2026, 11, 28);
const int subtotalCents = 4000; // $40.00
const int gstCents = 200; // $2.00
const int qstCents = 399; // $3.99
const int totalCents = 4599; // $45.99
const String vendor = 'Boulangerie Soleil';

/// Renders [invoiceText] into a real PNG and writes it to [dir]. Returns the
/// path. The file is a genuine, decodable PNG containing ink (glyphs), so the
/// `extractText` file check and path handling are exercised for real.
Future<String> writeInvoicePng(Directory dir) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  const width = 900.0;
  const height = 360.0;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    const ui.Rect.fromLTWH(0, 0, width, height),
    ui.Paint()..color = const ui.Color(0xFFFFFFFF),
  );
  final painter = TextPainter(
    text: const TextSpan(
      text: invoiceText,
      style: TextStyle(color: Color(0xFF000000), fontSize: 26, height: 1.4),
    ),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: width - 40);
  painter.paint(canvas, const ui.Offset(20, 20));
  final image = await recorder
      .endRecording()
      .toImage(width.toInt(), height.toInt());
  final bytes =
      (await image.toByteData(format: ui.ImageByteFormat.png))!
          .buffer
          .asUint8List();
  final path = '${dir.path}/invoice.png';
  await File(path).writeAsBytes(bytes);
  return path;
}

void main() {
  late Directory dir;
  late String pngPath;
  final List<String> ocrExtractPaths = <String>[];

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('j5_acceptance_');
    ocrExtractPaths.clear();
    // Stub the one thing that is not automatable headless: the native
    // Tesseract the channel stands in for. It returns the exact rendered text.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('pistisai/ocr_engine'), (
      MethodCall call,
    ) async {
      switch (call.method) {
        case 'ocrInitialize':
          return true;
        case 'ocrExtractText':
        case 'ocrExtractTextMultilingual':
          final args = call.arguments as Map<Object?, Object?>;
          ocrExtractPaths.add(args['imagePath']! as String);
          return invoiceText;
        default:
          return null;
      }
    });
    pngPath = await writeInvoicePng(dir);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('pistisai/ocr_engine'), null);
    await dir.delete(recursive: true);
  });

  Future<BookkeepingService> newService() async {
    final service = BookkeepingService(
      storage: MemoryBookkeepingStorage(),
      reader: OcrEngineReceiptReader(OcrEngineService()),
    );
    await service.load();
    return service;
  }

  /// Imports the invoice image as a draft, as "Import receipts" does.
  Future<BookkeepingService> importedService() async {
    final service = await newService();
    final report = await service.importReceipts({'invoice.png': pngPath});
    expect(report.added, 1);
    return service;
  }

  group('scan: the invoice becomes a draft that needs review', () {
    test('the generated invoice is a real PNG with ink', () async {
      final bytes = await File(pngPath).readAsBytes();
      expect(bytes.sublist(0, 8),
          [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      final decoded = await ui.instantiateImageCodec(bytes);
      final frame = await decoded.getNextFrame();
      final raw =
          await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      var dark = 0;
      for (var i = 0; i < raw!.lengthInBytes; i += 4) {
        final r = raw.getUint8(i);
        final g = raw.getUint8(i + 1);
        final b = raw.getUint8(i + 2);
        if (r < 200 || g < 200 || b < 200) dark++;
      }
      expect(dark, greaterThan(0),
          reason: 'the fixture must contain glyphs, not a blank image');
    });

    test('OCR through the real OcrEngineService returns the invoice text',
        () async {
      final text = await OcrEngineService().extractText(pngPath);
      expect(text, invoiceText.trim());
      expect(ocrExtractPaths, [pngPath],
          reason: 'the channel must be handed the real image path');
    });

    test('the parsed receipt carries vendor, date, GST/QST and total', () {
      final ParsedReceipt p = parseReceiptText(invoiceText);
      expect(p.vendor, vendor);
      expect(p.date, invoiceDate);
      expect(p.totalCents, totalCents);
      expect(p.gstCents, gstCents);
      expect(p.qstCents, qstCents);
    });

    test('the import is an unconfirmed draft with the read values', () async {
      final service = await importedService();
      final entry = service.entries.single;
      expect(entry.confirmed, isFalse, reason: 'shown as "Needs review"');
      expect(service.confirmedCount, 0);
      expect(entry.payee, vendor);
      expect(entry.date, invoiceDate);
      expect(entry.subtotalCents, subtotalCents);
      expect(entry.gstCents, gstCents);
      expect(entry.qstCents, qstCents);
      expect(entry.totalCents, totalCents);
    });
  });

  group('review and confirm: one human approval gates the export', () {
    test('an unconfirmed draft is not in the CSV export', () async {
      final service = await importedService();
      final rows = parseCsvRecords(service.exportConfirmedCsv(), ',');
      expect(rows, hasLength(1), reason: 'header only: nothing confirmed yet');
      expect(rows.first, BookkeepingCsvExporter.headersEn);
    });

    test('confirm -> the CSV export carries the receipt', () async {
      final service = await importedService();
      expect(await service.confirm(service.entries.single.id), isTrue);
      expect(service.confirmedCount, 1);

      final rows = parseCsvRecords(service.exportConfirmedCsv(), ',');
      expect(rows, hasLength(2));
      expect(rows.first, BookkeepingCsvExporter.headersEn);
      final row = rows[1];
      expect(row[0], '2026-11-28');
      expect(row[1], vendor);
      expect(row[2], '5200 - Meals and entertainment');
      expect(row[3], BookkeepingCsvExporter.formatCents(subtotalCents));
      expect(row[4], BookkeepingCsvExporter.formatCents(gstCents));
      expect(row[5], BookkeepingCsvExporter.formatCents(qstCents));
      expect(row[6], BookkeepingCsvExporter.formatCents(totalCents));
      expect(row[7], 'CAD');
    });

    test('reopen takes the receipt out of the export again', () async {
      final service = await importedService();
      final id = service.entries.single.id;
      await service.confirm(id);
      await service.unconfirm(id);
      expect(service.confirmedCount, 0);
      expect(service.exportConfirmedCsv(), isNot(contains(vendor)));
    });

    test('an edit un-confirms, so the person confirms the final values',
        () async {
      final service = await importedService();
      final id = service.entries.single.id;
      await service.confirm(id);
      await service.updateEntry(
          service.entries.single.copyWith(payee: 'Boulangerie Lune'));
      expect(service.entries.single.confirmed, isFalse);
      expect(service.exportConfirmedCsv(), isNot(contains('Boulangerie')));
      await service.confirm(id);
      expect(service.exportConfirmedCsv(), contains('Boulangerie Lune'));
    });

    test('a deleted draft never reaches the export', () async {
      final service = await importedService();
      await service.deleteEntry(service.entries.single.id);
      expect(service.entries, isEmpty);
      expect(service.exportConfirmedCsv(), isNot(contains(vendor)));
    });

    test('confirm refuses a draft with a zero total and exports nothing',
        () async {
      final service = await importedService();
      final id = service.entries.single.id;
      await service.updateEntry(service.entries.single.copyWith(totalCents: 0));
      expect(await service.confirm(id), isFalse);
      expect(service.confirmedCount, 0);
      expect(service.exportConfirmedCsv(), isNot(contains(vendor)));
    });
  });
}
