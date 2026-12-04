// Page numbers in PDF search results (#1427): a chunk that comes from a PDF
// page is indexed with that page, surfaces it on the search result, and the
// citation shown to the user names the page.
//
// What is real: ingestion (a real PDF written by `buildMinimalPdf`), indexing
// (KnowledgeBaseService.indexAll), and retrieval (KnowledgeBaseService.search).
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/documents/pdf_text_extractor.dart';
import 'package:pistisai/services/knowledge/knowledge_base_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/minimal_pdf.dart';

/// Wraps the real PDF extractor and prepends a run of NUL bytes to page 1
/// of the result. PDFium emits NUL bytes for some encoding glitches; without
/// the fix in [KnowledgeBaseService.indexAll] the page-offset table measured
/// `page.text.length` before NUL stripping, which skewed the per-page start
/// offsets and attributed chunks to the page before the one their text
/// actually sits on (#1427). The NUL run is wide enough (50 bytes) that
/// the chunker's single chunk in the regression test has its midpoint
/// safely inside the gap between the buggy and the correct page boundary.
class _NulPageOneExtractor implements PdfTextExtractor {
  _NulPageOneExtractor(this._inner);

  final PdfTextExtractor _inner;

  static const int _nulsPerPage = 50;

  @override
  bool get isSupported => _inner.isSupported;

  @override
  Future<PdfTextExtraction> extract(
    Uint8List bytes, {
    int maxPages = 200,
  }) async {
    final result = await _inner.extract(bytes, maxPages: maxPages);
    if (result.status != PdfExtractionStatus.text) return result;
    if (result.pageTexts.isEmpty) return result;
    final nulRun = '\u0000' * _nulsPerPage;
    final first = result.pageTexts.first;
    final nulFirst = PdfTextPage(
      first.pageNumber,
      '$nulRun${first.text}',
    );
    return PdfTextExtraction(
      result.status,
      text: '$nulRun${result.text}',
      pageCount: result.pageCount,
      pageTexts: [nulFirst, ...result.pageTexts.skip(1)],
    );
  }
}

