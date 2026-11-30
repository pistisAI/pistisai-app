// Native platform E2E test - requires app to be running or integration test.
// Channel-surface checks (removed methods, per-channel method lists) live in
// integration_test/native_channels_test.dart and
// test/native/native_channel_surface_test.dart.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Native Platform E2E Tests', () {
    testWidgets('Get windows test', (WidgetTester tester) async {
      const windowChannel = MethodChannel('pistisai/window_manager');

      await tester.pumpWidget(MaterialApp(home: Container()));
      await tester.pumpAndSettle();

      final result = await windowChannel.invokeMethod('getWindows');

      debugPrint('Windows result: $result');
      expect(result, isA<List>());
      expect((result as List).isNotEmpty, isTrue);
    });
  }, skip: Platform.environment['PISTISAI_NATIVE_E2E'] != '1');
}
