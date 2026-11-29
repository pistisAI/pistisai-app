import 'dart:convert';

import '../deployment_profile.dart';

/// Every setting an access profile describes (#1205).
enum AccessSettingId {
  deploymentProfile,
  cloudOutbound,
  localModelRequirement,
  connectorScopes,
  screenControl,
  selfImprovement,
  approvalMode,
  layoutMode,
  backupAuditVisibility,
  cloudAttachmentSharing,
}

/// What the app can honestly do with a setting today.
enum SettingAvailability {
  /// The app can change it, and a profile sets it.
  settable,

  /// It is on for everyone and cannot be turned off.
  alwaysOn,

  /// No control exists yet. It is listed so the profile is complete, but it is
  /// never applied and never reported as applied.
  notAvailable,
}

/// Availability of each setting. Change an entry only when a real control
/// behind it exists.
const Map<AccessSettingId, SettingAvailability> accessSettingAvailability = {
  AccessSettingId.deploymentProfile: SettingAvailability.settable,
  AccessSettingId.cloudOutbound: SettingAvailability.settable,
  // The sealed profile shows local model readiness; nothing blocks use yet.
  AccessSettingId.localModelRequirement: SettingAvailability.notAvailable,
  AccessSettingId.connectorScopes: SettingAvailability.notAvailable,
  AccessSettingId.screenControl: SettingAvailability.settable,
  AccessSettingId.selfImprovement: SettingAvailability.settable,
  // Critical actions always need a person (ApprovalGateService).
  AccessSettingId.approvalMode: SettingAvailability.alwaysOn,
  AccessSettingId.layoutMode: SettingAvailability.notAvailable,
  AccessSettingId.backupAuditVisibility: SettingAvailability.notAvailable,
  AccessSettingId.cloudAttachmentSharing: SettingAvailability.notAvailable,
};

/// What a profile does with the cloud switches.
enum CloudOutboundChoice {
  /// Turns Cloud services and the cloud model switch off.
  off,

  /// Leaves the switches as the user set them (off until the user turns them
  /// on in Cloud services).
  existingConsent;

  static CloudOutboundChoice? fromName(Object? value) {
    for (final choice in values) {
      if (choice.name == value) return choice;
    }
    return null;
  }
}

/// The values a profile sets. Only settings the app can change appear here.
class AccessProfileValues {
  const AccessProfileValues({
    this.deployment = DeploymentProfile.personal,
    this.cloud = CloudOutboundChoice.existingConsent,
    this.screenControl = false,
    this.selfImprovement = false,
  });

  final DeploymentProfile deployment;
  final CloudOutboundChoice cloud;
  final bool screenControl;
  final bool selfImprovement;

  AccessProfileValues copyWith({
    DeploymentProfile? deployment,
    CloudOutboundChoice? cloud,
    bool? screenControl,
    bool? selfImprovement,
  }) =>
      AccessProfileValues(
        deployment: deployment ?? this.deployment,
        cloud: cloud ?? this.cloud,
        screenControl: screenControl ?? this.screenControl,
        selfImprovement: selfImprovement ?? this.selfImprovement,
      );

  @override
  bool operator ==(Object other) =>
      other is AccessProfileValues &&
      other.deployment == deployment &&
      other.cloud == cloud &&
      other.screenControl == screenControl &&
      other.selfImprovement == selfImprovement;

  @override
  int get hashCode =>
      Object.hash(deployment, cloud, screenControl, selfImprovement);
}

/// True for settings that need explicit informed consent before they apply.
bool isHighRiskRequest(AccessSettingId id, AccessProfileValues values) {
  switch (id) {
    case AccessSettingId.screenControl:
      return values.screenControl;
    case AccessSettingId.selfImprovement:
      return values.selfImprovement;
    case AccessSettingId.deploymentProfile:
      return values.deployment == DeploymentProfile.sealed;
    default:
      return false;
  }
}

/// The settings with a high-risk request, in display order.
const List<AccessSettingId> highRiskSettings = [
  AccessSettingId.deploymentProfile,
  AccessSettingId.screenControl,
  AccessSettingId.selfImprovement,
];

/// A declarative preset. Built-in profiles take their words from the l10n
/// files by [id]; a profile added by configuration carries its own [title] and
/// [summary].
class AccessProfile {
  const AccessProfile({
    required this.id,
    required this.values,
    this.title,
    this.summary,
    this.builtIn = false,
  });

  final String id;
  final AccessProfileValues values;
  final String? title;
  final String? summary;
  final bool builtIn;
}

/// The profiles offered in the first-run wizard.
class AccessProfileCatalog {
  AccessProfileCatalog._();

  static const String personalId = 'personal';
  static const String businessId = 'business';
  static const String regulatedId = 'regulated';
  static const String operatorId = 'operator';

  /// The wizard offers at most this many profiles.
  static const int maxProfiles = 5;

  static const List<AccessProfile> builtIn = [
    AccessProfile(
      id: personalId,
      builtIn: true,
      values: AccessProfileValues(),
    ),
    AccessProfile(
      id: businessId,
      builtIn: true,
      values: AccessProfileValues(deployment: DeploymentProfile.sealed),
    ),
    AccessProfile(
      id: regulatedId,
      builtIn: true,
      values: AccessProfileValues(
        deployment: DeploymentProfile.sealed,
        cloud: CloudOutboundChoice.off,
      ),
    ),
    AccessProfile(
      id: operatorId,
      builtIn: true,
      values: AccessProfileValues(screenControl: true, selfImprovement: true),
    ),
  ];

