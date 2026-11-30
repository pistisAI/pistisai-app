import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/documents/pdf_text_extractor.dart';

import '../../helpers/minimal_pdf.dart';

void main() {
  final extractor = PdfTextExtractor.create();

  test('extracts the text layer, pages in order', () async {
    final r = await extractor.extract(
      buildMinimalPdf(['Invoice 4521 for the garden', 'Second page total']),
    );
    expect(r.status, PdfExtractionStatus.text);
    expect(r.pageCount, 2);
    expect(r.text, contains('Invoice 4521 for the garden'));
    expect(r.text.indexOf('Invoice'), lessThan(r.text.indexOf('Second page')));
  });

  test('a page with no text object is reported as no text layer', () async {
    final r = await extractor.extract(buildMinimalPdf([null]));
    expect(r.status, PdfExtractionStatus.noTextLayer);
    expect(r.text, isEmpty);
    expect(r.pageCount, 1);
  });

  test('garbage bytes are unreadable, not an exception', () async {
    final r = await extractor.extract(Uint8List.fromList([1, 2, 3, 4]));
    expect(r.status, PdfExtractionStatus.unreadable);
  });

  test('more pages than allowed are not read', () async {
    final r = await extractor.extract(
      buildMinimalPdf(['a', 'b', 'c']),
      maxPages: 2,
    );
    expect(r.status, PdfExtractionStatus.tooManyPages);
    expect(r.text, isEmpty);
  });

  test('extraction creates no HttpClient', () async {
    final guard = _NoHttpOverrides();
    await HttpOverrides.runWithHttpOverrides(() async {
      final r = await extractor.extract(buildMinimalPdf(['offline text']));
      expect(r.status, PdfExtractionStatus.text);
    }, guard);
    expect(guard.created, 0);
  });
}

class _NoHttpOverrides extends HttpOverrides {
  int created = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    created++;
    throw StateError('HttpClient created during PDF extraction');
  }
}
