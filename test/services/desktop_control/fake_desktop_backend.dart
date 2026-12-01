import 'package:pistisai/services/desktop_control/desktop_control_backend.dart';
import 'package:pistisai/services/desktop_control/desktop_control_models.dart';

/// Test backend. Counts every call so tests can prove none was made.
class FakeDesktopBackend implements DesktopControlBackend {
  FakeDesktopBackend({Map<DesktopCapability, CapabilityStatus>? status})
    : status =
          status ??
          <DesktopCapability, CapabilityStatus>{
            for (final c in DesktopCapability.values)
              c: CapabilityStatus.available,
          };

  Map<DesktopCapability, CapabilityStatus> status;
  bool throwOnRead = false;

  /// What [resolve] returns; null means the target cannot be described.
  ResolvedTarget? target = const ResolvedTarget(
    app: 'editor',
    window: 'notes.txt',
    role: 'text',
    name: 'body',
  );
  ActLanding landing = ActLanding.verified;
  final List<DesktopAct> acted = <DesktopAct>[];
  int probeCalls = 0;
  int captureCalls = 0;
  int uiTreeCalls = 0;
  int windowsCalls = 0;
  int resolveCalls = 0;
  int actCalls = 0;

  int get totalCalls =>
      probeCalls +
      captureCalls +
      uiTreeCalls +
      windowsCalls +
      resolveCalls +
      actCalls;

  @override
  String get name => 'fake';

  @override
  Future<Map<DesktopCapability, CapabilityStatus>> probe() async {
    probeCalls++;
    return status;
  }

  @override
  Future<ScreenFrame> capture(CaptureTarget target) async {
    captureCalls++;
    if (throwOnRead) throw StateError('capture failed');
    return const ScreenFrame(width: 1, height: 1, pixels: <int>[0, 0, 0, 255]);
  }

  @override
  Future<UiNode> uiTree(WindowRef window) async {
    uiTreeCalls++;
    return const UiNode(role: 'window', name: 'SECRET TREE TEXT');
  }

  @override
  Future<List<WindowRef>> windows() async {
    windowsCalls++;
    return const <WindowRef>[
      WindowRef(id: 'w1', appName: 'app', title: 'SECRET WINDOW TITLE'),
    ];
  }

  @override
  Future<ResolvedTarget?> resolve(DesktopAct act) async {
    resolveCalls++;
    return target;
  }

  @override
  Future<ActLanding> act(DesktopAct act) async {
    actCalls++;
    acted.add(act);
    return landing;
  }
}
