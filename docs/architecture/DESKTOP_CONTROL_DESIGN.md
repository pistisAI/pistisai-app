# Design: app-owned, harness-driven desktop control

Status: planned design. Nothing here is shipped unless [DESKTOP_CONTROL.md](DESKTOP_CONTROL.md) says so.

Tracking issue: #1240. File and line references were verified against `origin/main` f3eccb63.

The owner decisions below are fixed:
- the capability is in the frozen core;
- it is app-owned and harness-driven: the capability, consent, policy, approval and audit live in the app, a harness supplies the reasoning and initiates actions through the app's bridge, and there is no in-app agent or tool-calling loop. With no harness running, no autonomous desktop-control action is initiated;
- consent is stored by the app before first use;
- every action is audited;
- the default is read-only, and drafts-only for accounting apps;
- desktop control is done by the harness calling a PistisAI desktop-control plugin, which replaces the harness's own `computer_use`. Once the bridge exists, native `computer_use` is blocked and the plugin is the single control path; the app does not keep native `computer_use` as a second backend;
- Linux, macOS and Windows are designed together.

## 1. Current state (verified)

**Harness-owned today.**
- `docs/architecture/DESKTOP_CONTROL.md:7,51` says GUI control belongs to the harness plugin and must not be added to the app. The owner decision supersedes this.
- `GuiAutomationService` offers control only for Hermes (`lib/services/gui_automation_service.dart:59-60`). Consent is a single boolean in `<HERMES_HOME>/pistisai/screen-consent.json` (`lib/services/hermes/gui_consent_state_store.dart:26-35,62-89`). With no local Hermes home, the switch is dead.
- The Hermes plugin hook blocks `computer_use` and tools whose names look like screenshot tools unless that file says `true` (`assets/pistisai/hermes/plugins/pistisai/__init__.py:762-768,801-817,943-944`). It fails closed on error (`:954-959`).
  - **Gap:** once consent is on, the hook returns `None` for `computer_use` (`:943-944`). Its clicks and typing never reach the approval gate.

**App-side native code that exists, with no gate.**
- **Linux runner:** `pistisai/gui_automation` exposes `takeScreenshot` and `executeAction` (`linux/runner/platform_channels.cc:1091-1094,1150-1158`).
  - X11 capture uses XGetImage, and X11 input uses XTest (`:450-497`). Actions are string-parsed.
  - Wayland input is refused (`:423-425`).
  - The Wayland portal screenshot reads the method reply as if it were the Response signal (`:168-218`). It probably never works. **UNKNOWN**, needs a run.
  - The Wayland window list is always empty (`:506-520`).
- **Windows runner:** BitBlt capture of the primary monitor only (`windows/runner/platform_channels.cpp:52-160`), and deprecated `mouse_event`/`keybd_event` input (`:719-771`).
  - `std::stoi` runs on unvalidated strings with no try/catch, so a malformed coordinate can crash the runner (`:715-716`).
  - The handler reports success after dispatch only.
- **Both OSes:** all channels share one handler, so `executeAction` answers on any channel (`platform_channels.cc:1082-1133`, `platform_channels.cpp:786-835`).
- **No Dart code in `lib/` opens `pistisai/gui_automation`.** Only a skipped native e2e test does (`test/native/native_platform_e2e_test.dart`). Because method channels are in-process, this is a dormant capability, not a remote exposure.
- **`RegionCaptureService` and the desktop `WindowManagerService`** are registered with no consent check and no audit (`lib/di/locator.dart:1159-1161,1180-1182`).
- **macOS:** no native channels (`macos/Runner/AppDelegate.swift`). The release build is sandboxed (`macos/Runner/Release.entitlements`). The CI build is unsigned (`.github/workflows/build-desktop.yml:263-312`).

**Reusable pieces.**
- `ApprovalGateService` fails closed, and a timeout denies (`lib/services/approval_gate_service.dart:185-231`).
- `ToolApprovalCoordinator` denies requests it cannot describe without asking (`lib/services/agent_session/tool_approval_coordinator.dart:188-192`).
- `AgentActionAuditService.record` (`lib/services/agent_action_audit_service.dart:31-54`).
- The router binds to loopback with host and origin checks. Without an `authSecret`, any loopback caller is accepted (`lib/services/router_server.dart:240-241,269-306`).
- CI: a Linux Xvfb job (`.github/workflows/desktop-e2e.yml`), and Windows and macOS build runners.

