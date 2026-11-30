import 'dart:typed_data';

import 'pdf_text_extractor.dart';

/// Web: no PDF text extraction.
PdfTextExtractor createPdfTextExtractor() => const _UnsupportedExtractor();

class _UnsupportedExtractor implements PdfTextExtractor {
  const _UnsupportedExtractor();

  @override
  bool get isSupported => false;

  @override
  Future<PdfTextExtraction> extract(
    Uint8List bytes, {
    int maxPages = 200,
  }) async => const PdfTextExtraction(PdfExtractionStatus.unsupported);
}
