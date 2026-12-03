import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:sqlite3/sqlite3.dart';

/// Writes the v14 schema for [LocalBrain] into [file] and pins `user_version`
/// to 14. The v14 `knowledge_chunks` table is intentionally missing the
/// `page_number` column that v15 introduces; the migration under test must
/// add it on open.
void _writeV14Schema(File file) {
  final raw = sqlite3.open(file.path);
  try {
    raw.execute('''
      CREATE TABLE "knowledge_chunks" (
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "folder_path" TEXT NOT NULL,
        "file_path" TEXT NOT NULL,
        "chunk_index" INTEGER NOT NULL,
        "start_offset" INTEGER NOT NULL,
        "end_offset" INTEGER NOT NULL,
        "chunk_text" TEXT NOT NULL,
        "embedding" TEXT NULL,
        "embedding_model" TEXT NULL
      )
    ''');
    raw.execute('PRAGMA user_version = 14;');
  } finally {
    raw.close();
  }
}

void main() {
  group('LocalBrain migration v14 -> v15 (PDF page citation, #1427)', () {
    late Directory tmpDir;

    setUp(() async {
      tmpDir = await Directory.systemTemp.createTemp('local_brain_mig_');
    });

    tearDown(() async {
      if (await tmpDir.exists()) {
        await tmpDir.delete(recursive: true);
      }
    });

    test(
      'adds page_number to knowledge_chunks on upgrade from v14',
      () async {
        final file = File('${tmpDir.path}/local_brain.sqlite');
        _writeV14Schema(file);

        // Before opening, the page_number column must be absent and
        // user_version must be 14. This is the exact failure mode PR #1429
        // was missing the migration for: an existing v14 install would
        // upgrade to a table without the column and the first write would
        // throw `no such column: page_number`.
        final before = sqlite3.open(file.path);
        try {
          final cols = before
              .select('PRAGMA table_info(knowledge_chunks);')
              .map((row) => row['name'] as String)
              .toList();
          expect(cols, isNot(contains('page_number')));
          expect(before.select('PRAGMA user_version;').single['user_version'],
              14);
        } finally {
          before.close();
        }

        final brain = LocalBrain.withExecutor(NativeDatabase(file));
        try {
          // Inspect the schema through drift itself: by the time drift's
          // migrator returns, the onUpgrade block must have added
          // page_number and bumped user_version to schemaVersion (15).
          final cols = await brain
              .customSelect(
                "SELECT name FROM pragma_table_info('knowledge_chunks');",
              )
              .map((row) => row.read<String>('name'))
              .get();
          expect(cols, contains('page_number'));

          final userVersion = await brain
              .customSelect('PRAGMA user_version;')
              .map((row) => row.read<int>('user_version'))
              .getSingle();
          expect(userVersion, 15);

          // The actual failure mode: writing a row referencing the new
          // column must succeed and the page number must round-trip.
          final id = await brain.into(brain.knowledgeChunks).insert(
                KnowledgeChunksCompanion.insert(
                  folderPath: '/docs',
                  filePath: '/docs/manual.pdf',
                  chunkIndex: 0,
                  startOffset: 0,
                  endOffset: 16,
                  chunkText: 'Page three body.',
                  pageNumber: const Value(3),
                ),
              );
          final rows = await (brain.select(brain.knowledgeChunks)
                ..where((t) => t.id.equals(id)))
              .get();
          expect(rows, hasLength(1));
          expect(rows.single.pageNumber, 3);
          expect(rows.single.chunkText, 'Page three body.');
        } finally {
          await brain.close();
        }
      },
    );

    test(
      'accepts null page_number for chunks from non-paginated files',
      () async {
        final file = File('${tmpDir.path}/local_brain.sqlite');
        _writeV14Schema(file);

        final brain = LocalBrain.withExecutor(NativeDatabase(file));
        try {
          final id = await brain.into(brain.knowledgeChunks).insert(
                KnowledgeChunksCompanion.insert(
                  folderPath: '/docs',
                  filePath: '/docs/notes.txt',
                  chunkIndex: 0,
                  startOffset: 0,
                  endOffset: 12,
                  chunkText: 'Plain text body.',
                ),
              );
          final rows = await (brain.select(brain.knowledgeChunks)
                ..where((t) => t.id.equals(id)))
              .get();
          expect(
            rows.single.pageNumber,
            isA<int?>().having((v) => v, 'pageNumber', (v) => v == null),
          );
        } finally {
          await brain.close();
        }
      },
    );
  });
}
