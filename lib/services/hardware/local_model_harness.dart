import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:pistisai/config/app_config.dart';
import 'package:pistisai/models/provider_configuration.dart';
import 'package:pistisai/services/hermes/hermes_endpoint_resolver.dart';
import 'package:pistisai/services/provider_discovery_service.dart';
import 'package:pistisai/services/settings_preference_service.dart';

import 'local_model_capability.dart';
import 'package:pistisai/services/egress_guard.dart';

/// Outcome of harness-first detection for local-model capability (#1220 Q35).
class LocalModelHarnessDetection {
  const LocalModelHarnessDetection({
    required this.kind,
    this.baseUrl,
    this.providers = const [],
    this.hermes,
  });

  final LocalModelHarnessKind kind;

  /// Hermes dashboard base URL when [kind] is [LocalModelHarnessKind.hermesManaged].
  final String? baseUrl;

  /// Reachable external providers for Ollama / LM Studio / llama.cpp.
  final List<LocalProviderReading> providers;

  /// Hermes status+catalog evidence when it could be read.
  final HermesLocalModelEvidence? hermes;
}

const Duration _harnessTimeout = Duration(seconds: 8);
const _loopbackHosts = {'127.0.0.1', 'localhost', '::1'};

/// Detect the local-model harness first, then collect only that harness's
/// capability evidence. Does not run a generic host hardware probe.
Future<LocalModelHarnessDetection> detectLocalModelHarness({
  http.Client? client,
  HermesEndpointResolver? hermesResolver,
  SettingsPreferenceService? settings,
  Future<List<int>> Function()? listServePorts,
}) async {
  final httpClient = client ?? EgressGuard.live.wrapClient();
  final ownsClient = client == null;
  try {
    final hermes = await _detectHermesManaged(
      httpClient,
      hermesResolver: hermesResolver ?? HermesEndpointResolver(),
      settings: settings ?? SettingsPreferenceService(),
      listServePorts: listServePorts ?? discoverWindowsHermesServePorts,
    );
    if (hermes != null) return hermes;

    final ollama = await _detectOllama(httpClient);
    if (ollama != null) return ollama;

    final lmStudio = await _detectLmStudio(httpClient);
    if (lmStudio != null) return lmStudio;

    final llama = await _detectLlamaCpp(httpClient);
    if (llama != null) return llama;

    return const LocalModelHarnessDetection(
      kind: LocalModelHarnessKind.unknown,
    );
  } finally {
    if (ownsClient) httpClient.close();
  }
}

Future<LocalModelHarnessDetection?> _detectHermesManaged(
  http.Client client, {
  required HermesEndpointResolver hermesResolver,
  required SettingsPreferenceService settings,
  required Future<List<int>> Function() listServePorts,
}) async {
  final candidates = <String>[];
  Future<void> add(String? raw) async {
    final base = _normalizeBase(raw);
    if (base == null || candidates.contains(base)) return;
    candidates.add(base);
  }

  final saved = await settings.getHermesUrl();
  await add(saved);
  await add('http://127.0.0.1:9119');
  await add(AppConfig.defaultHermesUrl);

  // Prefer a live dashboard even when the agent API also answers.
  final resolution = await hermesResolver.resolve(
    savedUrl: (saved?.isNotEmpty ?? false) ? saved : null,
  );
  if (resolution.isDesktopDashboard) {
    await add(resolution.url);
  }

  for (final port in await listServePorts()) {
    if (port > 0 && port <= 65535) {
      await add('http://127.0.0.1:$port');
    }
  }

  for (final base in candidates) {
    final health = await _statusCode(client, '$base/api/health');
    final statusCode = await _statusCode(client, '$base/api/local-models/status');
    final looksLikeDashboard = health == 200 || statusCode == 200 || statusCode == 401;
    if (!looksLikeDashboard) continue;

    HermesLocalModelEvidence? evidence;
    if (statusCode == 200) {
      evidence = await _fetchHermesEvidence(client, base);
    }
    // 401 / unreadable evidence still means Hermes managed is present.
    return LocalModelHarnessDetection(
      kind: LocalModelHarnessKind.hermesManaged,
      baseUrl: base,
      hermes: evidence,
      providers: const [LocalProviderReading('Hermes')],
    );
  }
  return null;
}

Future<HermesLocalModelEvidence?> _fetchHermesEvidence(
  http.Client client,
  String base,
) async {
  try {
    final statusRes = await client
        .get(Uri.parse('$base/api/local-models/status'))
        .timeout(_harnessTimeout);
    if (statusRes.statusCode != 200) return null;

    final catalogRes = await client
        .get(Uri.parse('$base/api/local-models/catalog'))
        .timeout(_harnessTimeout);
    if (catalogRes.statusCode != 200) {
      // Status alone is still usable for loaded-model evidence.
      return HermesLocalModelEvidence(
        loadedModelIds: _parseLoadedModelIds(statusRes.body),
        catalog: const [],
      );
    }
    return HermesLocalModelEvidence(
      loadedModelIds: _parseLoadedModelIds(statusRes.body),
      catalog: _parseCatalogFits(catalogRes.body),
    );
  } catch (e) {
    debugPrint('[LocalModelHarness] Hermes evidence failed: $e');
    return null;
  }
}

