/// Finds an embedding model on this computer for the knowledge layer (#1290).
///
/// Only the default loopback addresses of Ollama and LM Studio are asked, and
/// every URL is checked with [isLoopbackUri] before a request is made, so a
/// remote host is never contacted. No cloud embedding provider exists here.
/// When nothing on this machine can embed, the result is null and search stays
/// keyword search, with no error.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:pistisai/services/knowledge/knowledge_embedding_client.dart';
import 'package:pistisai/services/egress_guard.dart';

/// Which local server provides the embeddings.
enum KnowledgeEmbeddingProvider { ollama, lmStudio }

/// An embedding model found on this machine and ready to use.
class KnowledgeEmbeddingSelection {
  const KnowledgeEmbeddingSelection({
    required this.provider,
    required this.baseUri,
    required this.client,
  });

  final KnowledgeEmbeddingProvider provider;
  final Uri baseUri;
  final KnowledgeEmbeddingClient client;

  String get model => client.model;

  /// Same server and model: the running client can stay.
  bool sameAs(KnowledgeEmbeddingSelection? o) =>
      o != null &&
      o.provider == provider &&
      o.baseUri == baseUri &&
      o.model == model;
}

typedef KnowledgeEmbeddingDetector =
    Future<KnowledgeEmbeddingSelection?> Function();

/// Default loopback addresses (the same ones the model harness probes).
final Uri defaultOllamaBase = Uri.parse('http://127.0.0.1:11434');
final Uri defaultLmStudioBase = Uri.parse('http://127.0.0.1:1234');

/// Looks for an embedding-capable model on this machine, Ollama first, then
/// LM Studio. Sequential, every request time-limited; any failure moves on and
/// finally returns null. A model is chosen only after it returned a vector for
/// a short probe text. Candidates are tried in name order so the choice is
/// stable between runs. The returned client has its own connection pool
/// unless the caller passed an [httpClient], which it then shares.
Future<KnowledgeEmbeddingSelection?> detectLoopbackEmbedding({
  http.Client? httpClient,
  Uri? ollamaBase,
  Uri? lmStudioBase,
  Duration requestTimeout = const Duration(seconds: 3),
  Duration embedTimeout = const Duration(seconds: 30),
  int maxProbes = 3,
}) async {
  final client = httpClient ?? EgressGuard.live.wrapClient();
  try {
    final ollama = ollamaBase ?? defaultOllamaBase;
    if (isLoopbackUri(ollama)) {
      final found = await _detectOllama(
        client,
        ollama,
        requestTimeout,
        embedTimeout,
        maxProbes,
        httpClient == null,
      );
      if (found != null) return found;
    }
    final lm = lmStudioBase ?? defaultLmStudioBase;
    if (isLoopbackUri(lm)) {
      return await _detectLmStudio(
        client,
        lm,
        requestTimeout,
        embedTimeout,
        maxProbes,
        httpClient == null,
      );
    }
    return null;
  } catch (_) {
    return null;
  } finally {
    if (httpClient == null) client.close();
  }
}

bool _looksLikeEmbeddingModel(String name) =>
    name.toLowerCase().contains('embed');

Future<dynamic> _json(
  http.Client client,
  String method,
  Uri uri,
  Duration timeout, {
  Object? body,
}) async {
  try {
    final r = await sendLoopback(
      client,
      method,
      uri,
      jsonBody: body,
      timeout: timeout,
    );
    if (r.statusCode != 200) return null;
    return jsonDecode(r.body);
  } catch (_) {
    return null;
  }
}

Future<KnowledgeEmbeddingSelection?> _detectOllama(
  http.Client client,
  Uri base,
  Duration requestTimeout,
  Duration embedTimeout,
  int maxProbes,
  bool owned,
) async {
  final tags = await _json(
    client,
    'GET',
    base.resolve('/api/tags'),
    requestTimeout,
  );
  final models = tags is Map ? tags['models'] : null;
  if (models is! List) return null;
  final names = <String>[
    for (final m in models)
      if (m is Map && m['name'] is String && (m['name'] as String).isNotEmpty)
        m['name'] as String,
  ]..sort();

  final candidates = <String>[];
  final others = <String>[];
  for (final n in names) {
    (_looksLikeEmbeddingModel(n) ? candidates : others).add(n);
  }
  // Models without "embed" in the name may still declare the capability.
  for (final n in others.take(8)) {
    final show = await _json(
      client,
      'POST',
      base.resolve('/api/show'),
      requestTimeout,
      body: {'model': n},
    );
    final caps = show is Map ? show['capabilities'] : null;
    if (caps is List && caps.contains('embedding')) candidates.add(n);
  }
  candidates.sort();

  for (final name in candidates.take(maxProbes)) {
    final probe = OllamaEmbeddingClient(
      baseUri: base,
      model: name,
      httpClient: client,
      timeout: embedTimeout,
    );
    if (await probe.embed('probe') != null) {
      return KnowledgeEmbeddingSelection(
        provider: KnowledgeEmbeddingProvider.ollama,
        baseUri: base,
        client: OllamaEmbeddingClient(
          baseUri: base,
          model: name,
          httpClient: owned ? null : client,
          timeout: embedTimeout,
        ),
      );
    }
  }
  return null;
}

Future<KnowledgeEmbeddingSelection?> _detectLmStudio(
  http.Client client,
  Uri base,
  Duration requestTimeout,
  Duration embedTimeout,
  int maxProbes,
  bool owned,
) async {
  final list = await _json(
    client,
    'GET',
    base.resolve('/v1/models'),
    requestTimeout,
  );
  final data = list is Map ? list['data'] : null;
  if (data is! List) return null;
  final ids = <String>[
    for (final m in data)
      if (m is Map &&
          m['id'] is String &&
          _looksLikeEmbeddingModel(m['id'] as String))
        m['id'] as String,
  ]..sort();

  for (final id in ids.take(maxProbes)) {
    final probe = OpenAiCompatEmbeddingClient(
      baseUri: base,
      model: id,
      httpClient: client,
      timeout: embedTimeout,
    );
    if (await probe.embed('probe') != null) {
      return KnowledgeEmbeddingSelection(
        provider: KnowledgeEmbeddingProvider.lmStudio,
        baseUri: base,
        client: OpenAiCompatEmbeddingClient(
          baseUri: base,
          model: id,
          httpClient: owned ? null : client,
          timeout: embedTimeout,
        ),
      );
    }
  }
  return null;
}
