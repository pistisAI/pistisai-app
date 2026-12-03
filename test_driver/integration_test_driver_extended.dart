// Host-side driver for the device-level wizard visual test
// (integration_test/visual/wizard_visual_test.dart) when run via
// `flutter drive`. The app-side test calls binding.takeScreenshot(...); this
// driver receives each screenshot, archives the actual render, and compares it
// against the committed golden so a visual regression fails the run instead of
// always passing.
//
// Note: on the Linux desktop embedder `takeScreenshot` is not implemented
// (flutter/flutter#123063), so this path is exercised on web/mobile. The
// desktop CI job runs the test directly with `flutter test -d linux`, where
// the runner injects LocalFileComparator for matchesGoldenFile and no driver
// is involved — see .github/workflows/visual-regression.yml.
//
// Run: flutter drive --driver=test_driver/integration_test_driver_extended.dart \
//        --target=integration_test/visual/wizard_visual_test.dart -d <device>
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test_driver_extended.dart';
import 'package:path/path.dart' as p;

/// Where the committed goldens live (one PNG per screenshot name).
const String _goldensDir = 'integration_test/goldens';

/// Where the actual render of each screenshot is archived for CI artifacts.
const String _actualDir = 'integration_test/goldens/actual';

Future<void> main() async {
  await integrationDriver(
    onScreenshot:
        (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      // Archive what actually rendered (CI uploads this unconditionally).
      final File actual = File(p.join(_actualDir, '$name.png'));
      actual.parent.createSync(recursive: true);
      actual.writeAsBytesSync(bytes.cast<int>());

      // Forward to the default local comparator against the committed golden.
      // `name.png` is resolved relative to `_goldensDir`.
      final Uri goldenKey = Uri.parse('$name.png');
      final LocalFileComparator comparator =
          LocalFileComparator(Uri.file(p.join(_goldensDir, '.baseline')));
      final Uint8List imageBytes = Uint8List.fromList(bytes);
      try {
        return await comparator.compare(imageBytes, goldenKey);
      } catch (_) {
        // compare() writes the diff images under `_goldensDir/failures/` and
        // then throws on mismatch (or a missing golden). Surface it as a failed
        // screenshot so integrationDriver reports it clearly.
        return false;
      }
    },
  );
}
