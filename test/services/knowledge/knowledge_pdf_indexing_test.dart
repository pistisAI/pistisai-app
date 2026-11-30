// PDF text indexing for the business knowledge layer (#1178): text PDFs are
// indexed and searchable, scanned PDFs are skipped with a reason, PDFs outside
// the permitted folders are never read, and extraction opens no connection.
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/documents/pdf_text_extractor.dart';
import 'package:pistisai/services/knowledge/knowledge_base_service.dart';
import 'package:pistisai/services/knowledge/knowledge_file_system.dart';

import '../../helpers/minimal_pdf.dart';

/// Records every path read from disk, delegating to the real file system.
class _SpyFileSystem implements KnowledgeFileSystem {
  final KnowledgeFileSystem _inner = KnowledgeFileSystem.create();
  final List<String> reads = [];

  @override
  bool get isSupported => _inner.isSupported;
  @override
  String get separator => _inner.separator;
  @override
  Future<String?> resolveRealPath(String path) => _inner.resolveRealPath(path);
  @override
  Stream<KnowledgeFileInfo> listFiles(String realRoot) =>
      _inner.listFiles(realRoot);
  @override
  Future<List<int>?> readBytes(String realPath, {required int maxBytes}) {
    reads.add(realPath);
    return _inner.readBytes(realPath, maxBytes: maxBytes);
  }
}

/// Counts extractions, delegating to the real PDFium extractor.
class _CountingExtractor implements PdfTextExtractor {
  final PdfTextExtractor _inner = PdfTextExtractor.create();
  int calls = 0;

  @override
  bool get isSupported => _inner.isSupported;

  @override
  Future<PdfTextExtraction> extract(Uint8List bytes, {int maxPages = 200}) {
    calls++;
    return _inner.extract(bytes, maxPages: maxPages);
  }
}

class _NoHttpOverrides extends HttpOverrides {
  int created = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    created++;
    throw StateError('HttpClient created while indexing PDFs');
  }
}

