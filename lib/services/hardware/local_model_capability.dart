/// Whether the computer the app runs on can host a local model (#1077,
/// #1220).
///
/// Two separate results come out of hardware detection (owner decision):
/// [AppRuntimeCapabilityResult] says whether the app itself can run here (no
/// threshold is defined yet), and [LocalModelCapabilityResult] says whether a
/// local model can be hosted here.
///
/// Local-model capability is harness-first (Q35 / #1220): identify the agent
/// harness or local provider first, then use that harness's own loaded-model
/// and fit/spill evidence. Generic host hardware probing (system RAM, an
/// invented VRAM gate, Apple unified memory alone) never produces `sufficient`.
library;

/// The answers of the app-runtime check. There is deliberately no
/// "unsupported" value: no hardware minimum is defined for the app itself.
enum AppRuntimeCapability {
  /// Reported as supported: an ordinary desktop or laptop is expected to run
  /// the app. This is an assumption, not a measured threshold.
  supported,

  /// Detection failed or is not available on this platform. This does not
  /// mean the app cannot run here.
  unknown,
}

/// The answer of the app-runtime check.
class AppRuntimeCapabilityResult {
  const AppRuntimeCapabilityResult(this.capability);

  final AppRuntimeCapability capability;

  bool get isSupported => capability == AppRuntimeCapability.supported;

  @override
  String toString() => 'AppRuntimeCapabilityResult(${capability.name})';
}

/// The app-runtime rule: supported unless detection fails. Pure. Local-model
/// harness evidence plays no part here.
///
/// [snapshot] is null when the platform has no probe; a snapshot with no
/// signal at all means the probe ran but returned nothing.
AppRuntimeCapabilityResult evaluateAppRuntimeCapability({
  required HardwareSnapshot? snapshot,
}) {
  final detected = snapshot != null &&
      (snapshot.architecture != null || (snapshot.totalMemoryBytes ?? 0) > 0);
  return AppRuntimeCapabilityResult(
    detected ? AppRuntimeCapability.supported : AppRuntimeCapability.unknown,
  );
}

/// Both hardware results, produced from one check.
class HardwareReport {
  const HardwareReport(
      {required this.appRuntime, required this.localInference});

  /// Whether the app itself can run on this computer.
  final AppRuntimeCapabilityResult appRuntime;

  /// Whether this computer can host a local model.
  final LocalModelCapabilityResult localInference;
}

/// Which local-model harness/provider the check is scoped to.
enum LocalModelHarnessKind {
  /// Hermes managed local-models API (`/api/local-models/...`).
  hermesManaged,

  /// Ollama on loopback.
  ollama,

  /// LM Studio on loopback.
  lmStudio,

  /// A standalone llama.cpp / llama-server on loopback.
  llamaCpp,

  /// Nothing identifiable answered.
  unknown,
}

/// The three answers the local-inference capability check can give.
enum LocalModelCapability {
  /// This machine can host a local model.
  sufficient,

  /// This machine should use a provided local machine to host the model.
  insufficient,

  /// Detection is unavailable, or the harness exposed no usable evidence.
  unknown,
}

/// Why the check returned its [LocalModelCapability]. The UI and setup logic
/// read this instead of re-deriving the rule. A `sufficient` result always
/// names the harness signal that qualified the machine (#1220).
enum LocalModelCapabilityReason {
  /// Web, mobile or another platform without a harness probe.
  unsupportedPlatform,

  /// No local harness or provider was detected.
  noHarnessDetected,

  /// A harness was found but it exposed no capability evidence (for example
  /// Hermes `/api/local-models/status` and `/catalog` were unreachable or
  /// unauthorized).
  harnessEvidenceUnavailable,

  /// Qualified: Hermes `/api/local-models/status` reports at least one loaded
  /// model.
  hermesLoadedModel,

  /// Qualified: Hermes `/api/local-models/catalog` reports a build that fits
  /// fully on GPU (`fits` and not `spilled`).
  hermesCatalogGpuFit,

  /// Not proven: Hermes catalog only offers builds that spill to system RAM.
  hermesCatalogSpillOnly,

  /// Not proven: Hermes catalog reports no build that fits this machine.
  hermesCatalogNoFit,

