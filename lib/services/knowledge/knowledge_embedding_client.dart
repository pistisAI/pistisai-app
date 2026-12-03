import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:pistisai/services/egress_guard.dart';

/// True for an http(s) URI whose host is this machine (loopback). Every
/// embedding request is checked against this; nothing else is ever contacted.
bool isLoopbackUri(Uri uri) =>
    (uri.scheme == 'http' || uri.scheme == 'https') &&
    OllamaEmbeddingClient.isLoopbackHost(uri.host);

/// Sends one request without following redirects, so a loopback server cannot
/// bounce it to another host. Throws for a non-loopback URL, before any
/// request is made.
Future<http.Response> sendLoopback(
  http.Client client,
  String method,
  Uri uri, {
  Object? jsonBody,
  required Duration timeout,
}) async {
  if (!isLoopbackUri(uri)) {
    throw ArgumentError.value(uri.toString(), 'uri', 'Not a loopback URL.');
  }
  final request = http.Request(method, uri)..followRedirects = false;
  if (jsonBody != null) {
    request.headers['Content-Type'] = 'application/json';
    request.body = jsonEncode(jsonBody);
  }
  final streamed = await client.send(request).timeout(timeout);
  return http.Response.fromStream(streamed).timeout(timeout);
}

/// Produces an embedding vector for a text. Implementations must stay on the
/// local machine.
abstract class KnowledgeEmbeddingClient {
  /// Embedding model name, stored with each vector.
  String get model;

  /// Null when the model could not be reached or answered nonsense.
  Future<List<double>?> embed(String text);
}

/// Calls a local Ollama `/api/embed`. Only loopback addresses are accepted;
/// anything else is rejected at construction, so no cloud embedding path
/// exists.
class OllamaEmbeddingClient implements KnowledgeEmbeddingClient {
  OllamaEmbeddingClient({
    required Uri baseUri,
    required this.model,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 30),
  })  : _baseUri = baseUri,
        _http = httpClient ?? EgressGuard.live.wrapClient() {
    if (!isLoopbackHost(baseUri.host) ||
        (baseUri.scheme != 'http' && baseUri.scheme != 'https')) {
      throw ArgumentError.value(
        baseUri.toString(),
        'baseUri',
        'Embeddings only use an Ollama on this machine (loopback).',
      );
    }
  }

  @override
  final String model;
  final Duration timeout;
  final Uri _baseUri;
  final http.Client _http;

  static bool isLoopbackHost(String host) {
    final h = host.toLowerCase();
    return h == 'localhost' ||
        h == '::1' ||
        h == '[::1]' ||
        RegExp(r'^127(\.\d{1,3}){3}$').hasMatch(h);
  }

  /// True when the local Ollama lists [model].
  Future<bool> isAvailable() async {
    try {
      final res = await sendLoopback(
        _http,
        'GET',
        _baseUri.resolve('/api/tags'),
        timeout: timeout,
      );
      if (res.statusCode != 200) return false;
      final models = (jsonDecode(res.body) as Map<String, dynamic>)['models'];
      if (models is! List) return false;
      return models.any((m) {
        final name = (m as Map<String, dynamic>)['name'] as String? ?? '';
        return name == model || name.split(':').first == model;
      });
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<double>?> embed(String text) async {
    try {
      final res = await sendLoopback(
        _http,
        'POST',
        _baseUri.resolve('/api/embed'),
        jsonBody: {'model': model, 'input': text},
        timeout: timeout,
      );
      if (res.statusCode != 200) return null;
      final embeddings =
          (jsonDecode(res.body) as Map<String, dynamic>)['embeddings'];
      if (embeddings is! List || embeddings.isEmpty) return null;
      final first = embeddings.first;
      if (first is! List || first.isEmpty) return null;
      return [for (final v in first) (v as num).toDouble()];
    } catch (_) {
      return null;
    }
  }
}

/// Calls an OpenAI-compatible `/v1/embeddings` served on this machine (LM
/// Studio). Same loopback-only rule as [OllamaEmbeddingClient]; no API key is
/// sent and none is needed.
class OpenAiCompatEmbeddingClient implements KnowledgeEmbeddingClient {
  OpenAiCompatEmbeddingClient({
    required Uri baseUri,
    required this.model,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 30),
  })  : _baseUri = baseUri,
        _http = httpClient ?? EgressGuard.live.wrapClient() {
    if (!isLoopbackUri(baseUri)) {
      throw ArgumentError.value(
        baseUri.toString(),
        'baseUri',
        'Embeddings only use a model server on this machine (loopback).',
      );
    }
  }

  @override
  final String model;
  final Duration timeout;
  final Uri _baseUri;
  final http.Client _http;

  @override
  Future<List<double>?> embed(String text) async {
    try {
      final res = await sendLoopback(
        _http,
        'POST',
        _baseUri.resolve('/v1/embeddings'),
        jsonBody: {'model': model, 'input': text},
        timeout: timeout,
      );
      if (res.statusCode != 200) return null;
      final data = (jsonDecode(res.body) as Map<String, dynamic>)['data'];
      if (data is! List || data.isEmpty) return null;
      final vector = (data.first as Map<String, dynamic>)['embedding'];
      if (vector is! List || vector.isEmpty) return null;
      return [for (final v in vector) (v as num).toDouble()];
    } catch (_) {
      return null;
    }
  }
}
