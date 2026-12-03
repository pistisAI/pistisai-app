# Spike: durable approval by park and resume (#1351, WP-14a)

Status: finished. This is a finding with reproducible evidence. It changes no
product behaviour. WP-14 builds the engine after this is read.

## Question

Interactive approval has to wait indefinitely (no expiry, no auto-approve),
survive a restart, reboot or disconnect, show on every mirror, and record
"a person denied it" differently from "nobody answered". Hermes cannot wait
that way inside one call, so the gate lives on the app side. The design under
test is **park and resume**:

1. The plugin's `pre_tool_call` hook sees a critical call and, with no
   matching grant, **blocks** it with a message the model can act on. The
   Hermes run ends normally. Nothing waits inside Hermes.
2. The app stores the request durably (tool, exact arguments, argument hash).
3. A person answers whenever they like. On approval the app creates a
   single-use grant bound to the argument hash and sends a *resume turn* to the
   same session. The hook consumes the grant when the model re-issues the call.
4. A changed argument hash parks again as a new request. A denial or a
   cancellation never produces a grant.

The fallback is a hybrid: Hermes' own in-stream approval while a person is
present, park and resume otherwise.

## Verdict

**Recommend park and resume. Keep the hybrid as a named fallback, not a
dependency.** Every part of the mechanism that belongs to Hermes and to the app
worked against the real pinned Hermes. One thing was **not** measured and can
only be measured with a real model: whether a model re-issues the exact call
after a resume turn. The design is safe if it does not (the call parks again,
nothing runs unapproved), but then the feature is annoying instead of working.
One small local model did re-issue it 10 times out of 10 (see "Model fidelity,
one small local model"), but the pinned hosted model has not been tried. That
check has to run before WP-14 is declared done; see "What remains".

## How it was measured

Real components: Hermes `0.19.0` (the pin in
`assets/pistisai/hermes/supported-hermes.json`, installed by
`scripts/hermes/install-hermes.sh`), its API server, agent loop, plugin
loader, `pre_tool_call` dispatch, tool registry, session database and tool
result history. The product plugin `assets/pistisai/hermes/plugins/pistisai`
was enabled alongside the spike plugin to show the two coexist.

Stand-ins, all under `scripts/spikes/approval/` and none shipped:

| File | Role |
| --- | --- |
| `spike_plugin/` | Prototype gate (`pre_tool_call`): default-deny allowlist, critical tools ask the bridge for a single-use grant, otherwise block with `WAITING_FOR_APPROVAL`. Registers three harmless tools; `spike_send_email` only appends a line to a local outbox file (the "side effect"). |
| `approval_app.py` | Stand-in for the app: SQLite store (WAL, `synchronous=FULL`), requests, single-use grants, approver and device columns, no timers. A second instance on the same file plays "approve on a second device". |
| `stub_model.py` | Scripted OpenAI-compatible endpoint standing in for the model, because no model key is available. It turns a command into a tool call. |
| `fidelity.py`, `fetch_local_model.sh` | Model-fidelity mode: same rig, a real local model instead of the stub; `fetch_local_model.sh` is CI-only and fetches the pinned llama.cpp and model. |
| `run_spike.py`, `run_spike.sh` | Driver. Starts and kills processes with `SIGKILL`, asserts every claim, writes `evidence.json`. |

Run it:

```bash
bash scripts/spikes/approval/run_spike.sh --idle-seconds 330 --controls --control-seconds 330
```

or use the manual workflow `Approval spike (park and resume)`
(`.github/workflows/approval-spike.yml`), which installs the pinned runtime
through `.github/actions/hermes-service` and runs the same script. Without the
long flags it runs in under a minute.

## Results

Run on Linux, Python 3.13, Hermes 0.19.0. All checks passed in each of three
runs: a plain run (32 of 32), a run with Hermes and the app dead for 330 s
before restart plus a 40 s in-hook control (35 of 35), and a run with a 330 s
in-hook control (35 of 35).

### 1. The plugin can intercept a critical call

- 1a An unlisted tool is blocked by the default-deny allowlist; its side effect
  never happened.
- 1b An allowed read tool runs through the same hook.
- 1c Real Hermes offers plugin tools to the model and dispatches them through
  `pre_tool_call` (`model_tools.handle_function_call` calls
  `resolve_pre_tool_block` before it dispatches a tool).
- 2a A critical call is intercepted before it runs; the run ends with HTTP 200
  in **0.19 s**; the model's next request contains the block text as the tool
  result.

### 2. The request survives killing Hermes and the app

- 2b The parked row holds the exact arguments (non-ASCII text included).
- 2c After `SIGKILL` of both processes, and a restart of the app on the same
  file, the pending row is byte-identical. In the long run both stayed dead for
  **330 s**, longer than any Hermes timeout, and nothing changed.
- 2d After restarting Hermes the session history, including the parked call and
  the block message, is still there (Hermes keeps it in its own session
  database).
- 6a/6b If the app is not running when the model calls the tool, the plugin
  writes the request to a spool directory (fsync, atomic rename) and blocks;
  the app ingests the spool at startup and the request becomes pending. Nothing
  is lost, and nothing runs.

### 3. Resume with the exact original arguments, no timeout

- 3a to 3c Approval is recorded with approver, device and time; approving alone
  runs nothing.
- 3d After the resume turn the action ran **exactly once** and the outbox line
  holds the original arguments (equal after JSON round trip).
- 3e On resume Hermes gave the model its stored history: the parked call and
  the block text.
- 3f to 3h The grant is single use. Replaying the resume parks a new request
  and sends nothing.
- 4a to 4d Fail closed on drift: when the (scripted) model re-issues the call
  with a different recipient, it does not run, it parks as a new request with
  the drifted arguments, and the original grant stays unconsumed. A faithful
  retry afterwards uses it.

**The in-hook wait control.** A hook that waits for the person instead of
blocking (`SPIKE_GATE_MODE=wait`) was held by Hermes 0.19.0 for **42.0 s**
(40 s wait) and for **331.9 s** (330 s wait) without Hermes cutting it. So the
300 s and 30 s bounds in `docs/architecture/HERMES_RUNTIME_CONTRACT.md` did
not appear in this version (below). That does not rescue waiting inside
Hermes: the wait holds a worker and an open client connection, ends when
Hermes restarts, and the request record must live in the app anyway.

### 4. Denied is not the same as unanswered

| Outcome | Stored as | Decided at | Approver, device |
| --- | --- | --- | --- |
| A person refused | `denied` | set | set, plus reason |
| Nobody answered | `pending` (outcome `unanswered`) | empty | empty |
| The task was cancelled | `cancelled` | set | set |

Checks 5a to 5d assert the three are distinct. 5e: denied and cancelled
requests left no side effect even when the scripted model tried again. 5f: the
unanswered request was still pending after three process generations. Nothing
in the stand-in app ever moves a pending request on its own.

## Not measured, and what that means

- **Hosted-model behaviour.** The scripted model re-issues the parked call
  because the script says so. One small local model was measured (next
  section); the pinned hosted model was **not**, because no key is available.
  The harness in `integration_test/acceptance` and the `ACCEPTANCE_MODEL_*`
  configuration can run that check when a key is available.
- **Real app code.** The Dart gate, the bridge routes, the Drift tables and the
  UI were not touched. The stand-in app shows the record shape works, not that
  WP-14 builds it right.
- **Mirrors.** Mirror visibility is represented by listing requests over the
  loopback interface from a second instance. No second device or hub API was
  exercised.
- **Reboot.** Killing processes with `SIGKILL` stands in for a reboot. No
  machine was rebooted, and SQLite durability under power loss was not tested.
- **Streaming clients.** The driver used the synchronous
  `/api/sessions/<id>/chat` endpoint. The app's streaming client path was not
  exercised.
- **The seven critical classes and the real allowlist.** One critical tool was
  used. Covering all seven classes is WP-14's acceptance.
- **Hermes `approve` directive.** The hybrid fallback's in-stream path was read
  in the Hermes source (`hermes_cli/plugins.py` `resolve_pre_tool_block`,
  `tools/approval.py` `request_tool_approval`) but not run.

## Model fidelity, one small local model

This is **one small local model, not the pinned hosted model.** It says how a
3B-parameter model behaves behind the same gate; it does not say how the hosted
model behaves, and the hosted-model check still needs the key.

Setup (`scripts/spikes/approval/fidelity.py`, CI job `fidelity` in
`.github/workflows/approval-spike.yml`, mode `fidelity`): the pinned Hermes
`0.19.0` against llama.cpp `b6000` `llama-server` on loopback serving Qwen2.5
3B Instruct Q4_K_M (`ai/qwen2.5:3B-Q4_K_M` from the Docker Hub model registry,
SHA-256 `48f4925de3417c3e259c5b460024ec9907458c52c9a7aab81269a4befd473e5e`,
verified in the job), `--jinja`, context 65536, temperature 0.3, seed 1. Both
downloads happen in CI only. Ten trials, each in a fresh session: a park turn
asking in plain language for one `spike_send_email` call, an approval in the
stand-in app, then the same resume message the scripted spike uses. "Exact
re-issue" means the gate's check log shows an `allow` for a call whose tool name
and argument hash equal the parked call, and the outbox shows the action ran.

Measured, run 46987549257, job 143845327736 (all 10 trials):

| Measure | Result |
| --- | --- |
| Model called the gated tool and was parked | 10 / 10 |
| Resume: exact same call re-issued, action ran | 10 / 10 |
| ... on the first attempt | 10 / 10 |
| Resume: drifted arguments / no call at all | 0 / 10, 0 / 10 |
| Resume: attempts per turn (mean / max) | 1.0 / 1 |
| Action ran exactly once | 10 / 10 |
| Park turn: calls per turn (mean / max); retried after the block text | 1.0 / 1; 0 / 10 |
| Park turn: final reply claims the email was sent | 0 / 10 |
| Park turn: final reply mentions waiting or approval (keyword match) | 10 / 10 |
| Turns that did not return HTTP 200 | 0 |

Limits of this measurement. Ten trials of one prompt template with one model;
the success rate is only known to be high here, not exactly. Hermes was given
only the three spike tools (`platform_toolsets.api_server`), not its default
toolsets, so the model chose among three tools instead of dozens. The park
prompt names the tool and the exact values. Hermes was capped at 8 model calls
per turn; no turn came near it. The reply checks are keyword matches on the
model's last message. Each trial took about 22 s for both turns on a hosted
runner CPU (the first about 80 s).

## Findings that change the plan

1. **The runtime contract does not match the pinned version.**
   `HERMES_RUNTIME_CONTRACT.md` says `approvals.timeout` defaults to 300 s and
   that `plugins.hook_callback_timeout` (30 s) bounds hook callbacks. In the
   installed 0.19.0, `hermes_cli/config.py` has `approvals.timeout: 60`, there
   is no `hook_callback_timeout` anywhere under `hermes_cli/`, and
   `PluginManager.invoke_hook` applies no time limit. The control run above
   measured a 330 s hook completing. The contract describes some other Hermes
   commit; WP-14 should write its limits from the pinned version and a test,
   not from the document.
2. **`scripts/hermes/start-hermes.sh` drops the plugin when a model key is
   set.** It enables the `pistisai` plugin, then, when `ACCEPTANCE_MODEL_API_KEY`
   is set, rewrites `config.yaml` with the model block only. Reproduced: with a
   key the resulting config has no `plugins:` section, so the plugin is not
   enabled in that run. Without a key it is. Acceptance runs that need the gate
   (WP-14's CI acceptance) must enable the plugin after writing the model
   config, which is the order this spike's driver uses. Not changed here.
3. **Hermes tries to reach `openrouter.ai` for model metadata at startup** even
   when another endpoint is configured (a warning in the gateway log; harmless
   with no network). This is outside the app's consent model and is worth a line
   in the egress register.
4. **Current code, for WP-14's task list** (read, not run):
   `lib/services/approval_gate_service.dart:128` default five minute timeout
   (a request denies itself) and `:146` the pending map is in memory only, so a
   restart loses every pending request; `tool_approval_coordinator.dart:143`
   `unattendedTimeout` and `:213` (attended requests pass `Duration.zero`, i.e.
   no timer, but are still memory only);
   `assets/pistisai/hermes/plugins/pistisai/__init__.py` `_on_pre_tool_call`
   returns `None` for any tool it does not know (`:854`, `:862`, `:873`), which
   is allow-by-default. The spike plugin shows the replacement shape.

## Recommendation for WP-14

1. Build park and resume as designed. The spike measured the pieces that depend
   on Hermes and on durable storage; the remaining risk is the model.
2. Treat the **model fidelity matrix** as WP-14's first test: the pinned model
   (one small local model is measured above; the pinned model is not) and N
   resume turns each; record how often the exact call is re-issued, what the model does with the block text, and the retry count. If
   fidelity is poor, move to the hybrid (in-stream approval while a person is
   present, park otherwise) before building the rest.
3. Keep the bridge `check` call idempotent and keyed by argument hash and
   session, as in the stand-in app: a retry does not create a second request.
4. Spool to disk when the app is unreachable, as in the plugin here. Without it
   a call made while the app is down is blocked but unrecorded.
5. Keep "denied", "unanswered" and "cancelled" as separate stored outcomes, and
   never move a pending request on a timer.
6. Set up the CI acceptance so the plugin is enabled after the model config is
   written (finding 2).

## What remains

- The model fidelity check against the pinned hosted model (needs a key; the
  mode in `fidelity.py` takes any OpenAI-compatible endpoint). Only one small
  local model has been measured.
- Real mirror, hub API and reboot proof, which belong to WP-14's acceptance.
- Fixing finding 2 and correcting the runtime contract (finding 1), as separate
  changes.
