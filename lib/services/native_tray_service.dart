import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:tray_manager/legacy.dart';
import 'connection_manager_service.dart';
import 'tray_labels.dart';
import '../utils/logger.dart';

/// Tray connection status enumeration
enum TrayConnectionStatus {
  allConnected,
  partiallyConnected,
  connecting,
  disconnected,
}

/// Localized text of a connection [status] in the tray.
@visibleForTesting
String trayStatusLabel(TrayLabels labels, TrayConnectionStatus status) {
  switch (status) {
    case TrayConnectionStatus.allConnected:
      return labels.statusConnected;
    case TrayConnectionStatus.partiallyConnected:
      return labels.statusPartiallyConnected;
    case TrayConnectionStatus.connecting:
      return labels.statusConnecting;
    case TrayConnectionStatus.disconnected:
      return labels.statusDisconnected;
  }
}

/// The tray context menu for [status], with every text taken from [labels].
@visibleForTesting
List<MenuItem> buildTrayMenuItems(
  TrayLabels labels,
  TrayConnectionStatus status,
) {
  return [
    MenuItem(key: 'show', label: labels.show),
    MenuItem(key: 'hide', label: labels.hide),
    MenuItem.separator(),
    MenuItem(
      key: 'status',
      label: labels.statusLine(trayStatusLabel(labels, status)),
      disabled: true,
    ),
    MenuItem.separator(),
    MenuItem(key: 'settings', label: labels.settings),
    MenuItem.separator(),
    MenuItem(key: 'quit', label: labels.quit),
  ];
}

/// Native Flutter system tray service for Pistisai
///
/// Note: Ollama integration removed. Uses ConnectionManagerService only.
class NativeTrayService with TrayListener {
  static final NativeTrayService _instance = NativeTrayService._internal();
  factory NativeTrayService() => _instance;
  NativeTrayService._internal();

  bool _isInitialized = false;
  bool _isSupported = false;
  ConnectionManagerService? _connectionManager;
  StreamSubscription? _statusSubscription;
  Timer? _updateDebounceTimer;
  TrayConnectionStatus? _lastStatus;
  TrayLabels? _labels;

  // Callbacks for tray events
  void Function()? _onShowWindow;
  void Function()? _onHideWindow;
  void Function()? _onSettings;
  void Function()? _onQuit;

  /// Check if system tray is supported on this platform
  bool get isSupported => _isSupported;

  /// Check if tray service is initialized
  bool get isInitialized => _isInitialized;

  /// Initialize the native tray service
  ///
  /// [labels] are the localized menu texts; the service has no user-facing
  /// string of its own. Call [updateLabels] when the app language changes.
  Future<bool> initialize({
    required TrayLabels labels,
    ConnectionManagerService? connectionManager,
    void Function()? onShowWindow,
    void Function()? onHideWindow,
    void Function()? onSettings,
    void Function()? onQuit,
  }) async {
    if (_isInitialized) return true;

    try {
      appLogger.debug('[NativeTray] Initializing native tray service...');

      // Check platform support - web platforms don't support native tray
      if (kIsWeb) {
        _isSupported = false;
        appLogger.warning(
          '[NativeTray] System tray not supported on web platform',
        );
        return false;
      }

      try {
        _isSupported =
            Platform.isLinux || Platform.isWindows || Platform.isMacOS;
        if (!_isSupported) {
          appLogger.warning(
            '[NativeTray] System tray not supported on this platform',
          );
          return false;
        }
      } catch (e) {
        appLogger.error('[NativeTray] Platform detection failed', error: e);
        _isSupported = false;
        return false;
      }

      // Store labels, connection manager and callbacks
      _labels = labels;
      if (connectionManager != null) {
        _connectionManager = connectionManager;
      }
      _onShowWindow = onShowWindow;
      _onHideWindow = onHideWindow;
      _onSettings = onSettings;
      _onQuit = onQuit;

      // Listen to connection changes
      if (_connectionManager != null) {
        _connectionManager!.addListener(_onConnectionStatusChanged);
      }

      // Icon + context menu together. On Linux the panel opens the menu itself
      // from the StatusNotifierItem DBus Menu property — setContextMenu must
      // run (with rightClicked trigger) or XFCE reports /NO_DBUSMENU.
      await _updateTrayMenu();

      // Add tray listener
      trayManager.addListener(this);

      _isInitialized = true;

      // XFCE often queries Menu before the first export settles; re-export once.
      if (!kIsWeb && Platform.isLinux) {
        unawaited(Future<void>.delayed(const Duration(milliseconds: 400), () {
          if (_isInitialized) {
            unawaited(_updateTrayMenu());
          }
        }));
      }
      appLogger
          .info('[NativeTray] Native tray service initialized successfully');
      return true;
    } catch (e) {
      appLogger.error('[NativeTray] Failed to initialize tray service',
          error: e);
      return false;
    }
  }

