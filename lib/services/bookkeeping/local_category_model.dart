import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../hardware/local_model_capability.dart';
import '../hardware/local_model_harness.dart';
import '../hermes/hermes_endpoint_resolver.dart';
import '../knowledge/knowledge_embedding_client.dart';
import 'chart_of_accounts.dart';
import 'package:pistisai/services/egress_guard.dart';

/// A model on this computer that can pick a category code for a draft.
///
/// Implementations must never reach a non-loopback host and must never use a
/// cloud provider: bookkeeping drafts stay on the device.
abstract class LocalCategoryModel {
  /// True when a usable local model was found. Checked once per import, not
  /// once per draft.
  Future<bool> isAvailable();

  /// The model's raw answer to [prompt], or null when it did not answer in
  /// time or failed. Never throws.
  Future<String?> complete(String prompt);
}

/// Prompt asking for exactly one code from [accounts]. Only the vendor, a
/// short description and the amounts are sent, plus the chart of accounts.
String buildCategoryPrompt({
  required String vendor,
  required String description,
  required int totalCents,
  required int gstCents,
  required int qstCents,
  required List<BookkeepingAccount> accounts,
}) {
  String money(int cents) => (cents / 100).toStringAsFixed(2);
  String clip(String s, int max) {
    final String one = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return one.length <= max ? one : one.substring(0, max);
  }

  final StringBuffer b = StringBuffer()
    ..writeln('Pick the expense category for this purchase.')
    ..writeln('Vendor: ${clip(vendor, 80)}')
    ..writeln('Description: ${clip(description, 300)}')
    ..writeln('Total: ${money(totalCents)}, '
        'GST: ${money(gstCents)}, QST: ${money(qstCents)}')
    ..writeln('Categories (code: name):');
  for (final BookkeepingAccount a in accounts) {
    b.writeln('${a.code}: ${a.name}');
  }
  b.writeln('Answer with exactly one category code from the list and '
      'nothing else.');
  return b.toString();
}

/// The account in [accounts] whose code is the model's whole answer, or null.
/// Anything else (extra words, an unknown code) is rejected, never guessed.
BookkeepingAccount? parseCategoryAnswer(
  String? answer,
  List<BookkeepingAccount> accounts,
) {
  if (answer == null) return null;
  final String code =
      answer.trim().replaceAll(RegExp(r'^["\x27`]+|["\x27`.]+$'), '');
  if (code.isEmpty) return null;
  for (final BookkeepingAccount a in accounts) {
    if (a.code == code) return a;
  }
  return null;
}

/// Default discovery: the existing harness-first detection, with the Hermes
/// lookup limited to loopback so no saved remote URL is ever probed.
Future<LocalModelHarnessDetection> detectLoopbackHarness() {
  return detectLocalModelHarness(
    hermesResolver: HermesEndpointResolver(
      probe: (Uri uri) => OllamaEmbeddingClient.isLoopbackHost(uri.host)
          ? probeHermesEndpoint(uri)
          : Future<int?>.value(null),
    ),
  );
}

/// [LocalCategoryModel] over a detected Ollama, LM Studio or llama.cpp on
/// loopback. Every request is checked against the loopback rule first; a
/// detected endpoint on any other host means no request at all.
class LoopbackCategoryModel implements LocalCategoryModel {
  LoopbackCategoryModel({
    this._client,
    Future<LocalModelHarnessDetection> Function()? detect,
    this.timeout = const Duration(seconds: 12),
  })  : _detect = detect ?? detectLoopbackHarness;

  final http.Client? _client;
  final Future<LocalModelHarnessDetection> Function() _detect;

  /// Applies to each request.
  final Duration timeout;

  LocalModelHarnessKind? _kind;
  Uri? _base;
  String? _model;

  static bool _isLoopback(Uri uri) =>
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      OllamaEmbeddingClient.isLoopbackHost(uri.host);

