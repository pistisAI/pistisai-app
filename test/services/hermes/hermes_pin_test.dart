import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hermes/hermes_pin.dart';

const String _sha =
    'bd0bac012aee38a60894781f4597dc29ee7bedb3448540249921f10d3bef327f';

Map<String, Object?> _manifest({String version = '0.19.0'}) =>
    <String, Object?>{
      'package': 'hermes-agent',
      'version': version,
      'python': <String, Object?>{'min': '3.11', 'maxExclusive': '3.14'},
      'wheelSha256': _sha,
      'extraRequirements': <String>['aiohttp==3.14.1'],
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
        expect(pin.requirement, 'hermes-agent==${pin.version}');
        expect(HermesVersion.tryParse(pin.version), isNotNull);
        expect(pin.wheelSha256, hasLength(64));
        expect(pin.apiHost, '127.0.0.1', reason: 'loopback only');
      },
    );

    test('parses every field', () {
      final pin = HermesPin.fromJson(_manifest());
      expect(pin.package, 'hermes-agent');
      expect(pin.version, '0.19.0');
      expect(pin.pythonMin, '3.11');
      expect(pin.pythonMaxExclusive, '3.14');
      expect(pin.extraRequirements, <String>['aiohttp==3.14.1']);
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
      final badHash = _manifest()..['wheelSha256'] = 'abc';
      expect(() => HermesPin.fromJson(badHash), throwsFormatException);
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
      expect(pin.compare('0.19.0'), HermesVersionRelation.match);
      expect(pin.compare('v0.19.0'), HermesVersionRelation.match);
      expect(pin.compare('0.18.9'), HermesVersionRelation.olderThanPin);
      expect(pin.compare('0.9.0'), HermesVersionRelation.olderThanPin);
      expect(pin.compare('0.20.0'), HermesVersionRelation.newerThanPin);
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
        HermesVersion.findIn('Hermes Agent v0.19.0 (2026.7.20)\nUp to date'),
        '0.19.0',
      );
      expect(HermesVersion.findIn('no version here'), isNull);
    });
  });
}
