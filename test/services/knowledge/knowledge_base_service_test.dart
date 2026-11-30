import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/database/drift_local_brain.dart';
import 'package:pistisai/services/agent_backup_service.dart';
import 'package:pistisai/services/knowledge/knowledge_base_service.dart';
import 'package:pistisai/services/knowledge/knowledge_embedding_client.dart';
import 'package:pistisai/services/local_agent_data_portability_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeEmbeddings implements KnowledgeEmbeddingClient {
  int calls = 0;
  @override
  String get model => 'fake-embed';

  @override
  Future<List<double>?> embed(String text) async {
    calls++;
    final t = text.toLowerCase();
    return [
      t.contains('invoice') ? 1.0 : 0.0,
      t.contains('garden') ? 1.0 : 0.0,
      0.1,
    ];
  }
}

void main() {
  late Directory tmp;
  late Directory docs;
  late Directory sibling;
  late LocalBrain brain;
  late KnowledgeBaseService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tmp = await Directory.systemTemp.createTemp('knowledge_test_');
    docs = await Directory('${tmp.path}/docs').create();
    sibling = await Directory('${tmp.path}/docs-private').create();
    brain = LocalBrain.withExecutor(NativeDatabase.memory());
    service = KnowledgeBaseService(brain: brain);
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

  test('indexes permitted folder only; sibling folder is never read', () async {
    await File('${docs.path}/a.txt').writeAsString('Quarterly invoice notes');
    await File('${sibling.path}/secret.txt')
        .writeAsString('Quarterly invoice secret');
    expect(await service.addFolder(docs.path), KnowledgeAddResult.added);
    final report = await service.indexAll();
    expect(report.indexed, 1);

    final hits = (await service.search('invoice')).results;
    expect(hits, hasLength(1));
    expect(hits.single.filePath, endsWith('docs/a.txt'));
    expect(await service.search('secret'), isA<KnowledgeSearchResponse>());
    expect((await service.search('secret')).results, isEmpty);
  });

  test('indexFolder refuses a folder that was not permitted', () async {
    expect(() => service.indexFolder(sibling.path), throwsStateError);
  });

  test('a symlink pointing outside the folder is not followed', () async {
    final outside = await File('${sibling.path}/outside.txt')
        .writeAsString('escaped invoice content');
    await Link('${docs.path}/link.txt').create(outside.path);
    await Link('${docs.path}/dirlink').create(sibling.path);
    await File('${docs.path}/ok.md').writeAsString('plain invoice');

    await service.addFolder(docs.path);
    await service.indexAll();

    final paths = (await service.search('invoice')).results.map(
          (r) => r.filePath,
        );
    expect(paths.every((p) => p.contains('/docs/ok.md')), isTrue);
    expect((await service.search('escaped')).results, isEmpty);
    expect(await count('file_index'), 1);
  });

  test('a symlink inside the folder to a file inside is not double indexed',
      () async {
    await File('${docs.path}/real.txt').writeAsString('invoice');
    await Link('${docs.path}/alias.txt').create('${docs.path}/real.txt');
    await service.addFolder(docs.path);
    await service.indexAll();
    expect(await count('file_index'), 1);
  });

  test('a folder reached through a symlink is stored by its real path',
      () async {
    final alias = '${tmp.path}/alias-to-docs';
    await Link(alias).create(docs.path);
    expect(await service.addFolder(alias), KnowledgeAddResult.added);
    expect(await service.listFolders(), [await docs.resolveSymbolicLinks()]);
  });

  test('overlapping and missing folders are rejected', () async {
    await Directory('${docs.path}/inner').create();
    await service.addFolder(docs.path);
    expect(await service.addFolder('${docs.path}/inner'),
        KnowledgeAddResult.overlaps);
    expect(await service.addFolder(docs.path),
        KnowledgeAddResult.alreadyPermitted);
    expect(await service.addFolder('${tmp.path}/nope'),
        KnowledgeAddResult.notFound);
  });

  test('revoking a folder deletes its rows and keeps other folders', () async {
    await File('${docs.path}/a.txt').writeAsString('invoice alpha');
    await File('${sibling.path}/b.txt').writeAsString('invoice beta');
    await service.addFolder(docs.path);
    await service.addFolder(sibling.path);
    await service.indexAll();
    expect(await count('knowledge_chunks'), 2);

    expect(await service.removeFolder(docs.path), isTrue);
    expect(await service.listFolders(), hasLength(1));
    expect(await count('knowledge_chunks'), 1);
    expect(await count('file_index'), 1);
    final hits = (await service.search('invoice')).results;
    expect(hits.single.filePath, contains('docs-private'));
    expect(await service.removeFolder(docs.path), isFalse);
  });

  test('unchanged file is skipped by hash; changed file is re-indexed',
      () async {
    final f = File('${docs.path}/a.txt')..writeAsStringSync('invoice one');
    await service.addFolder(docs.path);
    expect((await service.indexAll()).indexed, 1);

    final again = await service.indexAll();
    expect(again.indexed, 0);
    expect(again.skippedUnchanged, 1);

    // Same content, new modification time: still skipped (hash, not mtime).
    f.setLastModifiedSync(DateTime.now().add(const Duration(hours: 1)));
    expect((await service.indexAll()).skippedUnchanged, 1);

    f.writeAsStringSync('invoice two');
    final changed = await service.indexAll();
    expect(changed.indexed, 1);
    expect((await service.search('two')).results, hasLength(1));
    expect((await service.search('one')).results, isEmpty);
  });

  test('deleted files lose their rows on the next run', () async {
    final f = File('${docs.path}/a.txt')..writeAsStringSync('invoice');
    await service.addFolder(docs.path);
    await service.indexAll();
    f.deleteSync();
    final report = await service.indexAll();
    expect(report.removed, 1);
    expect(await count('knowledge_chunks'), 0);
    expect(await count('file_index'), 0);
  });

  test('size and file-count limits apply; other extensions are ignored',
      () async {
    final limited = KnowledgeBaseService(
      brain: brain,
      limits: const KnowledgeLimits(maxFileBytes: 20, maxFilesPerFolder: 2),
    );
    await File('${docs.path}/big.txt').writeAsString('x' * 100);
    await File('${docs.path}/a.txt').writeAsString('invoice a');
    await File('${docs.path}/b.txt').writeAsString('invoice b');
    await File('${docs.path}/c.txt').writeAsString('invoice c');
    await File('${docs.path}/d.docx').writeAsString('invoice docx');
    await limited.addFolder(docs.path);
    final report = await limited.indexAll();
    expect(report.skippedTooLarge, 1);
    expect(report.indexed, 2);
    expect(report.skippedOverLimit, 1);
    expect(await count('file_index'), 2);
  });

  test('file-count limit keeps the first N files by path, not listing order',
      () async {
    final limited = KnowledgeBaseService(
      brain: brain,
      limits: const KnowledgeLimits(maxFilesPerFolder: 2),
    );
    await Directory('${docs.path}/sub').create();
    for (final name in ['d.txt', 'sub/a.txt', 'b.txt', 'a.txt', 'c.txt']) {
      await File('${docs.path}/$name').writeAsString('invoice $name');
    }
    await limited.addFolder(docs.path);
    final report = await limited.indexAll();
    expect(report.indexed, 2);
    expect(report.skippedOverLimit, 3);
    final names = (await limited.search('invoice', limit: 10))
        .results
        .map((r) => r.filePath.split('/docs/').last)
        .toSet();
    expect(names, {'a.txt', 'b.txt'});
  });

  test('keyword search returns path and position for citations', () async {
    final body = '${'filler ' * 400}\n\nThe lease renewal clause is here.\n\n'
        '${'more ' * 400}';
    await File('${docs.path}/lease.md').writeAsString(body);
    await service.addFolder(docs.path);
    await service.indexAll();

    final response = await service.search('lease renewal');
    expect(response.mode, KnowledgeSearchMode.keyword);
    final hit = response.results.first;
    expect(hit.filePath, endsWith('docs/lease.md'));
    expect(hit.text, contains('lease renewal'));
    expect(body.substring(hit.startOffset, hit.endOffset), hit.text);
    expect(hit.startOffset, lessThan(body.indexOf('lease renewal')));
    expect(hit.endOffset, greaterThan(body.indexOf('lease renewal')));
  });

  test('embedding path with a fake client ranks by similarity', () async {
    await File('${docs.path}/a.txt').writeAsString('invoice for services');
    await File('${docs.path}/b.txt').writeAsString('garden shed plans');
    final fake = _FakeEmbeddings();
    final embedded = KnowledgeBaseService(brain: brain, embeddingClient: fake);
    await embedded.addFolder(docs.path);
    final report = await embedded.indexAll();
    expect(report.chunksEmbedded, 2);
    expect(await count('knowledge_chunks'), 2);

    final response = await embedded.search('garden');
    expect(response.mode, KnowledgeSearchMode.semantic);
    expect(response.results.first.filePath, endsWith('b.txt'));

    // Without a client the same data falls back to keyword search.
    embedded.setEmbeddingClient(null);
    expect(embedded.searchMode, KnowledgeSearchMode.keyword);
    expect((await embedded.search('garden')).mode, KnowledgeSearchMode.keyword);
  });

  group('network', () {
    test('no embedding client means zero outbound requests', () async {
      var requests = 0;
      // Nothing in the service takes an http client; this asserts the only
      // network path (the embedding client) is absent by default.
      final counting = MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      });
      addTearDown(counting.close);
      await File('${docs.path}/a.txt').writeAsString('invoice');
      await service.addFolder(docs.path);
      await service.indexAll();
      await service.search('invoice');
      expect(service.searchMode, KnowledgeSearchMode.keyword);
      expect(requests, 0);
    });

    test('Ollama client refuses non-loopback hosts', () {
      var requests = 0;
      final counting = MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      });
      for (final url in [
        'http://example.com:11434',
        'http://192.168.1.20:11434',
        'http://10.0.0.5:11434',
        'https://api.example.com',
        'http://127.0.0.1.example.com:11434',
      ]) {
        expect(
          () => OllamaEmbeddingClient(
              baseUri: Uri.parse(url), model: 'm', httpClient: counting),
          throwsArgumentError,
          reason: url,
        );
      }
      expect(requests, 0);
    });

    test('Ollama client talks only to loopback /api/embed and /api/tags',
        () async {
      final seen = <Uri>[];
      final client = MockClient((req) async {
        seen.add(req.url);
        if (req.url.path == '/api/tags') {
          return http.Response(
              jsonEncode({
                'models': [
                  {'name': 'nomic-embed-text:latest'}
                ]
              }),
              200);
        }
        return http.Response(
            jsonEncode({
              'embeddings': [
                [0.5, 0.25]
              ]
            }),
            200);
      });
      final ollama = OllamaEmbeddingClient(
        baseUri: Uri.parse('http://127.0.0.1:11434'),
        model: 'nomic-embed-text',
        httpClient: client,
      );
      expect(await ollama.isAvailable(), isTrue);
      expect(await ollama.embed('hello'), [0.5, 0.25]);
      expect(seen.map((u) => u.host).toSet(), {'127.0.0.1'});
      expect(seen.map((u) => u.path), ['/api/tags', '/api/embed']);
    });

    test('Ollama failure falls back to null, not an exception', () async {
      final client = MockClient((_) async => http.Response('boom', 500));
      final ollama = OllamaEmbeddingClient(
        baseUri: Uri.parse('http://localhost:11434'),
        model: 'm',
        httpClient: client,
      );
      expect(await ollama.embed('x'), isNull);
      expect(await ollama.isAvailable(), isFalse);
    });
  });

  test('local data deletion clears the index', () async {
    await File('${docs.path}/a.txt').writeAsString('invoice');
    await service.addFolder(docs.path);
    await service.indexAll();
    expect(await count('knowledge_chunks'), 1);
    expect(LocalBrain.userContentTableNames,
        containsAll(['knowledge_folders', 'knowledge_chunks']));

    final result = await LocalAgentDataPortabilityService(brain: brain)
        .deleteAllLocalAgentData();
    expect(result.verifiedEmpty, isTrue);
    expect(await count('knowledge_folders'), 0);
    expect(await count('knowledge_chunks'), 0);
    expect(await count('file_index'), 0);
  });

  test('agent backup excludes the knowledge tables', () async {
    expect(AgentBackupService.agentTables,
        isNot(contains('knowledge_folders')));
    expect(AgentBackupService.agentTables, isNot(contains('knowledge_chunks')));

    await File('${docs.path}/a.txt').writeAsString('invoice');
    await service.addFolder(docs.path);
    await service.indexAll();
    const passphrase = 'correct horse battery staple';
    const kdf = AgentBackupKdfParams(
        memoryKiB: 8, iterations: 1, parallelism: 1);
    final backup = AgentBackupService(kdfParams: kdf, brain: brain);
    final snapshot = await backup.createSnapshot(passphrase: passphrase);
    final manifest = await backup.inspect(snapshot, passphrase: passphrase);
    for (final t in [
      'knowledge_folders',
      'knowledge_chunks',
      'file_index',
    ]) {
      expect(manifest.tableRowCounts.containsKey(t), isFalse, reason: t);
    }
  });

  test('chunking covers the text with overlap and valid offsets', () {
    final text = List.generate(300, (i) => 'word$i').join(' ');
    final spans = KnowledgeBaseService.chunk(text, maxChars: 200, overlap: 20);
    expect(spans.length, greaterThan(5));
    expect(spans.first.start, 0);
    expect(spans.last.end, text.length);
    for (var i = 1; i < spans.length; i++) {
      expect(spans[i].start, lessThan(spans[i - 1].end));
      expect(spans[i].start, greaterThan(spans[i - 1].start));
    }
  });
}
