# Agent Runtime Contract

Pistisai is agent-first. The main application channel connects to an agent runtime, not directly to a raw local model provider.

## Terms

| Term | Meaning |
| --- | --- |
| Agent runtime | Hermes, OpenClaw, or a compatible gateway that manages agents, sessions, tools, and runtime state. |
| Agent session | A live assistant, task, or persona running inside an agent runtime. |
| Device node | An installed Pistisai desktop app exposing local capabilities under local permission rules. |
| Capability broker | The app-side broker that approves, executes, and audits desktop, vision, clipboard, file, and command actions. |
| Local model provider | Ollama, LM Studio, llama.cpp, or similar model endpoints used for app support features such as embeddings or summarization. |
| Cloud connector | Optional isolated per-user container joined to the user's Tailscale tailnet for sync and reachability. |
| Hosted agent runtime | Optional hosted agent runtime compute, isolated per user. |

## Non-Negotiable Rules

- The main secure channel connects to an agent runtime **from the primary Pistisai desktop hub**. Web, mobile, and secondary desktop clients reach the runtime through that hub (discovered via the hub endpoint), not directly. Direct client-to-Hermes paths are transitional and to be removed (issue #492).
- The hub is for Pistisai clients only. Hermes keeps owning its messaging-platform adapters (Telegram, Slack, etc.) directly; they do not route through Pistisai.
- Hermes is the primary harness. As built today, `BackendType` is only `hermes` (`lib/services/connection_manager_service.dart`, `lib/services/settings_preference_service.dart`). Runtime discovery scans Hermes only. The setup wizard offers Hermes only.
- OpenClaw remains an optional harness: the skill package at `services/openclaw-skills/pistisai/` and `scripts/install-openclaw-skill.sh`. The app has no OpenClaw backend type and no gateway control screen.
- Ollama and LM Studio are not primary app runtimes unless wrapped by an agent runtime.
- Local model providers can support app-owned features: memory embeddings, summarization, semantic search, classification, OCR cleanup, STT/TTS helpers, or other background intelligence.
- The cloud connector is not a hosted agent runtime and must not execute desktop actions.
- Desktop control is always device-scoped, permissioned, visible, and auditable.

## Channels

### Agent Channel

The agent channel is the main user-facing surface.

Responsibilities:

- chat and streaming
- agent session lifecycle
- runtime health and capability state
- tool requests
- desktop action requests
- vision context requests
- voice/avatar state handoff
- multi-device channel sync

Valid primary targets (configured on the primary desktop hub; other Pistisai clients inherit the hub's target):

Today the hub connects to Hermes only. The OpenClaw lines below are the contract's intended optional-harness shape. They are not wizard choices, and no OpenClaw backend type exists in the app.

- Hermes on this device
- Hermes on another private or Tailscale device
- OpenClaw on this device (optional harness; not selectable today)
- OpenClaw on another private or Tailscale device (optional harness; not selectable today)
- compatible custom agent gateway
- optional hosted agent runtime

### Support Model Channel

The support model channel is internal app infrastructure.

Valid targets:

- Ollama
- LM Studio
- llama.cpp-compatible local servers
- custom local/OpenAI-compatible model endpoint

Valid uses:

- memory embeddings
- memory summarization
- conversation compaction
- semantic search
- local classification
- OCR cleanup
- optional STT/TTS helpers
- other app-owned background intelligence

Invalid use:

- presenting the raw model provider as the main agent endpoint
- granting desktop control to a raw model provider
- treating model availability as agent runtime readiness

## Minimum Agent Runtime Capabilities (Target Contract — Not Fully As-Built)

The table below is the **target** agent-runtime contract, not a list of wired methods. A search across `lib/` and `services/` finds no `CapabilityBroker` class and none of `sessions.list`, `sessions.create`, `sessions.resume`, `sessions.end`, `chat.stream`, `tools.list`, `desktop.requestAction` or `vision.requestContext` as dispatched RPC names. The runtime lifecycle methods present today are `agent.list`, `agent.start`, `agent.stop` and `agent.status` (`lib/services/agent_lifecycle_service.dart:222,276,348,422`). Read the "Required" column as a design requirement, not as-built behaviour.

| Capability | Required | Purpose |
| --- | --- | --- |
| `health` | Yes | Check runtime availability and compatibility. |
| `sessions.list` | Yes | Show existing agent sessions. |
| `sessions.create` | Yes | Start a new agent session. |
| `sessions.resume` | Yes | Resume an existing agent session. |
| `sessions.end` | Yes | End or archive an agent session. |
| `chat.stream` | Yes | Main secure channel streaming. |
| `agent.status` | Yes | Reflect idle, thinking, working, speaking, error, and offline states. |
| `tools.list` | Yes | Show tools the runtime may request. |
| `desktop.requestAction` | Yes for desktop control | Request local app action through the capability broker. |
| `vision.requestContext` | Yes for vision | Request screen, region, OCR, or camera context through the capability broker. |
| `memory.query` | Optional | Query app-owned LocalBrain memory. |
| `memory.update` | Optional | Propose memory writes through app policy. |
| `voice.state` | Optional initially | Share listening/speaking/engaged state with the companion. |
| `voice.input` | Optional initially | Accept transcript or audio handoff. |
| `voice.output` | Optional initially | Return speech-ready responses or TTS metadata. |
| `models.list` | Optional | Report models available inside the runtime; not a primary app target. |

## Capability Broker Flow

```text
Agent runtime request
        |
Pistisai capability broker
        |
Device permission check
        |
User approval when required
        |
Local device execution
        |
Audit log and result back to runtime
```

The runtime can ask. The local app decides. The connector can route or sync. It cannot approve or execute device actions.

**As-built status:** This flow is the target design. No `CapabilityBroker` class exists in `lib/` or `services/`; desktop permissions are enforced inside the individual device services rather than through a single broker.

## Setup Wizard Requirements

The wizard must ask for the agent runtime first.

Today the wizard offers Hermes only. The list below is the intended contract, not the current wizard.

Agent runtime setup choices:

1. Hermes on this device.
2. Hermes on another private or Tailscale device.
3. OpenClaw on this device.
4. OpenClaw on another private or Tailscale device.
5. Compatible custom agent gateway.
6. Optional Pistisai-hosted agent runtime.
7. No agent runtime yet; guide the user to install or configure Hermes/OpenClaw/a compatible agent gateway.

Optional support model setup choices:

1. None.
2. Ollama.
3. LM Studio.
4. Custom local model endpoint.

The wizard must not list Ollama or LM Studio as primary agent runtime options.

## Code Migration Targets

| Old shape | Target shape |
| --- | --- |
| Provider discovery mixes agent runtimes and local model providers | Split into `AgentRuntimeDiscoveryService` and `LocalModelProviderDiscoveryService`. |
| `ConnectionManagerService` chooses LLM/provider paths | Agent-runtime-oriented connection and session manager. |
| Ollama/LM Studio appear as main runtime choices | Support-model provider settings only. |
| Tunnel/streaming proxy is primary remote path | Tailscale mesh and per-user cloud connector. |
| User container means streaming proxy | User container means cloud connector or hosted agent runtime depending on product tier. |
| Agent runtime can imply desktop control | Agent runtime requests go through the device capability broker. |

## Verification Gates

- Hermes local agent runtime connects as the first test path.
- Hermes over Tailscale connects through the agent channel.
- OpenClaw remains an optional harness. The app does not connect to it as a backend type today.
- Raw Ollama/LM Studio endpoints never satisfy agent runtime setup.
- Ollama/LM Studio can be configured as support model providers.
- Desktop actions require local device permission and audit.
- Cloud connector cannot perform desktop actions by itself.
