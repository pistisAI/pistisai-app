import 'dart:async';

import 'package:flutter/foundation.dart';

import 'hardware_probe.dart';
import 'hardware_probe_default_stub.dart'
    if (dart.library.io) 'hardware_probe_default_io.dart';
import 'local_model_capability.dart';
import 'local_model_harness.dart';

export 'local_model_capability.dart';
export 'local_model_harness.dart';

/// Detects the local-model harness and collects its capability evidence.
typedef LocalModelHarnessProbe = Future<LocalModelHarnessDetection> Function();

/// Answers whether this computer can host a local model (#1077, #1220) and,
/// as a separate result, whether it can run the app.
///
/// Local-model capability is harness-first (Q35): identify Hermes managed /
/// Ollama / LM Studio / llama.cpp / unknown first, then use that harness's
/// own loaded-model and fit/spill evidence. Generic host hardware probing
/// does not run before harness detection and never produces `sufficient` from
/// system RAM or an invented VRAM gate.
///
/// [checkAppRuntime] remains a separate host probe with no threshold.
///
/// Registered once in `setupCoreServices()` (`lib/di/locator.dart`); read it
/// with `serviceLocator.get<HardwareCapabilityService>()`. Tests build their
/// own instance through the constructor.
class HardwareCapabilityService {
  HardwareCapabilityService({
    PlatformHardwareProbe? probe,
    LocalModelHarnessProbe? detectHarness,
    bool useDefaultProbe = true,
    this.overallTimeout = const Duration(seconds: 15),
  })  : _probe = probe ?? (useDefaultProbe ? _defaultProbe() : null),
        _detectHarness = detectHarness ?? detectLocalModelHarness;

  /// Kept for older call sites that injected a provider scan. Prefer
  /// [detectHarness]; when only a scan is supplied, it is wrapped as an
  /// external-provider harness probe.
  factory HardwareCapabilityService.legacy({
    PlatformHardwareProbe? probe,
    Future<List<LocalProviderReading>> Function()? scanLocalProviders,
    bool useDefaultProbe = true,
    Duration overallTimeout = const Duration(seconds: 15),
  }) {
    return HardwareCapabilityService(
      probe: probe,
      useDefaultProbe: useDefaultProbe,
      overallTimeout: overallTimeout,
      detectHarness: scanLocalProviders == null
          ? null
          : () async {
              final providers = await scanLocalProviders();
              if (providers.any((p) => p.name == 'Ollama')) {
                return LocalModelHarnessDetection(
                  kind: LocalModelHarnessKind.ollama,
                  providers: providers,
                );
              }
              if (providers.any((p) => p.name == 'LM Studio')) {
                return LocalModelHarnessDetection(
                  kind: LocalModelHarnessKind.lmStudio,
                  providers: providers,
                );
              }
              if (providers.any((p) => p.name == 'llama.cpp')) {
                return LocalModelHarnessDetection(
                  kind: LocalModelHarnessKind.llamaCpp,
                  providers: providers,
                );
              }
              if (providers.isNotEmpty) {
                return LocalModelHarnessDetection(
                  kind: LocalModelHarnessKind.ollama,
                  providers: providers,
                );
              }
              return const LocalModelHarnessDetection(
                kind: LocalModelHarnessKind.unknown,
              );
            },
    );
  }

  /// Compatibility helper used by `locator.dart` registration.
  static LocalModelHarnessProbe scanWithDiscovery(Object discovery) {
    return detectLocalModelHarness;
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
  final LocalModelHarnessProbe _detectHarness;
  final Duration overallTimeout;

  Future<HardwareReport>? _pending;
  LocalModelCapabilityResult? _last;

  /// The last local-inference answer, or null before the first check
  /// finished.
  LocalModelCapabilityResult? get lastResult => _last;

  /// Both results, computing them on first use (cached until [refresh]).
  Future<HardwareReport> checkReport() => _pending ??= _compute();

  /// Local-inference result only (harness evidence; never system RAM alone).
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
      return await _harnessFirstThenAppRuntime(probe).timeout(overallTimeout);
    } catch (e) {
      debugPrint('[HardwareCapability] check failed: $e');
      return const HardwareReport(
        appRuntime: AppRuntimeCapabilityResult(AppRuntimeCapability.unknown),
        localInference: LocalModelCapabilityResult(
          capability: LocalModelCapability.unknown,
          reason: LocalModelCapabilityReason.harnessEvidenceUnavailable,
        ),
      );
    }
  }

  Future<HardwareReport> _harnessFirstThenAppRuntime(
    PlatformHardwareProbe probe,
  ) async {
    // 1. Harness first — no host hardware probe before this.
    final detection = await _safeDetect();
    final localInference = evaluateLocalModelCapability(
      harness: detection.kind,
      hermes: detection.hermes,
      providers: detection.providers,
    );
    debugPrint('[HardwareCapability] $localInference');

    // 2. App-runtime probe is separate and does not feed the local-model rule.
    final snapshot = await _safeRead(probe);
    return HardwareReport(
      appRuntime: evaluateAppRuntimeCapability(snapshot: snapshot),
      localInference: LocalModelCapabilityResult(
        capability: localInference.capability,
        reason: localInference.reason,
        harness: localInference.harness,
        snapshot: snapshot,
        localProviderNames: localInference.localProviderNames,
        loadedModelProviderNames: localInference.loadedModelProviderNames,
      ),
    );
  }

  Future<LocalModelHarnessDetection> _safeDetect() async {
    try {
      return await _detectHarness();
    } catch (e) {
      debugPrint('[HardwareCapability] harness detect failed: $e');
      return const LocalModelHarnessDetection(
        kind: LocalModelHarnessKind.unknown,
      );
    }
  }

  Future<HardwareSnapshot?> _safeRead(PlatformHardwareProbe probe) async {
    try {
      return await probe.read() ?? const HardwareSnapshot();
    } catch (_) {
      return const HardwareSnapshot();
    }
  }
}
