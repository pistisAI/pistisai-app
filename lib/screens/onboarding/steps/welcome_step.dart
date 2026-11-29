import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';
import '../../../brand/brand_copy.dart';
import '../../../config/theme.dart';
import '../../../services/hardware/hardware_capability_service.dart';
import '../widgets/local_model_capability_card.dart';

/// Welcome step - First screen of the setup wizard
class WelcomeStep extends StatelessWidget {
  const WelcomeStep({super.key, this.capabilityService});

  /// When set, the step shows whether this computer can host a local model
  /// (#1077). The setup wizard passes the instance registered in the
  /// service locator.
  final HardwareCapabilityService? capabilityService;

  /// Content stops growing past this width so wide windows stay readable.
  static const double _maxContentWidth = 960;

  /// Below this width the feature cards stack in a single column.
  static const double _stackedBelowWidth = 480;

  /// Compact spacing applies to short or narrow viewports (#1225).
  static bool _isCompact(double maxWidth, double maxHeight) =>
      maxHeight < 620 || maxWidth < 600;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = _isCompact(constraints.maxWidth, constraints.maxHeight);
        final padding = compact ? 16.0 : 24.0;
        final sectionGap = compact ? 12.0 : 20.0;
        final avatarSize = compact ? 72.0 : 96.0;
        final stacked = constraints.maxWidth < _stackedBelowWidth;

        // The page scrolls vertically when it does not fit; the Back/Next bar
        // lives outside this step, so it stays reachable.
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(padding, padding, padding, padding + 8),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxContentWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: _AvatarCircle(size: avatarSize)),
                  SizedBox(height: sectionGap),
                  const Center(child: _TitleText()),
                  SizedBox(height: compact ? 8 : 12),
                  const Center(child: _SubtitleText()),
                  SizedBox(height: sectionGap),
                  _FeatureCards(compact: compact, stacked: stacked),
                  SizedBox(height: sectionGap),
                  const _InfoBox(),
                  if (capabilityService != null) ...[
                    SizedBox(height: compact ? 8 : 12),
                    LocalModelCapabilityCard(service: capabilityService!),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AvatarCircle extends StatelessWidget {
  const _AvatarCircle({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Theme.of(context).primaryColor.withValues(alpha: 0.1),
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.rocket_launch,
        size: size * 0.55,
        color: Theme.of(context).primaryColor,
      ),
    );
  }
}

class _TitleText extends StatelessWidget {
  const _TitleText();

  @override
  Widget build(BuildContext context) {
    return Text(
      BrandCopy.welcomeTitle,
      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
      textAlign: TextAlign.center,
    );
  }
}

class _SubtitleText extends StatelessWidget {
  const _SubtitleText();

  @override
  Widget build(BuildContext context) {
    return Text(
      AppLocalizations.of(context).welcomeStepSubtitle,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppTheme.colorsOf(context).textColorLight,
          ),
      textAlign: TextAlign.center,
    );
  }
}

class _FeatureCards extends StatelessWidget {
  const _FeatureCards({required this.compact, required this.stacked});

  final bool compact;
  final bool stacked;

  /// Narrowest a card may get before the grid drops a column.
  static const double _minCardWidth = 150;
  static const double _maxCardWidth = 220;

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
        _FeatureCard(
          compact: compact,
          icon: Icons.chat_bubble_outline,
          title: AppLocalizations.of(context).welcomeFeatureChat,
          description:
              AppLocalizations.of(context).welcomeFeatureChatDescription,
        ),
        _FeatureCard(
          compact: compact,
          icon: Icons.hub_outlined,
          title: AppLocalizations.of(context).welcomeFeatureRuntimes,
          description:
              AppLocalizations.of(context).welcomeFeatureRuntimesDescription,
        ),
        _FeatureCard(
          compact: compact,
          icon: Icons.face_outlined,
          title: AppLocalizations.of(context).welcomeFeatureAvatar,
          description:
              AppLocalizations.of(context).welcomeFeatureAvatarDescription,
        ),
        _FeatureCard(
          compact: compact,
          icon: Icons.desktop_windows_outlined,
          title: AppLocalizations.of(context).homeToolDesktop,
          description:
              AppLocalizations.of(context).welcomeFeatureDesktopDescription,
        ),
        _FeatureCard(
          compact: compact,
          icon: Icons.visibility_outlined,
          title: AppLocalizations.of(context).homeToolVision,
          description:
              AppLocalizations.of(context).welcomeFeatureVisionDescription,
        ),
    ];
    final gap = compact ? 10.0 : 16.0;

    // Card width comes from the space available, not from fixed pixels.
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        final columns = stacked
            ? 1
            : ((available + gap) / (_minCardWidth + gap))
                .floor()
                .clamp(1, cards.length);
        final cardWidth = ((available - gap * (columns - 1)) / columns)
            .clamp(0.0, stacked ? double.infinity : _maxCardWidth);
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards) SizedBox(width: cardWidth, child: card),
          ],
        );
      },
    );
  }
}

class _InfoBox extends StatelessWidget {
  const _InfoBox();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.colorsOf(context).info.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
            color: AppTheme.colorsOf(context).info.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.info_outline,
                color: AppTheme.colorsOf(context).info, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              AppLocalizations.of(context).welcomeStepInfo,
              style: TextStyle(
                  color: AppTheme.colorsOf(context).info, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  final bool compact;
  final IconData icon;
  final String title;
  final String description;

  const _FeatureCard({
    required this.compact,
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    final cardPadding = compact ? 10.0 : 16.0;
    final iconSize = compact ? 24.0 : 32.0;

    return Container(
      padding: EdgeInsets.all(cardPadding),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).dividerColor,
        ),
      ),
      child: Column(
        children: [
          Icon(
            icon,
            size: iconSize,
            color: Theme.of(context).primaryColor,
          ),
          SizedBox(height: compact ? 6 : 8),
          Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontSize: compact ? 12 : null,
                ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: compact ? 2 : 4),
          Text(
            description,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: compact ? 11 : null,
                  height: 1.2,
                ),
            textAlign: TextAlign.center,
            maxLines: compact ? 3 : null,
          ),
        ],
      ),
    );
  }
}