  /// Get the current connection status
  TrayConnectionStatus _getCurrentStatus() {
    if (_connectionManager == null) {
      return TrayConnectionStatus.disconnected;
    }

    final hasCloud = _connectionManager!.hasCloudConnection;

    if (hasCloud) {
      return TrayConnectionStatus.allConnected;
    }
    return TrayConnectionStatus.disconnected;
  }

  /// Get tray icon path based on connection status
  String _getTrayIconPath(TrayConnectionStatus status) {
    switch (status) {
      case TrayConnectionStatus.allConnected:
        return 'assets/images/tray_icon_connected.png';
      case TrayConnectionStatus.partiallyConnected:
      case TrayConnectionStatus.connecting:
        return 'assets/images/tray_icon_connecting.png';
      case TrayConnectionStatus.disconnected:
        return 'assets/images/tray_icon_disconnected.png';
    }
  }

  /// Replaces the menu texts, for example after a language change, and
  /// rebuilds the menu when the tray is running.
  Future<void> updateLabels(TrayLabels labels) async {
    _labels = labels;
    if (_isInitialized) {
      await _updateTrayMenu();
    }
  }

  /// Update tray menu based on current status
  Future<void> _updateTrayMenu() async {
    final labels = _labels;
    if (labels == null) return;
    final status = _getCurrentStatus();
    _lastStatus = status;

    try {
      await trayManager.setIcon(_getTrayIconPath(status));

      final Menu menu = Menu(items: buildTrayMenuItems(labels, status));

      await trayManager.setContextMenu(menu);

      try {
        await trayManager
            .setToolTip(labels.tooltip(trayStatusLabel(labels, status)));
      } catch (_) {
        // setToolTip is not implemented on Linux — ignore silently.
      }
    } catch (e) {
      appLogger.error('[NativeTray] Failed to update tray menu', error: e);
    }
  }

  /// Handle connection status changes
  void _onConnectionStatusChanged() {
    // Debounce updates to prevent rapid menu rebuilds
    _updateDebounceTimer?.cancel();
    _updateDebounceTimer = Timer(const Duration(milliseconds: 500), () {
      final currentStatus = _getCurrentStatus();
      if (currentStatus != _lastStatus) {
        _updateTrayMenu();
      }
    });
  }

  /// TrayListener: Handle tray icon click
  @override
  void onTrayIconMouseDown() {
    _onShowWindow?.call();
  }

  /// TrayListener: Handle tray icon right-click (press).
  ///
  /// Linux: the panel owns right-click and opens the exported DBus menu —
  /// do not call popUpContextMenu (it targets /NO_DBUSMENU and breaks XFCE).
  /// Windows/macOS: pop the menu explicitly.
  @override
  void onTrayIconRightMouseDown() {
    if (!kIsWeb && Platform.isLinux) {
      // Keep the DBus menu registered; panel opens it.
      unawaited(_ensureLinuxDbusMenu());
      return;
    }
    unawaited(_showContextMenu());
  }

  /// Fallback when the host fires right-click on release instead of press.
  @override
  void onTrayIconRightMouseUp() {
    if (!kIsWeb && Platform.isLinux) {
      return;
    }
    unawaited(_showContextMenu());
  }

  Future<void> _ensureLinuxDbusMenu() async {
    try {
      await _updateTrayMenu();
    } catch (e) {
      appLogger.warning('[NativeTray] Failed to refresh Linux tray menu: $e');
    }
  }

  Future<void> _showContextMenu() async {
    try {
      await _updateTrayMenu();
      await trayManager.popUpContextMenu();
    } catch (e) {
      appLogger.warning('[NativeTray] Failed to show context menu: $e');
    }
  }

  /// TrayListener: Handle menu item click
  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case 'show':
        _onShowWindow?.call();
        break;
      case 'hide':
        _onHideWindow?.call();
        break;
      case 'settings':
        _onSettings?.call();
        break;
      case 'quit':
        appLogger.info('[NativeTray] Quit menu item selected');
        _onQuit?.call();
        break;
    }
  }

  /// Dispose tray service
  Future<void> dispose() async {
    _updateDebounceTimer?.cancel();
    await _statusSubscription?.cancel();
    _connectionManager?.removeListener(_onConnectionStatusChanged);
    trayManager.removeListener(this);
    await trayManager.destroy();
    _isInitialized = false;
  }
}
