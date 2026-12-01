// Local embeddings default (#1290): the detector asks only loopback servers,
// picks a model that really embeds, and gives up quietly when none does.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pistisai/services/knowledge/knowledge_embedding_client.dart';
import 'package:pistisai/services/knowledge/knowledge_embedding_detector.dart';

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

/// A fake Ollama on loopback with the given models; [embedding] is the
/// vector `/api/embed` answers with (null: HTTP 500).
MockClient _ollama(
  List<Uri> seen, {
  required List<String> models,
  Set<String> embeddingCapable = const {},
  List<double>? embedding = const [0.5, 0.25],
}) => MockClient((req) async {
  seen.add(req.url);
  switch (req.url.path) {
    case '/api/tags':
      return _json({
        'models': [
          for (final m in models) {'name': m},
        ],
      });
    case '/api/show':
      final name = (jsonDecode(req.body) as Map)['model'];
      return _json({
        'capabilities': embeddingCapable.contains(name)
            ? ['embedding']
            : ['completion'],
      });
    case '/api/embed':
      if (embedding == null) return http.Response('boom', 500);
      return _json({
        'embeddings': [embedding],
      });
  }
  return http.Response('not found', 404);
});

void main() {
  group('detectLoopbackEmbedding', () {
    test('uses an Ollama embedding model on loopback', () async {
      final seen = <Uri>[];
      final found = await detectLoopbackEmbedding(
        httpClient: _ollama(
          seen,
          models: ['llama3:8b', 'nomic-embed-text:latest'],
        ),
      );
      expect(found, isNotNull);
      expect(found!.provider, KnowledgeEmbeddingProvider.ollama);
      expect(found.model, 'nomic-embed-text:latest');
      expect(found.baseUri.host, '127.0.0.1');
      expect(seen.map((u) => u.host).toSet(), {'127.0.0.1'});
      expect(
        seen.map((u) => u.path),
        containsAll(['/api/tags', '/api/show', '/api/embed']),
      );
    });

    test('accepts a model that declares the embedding capability', () async {
      final found = await detectLoopbackEmbedding(
        httpClient: _ollama(
          [],
          models: ['bge-m3', 'llama3'],
          embeddingCapable: {'bge-m3'},
        ),
      );
      expect(found?.model, 'bge-m3');
    });

    test('a chat-only Ollama gives no embedding model', () async {
      final seen = <Uri>[];
      final found = await detectLoopbackEmbedding(
        httpClient: _ollama(seen, models: ['llama3', 'qwen']),
        lmStudioBase: Uri.parse('http://127.0.0.1:1'),
      );
      expect(found, isNull);
      expect(seen.where((u) => u.path == '/api/embed'), isEmpty);
    });

    test('a model that does not return a vector is not chosen', () async {
      final found = await detectLoopbackEmbedding(
        httpClient: _ollama([], models: ['nomic-embed-text'], embedding: null),
      );
      expect(found, isNull);
    });

    test('falls back to LM Studio when Ollama is not running', () async {
      final seen = <Uri>[];
      final client = MockClient((req) async {
        seen.add(req.url);
        if (req.url.port == 11434) throw const SocketException('refused');
        if (req.url.path == '/v1/models') {
          return _json({
            'data': [
              {'id': 'some-chat-model'},
              {'id': 'text-embedding-nomic-embed-text-v1.5'},
            ],
          });
        }
        if (req.url.path == '/v1/embeddings') {
          expect(
            jsonDecode(req.body)['model'],
            'text-embedding-nomic-embed-text-v1.5',
          );
          return _json({
            'data': [
              {
                'embedding': [1, 2, 3],
              },
            ],
          });
        }
        return http.Response('no', 404);
      });
      final found = await detectLoopbackEmbedding(httpClient: client);
      expect(found?.provider, KnowledgeEmbeddingProvider.lmStudio);
      expect(found?.model, 'text-embedding-nomic-embed-text-v1.5');
      expect(await found!.client.embed('x'), isNotNull);
      expect(seen.map((u) => u.host).toSet(), {'127.0.0.1'});
    });

    test('no provider on this machine: null, no error', () async {
      final client = MockClient((_) async => throw const SocketException('x'));
      expect(await detectLoopbackEmbedding(httpClient: client), isNull);
    });

    test('a non-loopback server is never asked', () async {
      final seen = <Uri>[];
      final client = MockClient((req) async {
        seen.add(req.url);
        return _json({'models': []});
      });
      for (final bad in [
        'http://example.com:11434',
        'http://192.168.1.20:11434',
        'http://10.0.0.5:1234',
        'https://api.example.com',
        'http://127.0.0.1.example.com:11434',
        'ftp://127.0.0.1:11434',
      ]) {
        final found = await detectLoopbackEmbedding(
          httpClient: client,
          ollamaBase: Uri.parse(bad),
          lmStudioBase: Uri.parse(bad),
        );
        expect(found, isNull, reason: bad);
      }
      expect(seen, isEmpty);
    });

    test('a hung server times out and detection returns null', () async {
      final client = MockClient((_) => Completer<http.Response>().future);
      final found = await detectLoopbackEmbedding(
        httpClient: client,
        requestTimeout: const Duration(milliseconds: 50),
      );
      expect(found, isNull);
    });

    test('the real HTTP stack only ever connects to loopback', () async {
      final attempts = <Uri>[];
      await HttpOverrides.runZoned(() async {
        final found = await detectLoopbackEmbedding(
          ollamaBase: Uri.parse('http://127.0.0.1:1'),
          lmStudioBase: Uri.parse('http://[::1]:1'),
        );
        expect(found, isNull);
        // A non-loopback base adds no connection attempt at all.
        await detectLoopbackEmbedding(
          ollamaBase: Uri.parse('http://example.com:11434'),
          lmStudioBase: Uri.parse('http://203.0.113.9:1234'),
        );
      }, createHttpClient: (_) => _RecordingHttpClient(attempts));
      expect(attempts, isNotEmpty);
      expect(
        attempts.map((u) => u.host).toSet().difference({'127.0.0.1', '::1'}),
        isEmpty,
      );
    });
  });

  group('loopback clients', () {
    test('OpenAI-compatible client refuses non-loopback hosts', () {
      for (final url in [
        'http://example.com:1234',
        'http://192.168.1.20:1234',
        'https://api.example.com',
      ]) {
        expect(
          () => OpenAiCompatEmbeddingClient(
            baseUri: Uri.parse(url),
            model: 'm',
            httpClient: MockClient((_) async => http.Response('{}', 200)),
          ),
          throwsArgumentError,
          reason: url,
        );
      }
    });

    test('sendLoopback throws before any request to a remote URL', () async {
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      });
      await expectLater(
        sendLoopback(
          client,
          'GET',
          Uri.parse('http://example.com/'),
          timeout: const Duration(seconds: 1),
        ),
        throwsArgumentError,
      );
      expect(requests, 0);
    });

    test('OpenAI-compatible client returns null on a bad answer', () async {
      final client = OpenAiCompatEmbeddingClient(
        baseUri: Uri.parse('http://localhost:1234'),
        model: 'm',
        httpClient: MockClient((_) async => http.Response('nope', 200)),
      );
      expect(await client.embed('x'), isNull);
    });
  });
}

/// Records and refuses every connection so the test sends no traffic.
class _RecordingHttpClient implements HttpClient {
  _RecordingHttpClient(this._attempts);
  final List<Uri> _attempts;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #openUrl) {
      final url = invocation.positionalArguments[1] as Uri;
      _attempts.add(url);
      return Future<HttpClientRequest>.error(
        const SocketException('refused by the test'),
      );
    }
    if (invocation.memberName == #close) return null;
    return null;
  }
}
