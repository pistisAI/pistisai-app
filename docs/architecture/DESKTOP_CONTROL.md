# Desktop Control Architecture

Desktop Control lets Pistisai inspect and operate the local desktop through explicit services and user-controlled actions.

## Ownership (owner decision) and status

The owner decision is that desktop control is **app-owned and harness-driven**: the capability, consent, policy, approval and audit live in the app, and actions are initiated by a harness through a token-protected bridge in the app. A harness is required, because the app cannot do the reasoning. There is no in-app agent loop, and with no harness running no autonomous desktop-control action is initiated. **This is planned, not shipped.** The design is in [DESKTOP_CONTROL_DESIGN.md](DESKTOP_CONTROL_DESIGN.md). This decision supersedes the earlier rule that GUI control belongs to the harness plugin and that the app must not capture the screen.

What the code does today:

- The app has a `DesktopControlService` (`lib/services/desktop_control/desktop_control_service.dart`) that is present but cannot read or act yet. It holds the consent store (`<app support>/desktop-control/consent.json`, everything off by default), the policy and the audit log. Its only backend reports every capability as unsupported, so no read or act works yet, and nothing in the app or any bridge calls it. No screen is captured and no input is sent through it. Acts are wired to the approval gate: with input control consented, every single act opens an approval card (`CriticalActionCategory.desktopInput`, one act per approval, a timeout denies), and the backend runs it only after a person approves and consent and target are checked again. Without input control consent, acts are refused as read-only. There is no auto-approved act. The accounting-app policy (hard-blocked commit acts) and the consent UI are not built yet.
- Beyond that service, the app has **no** code that captures the screen for GUI control or sends clicks and key presses for it. `GuiAutomationService` only checks the selected harness, stores consent and writes the audit log.
- The only enforcement path for GUI control is the Hermes plugin consent gate (`assets/pistisai/hermes/plugins/pistisai/__init__.py`), described below. It applies to Hermes only.
- Native screen-capture and input handlers exist in the Linux and Windows runners (see [Native handlers that exist today](#native-handlers-that-exist-today)). The app does not call the input handler today. They have no consent check, no approval step and no audit, and they are being hardened as planned work.
- Clipboard, window management, and a file operations screen are implemented.
- There is **no** `system_control_service.dart` / `SystemControlService` in the codebase. Macro recording is not currently present. Agent actions are recorded by `AgentActionAuditService`.

## Current Components

| Component | Status | File |
| --- | --- | --- |
| GUI automation | Hermes plugin gate only | `lib/services/gui_automation_service.dart` checks the selected harness, consent, and the audit log. It does not capture the screen or send input. |
| App-owned desktop control | Core service with approval gate; cannot read or act yet | `lib/services/desktop_control/desktop_control_service.dart`: consent, policy, per-act approval and audit. Backend reports everything unsupported, so nothing runs. No UI, no bridge, no OS backends. See [DESKTOP_CONTROL_DESIGN.md](DESKTOP_CONTROL_DESIGN.md). |
| System control | Not present | No `system_control_service.dart` / `SystemControlService` in the codebase |
| Clipboard service | Implemented | `lib/services/desktop_control/clipboard_service.dart` |
| Desktop window manager | Implemented | `lib/services/desktop_control/window_manager_service.dart` |
| App window manager wrapper | Implemented | `lib/services/window_manager_service.dart` |
| File operations UI | Implemented | `lib/screens/desktop/file_operations_screen.dart` |
| GUI automation UI | Consent only | `lib/screens/gui_automation_screen.dart` |
| Macro service | Planned | Not present |
| Standalone action-history service | Planned | Not present |

## Service Responsibilities

### `GuiAutomationService`

Offers the GUI-control switch only for Hermes (`lib/services/gui_automation_service.dart:59-60`), whose computer-use tools do the work. Other harnesses stay off. The first use requires consent, and that choice is written to the audit log. The service does not capture the screen, post screenshots, or run clicks and key presses. This is the state before the planned app-owned service exists.

Consent is enforced by the Pistisai Hermes plugin, not only stored. `setConsent` writes `<HERMES_HOME>/pistisai/screen-consent.json` atomically, reads it back, and only then writes the audit entry; the switch shows what that file says. The plugin's `pre_tool_call` hook reads the file on every tool call and blocks the `computer_use` tool, and any tool whose name says it takes screenshots, unless it holds the JSON boolean `true`. A missing, unreadable or malformed file blocks. The app does not edit the user's Hermes `config.yaml`.

Limit of the gate: once consent is on, the hook lets `computer_use` run (`__init__.py:943-944`), so its clicks and typing do not go through the per-action approval card. The planned design closes this gap.

Limits: the switch needs a local Hermes home, so with a remote Hermes it is disabled and labelled. The hook only runs once the updated plugin is installed and the Hermes gateway has restarted; the app installs the plugin (and replaces an older copy, keeping a `.bak`) but does not yet confirm from Hermes that the hook is active.

### Self-improvement is off

The plugin hook also blocks `skill_manage`, the tool with which the agent creates, patches, deletes and adds files to its own skills (every action it has writes), unless `<HERMES_HOME>/pistisai/self-improvement-consent.json` holds `{"self_improvement": true}`. Missing, unreadable or wrongly typed blocks. `skills_list` and `skill_view` stay allowed. Self-improvement is therefore off by default. The app turns it on only from the first-run access step or the General settings switch, after a risk summary and explicit consent: `SelfImprovementConsentService` writes that file atomically, reads it back, and only then writes the audit entry; any failure leaves it off. With no local Hermes home the switch is disabled and labelled (see [Deployment Profiles](DEPLOYMENT_PROFILES.md#first-run-access-profiles)). The `memory` tool is not gated: it is core memory, not code or skill modification. Whether to gate it is a decision for the owner.

### Critical actions need a person

The same plugin hook sends critical tool calls to the Hermes human approval gate (`{"action": "approve"}`): `terminal` and `execute_code`, `write_file` and `patch` outside the workspace (the `TERMINAL_CWD` folder, else the working directory), patches that delete files, and tools whose name says they send an email or message, pay, or delete. Hermes pauses the call and sends an SSE `approval.request`. The app shows an approve or deny card inside the chat (`lib/widgets/approval/tool_approval_cards.dart`) and answers with `POST /v1/runs/{run_id}/approval`, sending only `once` or `deny`, so a decision never covers a later call. Interactive requests wait until the user decides. A request whose payload does not say which tool it is for is denied without asking. Every decision writes an audit row with `authorizedBy: user`, or `none` for a refusal made without asking, and no critical tool is logged as `auto_allowed`.

Limits: the classification is by tool name (and file path for writes), so a critical action under another name is not caught. Hermes has one global approval timeout (default 300 s), so an interactive request is still denied by Hermes after that time; the app cannot lengthen it without editing the user's config. The app starts only interactive runs, so there is no unattended path yet. The coordinator already denies an unattended request after 5 minutes and records it. A refusal made without a person pressing Deny (an unattended request that timed out, a request the app could not describe, or a card still waiting when the run ended) also shows as a notice in the reply, stored in the message metadata, not only in the audit log.

### System control

There is no `SystemControlService` in the codebase. Shell and process control are not provided by a dedicated registered service. Do not add imports of a system-control service.

### Native handlers that exist today

These are in the runners, not in a registered Dart service. No Dart code in `lib/` opens the `pistisai/gui_automation` channel; only a skipped native test does (`test/native/native_platform_e2e_test.dart`). Method channels are in-process, so this is a dormant capability, not a remote exposure. It has no consent check, approval or audit, and it is being hardened as planned work (see the design, slice 2).

- Linux (`linux/runner/platform_channels.cc`): `takeScreenshot` and `executeAction` on `pistisai/gui_automation` (`:1091-1094`, channel at `:1150-1158`). X11 capture uses XGetImage and input uses XTest (`:450-497`). Wayland input is refused (`:423-425`). The Wayland portal screenshot path is unverified and may not work. The Wayland window list is always empty (`:506-520`).
- Windows (`windows/runner/platform_channels.cpp`): GDI BitBlt capture (`:52-160`) and `mouse_event`/`keybd_event` input (`:719-771`). Coordinates are parsed with `std::stoi` without validation (`:715-716`), so a malformed value can crash the runner. This is a known defect to fix.
- macOS: no native desktop-control channels (`macos/Runner/AppDelegate.swift`).
- Region capture: `RegionCaptureService` (`lib/services/vision/region_capture_service.dart`) calls the native `captureRegion` method on `pistisai/region_capture`. It and the desktop `WindowManagerService` are registered in `lib/di/locator.dart:1159-1161,1180-1182` without a consent check or audit. Today its only consumer outside the service is the vision settings screen, which only initializes it and shows its status.

### `ClipboardService`

Handles clipboard copy/read operations and optional polling-based history on desktop platforms. Web monitoring is intentionally limited by browser security rules.

### `WindowManagerService`

There are two window-manager-related services:

- `lib/services/window_manager_service.dart` handles app-window behavior.
- `lib/services/desktop_control/window_manager_service.dart` handles desktop-control window operations.

Check imports before editing to avoid mixing these responsibilities.

## Data Flow

GUI control flow:

1. The user selects a harness.
2. The app checks whether that harness's plugin offers GUI control (Hermes only).
3. If it does not, the feature stays off.
4. If it does, the user consents before the first use.
5. The app writes the consent file, reads it back, then writes the choice to the audit log.
6. The Hermes plugin hook enforces the consent file on each tool call. The Hermes tool does the work. The app does not capture the screen for this path.

## Platform Support

| Feature | Linux | Windows | Web |
| --- | --- | --- | --- |
| Shell commands | Full | Full | Not supported |
| Screenshot for GUI control | Not used by the app today. Native handler exists, ungated. Hermes tool does it. | Not used by the app today. Native handler exists, ungated. Hermes tool does it. | Off |
| Window management | Desktop-only | Desktop-only | Not supported |
| File operations | Full | Full | Browser-limited |
| Clipboard | Full with optional monitoring | Full with optional monitoring | Limited |
| Notifications | Desktop notifications | Desktop notifications | Browser-limited |

## Privacy And Safety

- Desktop actions are local-first and should stay user-visible.
- Clipboard monitoring is optional and should not be enabled silently.
- Destructive file or shell actions should require clear user intent.
- Shared Flutter code must not import `dart:io` directly; use platform helpers or conditional imports.

## Planned Work

- App-owned, harness-driven desktop control (approval wiring, per-OS backends, harness bridge and plugin, consent UI). The core service with consent store, policy, per-act approval and audit exists but cannot read or act (no backend). See [DESKTOP_CONTROL_DESIGN.md](DESKTOP_CONTROL_DESIGN.md). No control works yet.
- Hardening of the native Linux and Windows handlers.
- Macro recording and replay are not in the app. They belong to a harness plugin when that plugin offers them.

## Related Documentation

- [System Architecture](SYSTEM_ARCHITECTURE.md)
- [Desktop Control Design (planned)](DESKTOP_CONTROL_DESIGN.md)
- [Vision System](VISION_SYSTEM.md)
- Product Specification: SPEC.md was deleted (see decision D-005).