## 2. Architecture

```dart
enum DesktopCapability { screenRead, uiTreeRead, windowList, inputControl }
enum CapabilityStatus { available, needsOsPermission, unsupported }
enum ActLanding { verified, dispatchedUnverified, refused, failed }

abstract interface class DesktopControlBackend {      // one per OS + FakeBackend
  Future<Map<DesktopCapability, CapabilityStatus>> probe();
  Future<ScreenFrame> capture(CaptureTarget target);   // in memory only
  Future<UiNode> uiTree(WindowRef window);
  Future<List<WindowRef>> windows();
  Future<ResolvedTarget?> resolve(DesktopAct act);     // app, window, element role and name
  Future<ActLanding> act(DesktopAct act);              // dispatch, then read back
}

class DesktopControlService {                          // the only holder of the backend
  Future<ReadResult> read(ReadRequest r, {required Requester by});
  Future<ActLanding> act(DesktopAct a, {required Requester by});
}
```

- **Pipeline for every call:** consent, then policy, then the approval gate (for acts), then the backend, then the audit row. The backend itself is never registered in DI.
- **The service is app-owned and harness-driven.** It is registered in core services, desktop only. Nothing in the app calls it to act on its own initiative; the app must not grow its own agent loop.
- **`probe()` decides what the UI offers.** An unsupported capability is shown as "not available", with the reason; never as a dead switch.
- **"Done" is reported only for `verified`.** That means the result was read back through the UI tree or the field value. Otherwise the UI says "sent, not confirmed".
- **Typed acts.** `DesktopAct` is a typed model and replaces the `"click(x,y)"` string parser. Semantic acts (an AT-SPI action, an AX action, a UIA pattern) are preferred over coordinates, so that the approval card can name the target.
- **Native side.** A single typed channel, `pistisai/desktop_control`. `pistisai/gui_automation` is retired, and the shared handler is split so that each channel answers only its own methods. `RegionCaptureService` and `WindowManagerService` become thin callers of the service.

### Per-OS backends (built together, enabled in one release)

| | Read | Act | OS limits |
|---|---|---|---|
| Linux X11 | XGetImage; EWMH window list; AT-SPI2 tree | XTest; AT-SPI actions preferred | No OS prompt, so the app's consent is the only gate. |
| Linux Wayland | ScreenCast portal (PipeWire) with a restore token; Screenshot portal fixed (Request/Response); AT-SPI2 tree | RemoteDesktop portal | A compositor dialog appears, and support varies by compositor (**UNKNOWN** matrix). Where a portal is missing, the capability is `unsupported`. There is no silent XWayland fallback. |
| macOS | ScreenCaptureKit (12.3+); AXUIElement tree; CGWindowList | AX actions preferred; CGEvent | TCC: Screen Recording and Accessibility. The app probes for these, deep-links to System Settings, and never claims a grant it cannot read. The sandbox question is in §7. |
| Windows | Windows.Graphics.Capture, with DXGI as the fallback; UI Automation tree | UIA Invoke/Value preferred; `SendInput` (`KEYEVENTF_UNICODE`) | UIPI blocks elevated windows, and the secure desktop is unreachable. Both are reported as `refused`. The app never elevates and never requests `uiAccess`. |

### Harness bridge (the primary initiation path)
- **Single control path.** The harness reaches desktop control only by calling the PistisAI desktop-control plugin tools, which call the routes below. The plugin tools replace the harness's native `computer_use`; once the bridge exists, native `computer_use` is blocked, so the plugin is the only way to read or act and every act passes the app's approval gate.
- **A harness is required.** The app cannot do the reasoning itself. The harness decides what to read or do and initiates each call through this bridge. The app enforces everything else.
- **Routes.** Loopback router routes `/api/pistisai/desktop/{capabilities,read,act}`. They **always** require a dedicated bridge token, even in loopback-only mode, because any local process can reach loopback.
- **Same pipeline.** A bridge call runs `DesktopControlService` with `Requester.harness(name)`: the same consent, policy, in-app approval card and audit. The harness holds no OS permission. The name comes from the token's registered client in the bridge store, not from any request header — a caller that holds a token cannot present itself as another client (#1534).
- **Separate consent to share.** Frames or UI text given to a harness may reach its model provider, so a separate `harness_share` consent is needed. It is off by default.
- **Remote Hermes.** No bridge is set up, so a remote harness cannot drive desktop control.
- **Revocation.** A person can revoke any capability at any time, and the tray item "Stop desktop control" remains; it denies pending approvals and aborts the act in progress.
- **Open point.** Whether Hermes plugins can register tools is **UNKNOWN**. Today they use hooks only. The plugin tools depend on it.

