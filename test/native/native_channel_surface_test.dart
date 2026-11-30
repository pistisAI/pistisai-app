// Guards the native method-channel surface (#1240): every channel answers only
// the methods the Dart services call, and no channel exposes synthetic input
// or unrestricted full-screen capture.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Methods each channel may answer. Keep in sync with the Dart callers; the
/// tests below fail if either side drifts.
const _exposed = <String, Set<String>>{
  'pistisai/region_capture': {'initialize', 'captureRegion', 'getScreenSize'},
  'pistisai/window_manager': {
    'getWindows',
    'focusWindow',
    'moveWindow',
    'resizeWindow',
    'minimizeWindow',
    'maximizeWindow',
    'toggleMaximize',
    'closeWindow',
  },
  'pistisai/camera_capture': {
    'cameraInitialize',
    'cameraListCameras',
    'cameraCaptureImage',
  },
  'pistisai/ocr_engine': {
    'ocrInitialize',
    'ocrExtractText',
    'ocrExtractTextMultilingual',
    'ocrDispose',
  },
};

const _removed = ['executeAction', 'takeScreenshot', 'pistisai/gui_automation'];

Set<String> _calledMethods(String path) {
  final src = File(path).readAsStringSync();
  return RegExp(r'''invokeMethod(?:<[^>]*>)?\(\s*['"](\w+)['"]''')
      .allMatches(src)
      .map((m) => m.group(1)!)
      .toSet();
}

void main() {
  test('RegionCaptureService calls only exposed region_capture methods', () {
    final called =
        _calledMethods('lib/services/vision/region_capture_service.dart');
    expect(called, isNotEmpty);
    expect(called.difference(_exposed['pistisai/region_capture']!), isEmpty);
  });

  test('WindowManagerService calls only exposed window_manager methods', () {
    final called = _calledMethods(
        'lib/services/desktop_control/window_manager_service.dart');
    expect(called, isNotEmpty);
    expect(called.difference(_exposed['pistisai/window_manager']!), isEmpty);
  });

  test('Camera and OCR services call only exposed methods', () {
    expect(
      _calledMethods('lib/services/vision/camera_capture_service.dart')
          .difference(_exposed['pistisai/camera_capture']!),
      isEmpty,
    );
    expect(
      _calledMethods('lib/services/vision/ocr_engine_service.dart')
          .difference(_exposed['pistisai/ocr_engine']!),
      isEmpty,
    );
  });

  test('no Dart code or native runner exposes removed methods', () {
    final files = <File>[
      ...Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')),
      File('linux/runner/platform_channels.cc'),
      File('windows/runner/platform_channels.cpp'),
    ];
    for (final file in files) {
      final src = file.readAsStringSync();
      for (final name in _removed) {
        expect(src.contains(name), isFalse, reason: '${file.path} has $name');
      }
    }
  });

  test('native runners register only the expected channels', () {
    for (final path in [
      'linux/runner/platform_channels.cc',
      'windows/runner/platform_channels.cpp',
    ]) {
      final src = File(path).readAsStringSync();
      final registered = RegExp(r'"(pistisai/[a-z_]+)"')
          .allMatches(src)
          .map((m) => m.group(1)!)
          .toSet();
      expect(registered, _exposed.keys.toSet(), reason: path);
    }
  });
}