  @override
  Future<bool> isAvailable() async {
    _kind = null;
    _base = null;
    _model = null;
    final http.Client client = _client ?? EgressGuard.live.wrapClient();
    try {
      final LocalModelHarnessDetection d = await _detect();
      final LocalModelHarnessKind kind = d.kind;
      // Hermes is an agent runtime, not a plain model endpoint: not used.
      if (kind != LocalModelHarnessKind.ollama &&
          kind != LocalModelHarnessKind.lmStudio &&
          kind != LocalModelHarnessKind.llamaCpp) {
        return false;
      }
      final Uri? base = d.baseUrl == null ? null : Uri.tryParse(d.baseUrl!);
      if (base == null || !_isLoopback(base)) return false;
      final String? model = await _pickModel(client, kind, base);
      if (model == null) return false;
      _kind = kind;
      _base = base;
      _model = model;
      return true;
    } catch (_) {
      return false;
    } finally {
      if (_client == null) client.close();
    }
  }

  Future<dynamic> _getJson(http.Client client, Uri uri) async {
    if (!_isLoopback(uri)) return null;
    final http.Response r = await client.get(uri).timeout(timeout);
    if (r.statusCode != 200) return null;
    return jsonDecode(r.body);
  }

  bool _usable(String name) => !name.toLowerCase().contains('embed');

  Future<String?> _pickModel(
    http.Client client,
    LocalModelHarnessKind kind,
    Uri base,
  ) async {
    if (kind == LocalModelHarnessKind.ollama) {
      for (final String path in const <String>['/api/ps', '/api/tags']) {
        final dynamic j = await _getJson(client, base.resolve(path));
        final dynamic models = j is Map ? j['models'] : null;
        if (models is List) {
          for (final dynamic m in models) {
            final dynamic name = m is Map ? m['name'] : null;
            if (name is String && name.isNotEmpty && _usable(name)) {
              return name;
            }
          }
        }
      }
      return null;
    }
    final dynamic j = await _getJson(client, base.resolve('/v1/models'));
    final dynamic models = j is Map ? j['data'] : null;
    if (models is List) {
      for (final dynamic m in models) {
        final dynamic id = m is Map ? m['id'] : null;
        if (id is String && id.isNotEmpty && _usable(id)) return id;
      }
    }
    return null;
  }

  @override
  Future<String?> complete(String prompt) async {
    final Uri? base = _base;
    final String? model = _model;
    final LocalModelHarnessKind? kind = _kind;
    if (base == null || model == null || kind == null || !_isLoopback(base)) {
      return null;
    }
    final http.Client client = _client ?? EgressGuard.live.wrapClient();
    try {
      final bool ollama = kind == LocalModelHarnessKind.ollama;
      final Uri uri =
          base.resolve(ollama ? '/api/chat' : '/v1/chat/completions');
      if (!_isLoopback(uri)) return null;
      final List<Map<String, String>> messages = <Map<String, String>>[
        <String, String>{'role': 'user', 'content': prompt},
      ];
      final Map<String, dynamic> body = ollama
          ? <String, dynamic>{
              'model': model,
              'messages': messages,
              'stream': false,
              'options': <String, dynamic>{
                'temperature': 0,
                'num_predict': 16,
              },
            }
          : <String, dynamic>{
              'model': model,
              'messages': messages,
              'stream': false,
              'temperature': 0,
              'max_tokens': 16,
            };
      final http.Response r = await client
          .post(
            uri,
            headers: const <String, String>{'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(timeout);
      if (r.statusCode != 200) return null;
      final dynamic j = jsonDecode(r.body);
      if (j is! Map) return null;
      if (ollama) {
        final dynamic m = j['message'];
        final dynamic c = m is Map ? m['content'] : null;
        return c is String ? c : null;
      }
      final dynamic choices = j['choices'];
      if (choices is List && choices.isNotEmpty && choices.first is Map) {
        final dynamic m = (choices.first as Map)['message'];
        final dynamic c = m is Map ? m['content'] : null;
        return c is String ? c : null;
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (_client == null) client.close();
    }
  }
}