## 3. Consent

- **The app store is the single source of truth.** It lives at `<app support>/desktop-control/consent.json` and holds `{version, screen_read, ui_tree_read, input_control, harness_share, updated_at}`.
  - It is written atomically and read back, the way `FileGuiConsentStateStore` does today.
  - A missing, unreadable or malformed file, a wrong type or an unknown version all mean **off**.
- **Order of a change:** write, read back, write the audit row, then take effect.
  - A grant whose audit write fails is reverted. A revocation always takes effect.
  - `input_control` requires `screen_read`.
- **First use:** a call without consent returns `ConsentRequired`, and that is audited.
  - A per-capability sheet says what is read or done, and that nothing leaves the device.
  - No OS permission prompt appears before the app's consent.
- **Revocable at any time:** a switch per capability in Settings, plus a tray item "Stop desktop control". It revokes input control, denies every pending approval, and aborts the act in progress.
- **OS permission is a second, separate state.** If consent is on but TCC or the portal is missing, the UI shows "allowed here, blocked by the system", never "on".
- **The Hermes file becomes a one-way mirror:** `screen_control = screen_read && input_control && harness_share`.
  - The app writes it at startup and after every change, and reads it back.
  - It is never read as input.
  - A failed mirror write keeps the Hermes tool blocked, and the UI shows the failure.

## 4. Audit

Reuse `AgentActionAuditService`, with no schema change.

- **Actions logged:**
  - `desktop.consent`
  - `desktop.os_permission`
  - `desktop.read`
  - `desktop.act.requested`: written before the card. If this write fails, the act is blocked.
  - `desktop.act.approved`: written after the person approves and before the backend runs. If this write fails, the act does not run. (Added in slice 4.)
  - `desktop.act.denied`: the person denied, the timeout denied, or a revocation or stop cancelled the card. (Added in slice 4.)
  - `desktop.act`: the backend ran the act, with the `landing`.
  - `desktop.blocked`: consent, policy, an undescribable target, UIPI, or a bad bridge token.
- **Fields:**
  - `dataTouched` = `desktop:<capability>`;
  - `agentId` = `app` or the harness name;
  - `authorizedBy` = `user`, `policy` or `none`. It is never `auto_allowed` for an act.
- **Allowlist of `details` keys:** `capability`, `backend`, `requester`, `act_kind`, `target_app`, `target_role`, `text_length`, `landing`, `approval_id`, `reason`.
- **Never logged:** pixels, image paths, OCR or UI-tree text, typed text (its length only), window titles, clipboard contents. Tests assert the allowlist.

## 5. Default policy

- **Everything is off by default.** After consent, the service is read-only unless `input_control` is granted.
- **Every act goes through the approval gate.**
  - It uses a new `CriticalActionCategory.desktopInput` with `requiresApproval: true`. Each approval covers one action, never "always", and a timeout denies.
- **What the approval card shows:** the app, the window, the kind of act, the target element (role and name), the **full** text to be typed, and any key chord.
  - If the target cannot be described, the act is denied without asking.
  - The target is read again just before execution. If it changed, the act is refused.
- **Accounting apps** (an allow-list by bundle ID, executable name or WM_CLASS): read-only plus drafts.
  - Commit acts (post, send, submit, pay, file, approve, delete, and Enter in a form) are **hard-blocked, not approvable**, in v1. So is any act that cannot be classified.
  - An accounting app with no usable UI tree gets read-only.
- **Captures stay in memory.** They never reach a cloud model without the existing cloud consent.

## 6. Implementation slices (dependency order)

1. **Docs (this change).** Rewrite `DESKTOP_CONTROL.md` for app-owned, harness-driven control. Everything not shipped is marked "planned". Fix the "the app never captures" claim in `VISION_SYSTEM.md:17-18`. *Accept:* no claim ahead of the code.
2. **Close the ungated native surface (security hardening).**
   - Split the shared handler.
   - Remove `executeAction` and `takeScreenshot` from the unreferenced `gui_automation` channel.
   - Remove the Windows `stoi` crash.
   - *Tests:* the Xvfb job asserts that the method is not implemented; the Windows build passes.