  /// Qualified: an external provider reports at least one loaded model.
  loadedModel,

  /// Not proven: an external provider is reachable but reports no loaded
  /// model. Host RAM/VRAM alone does not fill the gap.
  providerWithoutLoadedModel,
}

/// Display helpers only. No VRAM threshold is an approved sufficient signal.
class LocalModelThresholds {
  const LocalModelThresholds._();

  static const int bytesPerGiB = 1024 * 1024 * 1024;
}

/// Raw hardware signals read from this computer. Any field may be null when
/// the platform did not report it. Used for the app-runtime check and for
/// detail text — never as standalone proof of local-model capability.
class HardwareSnapshot {
  const HardwareSnapshot({
    this.architecture,
    this.totalMemoryBytes,
    this.availableMemoryBytes,
    this.gpuName,
    this.gpuMemoryBytes,
    this.gpuFreeMemoryBytes,
    this.gpuSharesSystemMemory = false,
  });

  /// Normalised to lower case, e.g. `x86_64`, `arm64`.
  final String? architecture;
  final int? totalMemoryBytes;
  final int? availableMemoryBytes;
  final String? gpuName;

  /// Dedicated video memory, when the platform reports it.
  final int? gpuMemoryBytes;

  /// Video memory that is free right now, when the platform reports it.
  final int? gpuFreeMemoryBytes;

  /// True for a GPU that uses system memory (Apple Silicon unified memory).
  final bool gpuSharesSystemMemory;

  @override
  String toString() => 'HardwareSnapshot(arch: $architecture, '
      'total: $totalMemoryBytes, available: $availableMemoryBytes, '
      'gpu: $gpuName, gpuMemory: $gpuMemoryBytes, '
      'gpuFree: $gpuFreeMemoryBytes, '
      'gpuShared: $gpuSharesSystemMemory)';
}

/// One reachable local model provider and how many models it reports loaded.
class LocalProviderReading {
  const LocalProviderReading(this.name, {this.loadedModelCount = 0});

  final String name;
  final int loadedModelCount;

  bool get hasLoadedModel => loadedModelCount > 0;
}

/// One Hermes catalog row's fit/spill facts for this machine.
class HermesCatalogFit {
  const HermesCatalogFit({
    required this.id,
    required this.fits,
    this.spilled,
  });

  final String id;
  final bool fits;

  /// `true` when Hermes says the build uses system RAM spill. `false` when it
  /// runs fully on GPU. Null when Hermes did not publish a spill flag.
  final bool? spilled;
}

/// Evidence from Hermes `GET /api/local-models/status` and `/catalog`.
class HermesLocalModelEvidence {
  const HermesLocalModelEvidence({
    required this.loadedModelIds,
    required this.catalog,
  });

  /// Model ids Hermes reports as loaded / ready / loading.
  final List<String> loadedModelIds;

  /// Catalog rows priced for this machine.
  final List<HermesCatalogFit> catalog;

  bool get hasLoadedModel => loadedModelIds.isNotEmpty;
}

/// The answer of the capability check, with the signals that produced it.
class LocalModelCapabilityResult {
  const LocalModelCapabilityResult({
    required this.capability,
    required this.reason,
    this.harness = LocalModelHarnessKind.unknown,
    this.snapshot,
    this.localProviderNames = const [],
    this.loadedModelProviderNames = const [],
  });

  final LocalModelCapability capability;
  final LocalModelCapabilityReason reason;
  final LocalModelHarnessKind harness;

  /// Null when no probe exists for this platform. Never a sufficient signal
  /// by itself.
  final HardwareSnapshot? snapshot;

  /// Names of local model providers found reachable on loopback.
  final List<String> localProviderNames;

  /// Names of reachable providers that report at least one loaded model.
  final List<String> loadedModelProviderNames;

  bool get localProviderReachable => localProviderNames.isNotEmpty;

  bool get isSufficient => capability == LocalModelCapability.sufficient;

  static const LocalModelCapabilityResult unsupportedPlatform =
      LocalModelCapabilityResult(
    capability: LocalModelCapability.unknown,
    reason: LocalModelCapabilityReason.unsupportedPlatform,
  );

