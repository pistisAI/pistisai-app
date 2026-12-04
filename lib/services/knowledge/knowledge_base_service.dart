/// Business knowledge layer v1 (#1178): permissioned local folders, local
/// indexing, optional loopback embeddings and cited search.
///
/// What it does:
///  * only folders the person added are read; each is stored by its resolved
///    real path, and every file must resolve (symlinks followed) to a path
///    under that root, so sibling folders and symlink escapes are never read;
///  * indexes `.txt`, `.md` and `.markdown` files, and the text layer of `.pdf`
///    files (read in memory by [PdfTextExtractor], no OCR), into `file_index`
///    and `knowledge_chunks` in the local brain; a PDF without a text layer
///    is recorded in `file_index` with no chunks and shown as skipped;
///  * skips files whose SHA-256 content hash is unchanged;
///  * stores a chunk embedding, with the model that made it, only when a
///    loopback embedding client is set (found by [embeddingDetector]: Ollama
///    or LM Studio on this machine), otherwise search is keyword search;
///  * re-embeds a file whose chunks were embedded by another model, and uses
///    vectors for search only when every passage has one from the current
///    model, so vectors of different models are never mixed;
///  * makes no network request by itself: the only network paths are the
///    loopback-only detector and embedding client.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/documents/pdf_text_extractor.dart';
import 'package:pistisai/services/knowledge/knowledge_embedding_client.dart';
import 'package:pistisai/services/knowledge/knowledge_embedding_detector.dart';
import 'package:pistisai/services/knowledge/knowledge_file_system.dart';

/// Result of adding a folder.
enum KnowledgeAddResult {
  added,
  alreadyPermitted,
  notAvailable,
  notFound,

  /// The folder contains, or is inside, a folder that is already permitted.
  overlaps,
}

/// How a search was answered, so the UI can say so.
enum KnowledgeSearchMode { keyword, semantic }

/// Size and count limits for indexing.
class KnowledgeLimits {
  const KnowledgeLimits({
    this.maxFileBytes = 1024 * 1024,
    this.maxFilesPerFolder = 2000,
    this.chunkChars = 1000,
    this.chunkOverlapChars = 100,
    this.maxPdfPages = 200,
  });

  final int maxFileBytes;
  final int maxFilesPerFolder;
  final int chunkChars;
  final int chunkOverlapChars;

  /// A PDF with more pages is skipped (counted as too large).
  final int maxPdfPages;
}

/// What an indexing run did.
class KnowledgeIndexReport {
  const KnowledgeIndexReport({
    this.indexed = 0,
    this.skippedUnchanged = 0,
    this.skippedTooLarge = 0,
    this.skippedOutsideFolder = 0,
    this.skippedOverLimit = 0,
    this.removed = 0,
    this.chunksEmbedded = 0,
    this.skippedNoTextLayer = 0,
    this.skippedUnreadable = 0,
  });

  final int indexed;
  final int skippedUnchanged;
  final int skippedTooLarge;
  final int skippedOutsideFolder;
  final int skippedOverLimit;
  final int removed;
  final int chunksEmbedded;

  /// PDFs that opened but have no text layer (scanned); not indexed.
  final int skippedNoTextLayer;

  /// PDFs that are password protected or damaged; not indexed.
  final int skippedUnreadable;

  KnowledgeIndexReport operator +(KnowledgeIndexReport o) =>
      KnowledgeIndexReport(
        indexed: indexed + o.indexed,
        skippedUnchanged: skippedUnchanged + o.skippedUnchanged,
        skippedTooLarge: skippedTooLarge + o.skippedTooLarge,
        skippedOutsideFolder: skippedOutsideFolder + o.skippedOutsideFolder,
        skippedOverLimit: skippedOverLimit + o.skippedOverLimit,
        removed: removed + o.removed,
        chunksEmbedded: chunksEmbedded + o.chunksEmbedded,
        skippedNoTextLayer: skippedNoTextLayer + o.skippedNoTextLayer,
        skippedUnreadable: skippedUnreadable + o.skippedUnreadable,
      );
}

/// One citable search hit.
class KnowledgeSearchResult {
  const KnowledgeSearchResult({
    required this.text,
    required this.filePath,
    required this.chunkIndex,
    required this.startOffset,
    required this.endOffset,
    required this.score,
    this.pageNumber,
  });

