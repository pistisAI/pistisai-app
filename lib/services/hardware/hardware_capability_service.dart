import 'dart:async';

import 'package:flutter/foundation.dart';

import '../provider_discovery_service.dart';
import 'hardware_probe.dart';
import 'hardware_probe_default_stub.dart'
    if (dart.library.io) 'hardware_probe_default_io.dart';
import 'local_model_capability.dart';

export 'local_model_capability.dart';

/// Lists local model providers (Ollama / LM Studio) reachable on loopback,
/// each with the number of models it reports loaded.
typedef LocalProviderScan = Future<List<LocalProviderReading>> Function();

/// Answers whether this computer can host a local model (#1077) and, as a
/// separate result, whether it can run the app.
///
/// The loaded-model / GPU-memory rule applies to local model inference only
/// ([check]); [checkAppRuntime] has no threshold and reports supported unless
/// detection fails.
///
/// Combines the hardware probe with a loopback scan for a local model
/// provider through [ProviderDiscoveryService]. No cloud call is made. The
/// result is cached, so onboarding and later setup logic share one answer;
/// call [refresh] to probe again. [check] never throws: any failure answers
/// `unknown`.
///
/// Registered once in `setupCoreServices()` (`lib/di/locator.dart`); read it
/// with `serviceLocator.get<HardwareCapabilityService>()`. Tests build their
/// own instance through the constructor.
class HardwareCapabilityService {
  HardwareCapabilityService({
    PlatformHardwareProbe? probe,
    LocalProviderScan? scanLocalProviders,
    bool useDefaultProbe = true,
    this.overallTimeout = const Duration(seconds: 15),
    this.providerScanTimeout = const Duration(seconds: 12),
  })  : _probe = probe ?? (useDefaultProbe ? _defaultProbe() : null),
        _scanLocalProviders = scanLocalProviders;

  /// Uses [ProviderDiscoveryService.scanForSupportModelProviders], which only
  /// probes loopback ports of Ollama and LM Studio.
  static LocalProviderScan scanWithDiscovery(
    ProviderDiscoveryService discovery,
  ) {
    return () async {
      final providers = await discovery.scanForSupportModelProviders();
      final local = [
        for (final p in providers)
          if (p.isLocal && p.isAvailable) p,
      ];
      return Future.wait([
        for (final p in local)
          countLoadedModels(p).then(
            (count) => LocalProviderReading(p.name, loadedModelCount: count),
          ),
      ]);
    };
  }

  static PlatformHardwareProbe? _defaultProbe() {
    if (kIsWeb) return null;
    try {
      return createDefaultHardwareProbe();
    } catch (_) {
      return null;
    }
  }

  final PlatformHardwareProbe? _probe;
  final LocalProviderScan? _scanLocalProviders;
  final Duration overallTimeout;

  /// Kept below [overallTimeout] so a slow scan still leaves the hardware
  /// answer (the discovery scan itself gives up after 10 seconds).
  final Duration providerScanTimeout;

  Future<HardwareReport>? _pending;
  LocalModelCapabilityResult? _last;

  /// The last local-inference answer, or null before the first check
  /// finished.
  LocalModelCapabilityResult? get lastResult => _last;

  /// Both results, computing them on first use (cached until [refresh]).
  Future<HardwareReport> checkReport() => _pending ??= _compute();

  /// Local-inference result only (loaded model, available GPU memory or
  /// Apple unified memory; never system RAM alone).
  Future<LocalModelCapabilityResult> check() async =>
      (await checkReport()).localInference;

  /// App-runtime result only: supported unless detection fails.
  Future<AppRuntimeCapabilityResult> checkAppRuntime() async =>
      (await checkReport()).appRuntime;

  /// Discards the cached answer and probes again.
  Future<LocalModelCapabilityResult> refresh() {
    _pending = null;
    return check();
  }

  Future<HardwareReport> _compute() async {
    final report = await _computeUncached();
    _last = report.localInference;
    return report;
  }

  Future<HardwareReport> _computeUncached() async {
    final probe = _probe;
    if (probe == null || !probe.isSupported) {
      return const HardwareReport(
        appRuntime: AppRuntimeCapabilityResult(AppRuntimeCapability.unknown),
        localInference: LocalModelCapabilityResult.unsupportedPlatform,
      );
    }
    try {
      return await _probeAndEvaluate(probe).timeout(overallTimeout);
    } catch (e) {
      debugPrint('[HardwareCapability] check failed: $e');
      return const HardwareReport(
        appRuntime: AppRuntimeCapabilityResult(AppRuntimeCapability.unknown),
        localInference: LocalModelCapabilityResult(
          capability: LocalModelCapability.unknown,
          reason: LocalModelCapabilityReason.probeFailed,
        ),
      );
    }
  }

  Future<HardwareReport> _probeAndEvaluate(
    PlatformHardwareProbe probe,
  ) async {
    final results = await Future.wait<Object?>([
      _safeRead(probe),
      _safeScan(),
    ]);
    final snapshot = results[0] as HardwareSnapshot?;
    final result = evaluateLocalModelCapability(
      snapshot: snapshot,
      providers: results[1] as List<LocalProviderReading>,
    );
    debugPrint('[HardwareCapability] $result');
    return HardwareReport(
      appRuntime: evaluateAppRuntimeCapability(snapshot: snapshot),
      localInference: result,
    );
  }

  Future<HardwareSnapshot?> _safeRead(PlatformHardwareProbe probe) async {
    try {
      return await probe.read() ?? const HardwareSnapshot();
    } catch (_) {
      return const HardwareSnapshot();
    }
  }

  Future<List<LocalProviderReading>> _safeScan() async {
    final scan = _scanLocalProviders;
    if (scan == null) return const [];
    try {
      return await scan().timeout(providerScanTimeout);
    } catch (_) {
      return const [];
    }
  }
}