  @override
  String toString() =>
      'LocalModelCapabilityResult(${capability.name}, ${reason.name}, '
      'harness: ${harness.name}, $snapshot, providers: $localProviderNames, '
      'loaded: $loadedModelProviderNames)';
}

/// Harness-first decision rule. Pure: same inputs, same answer.
///
/// Detect the harness first, then use only that harness's evidence. System
/// RAM, an invented free-VRAM gate, and Apple unified memory alone never
/// produce `sufficient` (#1220 Q35).
LocalModelCapabilityResult evaluateLocalModelCapability({
  required LocalModelHarnessKind harness,
  HermesLocalModelEvidence? hermes,
  List<LocalProviderReading> providers = const [],
  HardwareSnapshot? snapshot,
}) {
  final names = [for (final p in providers) p.name];
  final loaded = [
    for (final p in providers)
      if (p.hasLoadedModel) p.name,
  ];

  LocalModelCapabilityResult result(
    LocalModelCapability capability,
    LocalModelCapabilityReason reason, {
    List<String>? providerNames,
    List<String>? loadedNames,
  }) =>
      LocalModelCapabilityResult(
        capability: capability,
        reason: reason,
        harness: harness,
        snapshot: snapshot,
        localProviderNames: providerNames ?? names,
        loadedModelProviderNames: loadedNames ?? loaded,
      );

  switch (harness) {
    case LocalModelHarnessKind.hermesManaged:
      return _evaluateHermes(hermes, result);
    case LocalModelHarnessKind.ollama:
    case LocalModelHarnessKind.lmStudio:
    case LocalModelHarnessKind.llamaCpp:
      // External providers never inherit Hermes catalog/status answers.
      if (loaded.isNotEmpty) {
        return result(
          LocalModelCapability.sufficient,
          LocalModelCapabilityReason.loadedModel,
        );
      }
      if (names.isNotEmpty) {
        return result(
          LocalModelCapability.insufficient,
          LocalModelCapabilityReason.providerWithoutLoadedModel,
        );
      }
      return result(
        LocalModelCapability.unknown,
        LocalModelCapabilityReason.harnessEvidenceUnavailable,
      );
    case LocalModelHarnessKind.unknown:
      return result(
        LocalModelCapability.unknown,
        LocalModelCapabilityReason.noHarnessDetected,
      );
  }
}

LocalModelCapabilityResult _evaluateHermes(
  HermesLocalModelEvidence? hermes,
  LocalModelCapabilityResult Function(
    LocalModelCapability capability,
    LocalModelCapabilityReason reason, {
    List<String>? providerNames,
    List<String>? loadedNames,
  }) result,
) {
  if (hermes == null) {
    return result(
      LocalModelCapability.unknown,
      LocalModelCapabilityReason.harnessEvidenceUnavailable,
      providerNames: const ['Hermes'],
    );
  }

  if (hermes.hasLoadedModel) {
    return result(
      LocalModelCapability.sufficient,
      LocalModelCapabilityReason.hermesLoadedModel,
      providerNames: const ['Hermes'],
      loadedNames: const ['Hermes'],
    );
  }

  final gpuFit = hermes.catalog
      .where((row) => row.fits && row.spilled == false)
      .toList(growable: false);
  if (gpuFit.isNotEmpty) {
    return result(
      LocalModelCapability.sufficient,
      LocalModelCapabilityReason.hermesCatalogGpuFit,
      providerNames: const ['Hermes'],
    );
  }

  final spillOnly = hermes.catalog
      .where((row) => row.fits && row.spilled == true)
      .toList(growable: false);
  if (spillOnly.isNotEmpty) {
    return result(
      LocalModelCapability.insufficient,
      LocalModelCapabilityReason.hermesCatalogSpillOnly,
      providerNames: const ['Hermes'],
    );
  }

  if (hermes.catalog.isNotEmpty) {
    return result(
      LocalModelCapability.insufficient,
      LocalModelCapabilityReason.hermesCatalogNoFit,
      providerNames: const ['Hermes'],
    );
  }

  return result(
    LocalModelCapability.unknown,
    LocalModelCapabilityReason.harnessEvidenceUnavailable,
    providerNames: const ['Hermes'],
  );
}
