/// Native tray service stub - for platforms without native tray support
library;

import 'connection_manager_service.dart';
import 'tray_labels.dart';

/// Stub for NativeTrayService on unsupported platforms
class NativeTrayService {
  bool get isSupported => false;
  bool get isInitialized => false;

  Future<bool> initialize({
    required TrayLabels labels,
    ConnectionManagerService? connectionManager,
    void Function()? onShowWindow,
    void Function()? onHideWindow,
    void Function()? onSettings,
    void Function()? onQuit,
  }) async {
    return false;
  }

  Future<void> updateLabels(TrayLabels labels) async {}

  Future<void> dispose() async {}
}
