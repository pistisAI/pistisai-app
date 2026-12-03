/// Local PDF text extraction (#1178), reusable for other features that read
/// the person's own PDFs (for example receipts, #1190).
///
/// An extractor only turns PDF bytes into text. It never opens files, never
/// uses the network and keeps nothing: the caller decides which files may be
/// read and what is stored.
library;

import 'dart:typed_data';

import 'pdf_text_extractor_stub.dart'
    if (dart.library.io) 'pdf_text_extractor_io.dart'
    as platform;

/// Why no text came out of a PDF, or that text did.
enum PdfExtractionStatus {
  /// [PdfTextExtraction.text] holds the text layer of the document.
  text,

  /// The document opened but has no text layer, as in a scanned PDF made of
  /// images. Reading it would need OCR, which is not done here.
  noTextLayer,

  /// Password protected, damaged or not a PDF.
  unreadable,

  /// More pages than the caller allowed; nothing was extracted.
  tooManyPages,

  /// This platform cannot extract PDF text (web).
  unsupported,
}

class PdfTextPage {
  final int pageNumber;
  final String text;

  PdfTextPage(this.pageNumber, this.text);
}

class PdfTextExtraction {
  const PdfTextExtraction(this.status, {this.text = '', this.pageCount = 0, this.pageTexts = const []});

  final PdfExtractionStatus status;

  /// Text of all pages in reading order, pages separated by a blank line.
  /// Empty unless [status] is [PdfExtractionStatus.text].
  final String text;

  /// Pages in the document; 0 when it could not be opened.
  final int pageCount;

  /// Text extracted from each page, with page numbers.
  final List<PdfTextPage> pageTexts;
}

/// Extracts text from PDF bytes.
abstract class PdfTextExtractor {
  /// The extractor for this platform.
  factory PdfTextExtractor.create() => platform.createPdfTextExtractor();

  /// False where extraction is not possible (web).
  bool get isSupported;

  /// Extracts the text layer of [bytes]. Does not throw for bad input; see
  /// [PdfExtractionStatus]. A document with more than [maxPages] pages is
  /// not read.
  Future<PdfTextExtraction> extract(Uint8List bytes, {int maxPages = 200});
}
