import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../brand/brand.dart';
import '../../../l10n/app_localizations.dart';
import '../../../services/access_profiles/access_profile.dart';
import '../../../services/access_profiles/access_profile_applier.dart';
import '../../../services/access_profiles/access_profile_wiring.dart';
import '../../../services/deployment_profile.dart';
import '../../../services/onboarding/setup_wizard_service.dart';

/// Words for a profile: built-in profiles read the l10n files, a profile added
/// by configuration carries its own text.
String accessProfileTitle(AppLocalizations l10n, AccessProfile profile) {
  switch (profile.id) {
    case AccessProfileCatalog.personalId when profile.builtIn:
      return l10n.accessProfilePersonalTitle;
    case AccessProfileCatalog.businessId when profile.builtIn:
      return l10n.accessProfileBusinessTitle;
    case AccessProfileCatalog.regulatedId when profile.builtIn:
      return l10n.accessProfileRegulatedTitle;
    case AccessProfileCatalog.operatorId when profile.builtIn:
      return l10n.accessProfileOperatorTitle;
  }
  return profile.title ?? profile.id;
}

String accessProfileSummary(AppLocalizations l10n, AccessProfile profile) {
  switch (profile.id) {
    case AccessProfileCatalog.personalId when profile.builtIn:
      return l10n.accessProfilePersonalSummary;
    case AccessProfileCatalog.businessId when profile.builtIn:
      return l10n.accessProfileBusinessSummary;
    case AccessProfileCatalog.regulatedId when profile.builtIn:
      return l10n.accessProfileRegulatedSummary;
    case AccessProfileCatalog.operatorId when profile.builtIn:
      return l10n.accessProfileOperatorSummary;
  }
  return profile.summary ?? '';
}

String _settingLabel(AppLocalizations l10n, AccessSettingId id) {
  switch (id) {
    case AccessSettingId.deploymentProfile:
      return l10n.accessSettingDeploymentProfile;
    case AccessSettingId.cloudOutbound:
      return l10n.accessSettingCloudOutbound;
    case AccessSettingId.localModelRequirement:
      return l10n.accessSettingLocalModel;
    case AccessSettingId.connectorScopes:
      return l10n.accessSettingConnectors;
    case AccessSettingId.screenControl:
      return l10n.accessSettingScreenControl;
    case AccessSettingId.selfImprovement:
      return l10n.accessSettingSelfImprovement;
    case AccessSettingId.approvalMode:
      return l10n.accessSettingApproval;
    case AccessSettingId.layoutMode:
      return l10n.accessSettingLayout;
    case AccessSettingId.backupAuditVisibility:
      return l10n.accessSettingAudit;
    case AccessSettingId.cloudAttachmentSharing:
      return l10n.accessSettingAttachments;
  }
}

String _statusLabel(AppLocalizations l10n, AccessApplyStatus status) {
  switch (status) {
    case AccessApplyStatus.applied:
      return l10n.accessApplyApplied;
    case AccessApplyStatus.unchanged:
      return l10n.accessApplyUnchanged;
    case AccessApplyStatus.notConfirmed:
      return l10n.accessApplyNotConfirmed;
    case AccessApplyStatus.failed:
      return l10n.accessApplyFailed;
    case AccessApplyStatus.unavailable:
      return l10n.accessApplyUnavailable;
  }
}

/// First-run step: choose an access profile, customize each setting, give
/// informed consent to anything high-risk, then apply (#1205).
///
/// Settings with no control behind them are listed as not available yet and
/// are never applied. Nothing high-risk applies without its confirmation box.
class AccessProfileStep extends StatefulWidget {
  const AccessProfileStep({super.key, this.applier, this.profiles});

  /// Injected in tests. The wizard builds the real one.
  final AccessProfileApplier? applier;

  /// Injected in tests. Defaults to the configured catalog.
  final List<AccessProfile>? profiles;

  @override
  State<AccessProfileStep> createState() => _AccessProfileStepState();
}

class _AccessProfileStepState extends State<AccessProfileStep> {
  late final AccessProfileApplier _applier =
      widget.applier ?? buildAccessProfileApplier();
  late final List<AccessProfile> _profiles =
      widget.profiles ?? AccessProfileCatalog.configured();
  bool _busy = false;

