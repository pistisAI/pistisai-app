import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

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
        _http = httpClient ?? http.Client() {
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
      final res =
          await _http.get(_baseUri.resolve('/api/tags')).timeout(timeout);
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
      final res = await _http
          .post(
            _baseUri.resolve('/api/embed'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'model': model, 'input': text}),
          )
          .timeout(timeout);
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