List<String> _parseLoadedModelIds(String body) {
  final data = jsonDecode(body);
  if (data is! Map) return const [];
  final loaded = data['loaded_models'];
  if (loaded is Map) {
    return [
      for (final entry in loaded.entries)
        if (entry.key is String &&
            _isLoadedState(entry.value))
          entry.key as String,
    ];
  }
  return const [];
}

bool _isLoadedState(Object? value) {
  if (value is String) {
    return value == 'loaded' || value == 'ready' || value == 'loading';
  }
  if (value is Map) {
    final nested = value['value'] ?? value['status'];
    return _isLoadedState(nested);
  }
  return false;
}

List<HermesCatalogFit> _parseCatalogFits(String body) {
  final data = jsonDecode(body);
  if (data is! Map) return const [];
  final models = data['models'];
  if (models is! List) return const [];
  return [
    for (final row in models)
      if (row is Map)
        HermesCatalogFit(
          id: '${row['id'] ?? row['model_id'] ?? ''}',
          fits: row['fits'] == true,
          spilled: row.containsKey('spilled') ? row['spilled'] == true : null,
        ),
  ];
}

Future<LocalModelHarnessDetection?> _detectOllama(http.Client client) async {
  const base = 'http://127.0.0.1:11434';
  final code = await _statusCode(client, '$base/api/tags');
  if (code != 200) return null;
  final provider = ProviderInfo(
    id: 'ollama_discovered',
    type: ProviderType.ollama,
    name: 'Ollama',
    url: base,
    isLocal: true,
    isAvailable: true,
    role: ProviderRole.supportModelProvider,
  );
  final count = await countLoadedModels(provider, client: client);
  return LocalModelHarnessDetection(
    kind: LocalModelHarnessKind.ollama,
    baseUrl: base,
    providers: [LocalProviderReading('Ollama', loadedModelCount: count)],
  );
}

Future<LocalModelHarnessDetection?> _detectLmStudio(http.Client client) async {
  const url = 'http://127.0.0.1:1234/v1/models';
  final code = await _statusCode(client, url);
  if (code != 200) return null;
  final provider = ProviderInfo(
    id: 'lmstudio_discovered',
    type: ProviderType.lmStudio,
    name: 'LM Studio',
    url: url,
    isLocal: true,
    isAvailable: true,
    role: ProviderRole.supportModelProvider,
  );
  final count = await countLoadedModels(provider, client: client);
  return LocalModelHarnessDetection(
    kind: LocalModelHarnessKind.lmStudio,
    baseUrl: 'http://127.0.0.1:1234',
    providers: [LocalProviderReading('LM Studio', loadedModelCount: count)],
  );
}

Future<LocalModelHarnessDetection?> _detectLlamaCpp(http.Client client) async {
  // Standalone llama-server defaults. Hermes managed is preferred above when
  // its dashboard answers, so this path does not inherit Hermes' answer.
  const bases = ['http://127.0.0.1:8080', 'http://127.0.0.1:8081'];
  for (final base in bases) {
    final modelsCode = await _statusCode(client, '$base/v1/models');
    if (modelsCode != 200) continue;
    final count = await _countLlamaCppLoaded(client, base);
    return LocalModelHarnessDetection(
      kind: LocalModelHarnessKind.llamaCpp,
      baseUrl: base,
      providers: [
        LocalProviderReading('llama.cpp', loadedModelCount: count),
      ],
    );
  }
  return null;
}

/// llama.cpp: `/v1/models` lists the loaded model; `/props` confirms residency.
Future<int> _countLlamaCppLoaded(http.Client client, String base) async {
  try {
    final modelsRes =
        await client.get(Uri.parse('$base/v1/models')).timeout(_harnessTimeout);
    if (modelsRes.statusCode != 200) return 0;
    final data = jsonDecode(modelsRes.body);
    var count = 0;
    if (data is Map && data['data'] is List) {
      count = (data['data'] as List).length;
    }
    if (count == 0) return 0;

    // Prefer /props when present: an empty default_generation_settings means
    // the server answered /v1/models without a resident model.
    final propsCode = await _statusCode(client, '$base/props');
    if (propsCode == 200) {
      final propsRes =
          await client.get(Uri.parse('$base/props')).timeout(_harnessTimeout);
      final props = jsonDecode(propsRes.body);
      if (props is Map) {
        final settings = props['default_generation_settings'];
        if (settings is Map && settings.isNotEmpty) return count;
        // Props present but empty: treat /v1/models count as authoritative.
      }
    }
    return count;
  } catch (_) {
    return 0;
  }
}

Future<int?> _statusCode(http.Client client, String url) async {
  try {
    final uri = Uri.parse(url);
    if (!_loopbackHosts.contains(uri.host.toLowerCase())) return null;
    final response = await client.get(uri).timeout(_harnessTimeout);
    return response.statusCode;
  } catch (_) {
    return null;
  }
}

String? _normalizeBase(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final normalized = AppConfig.normalizeHermesUrl(trimmed);
  final uri = Uri.tryParse(normalized);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    return normalized.replaceAll(RegExp(r'/+$'), '');
  }
  final portSuffix = uri.hasPort ? ':${uri.port}' : '';
  return '${uri.scheme}://${uri.host}$portSuffix';
}