  /// Chunk text.
  final String text;

  /// Real path of the source file.
  final String filePath;
  final int chunkIndex;

  /// Character offsets of the chunk in the decoded file.
  final int startOffset;
  final int endOffset;
  final double score;

  /// Page number in the source document (PDF), if applicable.
  final int? pageNumber;
}

class KnowledgeSearchResponse {
  const KnowledgeSearchResponse({required this.mode, required this.results});
  final KnowledgeSearchMode mode;
  final List<KnowledgeSearchResult> results;
}

/// What is indexed for one permitted folder, read from the local index.
class KnowledgeFolderStatus {
  const KnowledgeFolderStatus({
    required this.path,
    required this.fileCount,
    required this.chunkCount,
    this.lastIndexedAt,
    this.noTextLayerFiles = const [],
  });

  final String path;

  /// Files with indexed text; PDFs without a text layer are not counted.
  final int fileCount;
  final int chunkCount;

  /// When a file of this folder was last (re)indexed; null if none yet.
  /// Unchanged files are skipped, so this is the last run that changed
  /// something, not necessarily the last run.
  final DateTime? lastIndexedAt;

  /// Real paths of PDFs in this folder that have no text layer (scanned) and
  /// so are not searchable. Read from the local index, so it survives runs
  /// that skip them as unchanged.
  final List<String> noTextLayerFiles;
}

/// Which search the knowledge layer will use, for the settings screen.
class KnowledgeSearchStatus {
  const KnowledgeSearchStatus({
    required this.mode,
    this.provider,
    this.model,
    this.embeddedChunks = 0,
    this.totalChunks = 0,
  });

  /// [KnowledgeSearchMode.semantic] only when a local embedding model is in
  /// use and every passage has a vector from it.
  final KnowledgeSearchMode mode;

  /// The local server in use; null when none was found or it was set by hand.
  final KnowledgeEmbeddingProvider? provider;

  /// The embedding model in use; null when searching by keywords only.
  final String? model;

  /// Passages in permitted folders with a vector from [model], and all passages.
  final int embeddedChunks;
  final int totalChunks;

  /// A model is in use but some passages still need a re-index to be embedded.
  bool get partial => model != null && mode == KnowledgeSearchMode.keyword;
}

class KnowledgeBaseService {
  KnowledgeBaseService({
    required this._brain,
    KnowledgeFileSystem? fileSystem,
    KnowledgeEmbeddingClient? embeddingClient,
    this.embeddingDetector,
    PdfTextExtractor? pdfExtractor,
    this.limits = const KnowledgeLimits(),
  })  : _fs = fileSystem ?? KnowledgeFileSystem.create(),
        _embeddings = embeddingClient,
        _pdf = pdfExtractor ?? PdfTextExtractor.create();

  static const Set<String> indexedExtensions = {'txt', 'md', 'markdown', 'pdf'};

  /// `file_index.mime_type` of PDFs. A PDF row with no chunks is a PDF that
  /// has no text layer.
  static const String pdfMimeType = 'application/pdf';

  final LocalBrain _brain;
  final KnowledgeFileSystem _fs;
  final PdfTextExtractor _pdf;
  final KnowledgeLimits limits;

  /// Looks for a local embedding model; null means never look (keyword search
  /// only). The app passes [detectLoopbackEmbedding].
  final KnowledgeEmbeddingDetector? embeddingDetector;
  KnowledgeEmbeddingClient? _embeddings;
  KnowledgeEmbeddingSelection? _selection;
  Future<void>? _detecting;

  /// Set when an embedding call failed in the current indexing run: the rest
  /// of the run stores no vectors instead of waiting for every timeout.
  bool _embeddingFailed = false;

  /// False on web: the feature is hidden there.
  bool get isSupported => _fs.isSupported;

  /// Search mode the UI should show for the current configuration.
  KnowledgeSearchMode get searchMode => _embeddings == null
      ? KnowledgeSearchMode.keyword
      : KnowledgeSearchMode.semantic;

  /// Set or clear the loopback embedding client.
  void setEmbeddingClient(KnowledgeEmbeddingClient? client) {
    _embeddings = client;
    _selection = null;
  }

