import 'dart:convert';

import 'package:flutter/services.dart';

/// Where the supported Hermes version is declared. CI and the install scripts
/// in `scripts/hermes/` read the same file, so there is one declaration.
const String kSupportedHermesAsset =
    'assets/pistisai/hermes/supported-hermes.json';

/// The one Hermes release this build of the app supports.
class HermesPin {
  const HermesPin({
    required this.package,
    required this.version,
    required this.pythonMin,
    required this.pythonMaxExclusive,
    required this.wheelSha256,
    this.extraRequirements = const <String>[],
    this.apiHost = '127.0.0.1',
    this.apiPort = 8642,
  });

  final String package;
  final String version;

  /// Lowest supported Python as `major.minor`.
  final String pythonMin;

  /// First Python that is not supported, as `major.minor`.
  final String pythonMaxExclusive;

  /// SHA-256 of the pinned wheel, checked before anything is installed.
  final String wheelSha256;

  /// Extra pip requirements the gateway API server needs.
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
    final sha = text(json['wheelSha256'], 'wheelSha256').toLowerCase();
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) {
      throw const FormatException('Hermes manifest: bad wheelSha256');
    }
    final extras = json['extraRequirements'];
    final port = json['apiPort'];
    return HermesPin(
      package: text(json['package'], 'package'),
      version: version,
      pythonMin: text(python['min'], 'python.min'),
      pythonMaxExclusive: text(python['maxExclusive'], 'python.maxExclusive'),
      wheelSha256: sha,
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

  /// `pip install` requirement for the pinned package.
  String get requirement => '$package==$version';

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

  /// Newer than the supported version: not tested with this app.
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
