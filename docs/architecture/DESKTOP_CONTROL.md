# Desktop Control Architecture

Desktop Control lets Pistisai inspect and operate the local desktop through explicit services and user-controlled actions.

## Current Status

Clipboard, window management, and a file operations screen are implemented. GUI control is not implemented in the app: it belongs to the selected harness plugin (Hermes computer-use tools). When the harness has no GUI plugin, the feature stays off. The app keeps harness selection, consent before the first use, and the audit log. There is **no** `system_control_service.dart` / `SystemControlService` in the codebase. Macro recording is not currently present. Agent actions are recorded by `AgentActionAuditService`.

## Current Components

| Component | Status | File |
| --- | --- | --- |
| GUI automation | Harness plugin | `lib/services/gui_automation_service.dart` checks the selected harness, consent, and the audit log. It does not capture the screen. |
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

Checks whether the selected harness offers GUI control through its own plugin. Hermes does, via its computer-use tools. Other harnesses stay off. The first use requires consent, and that choice is written to the audit log. The service does not capture the screen, post screenshots, or run clicks and key presses.

### System control

There is no `SystemControlService` in the codebase. Shell and process control are not provided by a dedicated registered service. Do not add imports of a system-control service, and do not add GUI capture to the app.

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
2. The app checks whether that harness's plugin offers GUI control.
3. If it does not, the feature stays off.
4. If it does, the user consents before the first use.
5. The app writes that choice to the audit log.
6. The harness plugin does the work. The app does not capture the screen.

## Platform Support

| Feature | Linux | Windows | Web |
| --- | --- | --- | --- |
| Shell commands | Full | Full | Not supported |
| Screenshot for GUI control | Not in the app. The harness plugin does it. | Not in the app. The harness plugin does it. | Off |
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

- Macro recording and replay are not in the app. They belong to a harness plugin when that plugin offers them.

## Related Documentation

- [System Architecture](SYSTEM_ARCHITECTURE.md)
- [Vision System](VISION_SYSTEM.md)
- Product Specification: SPEC.md was deleted (see decision D-005).