  /// The local embedding server in use, if it was found by the detector.
  KnowledgeEmbeddingProvider? get embeddingProvider => _selection?.provider;

  /// The embedding model in use, null when searching by keywords only.
  String? get embeddingModel => _embeddings?.model;

  /// Asks [embeddingDetector] for a local embedding model and uses it, or
  /// clears the client when none answers. Never throws; with no detector or
  /// on web it does nothing. Concurrent calls share one detection.
  Future<void> refreshEmbeddingSource() {
    final detector = embeddingDetector;
    if (detector == null || !isSupported) return Future<void>.value();
    return _detecting ??= () async {
      try {
        KnowledgeEmbeddingSelection? found;
        try {
          found = await detector();
        } catch (_) {
          found = null;
        }
        if (found == null) {
          setEmbeddingClient(null);
        } else if (!found.sameAs(_selection)) {
          _embeddings = found.client;
          _selection = found;
        }
      } finally {
        _detecting = null;
      }
    }();
  }

  /// What search will do now, and how many passages already have a vector
  /// from the model in use.
  Future<KnowledgeSearchStatus> searchStatus() async {
    final client = _embeddings;
    if (client == null) {
      return const KnowledgeSearchStatus(mode: KnowledgeSearchMode.keyword);
    }
    final chunks = await _permittedChunks();
    final embedded = chunks.where((c) => _hasVectorFrom(c, client)).length;
    return KnowledgeSearchStatus(
      mode: embedded == chunks.length
          ? KnowledgeSearchMode.semantic
          : KnowledgeSearchMode.keyword,
      provider: _selection?.provider,
      model: client.model,
      embeddedChunks: embedded,
      totalChunks: chunks.length,
    );
  }

  static bool _hasVectorFrom(
          KnowledgeChunk c, KnowledgeEmbeddingClient client) =>
      c.embedding != null && c.embeddingModel == client.model;

  Future<List<KnowledgeChunk>> _permittedChunks() async {
    final permitted = (await listFolders()).toSet();
    return (await _brain.select(_brain.knowledgeChunks).get())
        .where((c) => permitted.contains(c.folderPath))
        .toList();
  }

  /// True when a file's passages need (re-)embedding with the current model:
  /// no vector yet, or a vector made by another model.
  Future<bool> _needsEmbeddings(String real) async {
    final client = _embeddings;
    if (client == null || _embeddingFailed) return false;
    final rows = await (_brain.select(_brain.knowledgeChunks)
          ..where((t) => t.filePath.equals(real)))
        .get();
    return rows.any((c) => !_hasVectorFrom(c, client));
  }

  // ------------------------------------------------------------ permission

  Future<List<String>> listFolders() async {
    final rows = await (_brain.select(_brain.knowledgeFolders)
          ..orderBy([(t) => OrderingTerm.asc(t.path)]))
        .get();
    return [for (final r in rows) r.path];
  }

  /// File and passage counts per permitted folder.
  Future<List<KnowledgeFolderStatus>> folderStatuses() async {
    final folders = await listFolders();
    final files = await _brain.select(_brain.fileIndex).get();
    final chunks = await _brain.select(_brain.knowledgeChunks).get();
    final out = <KnowledgeFolderStatus>[];
    for (final root in folders) {
      final inFolder = files.where((f) => isWithin(root, f.path)).toList();
      final withChunks = <String>{
        for (final c in chunks)
          if (c.folderPath == root) c.filePath,
      };
      final noText = [
        for (final f in inFolder)
          if (f.mimeType == pdfMimeType && !withChunks.contains(f.path)) f.path,
      ]..sort();
      final own = [
        for (final f in inFolder)
          if (!noText.contains(f.path)) f,
      ];
      DateTime? last;
      for (final f in own) {
        if (last == null || f.indexedAt.isAfter(last)) last = f.indexedAt;
      }
      out.add(KnowledgeFolderStatus(
        path: root,
        fileCount: own.length,
        chunkCount: chunks.where((c) => c.folderPath == root).length,
        lastIndexedAt: last,
        noTextLayerFiles: noText,
      ));
    }
    return out;
  }

