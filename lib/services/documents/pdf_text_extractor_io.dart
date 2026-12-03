import 'dart:io';
import 'dart:typed_data';

import 'package:pdfrx_engine/pdfrx_engine.dart';

import 'pdf_text_extractor.dart';

PdfTextExtractor createPdfTextExtractor() => _PdfiumTextExtractor();

/// PDFium (through `pdfrx_engine`) reading from memory. The PDFium library is
/// bundled at build time; nothing is downloaded and no connection is opened
/// at run time because only [PdfDocument.openData] is used, never a URL.
class _PdfiumTextExtractor implements PdfTextExtractor {
  static Future<void>? _initialized;

  @override
  bool get isSupported => true;

  Future<void> _init() => _initialized ??= pdfrxInitialize(
    tmpPath:
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'pistisai_pdf',
  );

  @override
  Future<PdfTextExtraction> extract(
    Uint8List bytes, {
    int maxPages = 200,
  }) async {
    PdfDocument? doc;
    try {
      await _init();
      doc = await PdfDocument.openData(bytes, sourceName: 'document.pdf');
      final count = doc.pages.length;
      if (count > maxPages) {
        return PdfTextExtraction(
          PdfExtractionStatus.tooManyPages,
          pageCount: count,
        );
      }
      final pages = <PdfTextPage>[];
      for (final page in doc.pages) {
        final raw = await page.loadText();
        pages.add(PdfTextPage(page.pageNumber, raw?.fullText.trim() ?? ''));
      }
      if (pages.every((p) => p.text.isEmpty)) {
        return PdfTextExtraction(
          PdfExtractionStatus.noTextLayer,
          pageCount: count,
        );
      }
      return PdfTextExtraction(
        PdfExtractionStatus.text,
        text: pages.map((p) => p.text).join('\n\n'),
        pageCount: count,
        pageTexts: pages,
      );
    } catch (_) {
      // Password protected, damaged or not a PDF.
      return const PdfTextExtraction(PdfExtractionStatus.unreadable);
    } finally {
      await doc?.dispose();
    }
  }
}