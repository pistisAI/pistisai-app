// Runs inside the real Linux runner:
//   xvfb-run -a flutter test integration_test/native_channels_test.dart -d linux
// Each native channel answers only its own methods, and nothing exposes
// synthetic input or unrestricted screen capture (#1240).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('removed methods are not implemented on any channel',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Container()));
    const names = <String>[
      'pistisai/gui_automation',
      'pistisai/region_capture',
      'pistisai/window_manager',
      'pistisai/camera_capture',
      'pistisai/ocr_engine',
    ];
    for (final name in names) {
      final channel = MethodChannel(name);
      await expectLater(
        channel.invokeMethod('executeAction', {'action': 'keypress(space)'}),
        throwsA(isA<MissingPluginException>()),
        reason: '$name must not answer executeAction',
      );
      await expectLater(
        channel.invokeMethod('takeScreenshot', {'path': 'unused.png'}),
        throwsA(isA<MissingPluginException>()),
        reason: '$name must not answer takeScreenshot',
      );
    }
  });

  testWidgets("channels do not answer each other's methods",
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Container()));
    const region = MethodChannel('pistisai/region_capture');
    const windows = MethodChannel('pistisai/window_manager');
    await expectLater(region.invokeMethod('getWindows'),
        throwsA(isA<MissingPluginException>()));
    await expectLater(windows.invokeMethod('getScreenSize'),
        throwsA(isA<MissingPluginException>()));
  });

  testWidgets('window_manager still answers getWindows',
      (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Container()));
    const windows = MethodChannel('pistisai/window_manager');
    final result = await windows.invokeMethod('getWindows');
    expect(result, isA<List>());
  });
}
