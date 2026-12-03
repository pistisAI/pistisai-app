import 'dart:convert';

import 'package:flutter/services.dart';

/// Where the supported Hermes version is declared. CI and the install scripts
/// in `scripts/hermes/` read the same file, so there is one declaration.
const String kSupportedHermesAsset =
    'assets/pistisai/hermes/supported-hermes.json';

/// The one Hermes release this build of the app was tested with.
///
/// The pin follows the GitHub release channel
/// (github.com/NousResearch/hermes-agent/releases): [version] is the release
/// number, [commit] is the exact commit that tag resolves to, and [source] is
/// the release page. Because Hermes no longer publishes a PyPI wheel its
/// `setup.py` refuses non-Nix wheel/sdist builds), the installer points pip at
/// `git+https://github.com/NousResearch/hermes-agent@<commit>` and the commit
/// hash is the integrity anchor that the wheel signature used to be.
class HermesPin {
  const HermesPin({
    required this.package,
    required this.version,
    required this.commit,
    required this.pythonMin,
    required this.pythonMaxExclusive,
    this.source = '',
    this.extraRequirements = const <String>[],
    this.apiHost = '127.0.0.1',
    this.apiPort = 8642,
  });

  final String package;

  /// Release number, e.g. `0.23.6`, without the `v` prefix.
  final String version;

  /// Exact commit the pinned release resolves to (40 hex chars, lowercase).
  final String commit;

  /// Human-readable release page, e.g.
  /// `https://github.com/NousResearch/hermes-agent/releases/tag/v0.23.6`.
  final String source;

  /// Lowest supported Python as `major.minor`.
  final String pythonMin;

  /// First Python that is not supported, as `major.minor`.
  final String pythonMaxExclusive;

  /// Extra pip requirements the gateway API server needs, beyond what Hermes
  /// itself declares.
  final List<String> extraRequirements;

  final String apiHost;
  final int apiPort;

  /// Parse the manifest. Throws [FormatException] when it is incomplete, so a
  /// bad manifest fails loudly instead of installing the wrong thing.
  factory HermesPin.fromJson(Map<String, Object?> json) {
    String text(Object? value, String name) {
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
      throw FormatException('Hermes manifest: "$name" is missing');
    }

    final python = json['python'];
    if (python is! Map) {
      throw const FormatException('Hermes manifest: "python" is missing');
    }
    final version = text(json['version'], 'version');
    if (HermesVersion.tryParse(version) == null) {
      throw FormatException('Hermes manifest: bad version "$version"');
    }
    final commit = text(json['commit'], 'commit').toLowerCase();
    if (!RegExp(r'^[0-9a-f]{40}$').hasMatch(commit)) {
      throw const FormatException('Hermes manifest: bad commit hash');
    }
    final extras = json['extraRequirements'];
    final port = json['apiPort'];
    return HermesPin(
      package: text(json['package'], 'package'),
      version: version,
      commit: commit,
      source: (json['source'] as String? ?? '').trim(),
      pythonMin: text(python['min'], 'python.min'),
      pythonMaxExclusive: text(python['maxExclusive'], 'python.maxExclusive'),
      extraRequirements: extras is List
          ? extras.whereType<String>().toList()
          : const [],
      apiHost: json['apiHost'] is String
          ? json['apiHost']! as String
          : '127.0.0.1',
      apiPort: port is int ? port : 8642,
    );
  }

  factory HermesPin.fromJsonString(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Hermes manifest is not a JSON object');
    }
    return HermesPin.fromJson(decoded);
  }

  /// Read the manifest bundled with the app.
  static Future<HermesPin> load({AssetBundle? bundle}) async {
    final source = await (bundle ?? rootBundle).loadString(
      kSupportedHermesAsset,
    );
    return HermesPin.fromJsonString(source);
  }

  /// The `git+https` source pip installs from: the pinned commit, which is
  /// immutable and is the integrity anchor for what gets installed.
  String get gitUrl =>
      'git+https://github.com/NousResearch/hermes-agent@$commit';

  /// `pip install` requirement for the pinned commit.
  String get requirement => '$package @ $gitUrl';

  /// How an installed version relates to this pin.
  HermesVersionRelation compare(String? installed) {
    if (installed == null) {
      return HermesVersionRelation.absent;
    }
    final have = HermesVersion.tryParse(installed);
    final want = HermesVersion.tryParse(version);
    if (have == null || want == null) {
      return HermesVersionRelation.unknown;
    }
    final order = have.compareTo(want);
    if (order == 0) {
      return HermesVersionRelation.match;
    }
    return order < 0
        ? HermesVersionRelation.olderThanPin
        : HermesVersionRelation.newerThanPin;
  }
}

enum HermesVersionRelation {
  /// No Hermes found.
  absent,

  /// Hermes found but its version could not be read.
  unknown,

  /// Same version as the pin.
  match,

  /// Older than the supported version: offer an update.
  olderThanPin,

  /// Newer than the supported version: supported. A newer Hermes is the normal,
  /// desired state, never a warning and never a downgrade.
  newerThanPin,
}

/// Dotted numeric version (`0.19.0`). A release tag such as `v0.19.0` or a
/// trailing suffix such as `.post1` is tolerated; the numeric part decides.
class HermesVersion implements Comparable<HermesVersion> {
  const HermesVersion(this.parts);

  final List<int> parts;

  static HermesVersion? tryParse(String raw) {
    final match = RegExp(r'^v?(\d+(?:\.\d+)*)').firstMatch(raw.trim());
    if (match == null) {
      return null;
    }
    return HermesVersion(
      match.group(1)!.split('.').map(int.parse).toList(growable: false),
    );
  }

  /// First version found in command output such as `Hermes Agent v0.19.0 (2026.7.20)`.
  static String? findIn(String output) {
    final match = RegExp(r'v?(\d+\.\d+\.\d+)').firstMatch(output);
    return match?.group(1);
  }

  @override
  int compareTo(HermesVersion other) {
    final length = parts.length > other.parts.length
        ? parts.length
        : other.parts.length;
    for (var i = 0; i < length; i++) {
      final a = i < parts.length ? parts[i] : 0;
      final b = i < other.parts.length ? other.parts[i] : 0;
      if (a != b) {
        return a.compareTo(b);
      }
    }
    return 0;
  }

  @override
  String toString() => parts.join('.');
}
