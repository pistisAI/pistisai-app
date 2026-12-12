/// One reseller (or the upstream product) as the app should present it.
///
/// Internal package names and hub paths are not fields here. Those stay in
/// code. See `docs/WHITE_LABEL.md`.
///
/// API, WebSocket, tunnel, and streaming hosts *are* fields: a white-label
/// build must not call the upstream backend. They are required in
/// `brand/<id>/brand.yaml`.
class BrandConfig {
  const BrandConfig({
    required this.id,
    required this.productName,
    required this.shortName,
    required this.companyName,
    required this.tagline,
    required this.supportEmail,
    required this.supportUrl,
    required this.privacyEmail,
    required this.websiteDomain,
    required this.websiteUrl,
    required this.appUrl,
    required this.apiBaseUrl,
    required this.wsEndpoint,
    required this.tunnelSshUrl,
    required this.streamingBaseUrl,
    required this.adminCenterUrl,
    required this.urlScheme,
    required this.accessTeamDomain,
    required this.accessAud,
    required this.defaultLocale,
    required this.lockLocale,
    required this.logoAsset,
    this.logoSizeVariants = false,
    required this.iconAsset,
    required this.wordmark,
    required this.greekWordmark,
    required this.primaryArgb,
    required this.secondaryArgb,
    required this.accentArgb,
    required this.backgroundArgb,
    required this.textArgb,
    required this.appId,
    required this.bundleId,
    required this.linuxApplicationId,
    required this.executableName,
    required this.windowTitle,
    required this.aboutText,
    required this.closingLine,
    required this.legalLine,
    required this.copyright,
    required this.windowsCopyright,
    required this.fileDescription,
    required this.repositoryUrl,
    required this.repositoryLabel,
    required this.docsUrl,
    required this.releasesUrl,
    required this.artifactPrefix,
    required this.accentLabel,
    required this.packageTitle,
    required this.packageBlurb,
    required this.footerMotto,
    required this.webTitle,
    required this.webDescription,
    required this.socialDescription,
    required this.manifestDescription,
    required this.appstreamSummary,
    required this.appstreamDescription,
    required this.developerName,
    this.privacyBody = '',
    this.termsBody = '',
  });

  final String id;
  final String productName;
  final String shortName;
  final String companyName;
  final String tagline;
  final String supportEmail;
  final String supportUrl;
  final String privacyEmail;
  final String websiteDomain;
  final String websiteUrl;
  final String appUrl;

  /// REST API origin. A white-label build must point this at its own backend.
  final String apiBaseUrl;

  /// WebSocket endpoint for the gateway (`wss://…/ws`).
  final String wsEndpoint;

  /// WebSocket endpoint for the SSH tunnel (`wss://…/ssh`).
  final String tunnelSshUrl;

  /// Streaming proxy origin.
  final String streamingBaseUrl;

  /// Admin center origin.
  final String adminCenterUrl;

  /// Custom URL scheme for desktop callbacks, without `://` (e.g. `acme`).
  final String urlScheme;

  /// Cloudflare Access team host, without a scheme. Empty when the brand does
  /// not sit behind Access. A `CF_ACCESS_TEAM_DOMAIN` build define overrides it.
  final String accessTeamDomain;

  /// Cloudflare Access application audience for [appUrl]. Public value.
  /// A `CF_ACCESS_AUD` build define overrides it.
  final String accessAud;

  /// Host of [apiBaseUrl], e.g. `api.example.com`.
  String get apiHost => Uri.parse(apiBaseUrl).host;

  /// Host of [appUrl], e.g. `app.example.com`.
  String get appHost => Uri.parse(appUrl).host;

