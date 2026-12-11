import 'package:flutter/material.dart';

import '../../config/app_config.dart';
import '../../config/theme.dart';

/// Bottom-left footer that identifies the running build.
///
/// The release pipeline writes `assets/version.json`; [AppConfig.loadVersionInfo]
/// reads it at startup so a screenshot is self-identifying. The footer renders
/// that identity as `v<version> (<build>)` — e.g. `v1.6.53 (773)`. When the
/// asset is missing it shows the same explanatory text the About screen uses,
/// so a user never sees a bare counter that can't be interpreted.
///
/// The widget accepts [version] and [buildNumber] directly so a widget test
/// can assert the rendered string without mutating the static [AppConfig]
/// state. [VersionFooter.fromAppConfig] reads the live values for the real
/// home shell.
class VersionFooter extends StatelessWidget {
  /// Semver string from `assets/version.json` (e.g. `1.6.53`). The footer
  /// prefixes this with `v` so the rendered line reads `v1.6.53 (773)`.
  final String version;

  /// Build number from `assets/version.json` (e.g. `773`). The footer wraps
  /// it in parentheses next to the version.
  final String buildNumber;

  /// True only when [AppConfig.loadVersionInfo] succeeded. When false, the
  /// footer renders the shared "asset missing" hint instead of guessing.
  final bool assetAvailable;

  const VersionFooter({
    super.key,
    required this.version,
    required this.buildNumber,
    required this.assetAvailable,
  });

  /// Convenience constructor for the home shell: reads the live [AppConfig]
  /// values so the footer tracks whatever the release pipeline baked into
  /// `assets/version.json`.
  factory VersionFooter.fromAppConfig({Key? key}) {
    return VersionFooter(
      key: key,
      version: AppConfig.appVersion,
      buildNumber: AppConfig.appBuildNumber,
      assetAvailable: AppConfig.versionAssetAvailable,
    );
  }

  /// The text the footer paints. Exposed for assertions in widget tests
  /// without forcing the test to know about [assetAvailable] / fallback text.
  String get label =>
      assetAvailable ? 'v$version ($buildNumber)' : _missingAssetText;

  /// Matches [AppConfig.appBuildIdentifier]'s missing-asset wording so the
  /// home footer and the About screen never disagree about what's broken.
  static const String _missingAssetText = 'version unavailable (asset missing)';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = AppTheme.colorsOf(context);
    return Text(
      label,
      key: const Key('version-footer-label'),
      textAlign: TextAlign.left,
      style: theme.textTheme.bodySmall?.copyWith(
        // Muted so the footer reads as metadata, not as a primary CTA. The
        // alpha matches the connection-status badge so the two corners of the
        // bottom strip have the same visual weight.
        color: colors.textColorLight.withValues(alpha: 0.6),
        fontSize: 11,
        letterSpacing: 0.2,
      ),
    );
  }
}
