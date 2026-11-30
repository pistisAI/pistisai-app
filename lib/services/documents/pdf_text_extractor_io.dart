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
      final pages = <String>[];
      for (final page in doc.pages) {
        final raw = await page.loadText();
        final text = raw?.fullText.trim() ?? '';
        if (text.isNotEmpty) pages.add(text);
      }
      if (pages.isEmpty) {
        return PdfTextExtraction(
          PdfExtractionStatus.noTextLayer,
          pageCount: count,
        );
      }
      return PdfTextExtraction(
        PdfExtractionStatus.text,
        text: pages.join('\n\n'),
        pageCount: count,
      );
    } catch (_) {
      // Password protected, damaged or not a PDF.
      return const PdfTextExtraction(PdfExtractionStatus.unreadable);
    } finally {
      await doc?.dispose();
    }
  }
}
