import 'hardware/local_model_capability.dart';

/// How this installation treats larger cloud inference (#1128).
///
/// * [personal]: today's behaviour. Optional cloud model providers follow the
///   existing consent switches and may be any registered provider.
/// * [sealed]: the model runs locally, and larger cloud inference is limited
///   to providers flagged `dpaBacked` in `CloudOutboundPolicy` (enterprise
///   providers under a Data Processing Agreement). The existing Cloud
///   services consent switches are still required; there is no separate
///   per-provider consent flow.
enum DeploymentProfile {
  personal,
  sealed;

  /// Stored value. Anything unknown or missing reads as [personal].
  static DeploymentProfile fromStorage(String? value) =>
      value == DeploymentProfile.sealed.name
          ? DeploymentProfile.sealed
          : DeploymentProfile.personal;
}

/// Whether this computer can load a decent local model, for a sealed setup.
enum SealedLocalModelReadiness {
  /// The local-inference check says this computer can host a local model.
  ready,

  /// The check says it cannot; a local machine we provide can host the model.
  notReady,

  /// Detection is unavailable or returned nothing.
  unknown,
}

/// Maps the existing local-inference result to a sealed-setup readiness.
/// Pure. It adds no thresholds: [LocalModelThresholds] decide the tier.
SealedLocalModelReadiness sealedLocalModelReadiness(
  LocalModelCapabilityResult result,
) {
  switch (result.capability) {
    case LocalModelCapability.sufficient:
      return SealedLocalModelReadiness.ready;
    case LocalModelCapability.insufficient:
      return SealedLocalModelReadiness.notReady;
    case LocalModelCapability.unknown:
      return SealedLocalModelReadiness.unknown;
  }
}