  Future<void> _apply(SetupWizardService wizard) async {
    if (_busy) return;
    setState(() => _busy = true);
    AccessApplyResult result;
    try {
      result = await _applier.apply(wizard.accessDraft);
    } catch (_) {
      // Nothing is claimed: every settable setting is reported as failed.
      result = AccessApplyResult({
        for (final entry in accessSettingAvailability.entries)
          entry.key: entry.value == SettingAvailability.settable
              ? AccessApplyStatus.failed
              : AccessApplyStatus.unavailable,
      });
    }
    if (!mounted) return;
    wizard.setAccessApplyResult(result);
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final wizard = context.watch<SetupWizardService>();
    final draft = wizard.accessDraft;
    final result = wizard.accessApplyResult;
    final textTheme = Theme.of(context).textTheme;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(l10n.accessProfileStepTitle(Brand.current.productName), style: textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(l10n.accessProfileStepIntro),
        const SizedBox(height: 16),
        for (final profile in _profiles)
          _ProfileCard(
            profile: profile,
            selected: draft.profile.id == profile.id,
            customized: draft.profile.id == profile.id && draft.isCustomized,
            onSelect: _busy
                ? null
                : () => wizard
                    .setAccessDraft(AccessProfileDraft.fromProfile(profile)),
          ),
        const SizedBox(height: 16),
        Text(l10n.accessProfileWhatItSets, style: textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final id in AccessSettingId.values)
          _SettingRow(
            id: id,
            draft: draft,
            result: result,
            screenAvailable: _applier.screenControlAvailable,
            selfAvailable: _applier.selfImprovementAvailable,
            enabled: !_busy,
            onChanged: (values) => wizard.setAccessDraft(
              draft.withValues(values),
            ),
            onConsent: (id, value) =>
                wizard.setAccessDraft(draft.withConsent(id, value)),
          ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('access_profile_apply'),
          onPressed: _busy ? null : () => _apply(wizard),
          child: Text(
            _busy ? l10n.accessProfileApplying : l10n.accessProfileApply,
          ),
        ),
        if (result != null) ...[
          const SizedBox(height: 12),
          Text(
            result.complete ? l10n.accessApplyDone : l10n.accessApplyIncomplete,
            key: const Key('access_profile_result'),
          ),
        ],
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.profile,
    required this.selected,
    required this.customized,
    required this.onSelect,
  });

