import 'package:flutter/material.dart';

import '../../../config/theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../../services/hardware/hardware_capability_service.dart';

/// Shows the two hardware results (#1077, #1127): whether the app can run on
/// this computer (no threshold defined yet) and, separately, whether it can
/// host a local model (the memory and GPU thresholds).
///
/// Runs [HardwareCapabilityService.checkReport] once and renders both. The
/// local-model `insufficient` state points to a local machine we provide,
/// never to a cloud service, and never says the app cannot run here.
class LocalModelCapabilityCard extends StatefulWidget {
  const LocalModelCapabilityCard({super.key, required this.service});

  final HardwareCapabilityService service;

  @override
  State<LocalModelCapabilityCard> createState() =>
      _LocalModelCapabilityCardState();
}

class _LocalModelCapabilityCardState extends State<LocalModelCapabilityCard> {
  late Future<HardwareReport> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.service.checkReport();
  }

  @override
  void didUpdateWidget(covariant LocalModelCapabilityCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.service, widget.service)) {
      _future = widget.service.checkReport();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<HardwareReport>(
      future: _future,
      builder: (context, snapshot) {
        final report = snapshot.data;
        if (report == null) {
          return _Frame(
            key: const Key('local_model_capability_checking'),
            icon: Icons.memory,
            color: AppTheme.colorsOf(context).info,
            title: AppLocalizations.of(context).localModelCheckChecking,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _AppRuntimeView(result: report.appRuntime),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 4),
              child: Text(
                AppLocalizations.of(context).localModelCheckSectionLabel,
                key: const Key('local_model_capability_section'),
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ),
            _ResultView(result: report.localInference),
          ],
        );
      },
    );
  }
}

class _AppRuntimeView extends StatelessWidget {
  const _AppRuntimeView({required this.result});

  final AppRuntimeCapabilityResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = AppTheme.colorsOf(context);
    if (result.isSupported) {
      return _Frame(
        key: const Key('app_runtime_capability_supported'),
        icon: Icons.check_circle_outline,
        color: colors.success,
        title: l10n.appRuntimeCheckSupportedTitle,
        body: l10n.appRuntimeCheckSupportedBody,
      );
    }
    return _Frame(
      key: const Key('app_runtime_capability_unknown'),
      icon: Icons.help_outline,
      color: colors.info,
      title: l10n.appRuntimeCheckUnknownTitle,
      body: l10n.appRuntimeCheckUnknownBody,
    );
  }
}

class _ResultView extends StatelessWidget {
  const _ResultView({required this.result});

  final LocalModelCapabilityResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = AppTheme.colorsOf(context);
    var detail = localModelCapabilityDetail(l10n, result);
    if (result.reason == LocalModelCapabilityReason.middleZoneMemory) {
      detail = '$detail ${l10n.localModelGpuNote}';
    }
    switch (result.capability) {
      case LocalModelCapability.sufficient:
        return _Frame(
          key: const Key('local_model_capability_sufficient'),
          icon: Icons.check_circle_outline,
          color: colors.success,
          title: l10n.localModelCheckSufficientTitle,
          body: l10n.localModelCheckSufficientBody,
          detail: detail,
        );
      case LocalModelCapability.insufficient:
        return _Frame(
          key: const Key('local_model_capability_insufficient'),
          icon: Icons.dns_outlined,
          color: colors.warning,
          title: l10n.localModelCheckInsufficientTitle,
          body: l10n.localModelCheckInsufficientBody,
          detail: detail,
        );
      case LocalModelCapability.unknown:
        return _Frame(
          key: const Key('local_model_capability_unknown'),
          icon: Icons.help_outline,
          color: colors.info,
          title: l10n.localModelCheckUnknownTitle,
          body: l10n.localModelCheckUnknownBody(
            LocalModelThresholds.recommendedTotalMemoryGiB,
          ),
          detail: detail,
        );
    }
  }
}

String _gib(int bytes) =>
    (bytes / LocalModelThresholds.bytesPerGiB).toStringAsFixed(1);

/// One sentence naming the signals behind [result].
String localModelCapabilityDetail(
  AppLocalizations l10n,
  LocalModelCapabilityResult result,
) {
  final snapshot = result.snapshot;
  final total = snapshot?.totalMemoryBytes;
  final memory = total == null ? '?' : _gib(total);
  final providers = result.localProviderNames.join(', ');
  switch (result.reason) {
    case LocalModelCapabilityReason.unsupportedPlatform:
      return l10n.localModelReasonUnsupportedPlatform;
    case LocalModelCapabilityReason.probeFailed:
      return l10n.localModelReasonProbeFailed;
    case LocalModelCapabilityReason.unsupportedArchitecture:
      return l10n.localModelReasonUnsupportedArchitecture(
        snapshot?.architecture ?? l10n.localModelArchitectureUnknown,
      );
    case LocalModelCapabilityReason.belowMinimumMemory:
      return l10n.localModelReasonBelowMinimum(
        memory,
        LocalModelThresholds.minimumTotalMemoryGiB,
        LocalModelThresholds.recommendedTotalMemoryGiB,
      );
    case LocalModelCapabilityReason.middleZoneMemory:
      return l10n.localModelReasonMiddleZone(
        memory,
        LocalModelThresholds.recommendedTotalMemoryGiB,
      );
    case LocalModelCapabilityReason.middleZoneWithLocalProvider:
      return l10n.localModelReasonMiddleZoneProvider(memory, providers);
    case LocalModelCapabilityReason.middleZoneWithGpu:
      final gpu = snapshot?.gpuMemoryBytes;
      return l10n.localModelReasonMiddleZoneGpu(
        memory,
        gpu == null ? '?' : _gib(gpu),
      );
    case LocalModelCapabilityReason.meetsRecommendedMemory:
      return l10n.localModelReasonMeetsRecommended(
        memory,
        snapshot?.architecture ?? l10n.localModelArchitectureUnknown,
      );
    case LocalModelCapabilityReason.localProviderReachable:
      return l10n.localModelReasonProviderReachable(providers);
  }
}

class _Frame extends StatelessWidget {
  const _Frame({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    this.body,
    this.detail,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? body;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, color: color, size: 20),
          ),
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
                  Text(body!, style: TextStyle(color: color, height: 1.35)),
                ],
                if (detail != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    detail!,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppTheme.colorsOf(context).textColorLight,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