  /// Extra profiles a white-label brand supplies at build time:
  /// `--dart-define=ACCESS_PROFILES_EXTRA='[{"id":"x", ...}]'`.
  static const String _extraFromEnvironment =
      String.fromEnvironment('ACCESS_PROFILES_EXTRA');

  /// The built-in profiles plus any the build configuration adds.
  static List<AccessProfile> configured() => withExtras(_extraFromEnvironment);

  static final RegExp _idPattern = RegExp(r'^[a-z0-9][a-z0-9_-]{0,31}$');

  /// [builtIn] followed by the profiles in [extrasJson], a JSON array of
  /// `{"id", "title", "summary", "deployment": "personal"|"sealed",
  /// "cloud": "off"|"existingConsent", "screen_control": bool,
  /// "self_improvement": bool}`.
  ///
  /// An entry that cannot be read exactly (bad id, duplicate id, missing
  /// title, a field of the wrong type, an unknown value) is skipped. A missing
  /// value takes the most restrictive choice. A profile can only request
  /// high-risk settings: the wizard still asks the user for consent before any
  /// of them applies. The total never exceeds [maxProfiles].
  static List<AccessProfile> withExtras(String? extrasJson) {
    final profiles = <AccessProfile>[...builtIn];
    if (extrasJson == null || extrasJson.trim().isEmpty) return profiles;
    Object? decoded;
    try {
      decoded = jsonDecode(extrasJson);
    } catch (_) {
      return profiles;
    }
    if (decoded is! List) return profiles;
    for (final entry in decoded) {
      if (profiles.length >= maxProfiles) break;
      final profile = _parseExtra(entry);
      if (profile == null) continue;
      if (profiles.any((p) => p.id == profile.id)) continue;
      profiles.add(profile);
    }
    return profiles;
  }

  static AccessProfile? _parseExtra(Object? entry) {
    if (entry is! Map) return null;
    final id = entry['id'];
    final title = entry['title'];
    final summary = entry['summary'];
    if (id is! String || !_idPattern.hasMatch(id)) return null;
    if (title is! String || title.trim().isEmpty) return null;
    if (summary != null && summary is! String) return null;

    var deployment = DeploymentProfile.personal;
    if (entry.containsKey('deployment')) {
      final raw = entry['deployment'];
      if (raw == DeploymentProfile.sealed.name) {
        deployment = DeploymentProfile.sealed;
      } else if (raw != DeploymentProfile.personal.name) {
        return null;
      }
    }
    var cloud = CloudOutboundChoice.off;
    if (entry.containsKey('cloud')) {
      final parsed = CloudOutboundChoice.fromName(entry['cloud']);
      if (parsed == null) return null;
      cloud = parsed;
    }
    final screen = entry['screen_control'] ?? false;
    final self = entry['self_improvement'] ?? false;
    if (screen is! bool || self is! bool) return null;

    return AccessProfile(
      id: id,
      title: title.trim(),
      summary: (summary as String?)?.trim(),
      values: AccessProfileValues(
        deployment: deployment,
        cloud: cloud,
        screenControl: screen,
        selfImprovement: self,
      ),
    );
  }
}

/// The user's choices in the wizard: a profile, any customizations, and which
/// high-risk requests the user has consented to.
class AccessProfileDraft {
  const AccessProfileDraft._({
    required this.profile,
    required this.values,
    required this.consented,
  });

  /// Starts from [profile]. No consent is carried: every high-risk request in
  /// a preset needs the user's confirmation.
  factory AccessProfileDraft.fromProfile(AccessProfile profile) =>
      AccessProfileDraft._(
        profile: profile,
        values: profile.values,
        consented: const <AccessSettingId>{},
      );

  final AccessProfile profile;
  final AccessProfileValues values;

  /// High-risk settings the user has explicitly consented to.
  final Set<AccessSettingId> consented;

  /// True when the user changed any value of the chosen profile.
  bool get isCustomized => values != profile.values;

  /// A high-risk request whose consent is still missing. It will not apply.
  bool needsConsent(AccessSettingId id) =>
      isHighRiskRequest(id, values) && !consented.contains(id);

  /// Replaces the values. Consent is kept only for a high-risk request whose
  /// value did not change, so consent never carries to a different request.
  AccessProfileDraft withValues(AccessProfileValues next) {
    final kept = <AccessSettingId>{
      for (final id in consented)
        if (isHighRiskRequest(id, next) && _sameValue(id, values, next)) id,
    };
    return AccessProfileDraft._(
      profile: profile,
      values: next,
      consented: kept,
    );
  }

  AccessProfileDraft withConsent(AccessSettingId id, bool consent) {
    if (!highRiskSettings.contains(id)) return this;
    final next = {...consented};
    if (consent && isHighRiskRequest(id, values)) {
      next.add(id);
    } else {
      next.remove(id);
    }
    return AccessProfileDraft._(
      profile: profile,
      values: values,
      consented: next,
    );
  }

  static bool _sameValue(
    AccessSettingId id,
    AccessProfileValues a,
    AccessProfileValues b,
  ) {
    switch (id) {
      case AccessSettingId.screenControl:
        return a.screenControl == b.screenControl;
      case AccessSettingId.selfImprovement:
        return a.selfImprovement == b.selfImprovement;
      case AccessSettingId.deploymentProfile:
        return a.deployment == b.deployment;
      default:
        return false;
    }
  }
}