  final AccessProfile profile;
  final bool selected;
  final bool customized;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: Key('access_profile_${profile.id}'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? scheme.primary : Colors.transparent,
          width: 2,
        ),
      ),
      child: ListTile(
        selected: selected,
        onTap: onSelect,
        leading: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
        ),
        title: Text(accessProfileTitle(l10n, profile)),
        subtitle: Text(accessProfileSummary(l10n, profile)),
        trailing:
            customized ? Chip(label: Text(l10n.accessProfileCustomized)) : null,
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.id,
    required this.draft,
    required this.result,
    required this.screenAvailable,
    required this.selfAvailable,
    required this.enabled,
    required this.onChanged,
    required this.onConsent,
  });

  final AccessSettingId id;
  final AccessProfileDraft draft;
  final AccessApplyResult? result;
  final bool screenAvailable;
  final bool selfAvailable;
  final bool enabled;
  final ValueChanged<AccessProfileValues> onChanged;
  final void Function(AccessSettingId id, bool consent) onConsent;

  AccessProfileValues get _values => draft.values;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final availability = accessSettingAvailability[id]!;
    final status = result?.statusOf(id);

    Widget? control;
    String? valueText;
    switch (id) {
      case AccessSettingId.deploymentProfile:
        control = SegmentedButton<DeploymentProfile>(
          key: const Key('access_deployment'),
          segments: [
            ButtonSegment(
              value: DeploymentProfile.personal,
              label: Text(l10n.deploymentProfilePersonal),
            ),
            ButtonSegment(
              value: DeploymentProfile.sealed,
              label: Text(l10n.deploymentProfileSealed),
            ),
          ],
          selected: {_values.deployment},
          onSelectionChanged: enabled
              ? (s) => onChanged(_values.copyWith(deployment: s.first))
              : null,
        );
      case AccessSettingId.cloudOutbound:
        control = Wrap(
          key: const Key('access_cloud'),
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (choice, label) in [
              (
                CloudOutboundChoice.existingConsent,
                l10n.accessValueCloudExisting,
              ),
              (CloudOutboundChoice.off, l10n.accessValueCloudOff),
            ])
              ChoiceChip(
                key: Key('access_cloud_${choice.name}'),
                label: Text(label),
                selected: _values.cloud == choice,
                onSelected: enabled
                    ? (_) => onChanged(_values.copyWith(cloud: choice))
                    : null,
              ),
          ],
        );
      case AccessSettingId.screenControl:
        if (!screenAvailable) {
          valueText = l10n.accessValueNotAvailableHere;
        } else {
          control = Switch(
            key: const Key('access_screen_control'),
            value: _values.screenControl,
            onChanged: enabled
                ? (v) => onChanged(_values.copyWith(screenControl: v))
                : null,
          );
        }
      case AccessSettingId.selfImprovement:
        if (!selfAvailable) {
          valueText = l10n.accessValueNotAvailableHere;
        } else {
          control = Switch(
            key: const Key('access_self_improvement'),
            value: _values.selfImprovement,
            onChanged: enabled
                ? (v) => onChanged(_values.copyWith(selfImprovement: v))
                : null,
          );
        }
      case AccessSettingId.approvalMode:
        valueText = l10n.accessValueAlwaysOn;
      case AccessSettingId.localModelRequirement:
        valueText =
            '${l10n.accessValueNotAvailableYet} ${l10n.accessNoteLocalModel}';
      case AccessSettingId.connectorScopes:
      case AccessSettingId.layoutMode:
      case AccessSettingId.backupAuditVisibility:
      case AccessSettingId.cloudAttachmentSharing:
        valueText = l10n.accessValueNotAvailableYet;
    }

    final riskAvailable = switch (id) {
      AccessSettingId.screenControl => screenAvailable,
      AccessSettingId.selfImprovement => selfAvailable,
      AccessSettingId.deploymentProfile => true,
      _ => false,
    };
    final showRisk = riskAvailable &&
        isHighRiskRequest(id, _values) &&
        availability == SettingAvailability.settable;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _settingLabel(l10n, id),
                  style: textTheme.labelLarge,
                ),
              ),
              if (control != null && control is Switch) control,
            ],
          ),
          if (control != null && control is! Switch) ...[
            const SizedBox(height: 4),
            control,
          ],
          if (valueText != null)
            Text(
              valueText,
              key: Key('access_value_${id.name}'),
              style: textTheme.bodySmall,
            ),
          if (showRisk) _RiskCard(id: id, draft: draft, onConsent: onConsent),
          if (status != null && availability == SettingAvailability.settable)
            Text(
              _statusLabel(l10n, status),
              key: Key('access_status_${id.name}'),
              style: textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
        ],
      ),
    );
  }
}

class _RiskCard extends StatelessWidget {
  const _RiskCard({
    required this.id,
    required this.draft,
    required this.onConsent,
  });

  final AccessSettingId id;
  final AccessProfileDraft draft;
  final void Function(AccessSettingId id, bool consent) onConsent;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final (title, body) = switch (id) {
      AccessSettingId.screenControl => (
          l10n.accessRiskScreenTitle,
          l10n.accessRiskScreenBody,
        ),
      AccessSettingId.selfImprovement => (
          l10n.accessRiskSelfTitle,
          l10n.accessRiskSelfBody,
        ),
      _ => (l10n.accessRiskSealedTitle, l10n.accessRiskSealedBody),
    };
    final consented = draft.consented.contains(id);
    return Card(
      key: Key('access_risk_${id.name}'),
      color:
          Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.3),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: textTheme.labelLarge),
            const SizedBox(height: 4),
            Text(body, style: textTheme.bodySmall),
            CheckboxListTile(
              key: Key('access_consent_${id.name}'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: consented,
              onChanged: (v) => onConsent(id, v ?? false),
              title: Text(l10n.accessRiskConfirm),
            ),
            if (!consented)
              Text(
                l10n.accessRiskNeedsConfirm,
                style: textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }
}
