// Page numbers in PDF search results (#1427): a chunk that comes from a PDF
// page is indexed with that page, surfaces it on the search result, and the
// citation shown to the user names the page.
//
// What is real: ingestion (a real PDF written by `buildMinimalPdf`), indexing
// (KnowledgeBaseService.indexAll), and retrieval (KnowledgeBaseService.search).
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/knowledge/knowledge_base_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/minimal_pdf.dart';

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
}
