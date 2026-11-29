/// Whether the computer the app runs on can host a local model (#1077,
/// #1220).
///
/// Two separate results come out of hardware detection (owner decision):
/// [AppRuntimeCapabilityResult] says whether the app itself can run here (no
/// threshold is defined yet), and [LocalModelCapabilityResult] says whether a
/// local model can be hosted here. The thresholds below describe local model
/// inference only; they are never a requirement to run the app.
///
/// AGENTS.md wording: the app runs on the client's computer if it has enough
/// hardware; otherwise on a local machine we provide. This file holds the
/// result type, the thresholds and the pure decision rule. Detection lives in
/// `hardware_probe.dart`; nothing here touches the network or the platform.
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

/// The app-runtime rule: supported unless detection fails. Pure. The memory
/// and GPU thresholds of [LocalModelThresholds] play no part here.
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

/// Both hardware results, produced from one probe.
class HardwareReport {
  const HardwareReport(
      {required this.appRuntime, required this.localInference});

  /// Whether the app itself can run on this computer.
  final AppRuntimeCapabilityResult appRuntime;

  /// Whether this computer can host a local model.
  final LocalModelCapabilityResult localInference;
}

/// The three answers the local-inference capability check can give.
enum LocalModelCapability {
  /// This machine can host a local model.
  sufficient,

  /// This machine should use a provided local machine to host the model.
  insufficient,

  /// Detection is unavailable on this platform, or it did not return a result.
  unknown,
}

/// Why the check returned its [LocalModelCapability]. The UI and setup logic
/// read this instead of re-deriving the rule. A `sufficient` result always
/// names the signal that qualified the machine (#1220).
enum LocalModelCapabilityReason {
  /// Web, mobile or another platform without a hardware probe.
  unsupportedPlatform,

  /// The probe ran but returned no usable signal.
  probeFailed,

  /// The processor architecture is not one local model runtimes ship for.
  unsupportedArchitecture,

  /// Qualified: a local provider is reachable and reports at least one loaded
  /// model.
  loadedModel,

  /// Qualified: a dedicated GPU reports enough AVAILABLE (free) video memory.
  dedicatedGpuFreeMemory,

  /// Qualified: Apple Silicon unified memory (shared by CPU and GPU), not
  /// plain system RAM.
  appleUnifiedMemory,

  /// Not proven: no loaded model, no GPU and no unified memory was detected.
  /// System RAM alone never qualifies (CPU inference is not offered as a
  /// capability tier).
  noGpuOrLoadedModel,

  /// Not proven: a provider is reachable but reports no loaded model, and
  /// nothing else qualifies the machine.
  providerWithoutLoadedModel,

  /// Not proven: a dedicated GPU was detected but its available video memory
  /// is below [LocalModelThresholds.minimumGpuMemoryGiB].
  gpuFreeMemoryTooLow,

  /// Not proven: a GPU was detected but this platform cannot read its
  /// available video memory, so it is not counted as proof.
  gpuFreeMemoryUnknown,
}

/// Thresholds for the capability check, kept in one place.
///
/// These values describe LOCAL MODEL INFERENCE only, not the requirement to
/// run the app (see [evaluateAppRuntimeCapability]).
///
/// A machine is `sufficient` only through one of three signals (#1220):
/// a reachable local provider with at least one loaded model, a dedicated GPU
/// with at least [minimumGpuMemoryGiB] of AVAILABLE video memory, or Apple
/// Silicon unified memory of at least [minimumGpuMemoryGiB]. System RAM alone
/// never qualifies. [minimumGpuMemoryGiB] is the existing provisional figure
/// (formerly the middle-zone GPU constant); the owner has not yet confirmed a
/// final value for the target quantised model.
class LocalModelThresholds {
  const LocalModelThresholds._();

  /// Available GPU memory (or Apple unified memory) needed to qualify.
  static const int minimumGpuMemoryGiB = 8;

  /// Share of the nominal size a machine must report to count as that size.
  static const double reportedMemoryTolerance = 0.9;

  /// Architectures local model runtimes publish builds for (lower case, as
  /// returned by `uname -m` or `PROCESSOR_ARCHITECTURE`).
  static const Set<String> supportedArchitectures = {
    'x86_64',
    'amd64',
    'x64',
    'arm64',
    'aarch64',
  };

  static const int bytesPerGiB = 1024 * 1024 * 1024;

  static int get minimumGpuMemoryBytes =>
      (minimumGpuMemoryGiB * bytesPerGiB * reportedMemoryTolerance).floor();
}

