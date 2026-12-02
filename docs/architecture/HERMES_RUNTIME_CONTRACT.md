# Hermes Runtime Contract: Cancel, Pre-Tool Approval, Attachments, Model Choice

Status: research result for issue #1184, Phase A of the desktop-assistant plan. This page describes what the **upstream Hermes API server** supports and what this app's Hermes integration does **today**. It changes no code.

- Upstream: `github.com/NousResearch/hermes-agent`, read at commit `9d4184a5f9647a0f2623f16a12aa87772bd350f8` (shallow clone of the default branch, 2026-11-28). Paths below are upstream paths at that commit.
- This repo: `origin/main` at `fd17271b`.
- Rule from AGENTS.md: a control never claims more than the runtime does. Each capability below is a `HarnessCapabilities` flag that stays `false` until both the runtime supports it **and** the adapter code uses it.

## Summary

| # | Capability | Upstream | App today | Proposed flag |
|---|---|---|---|---|
| 1 | Cancel a running turn | Yes | Not wired | `cancelTurn` |
| 2 | Pause before a tool runs for external approval | Yes, with gaps (see proposal) | Not wired | `toolApproval` |
| 3 | Attachments / multimodal input | Partial: images yes, files no | Text only | `imageAttachments` |
| 4 | Per-turn model selection | Yes, with a lock caveat | Not wired on the session path | `perTurnModel` |

Before enabling any flag at run time, the adapter should read `GET /v1/capabilities` (`gateway/platforms/api_server.py:2352-2377`). Its `features` map (`api_server.py:48-57`) advertises `run_stop`, `approval_events`, `run_approval_response`, `session_chat_streaming`, `session_model_lock` and `model_options`. A Hermes build that lacks one keeps the matching flag `false`.

## Current app surface

- `HarnessAdapter.sendTurn(channelId, message)` takes a text string. It has no cancel, approval, attachment or model parameter (`lib/services/agent_session/harness_adapter.dart:62-85`).
- `HarnessCapabilities` has three flags, `streaming`, `agentEvents`, `proactive`, all default `false` (`harness_adapter.dart:11-28`).
- `HermesOwnedSessionApi` calls `POST /api/sessions`, `POST /api/sessions/{id}/chat`, `POST /api/sessions/{id}/chat/stream` and `DELETE /api/sessions/{id}`. Both chat calls send `{"message": "<text>"}` and nothing else (`lib/services/agent_session/hermes_owned_session.dart`, `HermesOwnedSessionApi`).
- `harnessEventForSse` maps `assistant.delta`, `assistant.completed`, `tool.*`, `run.failed`/`error` and `run.cancelled`. It drops `run.started`, and it turns `run.cancelled` into a `HarnessError` (`hermes_owned_session.dart`, `harnessEventForSse`). It has no case for `approval.request`.
- The shipped Hermes plugin registers only `transform_tool_result` and `pre_llm_call` (`assets/pistisai/hermes/plugins/pistisai/__init__.py:737-739`).

## 1. Cancel or interrupt a running turn: yes

Evidence:

- Route table: `POST /v1/runs/{run_id}/stop` (`gateway/platforms/api_server_runs.py:285-293`). Handler `_handle_stop_run` (`api_server_runs.py:1508-1538`) sets status `stopping`, calls `request_hard_interrupt(agent, "Stop requested via API")` and reaps that run's background processes. It answers `{"run_id": ..., "status": "stopping"}`; a run already finished returns its terminal status; a run not active in this process returns 409 `run_not_active`.
- Session streams are runs. `POST /api/sessions/{id}/chat/stream` mints `run_id = run_<hex>` (`api_server.py:3087`) and puts it in every SSE payload via `_SessionEventQueue.payload` (`api_server.py:966-972`, `setdefault("run_id", ...)`). The first event, `run.started`, carries it.
- An interrupted turn ends with `run.cancelled` (`api_server_runs.py:230-240`, interrupted maps to `cancelled`; the session stream emits `run.{status}` at `api_server.py:3146`).
- Closing the SSE connection also interrupts the live run (`api_server.py:3188-3189`, "SSE client disconnected; interrupted live run").
- Advertised as `features.run_stop` (`api_server.py:49`).

Request shape:

```
POST /v1/runs/{run_id}/stop        Authorization: Bearer <API_SERVER_KEY>
(no body)  ->  200 {"run_id": "run_...", "status": "stopping"}
```

Then the stream ends with `event: run.cancelled`.

App work needed before the flag flips: keep the `run_id` from the first stream event per turn, add `HarnessAdapter.cancelTurn(channelId)`, and map `run.cancelled` to a dedicated cancelled event rather than `HarnessError`. Proposed flag: `HarnessCapabilities.cancelTurn`, default `false`.

## 2. Pause before a tool runs for external approval: yes upstream, with gaps

Upstream already has a blocking human-approval gate, and it reaches API-server clients:

- A tool call reaches the gate in two ways. First, terminal commands matching the dangerous-command guard (`tools/terminal_tool.py` calls `check_all_command_guards`, `tools/approval.py:1402`). Second, **any** tool, when a plugin's `pre_tool_call` hook returns `{"action": "approve", "message": ..., "rule_key"?: ...}` (`hermes_cli/plugins.py:1253-1310`). `_resolve_block_from_details` then calls `request_tool_approval` and blocks the call on deny, timeout or gate error (`plugins.py:1333-1362`; `tools/approval.py:1372-1397`, fail closed with no human present).
- The tool thread blocks in `_await_gateway_decision` (`tools/approval_gateway_wait.py:169`) until a decision, a timeout or a withdrawal. Outcomes are `once`, `session`, `always`, `deny`, `timeout` and `cancelled` (`tools/approval.py:1106-1130`). Silence is never consent.
- On the session stream, `_register_session_stream_approval` (`api_server.py:3199-3209`) sets run status `waiting_for_approval` and emits SSE `approval.request`. The payload (`api_server.py:83-96`) carries `command`, `description`, `pattern_key(s)`, `allow_session`, `allow_permanent`, the run envelope (`event`, `run_id`, `timestamp`) and `choices`. The command and description are redacted. A per-prompt `request_id` is minted at `tools/approval_gateway_wait.py:38`.
- Response endpoint: `POST /v1/runs/{run_id}/approval` (`api_server_runs.py:1358-1400`). Body `{"choice": "once"|"session"|"always"|"deny", "request_id"?: "...", "all"?: bool}`. It answers `{"object": "hermes.run.approval_response", "run_id", "choice", "resolved"}`, 409 `approval_not_pending` when nothing is waiting, and records `approval.responded`.
- Timeout: `approvals.timeout`. Hermes 0.19.0 defaults to 60 s (`hermes_cli/config.py:2675-2677`, as reported in `docs/development/spikes/APPROVAL_PARK_RESUME_SPIKE.md`, PR #1376). The app's approval gate uses a 5-minute (300 s) timeout (`lib/services/approval_gate_service.dart:128`). The two do not match today. Aligning them is planned work, not done. The value is clamped to a platform-safe maximum (`tools/approval_context.py:327-345`). Cron and other unattended contexts follow `approvals.cron_mode` (default deny) or fail closed (`tools/approval.py:1377-1381`). `approvals.mode` is `manual`, `smart` or `off`.
- Advertised as `features.approval_events` and `features.run_approval_response` (`api_server.py:50`).

Gaps against what the app needs:

1. **The payload is not structured by tool.** For a plugin-escalated call, `command` is the synthetic label `<tool_name> (plugin approval rule)` (`tools/approval.py:1391`). There is no `tool_name`, `tool_call_id` or argument preview field, so the app cannot show "send this email to X" or tie the card to the `tool.started` event.
2. **One global timeout.** `approvals.timeout` is a config value for the whole gateway. The owner's hybrid rule (interactive requests queue, unattended auto-deny after 5 minutes) cannot be chosen per run. Raising the global value would also stop unattended runs from denying on time.
3. **No explicit expiry event.** A timeout shows up only as the tool result text ("timed out without user response"). The client cannot mark the card expired.
4. **The app declares no policy.** The shipped plugin has no `pre_tool_call` hook, so nothing marks which tools need approval.

### Upstream change proposal

Smallest change that closes the gaps. Names are proposals for the upstream issue.

**A. Structured approval event.** For approvals raised from `request_tool_approval` (and the terminal guard), add fields to the existing `approval.request` payload, keeping all current ones:

```
event: approval.request
data: {
  "event": "approval.request", "run_id": "run_...", "request_id": "<hex>",
  "surface": "tool",                     // "tool" | "terminal" | "mcp" | "vault"
  "tool_name": "send_email",
  "tool_call_id": "call_...",            // same id as tool.started
  "args_preview": {"to": "...", "subject": "..."},   // redacted, size-capped
  "description": "...", "choices": ["once", "deny"],
  "expires_at": 1764400000.0,            // null when the request queues without expiry
  "policy": "unattended"                 // "interactive" | "unattended"
}
```

**B. Per-run approval policy.** Accept an optional body field on `POST /api/sessions/{id}/chat/stream` (and `POST /v1/runs`): `"approval": {"policy": "interactive" | "unattended"}`. Default `unattended`, which is today's behaviour.

- `interactive`: the request has no expiry. It queues, so several requests can be pending at once (`request_id` and `all` already exist on the response endpoint). It ends only on an answer, on `POST /v1/runs/{run_id}/stop`, or on SSE disconnect, and then resolves as `cancelled`, which already fails closed (`tools/approval.py:1113-1118`).
- `unattended`: `approvals.timeout`, set to the planned 5-minute (300 s) value. Hermes 0.19.0 defaults to 60 s, so the 300 s value is not yet set upstream (see Timeout above). On expiry the call is denied with outcome `timeout`. This matches the existing fail-closed path.

**C. Expiry event.** On timeout or withdrawal, emit `approval.expired` with `{run_id, request_id, outcome: "timeout" | "cancelled"}`, alongside the existing `approval.responded`.

**D. Response endpoint.** No new endpoint. `POST /v1/runs/{run_id}/approval` stays as is. A response for an expired `request_id` returns 409 `approval_not_pending`, which exists today.

**App side (not upstream, tracked separately):** add a `pre_tool_call` hook to the shipped Pistisai plugin that returns `{"action": "approve"}` for tools on the user's "ask first" list (email send, invoices, deletions, payments, per AGENTS.md). Add `HarnessApprovalRequested` and `HarnessAdapter.respondApproval(channelId, requestId, choice)`. Until A and B land, the adapter can ship against today's payload with the limits above, but the card must say only what the payload contains, and the flag `toolApproval` stays `false` until a user can actually answer and the run resumes. Hermes 0.19.0 does not show a `plugins.hook_callback_timeout` setting: no such key exists under `hermes_cli/`, and `PluginManager.invoke_hook` applies no time limit. A hook that waited 330 s completed without being cut off (`docs/development/spikes/APPROVAL_PARK_RESUME_SPIKE.md`, PR #1376, lines 114-118 and 164-172). No hook callback bound is therefore verified for this version. Setting one is planned work, to be written from the pinned Hermes version and a test.

## 3. Attachments and multimodal input: partial (images yes, files no)

Evidence:

- `POST /api/sessions/{id}/chat[/stream]` reads `message` or `input` through `_session_chat_user_message` and `_normalize_multimodal_content` (`api_server.py:433-476, 568-576`). `message` may be a string or a list of parts: `{"type": "text", "text": ...}` and `{"type": "image_url", "image_url": {"url": ..., "detail"?: ...}}` (also `input_image`). The URL must be `http(s)://` or `data:image/...` (`api_server.py:403-430`).
- `file` and `input_file` parts are rejected with `unsupported_content_type` ("uploaded files and document inputs are not supported on this endpoint", `api_server.py:462-465`). Non-image data URLs are rejected too.
- Request body cap: `MAX_REQUEST_BYTES = 10_000_000` (`api_server.py:186`); text parts are capped at 64 KB (`api_server.py:192`).
- `POST /v1/runs` is text only: it takes the last input item's `content` as the message (`api_server_runs.py:718-728`). Use the session endpoints for images.

Request shape:

```
POST /api/sessions/{id}/chat/stream
{"message": [
  {"type": "text", "text": "What is in this picture?"},
  {"type": "image_url", "image_url": {"url": "data:image/png;base64,..."}}
]}
```

An `http(s)` image URL means the Hermes host fetches it, so the app should send local images as `data:image/...` and keep them under the body cap. Whether the image is understood depends on the selected model's vision support, which this contract does not guarantee. Documents (PDF and similar) have no upstream path on this endpoint.

Proposed flag: `imageAttachments`, default `false`. No `fileAttachments` flag until upstream accepts file parts. `sendTurn` needs a typed attachment parameter before this can be wired.

## 4. Per-turn model selection: yes, with one caveat

Evidence:

- `_prepare_session_chat` accepts `model`, `provider` and `model_options` in the chat body (`api_server.py:2789-2858`, via `_request_agent_overrides`, `gateway/platforms/api_server_request_options.py:51-75`). The virtual model `hermes-agent` means "gateway default" and is not treated as an override.
- Discovery: `GET /v1/models` and `GET /api/model/options` (`api_server.py:1552-1553, 2332`). The app already reads `/v1/models` (`lib/services/hermes/hermes_streaming_service.dart`).
- Caveat: a session-level lock wins. `POST /api/sessions/{id}/model` stores a lock (`api_server.py:3229-3254`), and in `_prepare_session_chat` a stored or locked route takes precedence over the body `model` (`api_server.py:2822-2836`). A body `model` that conflicts with the session's route can be refused with 400 (`_request_route_conflict_error`, `api_server.py:2839-2844`).
- Advertised as `features.model_options` and `features.session_model_lock` (`api_server.py:51-52`).

Request shape:

```
POST /api/sessions/{id}/chat/stream
{"message": "...", "model": "<id from /v1/models>", "provider": "<optional>"}
```

The final `assistant.completed` or `run.*` payload carries a sanitized `runtime` block (provider and model actually used), which the UI should show rather than assume. Proposed flag: `perTurnModel`, default `false`. The picker must show the model the runtime reports back, and must treat a locked session as "model fixed for this conversation".

## Proposed `HarnessCapabilities` additions

All default `false`, set by an adapter only when its code does the work and the `GET /v1/capabilities` probe agrees:

```dart
this.cancelTurn = false,        // 1: POST /v1/runs/{run_id}/stop
this.toolApproval = false,      // 2: approval.request + POST /v1/runs/{run_id}/approval
this.imageAttachments = false,  // 3: image_url parts on session chat
this.perTurnModel = false,      // 4: model/provider on session chat
```

Suggested wiring order: `cancelTurn` first (smallest, fully supported upstream), then `perTurnModel`, then `imageAttachments`, then `toolApproval` after the upstream proposal above.

## Out of scope

- No code is changed by this document.
- The proposal in section 2 needs an upstream issue or pull request; this repo does not fork Hermes.
- Privacy: none of these calls adds an outbound host. All go to the user's own Hermes endpoint.
