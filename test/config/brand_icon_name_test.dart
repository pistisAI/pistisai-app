import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// #1592: the desktop entry and the installer get their icon name from the
/// brand, but the two files the bake cannot rewrite did not. A whitelabel build
/// therefore shipped `Icon=iacle` while installing `pistisai.png`, and the GTK
/// runner looked for the upstream file by name.
///
/// These are read-the-source guards: the icon basename must come from
/// `BRAND_ICON_NAME` (the brand-driven icon key emitted by
/// `tool/brand_emit.dart`), not from a literal.
void main() {
  group('the Linux icon name follows the brand', () {
    test('CMake installs the icon under the brand icon name', () {
      final cmake = File('linux/CMakeLists.txt').readAsStringSync();
      final hardcoded = RegExp(r'RENAME\s+"pistisai\.png"').allMatches(cmake);
      expect(
        hardcoded,
        isEmpty,
        reason: 'icon RENAME must use the BRAND_ICON_NAME variable',
      );
      expect(
        RegExp(r'RENAME\s+"\$\{BRAND_ICON_NAME\}\.png"').allMatches(cmake),
        hasLength(5),
        reason: 'all five icon sizes (16/32/48/64/128) must be renamed',
      );
    });

    test('the GTK runner looks for the icon under the brand icon name', () {
      final runner = File('linux/runner/my_application.cc').readAsStringSync();
      expect(
        runner.contains('"/usr/share/pixmaps/pistisai.png"'),
        isFalse,
        reason: 'the pixmaps fallback must take BRAND_ICON_NAME',
      );
      expect(
        runner.contains('"/usr/share/pixmaps/" BRAND_ICON_NAME ".png"'),
        isTrue,
      );
      expect(
        runner.contains(
          '"/usr/share/icons/hicolor/128x128/apps/" BRAND_ICON_NAME ".png"',
        ),
        isTrue,
      );
    });

    test('the runner already has the brand header it needs', () {
      final runner = File('linux/runner/my_application.cc').readAsStringSync();
      expect(
        runner.contains('#include "brand_config.h"'),
        isTrue,
        reason: 'BRAND_ICON_NAME comes from the generated brand header',
      );
    });
  });
}
