import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/documents/pdf_text_extractor.dart';
import 'package:pistisai/services/knowledge/knowledge_base_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    // Create a mock PDF with multiple pages
    final pdfBytes = _createMultiPagePdf();
    final pdfFile = File('${docs.path}/test.pdf');
    await pdfFile.writeAsBytes(pdfBytes);

    // Add folder and index the PDF
    await service.addFolder(docs.path);
    await service.indexAll();

    // Perform a search that should return results with page numbers
    final response = await service.search('test');

    // Verify that page numbers are included in the results
    expect(response.results, isNotEmpty);
    for (final result in response.results) {
      // Page number should be present for PDF results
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
  });
}

// Helper function to create a simple multi-page PDF for testing
Uint8List _createMultiPagePdf() {
  // In a real implementation, this would generate actual PDF bytes
  // For this test, we're just returning dummy bytes to simulate a PDF file
  return Uint8List.fromList([
    0x25,
    0x50,
    0x44,
    0x46,
    0x2d,
    0x31,
    0x2e,
    0x34,
  ]); // %PDF-1.4 header
}
