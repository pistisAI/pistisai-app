import '../gui_automation_service.dart';
import '../self_improvement_consent_service.dart';
import '../settings_preference_service.dart';
import 'access_profile.dart';

/// What happened to one setting when a profile was applied.
enum AccessApplyStatus {
  /// The app changed it and confirmed the change.
  applied,

  /// It already had the requested value; nothing was written.
  unchanged,

  /// The user did not confirm a high-risk request. Nothing was changed.
  notConfirmed,

  /// The change could not be saved or confirmed. The setting is as before
  /// (high-risk consents fail to off).
  failed,

  /// No control exists for it here: the setting is not available yet, or this
  /// setup cannot enforce it. It is never applied.
  unavailable,
}

class AccessApplyResult {
  const AccessApplyResult(this.items);

  final Map<AccessSettingId, AccessApplyStatus> items;

  AccessApplyStatus statusOf(AccessSettingId id) =>
      items[id] ?? AccessApplyStatus.unavailable;

  /// True when every setting the user asked for was applied or already set.
  /// Settings with no control behind them are never part of the request.
  bool get complete => items.entries.every((e) =>
      accessSettingAvailability[e.key] != SettingAvailability.settable ||
      e.value == AccessApplyStatus.applied ||
      e.value == AccessApplyStatus.unchanged);
}

/// Applies a wizard draft to the real settings (#1205).
///
/// It only touches settings the app can enforce. Settings without a control
/// are reported as [AccessApplyStatus.unavailable] and never written. A
/// high-risk request without the user's consent changes nothing. Consent state
/// is written, read back and audited by the services that own it.
class AccessProfileApplier {
  AccessProfileApplier({
    required SettingsPreferenceService settings,
    GuiAutomationService? screenControl,
    SelfImprovementConsentService? selfImprovement,
  })  : _settings = settings,
        _screen = screenControl,
        _self = selfImprovement;

  final SettingsPreferenceService _settings;
  final GuiAutomationService? _screen;
  final SelfImprovementConsentService? _self;

  /// True when screen control can be enforced on this setup.
  bool get screenControlAvailable => _screen?.stateAvailable ?? false;

  /// True when self-improvement can be enforced on this setup.
  bool get selfImprovementAvailable => _self?.available ?? false;

  Future<AccessApplyResult> apply(AccessProfileDraft draft) async {
    final values = draft.values;
    final items = <AccessSettingId, AccessApplyStatus>{
      for (final entry in accessSettingAvailability.entries)
        if (entry.value != SettingAvailability.settable)
          entry.key: AccessApplyStatus.unavailable,
    };
    // The approval mode is always on; it is not something this applies.
    items[AccessSettingId.approvalMode] = AccessApplyStatus.unchanged;

    items[AccessSettingId.deploymentProfile] = await _applyDeployment(draft);
    items[AccessSettingId.cloudOutbound] = await _applyCloud(values.cloud);
    items[AccessSettingId.screenControl] = await _applyConsent(
      draft: draft,
      id: AccessSettingId.screenControl,
      want: values.screenControl,
      available: screenControlAvailable,
      read: () async {
        final screen = _screen!;
        await screen.load();
        return screen.consentGranted;
      },
      write: (value) => _screen!.setConsent(value),
    );
    items[AccessSettingId.selfImprovement] = await _applyConsent(
      draft: draft,
      id: AccessSettingId.selfImprovement,
      want: values.selfImprovement,
      available: selfImprovementAvailable,
      read: () async {
        final self = _self!;
        await self.load();
        return self.granted;
      },
      write: (value) => _self!.setConsent(value),
    );

    final result = AccessApplyResult(Map.unmodifiable(items));
    try {
      await _settings.setAccessProfile(
        draft.profile.id,
        customized: draft.isCustomized || !result.complete,
      );
    } catch (_) {
      // The settings above are the source of truth; the stored choice only
      // labels them.
    }
    return result;
  }

  Future<AccessApplyStatus> _applyDeployment(AccessProfileDraft draft) async {
    final want = draft.values.deployment;
    if (draft.needsConsent(AccessSettingId.deploymentProfile)) {
      return AccessApplyStatus.notConfirmed;
    }
    try {
      if (await _settings.getDeploymentProfile() == want) {
        return AccessApplyStatus.unchanged;
      }
      await _settings.setDeploymentProfile(want);
      return AccessApplyStatus.applied;
    } catch (_) {
      return AccessApplyStatus.failed;
    }
  }

  Future<AccessApplyStatus> _applyCloud(CloudOutboundChoice choice) async {
    if (choice == CloudOutboundChoice.existingConsent) {
      return AccessApplyStatus.unchanged;
    }
    try {
      await _settings.setCloudServicesEnabled(false);
      await _settings.setCloudLlmProvidersEnabled(false);
      return AccessApplyStatus.applied;
    } catch (_) {
      return AccessApplyStatus.failed;
    }
  }

  Future<AccessApplyStatus> _applyConsent({
    required AccessProfileDraft draft,
    required AccessSettingId id,
    required bool want,
    required bool available,
    required Future<bool> Function() read,
    required Future<bool> Function(bool value) write,
  }) async {
    if (!available) {
      // Off is the only state that can exist here, so asking for off is met.
      // No consent can be asked for something that cannot be enforced.
      return want ? AccessApplyStatus.unavailable : AccessApplyStatus.unchanged;
    }
    if (draft.needsConsent(id)) return AccessApplyStatus.notConfirmed;
    try {
      if (await read() == want) return AccessApplyStatus.unchanged;
      return await write(want)
          ? AccessApplyStatus.applied
          : AccessApplyStatus.failed;
    } catch (_) {
      return AccessApplyStatus.failed;
    }
  }
}