  Future<KnowledgeAddResult> addFolder(String path) async {
    if (!isSupported) return KnowledgeAddResult.notAvailable;
    final real = await _fs.resolveRealPath(path);
    if (real == null) return KnowledgeAddResult.notFound;
    final root = _trimSeparator(real);
    final existing = await listFolders();
    if (existing.contains(root)) return KnowledgeAddResult.alreadyPermitted;
    for (final other in existing) {
      if (isWithin(other, root) || isWithin(root, other)) {
        return KnowledgeAddResult.overlaps;
      }
    }
    await _brain.into(_brain.knowledgeFolders).insert(
          KnowledgeFoldersCompanion.insert(path: root),
        );
    return KnowledgeAddResult.added;
  }

  /// Revokes a folder and deletes every index row that came from it.
  /// Returns false when the folder was not permitted.
  Future<bool> removeFolder(String path) async {
    final folders = await listFolders();
    String? root = folders.contains(_trimSeparator(path))
        ? _trimSeparator(path)
        : null;
    if (root == null && isSupported) {
      final real = await _fs.resolveRealPath(path);
      if (real != null && folders.contains(_trimSeparator(real))) {
        root = _trimSeparator(real);
      }
    }
    if (root == null) return false;
    final target = root;
    await _brain.transaction(() async {
      await _deleteIndexRows(target);
      await (_brain.delete(_brain.knowledgeFolders)
            ..where((t) => t.path.equals(target)))
          .go();
    });
    return true;
  }

  Future<void> _deleteIndexRows(String root) async {
    await (_brain.delete(_brain.knowledgeChunks)
          ..where((t) => t.folderPath.equals(root)))
        .go();
    final files = await _brain.select(_brain.fileIndex).get();
    for (final f in files) {
      if (isWithin(root, f.path)) {
        await (_brain.delete(_brain.fileIndex)
              ..where((t) => t.path.equals(f.path)))
            .go();
      }
    }
  }

  // -------------------------------------------------------------- indexing

  Future<KnowledgeIndexReport> indexAll() async {
    _embeddingFailed = false;
    var total = const KnowledgeIndexReport();
    for (final root in await listFolders()) {
      total = total + await _indexFolder(root);
    }
    return total;
  }

  /// Indexes one permitted folder. Throws [StateError] for a folder that was
  /// not added, or whose real path changed since it was added.
  Future<KnowledgeIndexReport> indexFolder(String root) {
    _embeddingFailed = false;
    return _indexFolder(root);
  }

