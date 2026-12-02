import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/machine_info.dart';

/// Reads and edits what the IT section shows about this machine (#1122).
///
/// The label is stored on this device only and is never sent anywhere. The
/// service never reads or returns an address.
class MachineInfoService {
  static const String labelKey = 'it_machine_label';

  final Future<bool?> Function()? _routerRunning;
  final bool _isHub;

  /// [routerRunning] reports whether the local router is up, or null when it
  /// cannot tell. [isHub] defaults to desktop builds, where this app is the
  /// hub for the customer's other devices.
  MachineInfoService({this._routerRunning, bool? isHub})
      : _isHub = isHub ?? _desktopPlatform();

  static bool _desktopPlatform() =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows);

  Future<MachineInfo> load() async {
    String? label;
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(labelKey)?.trim();
      // A value that reads as an address is ignored, however it got there.
      if (stored != null && MachineLabel.validate(stored) == null) {
        label = stored;
      }
    } catch (_) {
      label = null;
    }
    var health = MachineHealth.unknown;
    try {
      final running = await _routerRunning?.call();
      if (running != null) {
        health = running ? MachineHealth.running : MachineHealth.stopped;
      }
    } catch (_) {
      health = MachineHealth.unknown;
    }
    return MachineInfo(
      label: label,
      role: _isHub ? MachineRole.hub : null,
      health: health,
    );
  }

  /// Saves [raw] as the label. Returns why it was refused, or null on success.
  Future<MachineLabelError?> setLabel(String raw) async {
    final error = MachineLabel.validate(raw);
    if (error != null) return error;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(labelKey, raw.trim());
    return null;
  }
}