void main() {
  late Directory tmp;
  late Directory docs;
  late Directory sibling;
  late LocalBrain brain;
  late _SpyFileSystem fs;
  late _CountingExtractor extractor;
  late KnowledgeBaseService service;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('knowledge_pdf_test_');
    docs = await Directory('${tmp.path}/docs').create();
    sibling = await Directory('${tmp.path}/docs-private').create();
    brain = LocalBrain.withExecutor(NativeDatabase.memory());
    fs = _SpyFileSystem();
    extractor = _CountingExtractor();
    service = KnowledgeBaseService(
      brain: brain,
      fileSystem: fs,
      pdfExtractor: extractor,
    );
  });

  tearDown(() async {
    await brain.close();
    await tmp.delete(recursive: true);
  });

  Future<int> count(String table) async {
    final row = await brain
        .customSelect('SELECT COUNT(*) AS c FROM "$table"')
        .getSingle();
    return row.read<int>('c');
  }

  test('a text PDF is indexed and searchable with path and position', () async {
    await File('${docs.path}/lease.pdf')
        .writeAsBytes(buildMinimalPdf(['Lease renewal clause for the garden']));
    await service.addFolder(docs.path);
    final report = await service.indexAll();
    expect(report.indexed, 1);
    expect(report.skippedNoTextLayer, 0);

    final hits = (await service.search('renewal')).results;
    expect(hits, hasLength(1));
    expect(hits.single.filePath, endsWith('docs/lease.pdf'));
    expect(hits.single.text, contains('Lease renewal clause'));
    expect(hits.single.startOffset, 0);
    expect(hits.single.endOffset, greaterThan(0));

    final status = (await service.folderStatuses()).single;
    expect(status.fileCount, 1);
    expect(status.noTextLayerFiles, isEmpty);
    final mime = await brain
        .customSelect('SELECT mime_type FROM file_index')
        .getSingle();
    expect(mime.read<String>('mime_type'), 'application/pdf');
  });

  test(
    'a PDF with no text layer is skipped and reported, not indexed',
    () async {
      await File('${docs.path}/scan.pdf').writeAsBytes(buildMinimalPdf([null]));
      await service.addFolder(docs.path);
      final report = await service.indexAll();
      expect(report.indexed, 0);
      expect(report.skippedNoTextLayer, 1);
      expect(await count('knowledge_chunks'), 0);

      final status = (await service.folderStatuses()).single;
      expect(status.fileCount, 0);
      expect(status.noTextLayerFiles, hasLength(1));
      expect(status.noTextLayerFiles.single, endsWith('docs/scan.pdf'));

      // Unchanged on the next run: not extracted again, still listed.
      final callsBefore = extractor.calls;
      final again = await service.indexAll();
      expect(again.skippedUnchanged, 1);
      expect(extractor.calls, callsBefore);
      expect(
        (await service.folderStatuses()).single.noTextLayerFiles,
        hasLength(1),
      );
    },
  );

  test('a damaged PDF is skipped as unreadable and leaves no rows', () async {
    await File('${docs.path}/broken.pdf').writeAsString('%PDF- not a pdf');
    await service.addFolder(docs.path);
    final report = await service.indexAll();
    expect(report.skippedUnreadable, 1);
    expect(report.indexed, 0);
    expect(await count('file_index'), 0);
  });

  test('a PDF that gains a text layer replaces the no-text row', () async {
    final file = File('${docs.path}/doc.pdf');
    await file.writeAsBytes(buildMinimalPdf([null]));
    await service.addFolder(docs.path);
    await service.indexAll();
    await file.writeAsBytes(buildMinimalPdf(['Now with invoice text']));
    final report = await service.indexAll();
    expect(report.indexed, 1);
    expect((await service.search('invoice')).results, hasLength(1));
    expect((await service.folderStatuses()).single.noTextLayerFiles, isEmpty);
    expect(await count('file_index'), 1);
  });

  test('PDFs outside the permitted folders are never read', () async {
    await File('${docs.path}/inside.pdf')
        .writeAsBytes(buildMinimalPdf(['inside invoice']));
    final outside = File('${sibling.path}/secret.pdf');
    await outside.writeAsBytes(buildMinimalPdf(['secret invoice']));
    final outsideReal = await outside.resolveSymbolicLinks();
    // A link inside the permitted folder that points at the outside PDF.
    await Link('${docs.path}/link.pdf').create(outside.path);

    await service.addFolder(docs.path);
    final report = await service.indexAll();

    expect(report.indexed, 1);
    expect(extractor.calls, 1);
    expect(fs.reads, isNot(contains(outsideReal)));
    expect(fs.reads.where((p) => p.contains('docs-private')), isEmpty);
    expect((await service.search('secret')).results, isEmpty);
    expect((await service.search('inside')).results, hasLength(1));
  });

  test('a PDF over the size limit is not read or extracted', () async {
    final pdf = buildMinimalPdf(['invoice']);
    final limited = KnowledgeBaseService(
      brain: brain,
      fileSystem: fs,
      pdfExtractor: extractor,
      limits: KnowledgeLimits(maxFileBytes: pdf.length - 1),
    );
    await File('${docs.path}/big.pdf').writeAsBytes(pdf);
    await limited.addFolder(docs.path);
    final report = await limited.indexAll();
    expect(report.skippedTooLarge, 1);
    expect(extractor.calls, 0);
    expect(fs.reads, isEmpty);
  });

  test('a PDF over the page limit is skipped as too large', () async {
    final limited = KnowledgeBaseService(
      brain: brain,
      fileSystem: fs,
      pdfExtractor: extractor,
      limits: const KnowledgeLimits(maxPdfPages: 1),
    );
    await File('${docs.path}/long.pdf')
        .writeAsBytes(buildMinimalPdf(['page one', 'page two']));
    await limited.addFolder(docs.path);
    final report = await limited.indexAll();
    expect(report.skippedTooLarge, 1);
    expect(report.indexed, 0);
    expect(await count('file_index'), 0);
  });

  test(
    'removing the folder deletes PDF rows, including no-text ones',
    () async {
      await File('${docs.path}/a.pdf')
          .writeAsBytes(buildMinimalPdf(['invoice text']));
      await File('${docs.path}/scan.pdf').writeAsBytes(buildMinimalPdf([null]));
      await service.addFolder(docs.path);
      await service.indexAll();
      expect(await count('file_index'), 2);
      expect(await service.removeFolder(docs.path), isTrue);
      expect(await count('file_index'), 0);
      expect(await count('knowledge_chunks'), 0);
    },
  );

  test('indexing PDFs creates no HttpClient', () async {
    await File('${docs.path}/a.pdf')
        .writeAsBytes(buildMinimalPdf(['offline invoice']));
    await File('${docs.path}/scan.pdf').writeAsBytes(buildMinimalPdf([null]));
    await service.addFolder(docs.path);
    final guard = _NoHttpOverrides();
    await HttpOverrides.runWithHttpOverrides(() async {
      final report = await service.indexAll();
      expect(report.indexed, 1);
      expect(report.skippedNoTextLayer, 1);
      expect((await service.search('offline')).results, hasLength(1));
    }, guard);
    expect(guard.created, 0);
  });
}