3. **Core service, `FakeBackend`, consent store, policy and audit (pure Dart).** *Tests* (headless, in the gate):
   - an unreadable store means off;
   - a failed audit reverts a grant but not a revocation;
   - no backend call happens without consent;
   - acts are refused in read-only mode;
   - the `details` keys match the allowlist.
4. **Approval wiring and accounting policy.** *Tests:*
   - the card shows the full text;
   - an undescribable target is denied without asking;
   - the target-changed refusal works;
   - the commit-act table is enforced;
   - a timeout denies;
   - the backend is never called on a deny.
5. **Harness bridge (primary initiation path),** right after core and approval: the router routes with a mandatory token, the plugin tools, and the `requester=harness` audit, tested against `FakeBackend`. *Tests:* no token or a wrong token gives 403; a call with consent off is refused and audited; Python plugin tests. Blocked on the plugin-API unknown.
6. **Consent UI, first-use sheets, tray stop, and the Hermes mirror,** with en and fr strings. *Tests:* the off / on / blocked-by-system states; mirror read-back failure.
7. **Read backends**, one PR per OS, all three before enabling:
   - Linux (X11 and portal) gets an Xvfb capture test with a pixel check, plus an AT-SPI tree read of the app's own window.
   - Windows and macOS get compile and `probe()` smoke tests in CI.
   - TCC, WGC and the Wayland portal get manual checklists on the physical rig.
8. **Act backends**, one PR per OS:
   - Linux: an Xvfb XTest type-and-read-back test.
   - Windows: `SendInput` into a test window owned by the app, if the hosted runner has an interactive desktop (UNKNOWN).
   - macOS: manual.
9. **Privacy text:** `PRIVACY.md` §2.6 and `web/privacy.html`, in the PR that ships the first read backend.

## 7. Risks and unknowns

- **macOS sandbox (UNKNOWN, may block).** The App Sandbox likely blocks AX control of other apps, which would mean a non-sandboxed, signed, notarized Developer ID build. TCC grants follow the code signature, so unsigned builds lose them on every update. Whether the project holds a Developer ID: UNKNOWN. ScreenCaptureKit needs macOS 12.3, while the deployment target is 12.0.
- **Wayland:** the portal and restore-token matrix per compositor is UNKNOWN. There is no portable window list. Flutter publishes an empty AT-SPI tree unless semantics are forced.
- **X11:** there is no OS gate. Any X client can already do this, so the app's consent is only advisory against other local processes.
- **Windows:** UIPI and the secure desktop are hard limits. WGC needs Windows 10 1903+ and C++/WinRT in the runner (build impact UNKNOWN). Whether a hosted runner has an interactive desktop is UNKNOWN.
- **Integrity:** any process running as the same user can edit the consent file and the bridge-token file. This is the same threat model as today's consent file.
- **Dependencies:** prefer first-party runner code. Linux needs `libatspi`, `libportal` (LGPL, dynamic) and `libpipewire`. AppImage and deb packaging impact is UNKNOWN. Any pub plugin needs a licence check first.
- **Accounting-app detection** by name is spoofable and depends on locale. A false negative falls back to the general rule (approval); a false positive falls back to drafts-only.
- **Hosted CI** cannot grant TCC or portals, so those paths rely on the self-hosted rig.

## 8. Open owner questions

These are asked one at a time on the internal planning channel. No answers are recorded here.

1. May the macOS build drop the App Sandbox and ship as a signed, notarized Developer ID build, if a signed-build test shows that control is impossible inside the sandbox?
2. Approval granularity: one card per action, or one card for a short, fully listed sequence in the same window?
3. Should the first-run "screen control" profile choice grant screen read only, with input control always asked separately?
4. Which accounting apps are on the first drafts-only list, and are accounting websites in a browser in scope?
5. If the audit row cannot be written, should screen reads also be refused, or only acts and grants?
6. On Wayland compositors without the RemoteDesktop portal: ship read-only there, or is a privileged input fallback wanted?
7. Is hard-blocking commit acts in accounting apps (not even approvable) the intended v1 rule?