/// Raw hardware signals read from this computer. Any field may be null when
/// the platform did not report it.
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

  /// Dedicated video memory, when the platform reports it: NVIDIA
  /// (`nvidia-smi`), AMD on Linux (`rocm-smi` or sysfs) and AMD on Windows
  /// (registry). Null when unknown. Never set for [gpuSharesSystemMemory].
  final int? gpuMemoryBytes;

  /// Video memory that is free right now, when the platform reports it
  /// (NVIDIA via `nvidia-smi memory.free`). Null when unknown; a GPU without
  /// it is not counted as proof. This, not [gpuMemoryBytes], drives the
  /// decision.
  final int? gpuFreeMemoryBytes;

  /// True for a GPU that uses system memory (Apple Silicon unified memory).
  /// It has no dedicated video memory; its unified memory is compared to
  /// [LocalModelThresholds.minimumGpuMemoryGiB] and labelled as unified.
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

/// The answer of the capability check, with the signals that produced it.
class LocalModelCapabilityResult {
  const LocalModelCapabilityResult({
    required this.capability,
    required this.reason,
    this.snapshot,
    this.localProviderNames = const [],
    this.loadedModelProviderNames = const [],
  });

  final LocalModelCapability capability;
  final LocalModelCapabilityReason reason;

  /// Null when no probe exists for this platform.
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
      '$snapshot, providers: $localProviderNames, '
      'loaded: $loadedModelProviderNames)';
}

/// The decision rule. Pure: same inputs, same answer.
///
/// `sufficient` only through a loaded model on a reachable provider, enough
/// available GPU memory, or Apple Silicon unified memory. Total system RAM is
/// never a qualifying signal (#1220).
///
/// [snapshot] is null when the platform has no probe (web, mobile).
LocalModelCapabilityResult evaluateLocalModelCapability({
  required HardwareSnapshot? snapshot,
  List<LocalProviderReading> providers = const [],
}) {
  final names = [for (final p in providers) p.name];
  final loaded = [
    for (final p in providers)
      if (p.hasLoadedModel) p.name,
  ];
  if (snapshot == null) {
    return LocalModelCapabilityResult(
      capability: LocalModelCapability.unknown,
      reason: LocalModelCapabilityReason.unsupportedPlatform,
      localProviderNames: names,
      loadedModelProviderNames: loaded,
    );
  }

  LocalModelCapabilityResult result(
    LocalModelCapability capability,
    LocalModelCapabilityReason reason,
  ) =>
      LocalModelCapabilityResult(
        capability: capability,
        reason: reason,
        snapshot: snapshot,
        localProviderNames: names,
        loadedModelProviderNames: loaded,
      );

  final arch = snapshot.architecture;
  if (arch != null &&
      !LocalModelThresholds.supportedArchitectures.contains(arch)) {
    return result(
      LocalModelCapability.insufficient,
      LocalModelCapabilityReason.unsupportedArchitecture,
    );
  }

  // 1. Direct evidence: a provider already has a model loaded.
  if (loaded.isNotEmpty) {
    return result(
      LocalModelCapability.sufficient,
      LocalModelCapabilityReason.loadedModel,
    );
  }

  // 2. A dedicated GPU with enough available (free) video memory.
  final free = snapshot.gpuFreeMemoryBytes;
  if (free != null && free >= LocalModelThresholds.minimumGpuMemoryBytes) {
    return result(
      LocalModelCapability.sufficient,
      LocalModelCapabilityReason.dedicatedGpuFreeMemory,
    );
  }

  // 3. Apple Silicon unified memory, labelled as such.
  final total = snapshot.totalMemoryBytes;
  if (snapshot.gpuSharesSystemMemory &&
      total != null &&
      total >= LocalModelThresholds.minimumGpuMemoryBytes) {
    return result(
      LocalModelCapability.sufficient,
      LocalModelCapabilityReason.appleUnifiedMemory,
    );
  }

  // Nothing qualified. Say why, truthfully.
  if (free != null) {
    return result(
      LocalModelCapability.insufficient,
      LocalModelCapabilityReason.gpuFreeMemoryTooLow,
    );
  }
  if (snapshot.gpuName != null && !snapshot.gpuSharesSystemMemory) {
    return result(
      LocalModelCapability.insufficient,
      LocalModelCapabilityReason.gpuFreeMemoryUnknown,
    );
  }
  if (total == null || total <= 0) {
    return result(
      LocalModelCapability.unknown,
      LocalModelCapabilityReason.probeFailed,
    );
  }
  return result(
    LocalModelCapability.insufficient,
    names.isNotEmpty
        ? LocalModelCapabilityReason.providerWithoutLoadedModel
        : LocalModelCapabilityReason.noGpuOrLoadedModel,
  );
}