  /// `owner/repo` taken from [repositoryUrl] when it is a GitHub URL.
  String get githubRepoSlug {
    final uri = Uri.parse(repositoryUrl);
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length < 2) return '';
    return '${segments[0]}/${segments[1]}';
  }

  /// True when [url] starts with this brand's callback scheme.
  bool isCallbackUrl(String url) =>
      url.startsWith('$urlScheme://') || url.startsWith('$appId://');

  final String defaultLocale;
  final bool lockLocale;
  final String logoAsset;
  /// True when the bundled logo has `_64` / `_128` siblings. Default false.
  final bool logoSizeVariants;
  final String iconAsset;
  final String wordmark;
  final String greekWordmark;
  final int primaryArgb;
  final int secondaryArgb;
  final int accentArgb;
  final int backgroundArgb;
  final int textArgb;
  final String appId;
  final String bundleId;
  final String linuxApplicationId;

  /// Recorded for installers and download labels. The Flutter binary name is
  /// not renamed from this value yet.
  final String executableName;
  final String windowTitle;
  final String aboutText;
  final String closingLine;
  final String legalLine;
  final String copyright;
  final String windowsCopyright;
  final String fileDescription;
  final String repositoryUrl;
  final String repositoryLabel;
  final String docsUrl;
  final String releasesUrl;
  final String artifactPrefix;
  final String accentLabel;
  final String packageTitle;
  final String packageBlurb;
  final String footerMotto;
  final String webTitle;
  final String webDescription;
  final String socialDescription;
  final String manifestDescription;
  final String appstreamSummary;
  final String appstreamDescription;
  final String developerName;

  /// Optional Markdown body for the brand's `web/privacy.html`. When empty,
  /// the bake falls back to the upstream English template so the upstream
  /// build is unchanged. Rendered with `package:markdown` and substituted
  /// into the page shell.
  final String privacyBody;

  /// Optional Markdown body for the brand's `web/terms.html`. Same fallback
  /// rule as [privacyBody].
  final String termsBody;

  /// Returns a copy with the given fields replaced. Convenience for tests
  /// and for one-off brand variants; production code reads fields directly.
  BrandConfig copyWith({
    String? defaultLocale,
    bool? lockLocale,
    String? privacyBody,
    String? termsBody,
  }) {
    return BrandConfig(
      id: id,
      productName: productName,
      shortName: shortName,
      companyName: companyName,
      tagline: tagline,
      supportEmail: supportEmail,
      supportUrl: supportUrl,
      privacyEmail: privacyEmail,
      websiteDomain: websiteDomain,
      websiteUrl: websiteUrl,
      appUrl: appUrl,
      apiBaseUrl: apiBaseUrl,
      wsEndpoint: wsEndpoint,
      tunnelSshUrl: tunnelSshUrl,
      streamingBaseUrl: streamingBaseUrl,
      adminCenterUrl: adminCenterUrl,
      urlScheme: urlScheme,
      accessTeamDomain: accessTeamDomain,
      accessAud: accessAud,
      defaultLocale: defaultLocale ?? this.defaultLocale,
      lockLocale: lockLocale ?? this.lockLocale,
      logoAsset: logoAsset,
      logoSizeVariants: logoSizeVariants,
      iconAsset: iconAsset,
      wordmark: wordmark,
      greekWordmark: greekWordmark,
      primaryArgb: primaryArgb,
      secondaryArgb: secondaryArgb,
      accentArgb: accentArgb,
      backgroundArgb: backgroundArgb,
      textArgb: textArgb,
      appId: appId,
      bundleId: bundleId,
      linuxApplicationId: linuxApplicationId,
      executableName: executableName,
      windowTitle: windowTitle,
      aboutText: aboutText,
      closingLine: closingLine,
      legalLine: legalLine,
      copyright: copyright,
      windowsCopyright: windowsCopyright,
      fileDescription: fileDescription,
      repositoryUrl: repositoryUrl,
      repositoryLabel: repositoryLabel,
      docsUrl: docsUrl,
      releasesUrl: releasesUrl,
      artifactPrefix: artifactPrefix,
      accentLabel: accentLabel,
      packageTitle: packageTitle,
      packageBlurb: packageBlurb,
      footerMotto: footerMotto,
      webTitle: webTitle,
      webDescription: webDescription,
      socialDescription: socialDescription,
      manifestDescription: manifestDescription,
      appstreamSummary: appstreamSummary,
      appstreamDescription: appstreamDescription,
      developerName: developerName,
      privacyBody: privacyBody ?? this.privacyBody,
      termsBody: termsBody ?? this.termsBody,
    );
  }

  /// `#rrggbb` lowercase, matching the committed web files for the default brand.
  String get backgroundHex =>
      '#${(backgroundArgb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  String releaseAsset(String fileName) => '$releasesUrl/download/$fileName';

  String artifact(String suffix) => '$artifactPrefix$suffix';

  bool containsUpstreamProductName(String value) {
    final lower = value.toLowerCase();
    return lower.contains('pistisai');
  }
}
