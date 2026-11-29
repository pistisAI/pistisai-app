import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../di/locator.dart' as di;
import '../../l10n/app_localizations.dart';
import '../../services/deployment_profile.dart';
import '../../services/hardware/hardware_capability_service.dart';
import '../../services/settings_preference_service.dart';

/// Chooses the deployment profile (#1128): personal (default) or sealed.
///
/// Switching to sealed asks for confirmation first. The section also shows
/// whether this computer can load a local model, taken from the existing
/// local-inference check (no new thresholds). Cloud provider filtering for
/// sealed lives in `CloudOutboundPolicy` and the router.
class DeploymentProfileTile extends StatefulWidget {
  const DeploymentProfileTile({
    super.key,
    SettingsPreferenceService? preferences,
    HardwareCapabilityService? hardware,
  })  : _preferences = preferences,
        _hardware = hardware;

  final SettingsPreferenceService? _preferences;
  final HardwareCapabilityService? _hardware;

  @override
  State<DeploymentProfileTile> createState() => _DeploymentProfileTileState();
}

class _DeploymentProfileTileState extends State<DeploymentProfileTile> {
  late final SettingsPreferenceService _preferences =
      widget._preferences ?? SettingsPreferenceService();
  DeploymentProfile? _profile;
  Future<SealedLocalModelReadiness>? _readiness;
  bool _saveFailed = false;
  bool _busy = false;

  HardwareCapabilityService? get _hardware {
    final injected = widget._hardware;
    if (injected != null) return injected;
    if (di.serviceLocator.isRegistered<HardwareCapabilityService>()) {
      return di.serviceLocator<HardwareCapabilityService>();
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _load();
    _readiness = _loadReadiness();
  }

  Future<SealedLocalModelReadiness> _loadReadiness() async {
    final hardware = _hardware;
    if (hardware == null) return SealedLocalModelReadiness.unknown;
    try {
      return sealedLocalModelReadiness(await hardware.check());
    } catch (_) {
      return SealedLocalModelReadiness.unknown;
    }
  }

  Future<void> _load() async {
    DeploymentProfile value;
    try {
      value = await _preferences.getDeploymentProfile();
    } catch (_) {
      value = DeploymentProfile.personal;
    }
    if (mounted) setState(() => _profile = value);
  }

  Future<void> _select(DeploymentProfile value) async {
    if (_busy || value == _profile) return;
    if (value == DeploymentProfile.sealed) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (_) => const SealedProfileConfirmDialog(),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _saveFailed = false;
    });
    try {
      await _preferences.setDeploymentProfile(value);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saveFailed = true;
          _busy = false;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _profile = value;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final profile = _profile;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.shield_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.deploymentProfileTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(l10n.deploymentProfileExplanation),
            const SizedBox(height: 12),
            SegmentedButton<DeploymentProfile>(
              key: const Key('deployment_profile_selector'),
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
              selected: {profile ?? DeploymentProfile.personal},
              onSelectionChanged: (profile == null || _busy)
                  ? null
                  : (selection) => _select(selection.first),
            ),
            if (_saveFailed) ...[
              const SizedBox(height: 8),
              Text(
                l10n.deploymentProfileSaveFailed,
                key: const Key('deployment_profile_save_failed'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            FutureBuilder<SealedLocalModelReadiness>(
              future: _readiness,
              builder: (context, snapshot) =>
                  _ReadinessView(readiness: snapshot.data),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadinessView extends StatelessWidget {
  const _ReadinessView({required this.readiness});

  final SealedLocalModelReadiness? readiness;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = AppTheme.colorsOf(context);
    final textTheme = Theme.of(context).textTheme;
    final (Key key, IconData icon, Color color, String title, String? body) =
        switch (readiness) {
      null => (
          const Key('sealed_local_model_checking'),
          Icons.memory,
          colors.info,
          l10n.sealedLocalModelChecking,
          null,
        ),
      SealedLocalModelReadiness.ready => (
          const Key('sealed_local_model_ready'),
          Icons.check_circle_outline,
          colors.success,
          l10n.sealedLocalModelReadyTitle,
          l10n.sealedLocalModelReadyBody,
        ),
      SealedLocalModelReadiness.notReady => (
          const Key('sealed_local_model_not_ready'),
          Icons.dns_outlined,
          colors.warning,
          l10n.sealedLocalModelNotReadyTitle,
          l10n.sealedLocalModelNotReadyBody,
        ),
      SealedLocalModelReadiness.unknown => (
          const Key('sealed_local_model_unknown'),
          Icons.help_outline,
          colors.info,
          l10n.sealedLocalModelUnknownTitle,
          l10n.sealedLocalModelUnknownBody,
        ),
    };
    return Container(
      key: key,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: textTheme.labelLarge?.copyWith(
                    color: color,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (body != null) ...[
                  const SizedBox(height: 4),
                  Text(body, style: textTheme.bodySmall),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Confirms the switch to a sealed setup. Pops true only on confirm.
class SealedProfileConfirmDialog extends StatelessWidget {
  const SealedProfileConfirmDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.deploymentProfileConfirmTitle),
      content: Text(l10n.deploymentProfileConfirmBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.deploymentProfileConfirmCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.deploymentProfileConfirmAction),
        ),
      ],
    );
  }
}