  Future<KnowledgeIndexReport> _indexFolder(String root) async {
    if (!isSupported) return const KnowledgeIndexReport();
    final folders = await listFolders();
    if (!folders.contains(root)) {
      throw StateError('Folder is not permitted.');
    }
    final realRoot = await _fs.resolveRealPath(root);
    if (realRoot == null || _trimSeparator(realRoot) != root) {
      // Gone, or now points somewhere else (for example a swapped symlink).
      throw StateError('Folder no longer resolves to the permitted path.');
    }

    var indexed = 0, unchanged = 0, tooLarge = 0, outside = 0, over = 0;
    var embedded = 0, noTextLayer = 0, unreadable = 0;
    final seen = <String>{};

    // Sorted by path (case-sensitive) so that, when the file-count limit
    // applies, every machine indexes the same subset whatever the listing
    // order of the file system.
    final candidates = <KnowledgeFileInfo>[];
    await for (final info in _fs.listFiles(root)) {
      if (indexedExtensions.contains(_extension(info.path))) {
        candidates.add(info);
      }
    }
    candidates.sort((a, b) => a.path.compareTo(b.path));

    for (final info in candidates) {
      final real = await _fs.resolveRealPath(info.path);
      if (real == null || !isWithin(root, real)) {
        outside++;
        continue;
      }
      if (info.size > limits.maxFileBytes) {
        tooLarge++;
        continue;
      }
      if (seen.length >= limits.maxFilesPerFolder) {
        over++;
        continue;
      }
      final bytes = await _fs.readBytes(real, maxBytes: limits.maxFileBytes);
      if (bytes == null) {
        tooLarge++;
        continue;
      }
      seen.add(real);
      final hash = sha256.convert(bytes).toString();
      final existing = await (_brain.select(_brain.fileIndex)
            ..where((t) => t.path.equals(real)))
          .getSingleOrNull();
      if (existing != null &&
          existing.contentHash == hash &&
          !await _needsEmbeddings(real)) {
        unchanged++;
        continue;
      }
      final isPdf = _extension(real) == 'pdf';
      var text = '';
      List<PdfTextPage> pageTexts = [];
      if (isPdf) {
        final extraction = await _pdf.extract(
          Uint8List.fromList(bytes),
          maxPages: limits.maxPdfPages,
        );
        switch (extraction.status) {
          case PdfExtractionStatus.text:
            // Strip NUL bytes from the joined text and from each page's text
            // before the page-offset table is computed (#1427). The joined
            // text is built from `pageTexts`, so stripping only the joined
            // text shrinks `text` but leaves `page.text.length` unchanged,
            // which skews the per-page start offsets and attributes chunks
            // to the page before the one their text actually sits on.
            // Stripping on both sides keeps the offsets aligned with the
            // bytes the chunker will index.
            text = extraction.text.replaceAll('\u0000', '');
            pageTexts = [
              for (final p in extraction.pageTexts)
                PdfTextPage(p.pageNumber, p.text.replaceAll('\u0000', '')),
            ];
          case PdfExtractionStatus.noTextLayer:
            // Remembered with no chunks so the next run skips it as
            // unchanged and the settings screen can list it.
            await _storeFileRow(real, info, bytes.length, hash, isPdf: true);
            noTextLayer++;
            continue;
          case PdfExtractionStatus.tooManyPages:
            seen.remove(real);
            tooLarge++;
            continue;
          case PdfExtractionStatus.unreadable:
          case PdfExtractionStatus.unsupported:
            seen.remove(real);
            unreadable++;
            continue;
        }
      } else {
        text = utf8.decode(bytes, allowMalformed: true);
        if (text.contains('\u0000')) continue; // binary, not text
        if (text.startsWith('\uFEFF')) text = text.substring(1);
      }
      final spans = chunk(text,
          maxChars: limits.chunkChars, overlap: limits.chunkOverlapChars);
      // Map every character offset in the joined text back to its PDF page
      // (#1427). The chunker works on concatenated text, so chunk index is
      // not a page index: for each chunk we look up the page its midpoint
      // sits on. That survives the overlap region at page boundaries, so a
      // chunk whose text is on page 2 is cited as page 2 even when the
      // chunk's start overlaps the tail of page 1.
      final pageStarts = <int>[];
      var joinedCursor = 0;
      for (final page in pageTexts) {
        pageStarts.add(joinedCursor);
        joinedCursor += page.text.length + 2; // '\n\n' between pages
      }
      int? pageFor(int start, int end) => pageForSpan(
            pageStarts: pageStarts,
            pageTexts: pageTexts,
            start: start,
            end: end,
          );

      final rows = <KnowledgeChunksCompanion>[];
      for (var i = 0; i < spans.length; i++) {
        final s = spans[i];
        final piece = text.substring(s.start, s.end);
        List<double>? vector;
        final client = _embeddings;
        if (client != null && !_embeddingFailed) {
          vector = await client.embed(piece);
          // Fail closed: one failure or timeout ends embedding for this run;
          // the rest is stored for keyword search and retried next run.
          if (vector == null) _embeddingFailed = true;
        }
        if (vector != null) embedded++;
        rows.add(KnowledgeChunksCompanion.insert(
          folderPath: root,
          filePath: real,
          chunkIndex: i,
          startOffset: s.start,
          endOffset: s.end,
          chunkText: piece,
          embedding: Value(vector == null ? null : jsonEncode(vector)),
          embeddingModel: Value(vector == null ? null : client?.model),
          pageNumber: Value(pageFor(s.start, s.end)),
        ));
      }
      await _brain.transaction(() async {
        await (_brain.delete(_brain.knowledgeChunks)
              ..where((t) => t.filePath.equals(real)))
            .go();
        await _brain.batch((b) => b.insertAll(_brain.knowledgeChunks, rows));
        await _upsertFileRow(real, info, bytes.length, hash, isPdf: isPdf);
      });
      indexed++;
    }

    // Files that disappeared (or are no longer indexable) lose their rows.
    var removed = 0;
    final known = (await _brain.select(_brain.fileIndex).get())
        .where((f) => isWithin(root, f.path) && !seen.contains(f.path))
        .toList();
    for (final f in known) {
      await _brain.transaction(() async {
        await (_brain.delete(_brain.knowledgeChunks)
              ..where((t) => t.filePath.equals(f.path)))
            .go();
        await (_brain.delete(_brain.fileIndex)
              ..where((t) => t.path.equals(f.path)))
            .go();
      });
      removed++;
    }

    return KnowledgeIndexReport(
      indexed: indexed,
      skippedUnchanged: unchanged,
      skippedTooLarge: tooLarge,
      skippedOutsideFolder: outside,
      skippedOverLimit: over,
      removed: removed,
      chunksEmbedded: embedded,
      skippedNoTextLayer: noTextLayer,
      skippedUnreadable: unreadable,
    );
  }

