import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hermes/hermes_pin.dart';

Map<String, Object?> _manifest({String version = '0.23.6'}) =>
    <String, Object?>{
      'package': 'hermes-agent',
      'version': version,
      'tag': 'v$version',
      'channel': 'stable',
      'source':
          'https://github.com/NousResearch/hermes-agent/releases/tag/v$version',
      'python': <String, Object?>{'min': '3.11', 'maxExclusive': '3.14'},
      'extraRequirements': <String>['aiohttp==3.14.5'],
      'apiHost': '127.0.0.1',
      'apiPort': 8642,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('HermesPin manifest', () {
    test(
      'the bundled manifest parses and is the file CI and scripts read',
      () async {
        final pin = await HermesPin.load();
        final onDisk = HermesPin.fromJsonString(
          File(kSupportedHermesAsset).readAsStringSync(),
        );
        expect(pin.version, onDisk.version);
        expect(pin.package, 'hermes-agent');
        expect(pin.channel, anyOf('stable', 'main'));
        expect(
          pin.source,
          contains('github.com/NousResearch/hermes-agent/releases'),
        );
        expect(pin.tag, 'v${onDisk.version}');
        expect(pin.repoUrl, 'https://github.com/NousResearch/hermes-agent');
        expect(HermesVersion.tryParse(pin.version), isNotNull);
        expect(pin.apiHost, '127.0.0.1', reason: 'loopback only');
      },
    );

    test(
      'the bundled manifest pins the current stable release v1.1.2',
      () {
        final onDisk = HermesPin.fromJsonString(
          File(kSupportedHermesAsset).readAsStringSync(),
        );
        expect(onDisk.version, '1.1.2');
        expect(onDisk.tag, 'v1.1.2');
        expect(
          onDisk.source,
          'https://github.com/NousResearch/hermes-agent/releases/tag/v1.1.2',
        );
      },
    );

    test('parses every field', () {
      final pin = HermesPin.fromJson(_manifest());
      expect(pin.package, 'hermes-agent');
      expect(pin.version, '0.23.6');
      expect(pin.tag, 'v0.23.6');
      expect(pin.channel, 'stable');
      expect(pin.repoUrl, 'https://github.com/NousResearch/hermes-agent');
      expect(pin.source, contains('releases/tag/v0.23.6'));
      expect(pin.pythonMin, '3.11');
      expect(pin.pythonMaxExclusive, '3.14');
      expect(pin.extraRequirements, <String>['aiohttp==3.14.5']);
      expect(pin.apiPort, 8642);
    });

    test('rejects an incomplete or malformed manifest loudly', () {
      expect(
        () => HermesPin.fromJson(<String, Object?>{}),
        throwsFormatException,
      );
      expect(
        () => HermesPin.fromJson(_manifest(version: 'latest')),
        throwsFormatException,
      );
      final badTag = _manifest()..['tag'] = '0.23.6';
      expect(() => HermesPin.fromJson(badTag), throwsFormatException);
      final noTag = _manifest()..remove('tag');
      expect(() => HermesPin.fromJson(noTag), throwsFormatException);
      final badChannel = _manifest()..['channel'] = 'nightly';
      expect(() => HermesPin.fromJson(badChannel), throwsFormatException);
      expect(
        () => HermesPin.fromJsonString(jsonEncode(<int>[1])),
        throwsFormatException,
      );
    });
  });

  group('version comparison', () {
    final pin = HermesPin.fromJson(_manifest());

    test('absent, match, older, newer, unreadable', () {
      expect(pin.compare(null), HermesVersionRelation.absent);
      expect(pin.compare('0.23.6'), HermesVersionRelation.match);
      expect(pin.compare('v0.23.6'), HermesVersionRelation.match);
      expect(pin.compare('0.19.0'), HermesVersionRelation.olderThanPin);
      expect(pin.compare('0.9.0'), HermesVersionRelation.olderThanPin);
      expect(pin.compare('0.24.0'), HermesVersionRelation.newerThanPin);
      expect(pin.compare('1.0'), HermesVersionRelation.newerThanPin);
      expect(pin.compare('nightly'), HermesVersionRelation.unknown);
    });

    test('compares numbers, not strings', () {
      expect(
        HermesVersion.tryParse('0.9.0')!
            .compareTo(HermesVersion.tryParse('0.19.0')!),
        lessThan(0),
      );
    });

    test('reads the version out of `hermes --version` output', () {
      expect(
        HermesVersion.findIn('Hermes Agent v0.23.6 (2026.12.1)\nUp to date'),
        '0.23.6',
      );
      expect(HermesVersion.findIn('no version here'), isNull);
    });
  });
}