void main() {
  late Directory tmp;
  late Directory docs;
  late LocalBrain brain;
  late KnowledgeBaseService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tmp = await Directory.systemTemp.createTemp('pdf_page_citation_test_');
    docs = await Directory('${tmp.path}/docs').create();
    brain = LocalBrain.withExecutor(NativeDatabase.memory());
    service = KnowledgeBaseService(brain: brain);
  });

  tearDown(() async {
    await brain.close();
    await tmp.delete(recursive: true);
  });

  test('PDF search results include page numbers when available', () async {
    // Three pages, each short enough to fit in a single chunk, separated
    // by paragraph breaks so the chunker cuts at the page boundaries. The
    // chunker keeps its overlap at page boundaries, so the page-2 chunk's
    // start offset sits inside page 2.
    final pdfBytes = buildMinimalPdf([
      'Cover page. Pricing summary follows on the next page.',
      'Quarterly rent nine hundred dollars. The invoice total is 4200.',
      'Closing remarks and signatures.',
    ]);
    final pdfFile = File('${docs.path}/test.pdf');
    await pdfFile.writeAsBytes(pdfBytes);

    await service.addFolder(docs.path);
    final report = await service.indexAll();
    expect(report.indexed, 1);

    final response = await service.search('invoice');
    expect(response.results, isNotEmpty);
    for (final result in response.results) {
      expect(
        result.pageNumber,
        isNotNull,
        reason: 'Page number should be present for PDF search results',
      );
      expect(
        result.pageNumber,
        greaterThan(0),
        reason: 'Page number should be a positive integer',
      );
    }
    // The "invoice total is 4200" text lives on page 2; the chunk that
    // carries it must report page 2 (its midpoint sits in page 2, even
    // though the chunk's start overlaps the tail of page 1).
    final hit = response.results.firstWhere((r) => r.text.contains('4200'));
    expect(hit.pageNumber, 2);
  });

  test(
      'a PDF whose page 1 contains NUL bytes still attributes the chunk '
      'after them to page 2 (#1427)', () async {
    // A short page 1 plus a longer page 2 whose midpoint sits in the gap
    // between the buggy page boundary (unstripped page 1 length) and the
    // correct one (NUL-stripped page 1 length). Without the fix in
    // [KnowledgeBaseService.indexAll] the chunker's single chunk gets
    // attributed to page 1 instead of page 2.
    final nulService = KnowledgeBaseService(
      brain: brain,
      pdfExtractor: _NulPageOneExtractor(PdfTextExtractor.create()),
    );

    final pdfBytes = buildMinimalPdf([
      'page one.',
      'the invoice total is 4200 dollars.\n',
    ]);
    final pdfFile = File('${docs.path}/nul-test.pdf');
    await pdfFile.writeAsBytes(pdfBytes);

    await nulService.addFolder(docs.path);
    final report = await nulService.indexAll();
    expect(report.indexed, 1);

    final response = await nulService.search('invoice');
    expect(response.results, isNotEmpty);
    // The only chunk holds page 2's text (with NUL bytes from page 1
    // stripped out of the joined text by the indexing pipeline). The page
    // attribution must follow the bytes the chunker sees.
    final hit = response.results.firstWhere((r) => r.text.contains('4200'));
    expect(
      hit.pageNumber,
      2,
      reason: 'a chunk whose midpoint sits in the gap left by NUL bytes '
          'on page 1 must be attributed to page 2, not page 1',
    );
  });

  group('pageForSpan maps a chunk to the page its midpoint sits on', () {
    test('a chunk after a NUL byte inside page 1 maps to page 2', () {
      // Same setup as the integration test, but in isolation so the
      // assertion does not depend on chunking. Page 1 carries NUL bytes
      // (unstripped length 5); stripping leaves 3 chars. The buggy code
      // measured the page-offset table with unstripped lengths; the fixed
      // code uses stripped lengths so chunk (4, 8) — whose midpoint 6
      // sits on page 2 — is correctly attributed.
      final pageTexts = [
        PdfTextPage(1, 'a\u0000b\u0000c'), // unstripped length 5
        PdfTextPage(2, 'page two content here'),
      ];
      // Fixed path: page texts already NUL-stripped, pageStarts computed
      // from those stripped lengths.
      final strippedPageTexts = [
        PdfTextPage(1, 'abc'),
        PdfTextPage(2, 'page two content here'),
      ];
      final pageStarts = <int>[];
      var cursor = 0;
      for (final page in strippedPageTexts) {
        pageStarts.add(cursor);
        cursor += page.text.length + 2;
      }
      // pageStarts == [0, 5]. The chunk (4, 8) — midpoint 6 — sits past
      // the page-2 boundary at 5 and must read as page 2.
      expect(pageStarts[1], 5);
      expect(
        KnowledgeBaseService.pageForSpan(
          pageStarts: pageStarts,
          pageTexts: pageTexts,
          start: 4,
          end: 8,
        ),
        2,
      );
    });

    test('the buggy offset table would have attributed the same chunk to '
        'page 1 (the regression the fix prevents)', () {
      // Same data, but the page-offset table is built from unstripped
      // lengths — the bug. pageStarts[1] = 5 + 2 = 7. Midpoint 6 < 7,
      // so the chunk is misattributed to page 1.
      final pageTexts = [
        PdfTextPage(1, 'a\u0000b\u0000c'),
        PdfTextPage(2, 'page two content here'),
      ];
      final pageStarts = <int>[];
      var cursor = 0;
      for (final page in pageTexts) {
        pageStarts.add(cursor);
        cursor += page.text.length + 2; // unstripped: bug
      }
      expect(pageStarts[1], 7);
      expect(
        KnowledgeBaseService.pageForSpan(
          pageStarts: pageStarts,
          pageTexts: pageTexts,
          start: 4,
          end: 8,
        ),
        1,
        reason: 'documenting the regression: a chunk whose midpoint sits '
            'in the gap left by NUL bytes is attributed to the wrong page',
      );
    });

    test('null when there are no pages', () {
      expect(
        KnowledgeBaseService.pageForSpan(
          pageStarts: const [],
          pageTexts: const [],
          start: 0,
          end: 10,
        ),
        isNull,
      );
    });
  });
}