  /// Stores a file row with no chunks (a PDF without a text layer), dropping
  /// chunks left from an earlier version of the file.
  Future<void> _storeFileRow(
    String real,
    KnowledgeFileInfo info,
    int size,
    String hash, {
    required bool isPdf,
  }) =>
      _brain.transaction(() async {
        await (_brain.delete(_brain.knowledgeChunks)
              ..where((t) => t.filePath.equals(real)))
            .go();
        await _upsertFileRow(real, info, size, hash, isPdf: isPdf);
      });

  Future<void> _upsertFileRow(
    String real,
    KnowledgeFileInfo info,
    int size,
    String hash, {
    required bool isPdf,
  }) async {
    await (_brain.delete(_brain.fileIndex)..where((t) => t.path.equals(real)))
        .go();
    await _brain.into(_brain.fileIndex).insert(
          FileIndexCompanion.insert(
            path: real,
            filename: _basename(real),
            extension: Value(_extension(real)),
            size: Value(size),
            modifiedAt: Value(info.modifiedAt),
            contentHash: Value(hash),
            mimeType: Value(isPdf
                ? pdfMimeType
                : _extension(real) == 'txt'
                    ? 'text/plain'
                    : 'text/markdown'),
            parentPath: Value(_dirname(real)),
          ),
        );
  }

  // ---------------------------------------------------------------- search

  /// Searches permitted folders. Uses embeddings when a loopback embedding
  /// client is set and every stored passage has a vector from that same model
  /// (vectors of different models are never compared, and no passage is left
  /// out of the ranking); otherwise keyword search.
  /// [KnowledgeSearchResponse.mode] says which.
  Future<KnowledgeSearchResponse> search(String query, {int limit = 5}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty || limit <= 0) {
      return const KnowledgeSearchResponse(
          mode: KnowledgeSearchMode.keyword, results: []);
    }
    final chunks = await _permittedChunks();

    final client = _embeddings;
    if (client != null) {
      final withVectors =
          chunks.where((c) => _hasVectorFrom(c, client)).toList();
      if (withVectors.isNotEmpty && withVectors.length == chunks.length) {
        final q = await client.embed(trimmed);
        if (q != null) {
          final scored = <KnowledgeSearchResult>[];
          for (final c in withVectors) {
            final v = _decodeVector(c.embedding!);
            if (v == null || v.length != q.length) continue;
            scored.add(_toResult(c, _cosine(q, v)));
          }
          return KnowledgeSearchResponse(
            mode: KnowledgeSearchMode.semantic,
            results: _top(scored, limit),
          );
        }
      }
    }

