import 'desktop_control_models.dart';

/// One implementation per OS. Only `DesktopControlService` holds a backend;
/// it is never registered in DI by itself.
abstract interface class DesktopControlBackend {
  /// Short name for audit rows, for example `unsupported` or `fake`.
  String get name;

  Future<Map<DesktopCapability, CapabilityStatus>> probe();

  /// Captures in memory only.
  Future<ScreenFrame> capture(CaptureTarget target);

  Future<UiNode> uiTree(WindowRef window);

  Future<List<WindowRef>> windows();

  /// Describes the element an act would hit, or null when it cannot.
  Future<ResolvedTarget?> resolve(DesktopAct act);

  /// Dispatches the act, then reads the result back.
  Future<ActLanding> act(DesktopAct act);
}

/// Production backend until the per-OS slices land: every capability is
/// `unsupported`, so no control claims to work.
class UnsupportedDesktopBackend implements DesktopControlBackend {
  const UnsupportedDesktopBackend();

  @override
  String get name => 'unsupported';

  @override
  Future<Map<DesktopCapability, CapabilityStatus>> probe() async =>
      <DesktopCapability, CapabilityStatus>{
        for (final c in DesktopCapability.values)
          c: CapabilityStatus.unsupported,
      };

  Never _unsupported() =>
      throw UnsupportedError('Desktop control is not available on this build.');

  @override
  Future<ScreenFrame> capture(CaptureTarget target) async => _unsupported();

  @override
  Future<UiNode> uiTree(WindowRef window) async => _unsupported();

  @override
  Future<List<WindowRef>> windows() async => _unsupported();

  @override
  Future<ResolvedTarget?> resolve(DesktopAct act) async => _unsupported();

  @override
  Future<ActLanding> act(DesktopAct act) async => _unsupported();
}
