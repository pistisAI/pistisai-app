// Local embeddings default (#1290): the service uses a detected loopback
// embedding model, falls back to keyword search quietly, and never mixes
// vectors of different models.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/knowledge/knowledge_base_service.dart';
import 'package:pistisai/services/knowledge/knowledge_embedding_client.dart';
import 'package:pistisai/services/knowledge/knowledge_embedding_detector.dart';

class _Embed implements KnowledgeEmbeddingClient {
  _Embed(this.model, {this.dims = 3, this.fail = false});

  @override
  final String model;
  final int dims;
  bool fail;
  int calls = 0;

  @override
  Future<List<double>?> embed(String text) async {
    calls++;
    if (fail) return null;
    final t = text.toLowerCase();
    return [
      t.contains('invoice') ? 1.0 : 0.0,
      t.contains('garden') ? 1.0 : 0.0,
      if (dims > 2) 0.1,
    ];
  }
}

KnowledgeEmbeddingSelection _selection(
  _Embed client, [
  KnowledgeEmbeddingProvider p = KnowledgeEmbeddingProvider.ollama,
]) => KnowledgeEmbeddingSelection(
  provider: p,
  baseUri: Uri.parse('http://127.0.0.1:11434'),
  client: client,
);

void main() {
  late Directory tmp;
  late Directory docs;
  late LocalBrain brain;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('knowledge_embed_default_');
    docs = await Directory('${tmp.path}/docs').create();
    await File('${docs.path}/a.txt').writeAsString('invoice for services');
    await File('${docs.path}/b.txt').writeAsString('garden shed plans');
    brain = LocalBrain.withExecutor(NativeDatabase.memory());
  });

  tearDown(() async {
    await brain.close();
    await tmp.delete(recursive: true);
  });

  Future<Set<String?>> storedModels() async {
    final rows = await brain
        .customSelect(
          'SELECT DISTINCT embedding_model AS m FROM '
          'knowledge_chunks',
        )
        .get();
    return {for (final r in rows) r.read<String?>('m')};
  }

  group('default wiring', () {
    test('no detector: keyword search, nothing asked', () async {
      final service = KnowledgeBaseService(brain: brain);
      await service.refreshEmbeddingSource();
      await service.addFolder(docs.path);
      await service.indexAll();
      final status = await service.searchStatus();
      expect(status.mode, KnowledgeSearchMode.keyword);
      expect(status.model, isNull);
      expect(service.embeddingModel, isNull);
      expect(
        (await service.search('garden')).mode,
        KnowledgeSearchMode.keyword,
      );
    });

    test('a detected loopback model is used for indexing and search', () async {
      final embed = _Embed('nomic-embed-text:latest');
      final service = KnowledgeBaseService(
        brain: brain,
        embeddingDetector: () async => _selection(embed),
      );
      await service.refreshEmbeddingSource();
      expect(service.embeddingModel, 'nomic-embed-text:latest');
      expect(service.embeddingProvider, KnowledgeEmbeddingProvider.ollama);

      await service.addFolder(docs.path);
      final report = await service.indexAll();
      expect(report.chunksEmbedded, 2);
      expect(await storedModels(), {'nomic-embed-text:latest'});

      final status = await service.searchStatus();
      expect(status.mode, KnowledgeSearchMode.semantic);
      expect(status.embeddedChunks, 2);
      expect(status.totalChunks, 2);
      final response = await service.search('garden');
      expect(response.mode, KnowledgeSearchMode.semantic);
      expect(response.results.first.filePath, endsWith('b.txt'));
    });

    test('nothing found: keyword search, no error', () async {
      final service = KnowledgeBaseService(
        brain: brain,
        embeddingDetector: () async => null,
      );
      await service.refreshEmbeddingSource();
      await service.addFolder(docs.path);
      final report = await service.indexAll();
      expect(report.indexed, 2);
      expect(report.chunksEmbedded, 0);
      expect(
        (await service.search('garden')).mode,
        KnowledgeSearchMode.keyword,
      );
    });

    test('a throwing detector counts as nothing found', () async {
      final service = KnowledgeBaseService(
        brain: brain,
        embeddingDetector: () async => throw StateError('boom'),
      );
      await service.refreshEmbeddingSource();
      expect(service.embeddingModel, isNull);
    });

    test(
      'the provider going away clears the client on the next look',
      () async {
        final embed = _Embed('m1');
        var present = true;
        final service = KnowledgeBaseService(
          brain: brain,
          embeddingDetector: () async => present ? _selection(embed) : null,
        );
        await service.refreshEmbeddingSource();
        expect(service.embeddingModel, 'm1');
        present = false;
        await service.refreshEmbeddingSource();
        expect(service.embeddingModel, isNull);
        expect(service.searchMode, KnowledgeSearchMode.keyword);
      },
    );

    test('the same server and model keeps the running client', () async {
      final first = _Embed('m1');
      var n = 0;
      final service = KnowledgeBaseService(
        brain: brain,
        embeddingDetector: () async =>
            _selection(n++ == 0 ? first : _Embed('m1')),
      );
      await service.refreshEmbeddingSource();
      await service.refreshEmbeddingSource();
      await service.addFolder(docs.path);
      await service.indexAll();
      expect(first.calls, 2);
    });
  });

  group('model change', () {
    test(
      'a changed model re-embeds unchanged files; models are not mixed',
      () async {
        final a = _Embed('model-a', dims: 3);
        final b = _Embed('model-b', dims: 2);
        final service = KnowledgeBaseService(brain: brain, embeddingClient: a);
        await service.addFolder(docs.path);
        await service.indexAll();
        expect(await storedModels(), {'model-a'});

        // The person starts another embedding model.
        service.setEmbeddingClient(b);
        var status = await service.searchStatus();
        expect(status.model, 'model-b');
        expect(status.embeddedChunks, 0);
        expect(status.totalChunks, 2);
        // Old vectors are never compared with the new model's query vector.
        var response = await service.search('garden');
        expect(response.mode, KnowledgeSearchMode.keyword);
        expect(b.calls, 0);

        // Files are unchanged, but their vectors are from another model.
        final report = await service.indexAll();
        expect(report.indexed, 2);
        expect(report.skippedUnchanged, 0);
        expect(report.chunksEmbedded, 2);
        expect(await storedModels(), {'model-b'});

        status = await service.searchStatus();
        expect(status.mode, KnowledgeSearchMode.semantic);
        response = await service.search('garden');
        expect(response.mode, KnowledgeSearchMode.semantic);
        expect(response.results.first.filePath, endsWith('b.txt'));

        // Nothing changed now: the next run skips both files.
        final again = await service.indexAll();
        expect(again.skippedUnchanged, 2);
        expect(again.indexed, 0);
      },
    );

    test('some passages still without a vector means keyword search', () async {
      final service = KnowledgeBaseService(brain: brain);
      await service.addFolder(docs.path);
      await service.indexAll(); // no model yet: no vectors

      await File('${docs.path}/c.txt').writeAsString('garden invoice');
      final embed = _Embed('m1');
      service.setEmbeddingClient(embed);
      // Index only the new file with the model: a.txt and b.txt are kept
      // unchanged by hash, but need vectors, so a re-index covers them too.
      var status = await service.searchStatus();
      expect(status.mode, KnowledgeSearchMode.keyword);
      expect(status.partial, isTrue);
      expect(status.embeddedChunks, 0);

      await service.indexAll();
      status = await service.searchStatus();
      expect(status.mode, KnowledgeSearchMode.semantic);
      expect(status.embeddedChunks, 3);
    });

    test('no model after one was used: old vectors stay unused', () async {
      final a = _Embed('model-a');
      final service = KnowledgeBaseService(brain: brain, embeddingClient: a);
      await service.addFolder(docs.path);
      await service.indexAll();
      service.setEmbeddingClient(null);
      final report = await service.indexAll();
      expect(report.skippedUnchanged, 2);
      expect(
        (await service.search('garden')).mode,
        KnowledgeSearchMode.keyword,
      );
      expect((await service.searchStatus()).model, isNull);
    });
  });

  group('fail closed', () {
    test(
      'a failing model ends embedding for the run, indexing still works',
      () async {
        final embed = _Embed('m1', fail: true);
        final service = KnowledgeBaseService(
          brain: brain,
          embeddingClient: embed,
        );
        await service.addFolder(docs.path);
        final report = await service.indexAll();
        expect(report.indexed, 2);
        expect(report.chunksEmbedded, 0);
        // One try, then no more waiting on a model that does not answer.
        expect(embed.calls, 1);
        final status = await service.searchStatus();
        expect(status.mode, KnowledgeSearchMode.keyword);
        expect(status.partial, isTrue);
        final response = await service.search('garden');
        expect(response.mode, KnowledgeSearchMode.keyword);
        expect(response.results.single.filePath, endsWith('b.txt'));

        // When the model answers again, the next run embeds the passages.
        embed.fail = false;
        final next = await service.indexAll();
        expect(next.chunksEmbedded, 2);
        expect(
          (await service.searchStatus()).mode,
          KnowledgeSearchMode.semantic,
        );
      },
    );

    test(
      'a model that stops answering at query time falls back to keywords',
      () async {
        final embed = _Embed('m1');
        final service = KnowledgeBaseService(
          brain: brain,
          embeddingClient: embed,
        );
        await service.addFolder(docs.path);
        await service.indexAll();
        embed.fail = true;
        final response = await service.search('garden');
        expect(response.mode, KnowledgeSearchMode.keyword);
        expect(response.results.first.filePath, endsWith('b.txt'));
      },
    );
  });
}