    final tokens = RegExp(r'[\p{L}\p{N}]+', unicode: true)
        .allMatches(trimmed.toLowerCase())
        .map((m) => m.group(0)!)
        .toSet();
    final scored = <KnowledgeSearchResult>[];
    for (final c in chunks) {
      final hay = c.chunkText.toLowerCase();
      var score = 0.0;
      for (final t in tokens) {
        var from = 0;
        while (true) {
          final i = hay.indexOf(t, from);
          if (i < 0) break;
          score++;
          from = i + t.length;
        }
      }
      if (score > 0) scored.add(_toResult(c, score));
    }
    return KnowledgeSearchResponse(
      mode: KnowledgeSearchMode.keyword,
      results: _top(scored, limit),
    );
  }

  KnowledgeSearchResult _toResult(KnowledgeChunk c, double score) =>
      KnowledgeSearchResult(
        text: c.chunkText,
        filePath: c.filePath,
        chunkIndex: c.chunkIndex,
        startOffset: c.startOffset,
        endOffset: c.endOffset,
        score: score,
        pageNumber: c.pageNumber,
      );

  List<KnowledgeSearchResult> _top(
      List<KnowledgeSearchResult> all, int limit) {
    all.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byPath = a.filePath.compareTo(b.filePath);
      return byPath != 0 ? byPath : a.chunkIndex.compareTo(b.chunkIndex);
    });
    return all.take(limit).toList();
  }

  static List<double>? _decodeVector(String json) {
    try {
      return [for (final v in jsonDecode(json) as List) (v as num).toDouble()];
    } catch (_) {
      return null;
    }
  }

  static double _cosine(List<double> a, List<double> b) {
    var dot = 0.0, na = 0.0, nb = 0.0;
    for (var i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    if (na == 0 || nb == 0) return 0;
    return dot / (math.sqrt(na) * math.sqrt(nb));
  }

  // --------------------------------------------------------------- helpers

  /// True when [path] equals [root] or is below it, compared by path
  /// component so `/data/docs-old` is not inside `/data/docs`.
  bool isWithin(String root, String path) {
    final r = _trimSeparator(root);
    final sep = _fs.separator;
    return path == r || path.startsWith('$r$sep');
  }

  String _trimSeparator(String p) {
    final sep = _fs.separator;
    return p.length > 1 && p.endsWith(sep) ? p.substring(0, p.length - 1) : p;
  }

  String _basename(String p) => p.substring(p.lastIndexOf(_fs.separator) + 1);

  String _dirname(String p) {
    final i = p.lastIndexOf(_fs.separator);
    return i <= 0 ? p.substring(0, i < 0 ? 0 : 1) : p.substring(0, i);
  }

  String _extension(String p) {
    final name = _basename(p);
    final i = name.lastIndexOf('.');
    return i < 0 ? '' : name.substring(i + 1).toLowerCase();
  }

  /// Splits [text] into overlapping spans, preferring paragraph, line and
  /// word boundaries. Whitespace-only spans are dropped.
  static List<({int start, int end})> chunk(
    String text, {
    int maxChars = 1000,
    int overlap = 100,
  }) {
    final spans = <({int start, int end})>[];
    var start = 0;
    while (start < text.length) {
      var end = math.min(start + maxChars, text.length);
      if (end < text.length) {
        final floor = start + maxChars ~/ 2;
        var cut = -1;
        for (final sep in const ['\n\n', '\n', ' ']) {
          final i = text.lastIndexOf(sep, end - 1);
          if (i >= floor) {
            cut = i + sep.length;
            break;
          }
        }
        if (cut > start) end = cut;
      }
      if (text.substring(start, end).trim().isNotEmpty) {
        spans.add((start: start, end: end));
      }
      if (end >= text.length) break;
      final next = end - overlap;
      start = next > start ? next : end;
    }
    return spans;
  }

  /// Maps a character range in the joined text back to the PDF page whose
  /// range contains the range's midpoint (#1427).
  ///
  /// [pageStarts] is the per-page start offset in the joined text (one entry
  /// per page, in reading order); [pageTexts] is the per-page text and the
  /// PDF page number it came from. Both lists must be the same length and
  /// already aligned with the joined text — i.e. built from the same string
  /// the chunker sees, after any NUL stripping. Returns null when there are
  /// no pages.
  static int? pageForSpan({
    required List<int> pageStarts,
    required List<PdfTextPage> pageTexts,
    required int start,
    required int end,
  }) {
    if (pageStarts.isEmpty || pageTexts.isEmpty) return null;
    if (pageStarts.length != pageTexts.length) return null;
    final mid = (start + end) ~/ 2;
    var idx = 0;
    for (var p = 0; p < pageStarts.length; p++) {
      if (pageStarts[p] <= mid) idx = p;
    }
    return pageTexts[idx].pageNumber;
  }
}
