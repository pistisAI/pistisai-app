// "This machine" card in the IT section (#1122). Owner decisions Q65/Q67:
// label, role and health only, and never an address.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/di/locator.dart' as di;
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/models/machine_info.dart';
import 'package:pistisai/services/machine_info_service.dart';
import 'package:pistisai/widgets/admin/machine_info_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Independent of the production validator on purpose: the scan must not pass
// just because the validator and the strings share a blind spot.
final List<RegExp> _addressScan = [
  RegExp(r'\b\d{1,3}(\.\d{1,3}){3}\b'), // IPv4
  RegExp(r'\b[0-9a-fA-F]{2}([:-][0-9a-fA-F]{2}){5}\b'), // MAC
  RegExp(r'[0-9a-fA-F]{1,4}(:[0-9a-fA-F]{0,4}){3,}'), // IPv6
  RegExp(r'://'), // URL
  RegExp(r'[A-Za-z0-9.-]+:\d{2,5}\b'), // host:port
  RegExp(r'\b[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+\b'), // dotted host name
  RegExp(r'\blocalhost\b', caseSensitive: false),
  RegExp(r'\bport\s*\d+', caseSensitive: false),
];

void _expectNoAddress(String text, String where) {
  for (final pattern in _addressScan) {
    expect(
      pattern.hasMatch(text),
      isFalse,
      reason: '$where matches ${pattern.pattern}: $text',
    );
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await di.serviceLocator.reset();
  });

  tearDown(() async {
    await di.serviceLocator.reset();
  });

  group('MachineLabel', () {
    test('accepts plain names', () {
      for (final ok in ['Front desk', 'Bureau 2', 'Accueil', 'PC de Marie']) {
        expect(MachineLabel.validate(ok), isNull, reason: ok);
      }
    });

    test('refuses addresses of every kind', () {
      const bad = [
        '192.0.2.10',
        'office 10.0.0.1',
        '00:1A:2B:3C:4D:5E',
        '00-1a-2b-3c-4d-5e',
        'fe80::1',
        '2001:db8::1',
        'host.example.com',
        'https://example.com',
        'example:8080',
        'localhost',
      ];
      for (final text in bad) {
        expect(
          MachineLabel.validate(text),
          MachineLabelError.looksLikeAddress,
          reason: text,
        );
      }
    });

    test('refuses empty and over-long labels', () {
      expect(MachineLabel.validate('   '), MachineLabelError.empty);
      expect(MachineLabel.validate('a' * 41), MachineLabelError.tooLong);
    });
  });

  group('MachineInfoService', () {
    test('aggregates label, hub role and running health', () async {
      SharedPreferences.setMockInitialValues({
        MachineInfoService.labelKey: 'Front desk',
      });
      final info = await MachineInfoService(
        routerRunning: () async => true,
        isHub: true,
      ).load();
      expect(info.label, 'Front desk');
      expect(info.role, MachineRole.hub);
      expect(info.health, MachineHealth.running);
    });

    test('stopped, unknown and failing health sources stay honest', () async {
      expect(
        (await MachineInfoService(
          routerRunning: () async => false,
          isHub: true,
        ).load()).health,
        MachineHealth.stopped,
      );
      expect(
        (await MachineInfoService(
          routerRunning: () async => null,
          isHub: true,
        ).load()).health,
        MachineHealth.unknown,
      );
      expect(
        (await MachineInfoService(
          routerRunning: () async => throw StateError('boom'),
          isHub: true,
        ).load()).health,
        MachineHealth.unknown,
      );
    });

    test('no role is claimed off the desktop', () async {
      final info = await MachineInfoService(isHub: false).load();
      expect(info.role, isNull);
      expect(info.label, isNull);
    });

    test('a stored value that looks like an address is ignored', () async {
      SharedPreferences.setMockInitialValues({
        MachineInfoService.labelKey: '192.0.2.10',
      });
      final info = await MachineInfoService(isHub: true).load();
      expect(info.label, isNull);
    });

    test('setLabel saves a good label and refuses an address', () async {
      final service = MachineInfoService(isHub: true);
      expect(await service.setLabel('  Front desk '), isNull);
      expect((await service.load()).label, 'Front desk');
      expect(
        await service.setLabel('10.1.2.3'),
        MachineLabelError.looksLikeAddress,
      );
      expect((await service.load()).label, 'Front desk');
    });
  });

  group('MachineInfoCard', () {
    Future<void> pumpCard(
      WidgetTester tester,
      MachineInfoService service, {
      Locale locale = const Locale('en'),
    }) async {
      di.serviceLocator.registerSingleton<MachineInfoService>(service);
      tester.view.physicalSize = const Size(1200, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: SingleChildScrollView(child: MachineInfoCard()),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows label, role and health, and no address', (tester) async {
      SharedPreferences.setMockInitialValues({
        MachineInfoService.labelKey: 'Front desk',
      });
      await pumpCard(
        tester,
        MachineInfoService(routerRunning: () async => true, isHub: true),
      );
      expect(find.text('This machine'), findsOneWidget);
      expect(find.text('Front desk'), findsOneWidget);
      expect(find.text('Hub'), findsOneWidget);
      expect(find.text('Local router running'), findsOneWidget);
      for (final t in tester.widgetList<Text>(find.byType(Text))) {
        _expectNoAddress(t.data ?? '', 'rendered text');
      }
    });

    testWidgets('says "Not available" where it cannot know', (tester) async {
      await pumpCard(tester, MachineInfoService(isHub: false));
      expect(find.text('Not set'), findsOneWidget);
      expect(find.text('Not available in this version'), findsNWidgets(2));
    });

    testWidgets('editing refuses an address and saves a name', (tester) async {
      await pumpCard(
        tester,
        MachineInfoService(routerRunning: () async => true, isHub: true),
      );
      await tester.tap(find.byKey(const Key('machine-label-edit')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('machine-label-field')),
        '192.0.2.10',
      );
      await tester.tap(find.byKey(const Key('machine-label-save')));
      await tester.pumpAndSettle();
      expect(
        find.text('Use a plain name. Network addresses are not allowed.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('machine-label-field')),
        'Front desk',
      );
      await tester.tap(find.byKey(const Key('machine-label-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('machine-label-field')), findsNothing);
      expect(find.text('Front desk'), findsOneWidget);
    });

    testWidgets('french strings render too', (tester) async {
      await pumpCard(
        tester,
        MachineInfoService(routerRunning: () async => false, isHub: true),
        locale: const Locale('fr'),
      );
      expect(find.text('Cet ordinateur'), findsOneWidget);
      expect(find.text('Routeur local arrêté'), findsOneWidget);
    });
  });

  group('no addresses in strings', () {
    test('every adminMachine* string in en and fr is address-free', () {
      final entry = RegExp(
        r'^\s*"(adminMachine\w+)":\s*"((?:[^"\\]|\\.)*)"',
        multiLine: true,
      );
      for (final file in ['lib/l10n/app_en.arb', 'lib/l10n/app_fr.arb']) {
        final text = File(file).readAsStringSync();
        final matches = entry.allMatches(text).toList();
        expect(matches.length, greaterThanOrEqualTo(15), reason: file);
        for (final m in matches) {
          _expectNoAddress(m.group(2)!, '$file ${m.group(1)}');
        }
      }
    });

    test('new IT sources hold no address literal or secret', () {
      const files = [
        'lib/services/machine_info_service.dart',
        'lib/widgets/admin/machine_info_card.dart',
      ];
      final literal = RegExp(r'''(['"])((?:(?!\1)[^\\\n]|\\.)*)\1''');
      for (final file in files) {
        final source = File(file)
            .readAsLinesSync()
            .where(
              (l) => !l.startsWith('import ') && !l.trimLeft().startsWith('//'),
            )
            .join('\n');
        for (final m in literal.allMatches(source)) {
          final value = m.group(2)!;
          _expectNoAddress(value, '$file literal');
          expect(
            RegExp(
              r'bearer|token|secret|password',
              caseSensitive: false,
            ).hasMatch(value),
            isFalse,
            reason: '$file literal: $value',
          );
        }
      }
    });
  });
}
