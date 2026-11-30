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

Consent is enforced by the Pistisai Hermes plugin, not only stored. `setConsent` writes `<HERMES_HOME>/pistisai/screen-consent.json` atomically, reads it back, and only then writes the audit entry; the switch shows what that file says. The plugin's `pre_tool_call` hook reads the file on every tool call and blocks the `computer_use` tool, and any tool whose name says it takes screenshots, unless it holds the JSON boolean `true`. A missing, unreadable or malformed file blocks. The app does not edit the user's Hermes `config.yaml`.

Limits: the switch needs a local Hermes home, so with a remote Hermes it is disabled and labelled. The hook only runs once the updated plugin is installed and the Hermes gateway has restarted; the app installs the plugin (and replaces an older copy, keeping a `.bak`) but does not yet confirm from Hermes that the hook is active.

### Self-improvement is off

The plugin hook also blocks `skill_manage`, the tool with which the agent creates, patches, deletes and adds files to its own skills (every action it has writes), unless `<HERMES_HOME>/pistisai/self-improvement-consent.json` holds `{"self_improvement": true}`. Missing, unreadable or wrongly typed blocks. `skills_list` and `skill_view` stay allowed. Self-improvement is therefore off by default. The app turns it on only from the first-run access step or the General settings switch, after a risk summary and explicit consent: `SelfImprovementConsentService` writes that file atomically, reads it back, and only then writes the audit entry; any failure leaves it off. With no local Hermes home the switch is disabled and labelled (see [Deployment Profiles](DEPLOYMENT_PROFILES.md#first-run-access-profiles)). The `memory` tool is not gated: it is core memory, not code or skill modification. Whether to gate it is a decision for the owner.

### Critical actions need a person

The same plugin hook sends critical tool calls to the Hermes human approval gate (`{"action": "approve"}`): `terminal` and `execute_code`, `write_file` and `patch` outside the workspace (the `TERMINAL_CWD` folder, else the working directory), patches that delete files, and tools whose name says they send an email or message, pay, or delete. Hermes pauses the call and sends an SSE `approval.request`. The app shows an approve or deny card inside the chat (`lib/widgets/approval/tool_approval_cards.dart`) and answers with `POST /v1/runs/{run_id}/approval`, sending only `once` or `deny`, so a decision never covers a later call. Interactive requests wait until the user decides. A request whose payload does not say which tool it is for is denied without asking. Every decision writes an audit row with `authorizedBy: user`, or `none` for a refusal made without asking, and no critical tool is logged as `auto_allowed`.

Limits: the classification is by tool name (and file path for writes), so a critical action under another name is not caught. Hermes has one global approval timeout (default 300 s), so an interactive request is still denied by Hermes after that time; the app cannot lengthen it without editing the user's config. The app starts only interactive runs, so there is no unattended path yet. The coordinator already denies an unattended request after 5 minutes and records it. A refusal made without a person pressing Deny (an unattended request that timed out, a request the app could not describe, or a card still waiting when the run ended) also shows as a notice in the reply, stored in the message metadata, not only in the audit log.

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
