/// Types for the app-owned desktop control service (#1240).
///
/// Pure Dart: no platform imports, so every part can be tested headless.
library;

/// What a caller may ask the desktop backend for.
enum DesktopCapability {
  screenRead('screen_read'),
  uiTreeRead('ui_tree_read'),
  windowList('window_list'),
  inputControl('input_control');

  const DesktopCapability(this.wireName);

  /// Stable name used in audit rows.
  final String wireName;
}

/// What the operating system backend reports for one capability.
enum CapabilityStatus { available, needsOsPermission, unsupported }

/// How an act ended. Only [verified] means the result was read back.
enum ActLanding { verified, dispatchedUnverified, refused, failed }

enum RequesterKind { user, harness }

/// Who initiated a call: the person in the app, or a harness.
class Requester {
  const Requester.user() : kind = RequesterKind.user, name = 'app';

  /// A harness, identified by a short name such as `hermes`.
  const Requester.harness(this.name) : kind = RequesterKind.harness;

  final RequesterKind kind;

  /// `app` for the user, else the harness name. Written to the audit log.
  final String name;

  bool get isHarness => kind == RequesterKind.harness;
}

/// An opaque reference to a window. The title is never logged.
class WindowRef {
  const WindowRef({required this.id, this.appName, this.title});

  final String id;
  final String? appName;
  final String? title;
}

/// What to capture. In memory only; never written to disk or the audit log.
class CaptureTarget {
  const CaptureTarget.screen() : window = null;
  const CaptureTarget.window(WindowRef this.window);

  final WindowRef? window;
}

/// A captured frame. Held in memory only.
class ScreenFrame {
  const ScreenFrame({
    required this.width,
    required this.height,
    required this.pixels,
  });

  final int width;
  final int height;
  final List<int> pixels;
}

/// One node of a window's accessibility tree.
class UiNode {
  const UiNode({
    required this.role,
    this.name,
    this.children = const <UiNode>[],
  });

  final String role;
  final String? name;
  final List<UiNode> children;
}

enum DesktopActKind { click, typeText, keyChord, scroll }

/// A typed desktop act. Replaces the old `"click(x,y)"` string parser.
class DesktopAct {
  const DesktopAct({
    required this.kind,
    this.targetApp,
    this.targetRole,
    this.targetName,
    this.text,
    this.keys,
  });

  final DesktopActKind kind;
  final String? targetApp;
  final String? targetRole;
  final String? targetName;

  /// Text to type. Only its length is ever logged.
  final String? text;

  /// Key chord for [DesktopActKind.keyChord], for example `ctrl+s`.
  final String? keys;
}

/// The element an act would hit, resolved just before dispatch.
class ResolvedTarget {
  const ResolvedTarget({this.app, this.window, this.role, this.name});

  final String? app;
  final String? window;
  final String? role;
  final String? name;

  /// True when the target can be shown to a person: it names the app, the
  /// window and the element (role or name). Otherwise an act is denied
  /// without asking.
  bool get isDescribed =>
      _has(app) && _has(window) && (_has(role) || _has(name));

  static bool _has(String? value) => value != null && value.trim().isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is ResolvedTarget &&
      other.app == app &&
      other.window == window &&
      other.role == role &&
      other.name == name;

  @override
  int get hashCode => Object.hash(app, window, role, name);
}

/// Keys of the approval card's `CriticalAction.details` for a desktop act.
/// Held in memory for the card only; never written to the audit log.
abstract final class DesktopInputApprovalKeys {
  static const String requester = 'requester';
  static const String app = 'app';
  static const String window = 'window';
  static const String actKind = 'act_kind';
  static const String targetRole = 'target_role';
  static const String targetName = 'target_name';
  static const String text = 'text';
  static const String keys = 'keys';
}

/// How `DesktopControlService.act` ended.
class ActResult {
  const ActResult(this.landing, {this.reason, this.approvalId});

  /// A call that did not reach the backend.
  const ActResult.refused(String this.reason, {this.approvalId})
    : landing = ActLanding.refused;

  final ActLanding landing;

  /// Why the act was refused or failed. Null when it was dispatched.
  /// One of: `read_only`, `invalid_act`, `unsupported`, `needs_os_permission`,
  /// `backend_error`, `target_not_described`, `target_changed`,
  /// `audit_failed`, `backend_refused`, `approval_denied`, `approval_timeout`,
  /// `consent_revoked`, `stopped`, `disposed`. After a dispatched act whose
  /// audit row could not be written it is `audit_failed`.
  final String? reason;

  /// Id of the approval request, when one was made.
  final String? approvalId;

  /// True when the backend dispatched the act (verified or not).
  bool get executed =>
      landing == ActLanding.verified ||
      landing == ActLanding.dispatchedUnverified;
}

/// A read request for `DesktopControlService.read`.
class ReadRequest {
  const ReadRequest.screen([this.target = const CaptureTarget.screen()])
    : capability = DesktopCapability.screenRead,
      window = null;
  const ReadRequest.uiTree(WindowRef this.window)
    : capability = DesktopCapability.uiTreeRead,
      target = null;
  const ReadRequest.windows()
    : capability = DesktopCapability.windowList,
      target = null,
      window = null;

  final DesktopCapability capability;
  final CaptureTarget? target;
  final WindowRef? window;
}

enum ReadStatus { ok, consentRequired, blocked, unsupported, failed }

/// Result of a read. Exactly one payload is set when [status] is [ReadStatus.ok].
class ReadResult {
  const ReadResult.ok({this.frame, this.tree, this.windows})
    : status = ReadStatus.ok,
      reason = null;
  const ReadResult.denied(this.status, String this.reason)
    : frame = null,
      tree = null,
      windows = null;

  final ReadStatus status;
  final String? reason;
  final ScreenFrame? frame;
  final UiNode? tree;
  final List<WindowRef>? windows;

  bool get isOk => status == ReadStatus.ok;
}
