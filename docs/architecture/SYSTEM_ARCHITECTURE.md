# Pistisai System Architecture

Pistisai is a Flutter desktop/web application with optional Node.js backend services. It is a local-first companion and desktop capability layer for user-selected agent runtimes such as Hermes, OpenClaw, and compatible custom agent gateways.

Ollama, LM Studio, and similar local model servers are support model providers. They can power memory, embeddings, summarization, semantic search, OCR cleanup, speech helpers, and other app-owned background intelligence, but they are not primary app runtimes.

Core functionality is local-first. Cloud services add authentication, sync, presence, admin, per-user cloud connector containers, and optional hosted agent runtime compute. They should not be required for the single-device local path.

The setup wizard is the authority for agent runtime selection. Do not assume one universal default runtime. Hermes is the current first test path; OpenClaw remains a supported agent runtime and original integration.

## Desktop-as-Hub Topology

The **primary Pistisai desktop install** (normally the first app installed) is the main node: the **device/client hub** for all Pistisai clients. Web, mobile, and secondary desktop clients connect through that hub, not directly to the agent runtime.

```text
  Telegram / Slack / Discord / ...          (messaging platforms)
              │
              ▼
  ┌──────────────────────────┐
  │  Hermes gateway          │  messaging-platform hub: owns Telegram/Slack/etc. adapters
  │  (agent runtime)         │
  └────────────┬─────────────┘
               │ agent channel (local or Tailscale)
               ▼
  ┌──────────────────────────┐
  │  Primary Pistisai desktop   │  device/client hub: first installed app, main node
  │  (embedded router :1337, │  exposes the hub endpoint for discovery
  │   desktop control,       │
  │   vision, local brain)   │
  └──┬──────────┬─────────┬──┘
     │          │         │   Tailscale / private mesh
     ▼          ▼         ▼
   Web app   Mobile app  Secondary desktops     (Pistisai clients)
```

| Role | Owner | Scope |
| --- | --- | --- |
| Messaging-platform hub | Hermes gateway | Telegram, Slack, Discord, and other messaging adapters, owned directly by Hermes. They do **not** route through the Flutter app. |
| Device/client hub | Primary Pistisai desktop | Web app, mobile app, secondary desktops. Owns the agent-channel connection, desktop control, vision, and channel sync for Pistisai clients. |

- Discovery: the hub's embedded router (`lib/services/router_server.dart`) serves the hub endpoint (`AppConfig.hubPath`); mobile clients use it over Tailscale to locate the primary desktop hub.
- Transitional: any current code path where web, mobile, or a secondary desktop connects straight to Hermes (or another runtime) is transitional and slated for removal (issue #492). New client work should target the hub.
- Single-device local use is unchanged: the desktop is both hub and client.

## Technology Stack

| Layer | Current implementation |
| --- | --- |
| Flutter app | `pubspec.yaml`, Dart `>=3.5.0 <4.0.0`, package `pistisai` |
| Local database | Drift/SQLite in `lib/database/drift_local_brain.dart` |
| Embedded router | Shelf server in `lib/services/router_server.dart`, default port `1337` |
| API backend | Express 5 ESM in `services/api-backend/`, Node `>=26.0.0 <28.0.0` (`services/api-backend/package.json:67-69`), default port `8080` |
| Streaming proxy | Express 5 ESM in `services/streaming-proxy/`, Node `>=26.0.0 <28.0.0` (`services/streaming-proxy/package.json:51-53`), default port `3001` |
| Tailscale relay | ESM service in `services/tailscale-relay/`, default port `3002` |
| Auth | Cloudflare Access in `services/api-backend`. `backend/auth/` is a quarantined legacy Auth0 package and does not listen |

## Flutter Structure

| Path | Purpose |
| --- | --- |
| `lib/main.dart` | App entry point |
| `lib/bootstrap/` | Startup/bootstrap support |
| `lib/di/locator.dart` | GetIt service registration and two-phase DI |
| `lib/database/` | Drift database and platform connections |
| `lib/services/` | Service layer |
| `lib/services/providers/` | Support model and router provider adapters |
| `lib/services/avatar/` | Personality, evolution, memory, avatar state |
| `lib/services/voice/` | Avatar companion voice state, Hermes bridge status, TTS foundation |
| `lib/services/hermes_manager/` | Main-chat timeline record/sync trust helpers and Hermes gateway control |
| `lib/services/desktop_control/` | Clipboard and desktop window control |
| `lib/services/vision/` | Region capture, camera capture, OCR, vision orchestration |
| `lib/screens/` | App screens |
| `lib/widgets/` | Shared UI widgets |

## Dependency Injection

`lib/di/locator.dart` owns service registration.

1. `setupCoreServices()` registers pre-auth services: settings, session/auth support, local brain, router, provider discovery, platform detection, setup wizard, and tier services.
2. `setupAuthenticatedServices()` calls core setup first, then registers auth-dependent services: tunnel, streaming proxy, LLM provider manager, LangChain, agent lifecycle, admin, desktop control, vision, and popout services. OpenClaw CLI control is not registered.

Use `di.serviceLocator<T>()` or `serviceLocator.get<T>()` for registered services. Do not instantiate long-lived services directly unless the file already follows that pattern for a local helper.

## Core Services

### Chat

| Service | File |
| --- | --- |
| `StreamingChatService` | `lib/services/streaming_chat_service.dart` |
| `ConversationStorageService` | `lib/services/conversation_storage_service.dart` |
| `LocalConversationStorage` | `lib/services/local_conversation_storage.dart` |

### Agent Runtime And Session Management

| Service | File |
| --- | --- |
| `ConnectionManagerService` | `lib/services/connection_manager_service.dart` |
| `AgentStatusService` | `lib/services/agent_status_service.dart` |
| `AgentLifecycleService` | `lib/services/agent_lifecycle_service.dart` |

`ProviderDiscoveryService.scanForAgentRuntimes()` currently auto-scans **Hermes only** (`lib/services/provider_discovery_service.dart`). `AppConfig.gatewayUrl` still defaults to `127.0.0.1:18789`; nothing in the app posts screenshots there. That port is not an auto-discovered runtime and not a wizard choice. GUI control is meant to go through the Pistisai Hermes plugin's desktop tools and the app's token-protected bridge (the native Hermes computer-use tool is blocked); no OS backend exists yet, so it does nothing today. See [Desktop Control](DESKTOP_CONTROL.md). Support-provider scanning covers LM Studio on `localhost:1234` and Ollama on `localhost:11434` for memory/background features only.

### Avatar

| Service | File |
| --- | --- |
| `AvatarStateService` | `lib/services/avatar/avatar_state_service.dart` |
| `PersonalityEngine` | `lib/services/avatar/personality_engine.dart` |
| `EvolutionTracker` | `lib/services/avatar/evolution_tracker.dart` |
| `MemoryService` | `lib/services/avatar/memory_service.dart` |
| `MarkdownSyncService` | `lib/services/avatar/markdown_sync_service.dart` |

Voice is part of the avatar companion experience. The main app can show compact avatar/voice status, but the intended UX is a sidecar companion window attached to the secure agent channel.

### Voice Foundation

| Service | File |
| --- | --- |
| `VoiceConversationService` | `lib/services/voice/voice_conversation_service.dart` |
| `HermesVoiceBridgeService` | `lib/services/voice/hermes_voice_bridge_service.dart` |
| `CloudTtsService` | `lib/services/voice/cloud_tts_service.dart` |

### Desktop Control

| Service | File |
| --- | --- |
| `GuiAutomationService` | `lib/services/gui_automation_service.dart` — harness capability, consent, and audit. It does not capture the screen itself; `RegionCaptureService` (`lib/services/vision/region_capture_service.dart`) does have native region capture, which no feature calls yet. |
| `ClipboardService` | `lib/services/desktop_control/clipboard_service.dart` |
| `WindowManagerService` | `lib/services/desktop_control/window_manager_service.dart` |

### Vision

| Service | File |
| --- | --- |
| `VisionService` | `lib/services/vision/vision_service.dart` |
| `RegionCaptureService` | `lib/services/vision/region_capture_service.dart` |
| `CameraCaptureService` | `lib/services/vision/camera_capture_service.dart` |
| `OcrEngineService` | `lib/services/vision/ocr_engine_service.dart` |

## Embedded Router And Support Providers

The Flutter app embeds an OpenAI-compatible HTTP router for app-owned local services and support-provider integration. This router is not itself the primary agent runtime.

- Implementation: `lib/services/router_server.dart`
- Default port: `1337`
- Health: `GET /health`
- Models: `GET /v1/models`
- Chat: `POST /v1/chat/completions`
- Speech: `POST /v1/audio/speech`
- Voices: `GET /v1/audio/voices`
- Avatar state: `GET /avatar/state`
- Avatar traits: `POST /avatar/traits`
- Avatar evolution request: `POST /avatar/evolution/request`

### Security model of port 1337

What the code does today (`RouterServer.accessDecision` in `lib/services/router_server.dart`):

- **The socket listens on every network interface** (`InternetAddress.anyIPv4`), so that other devices on the network can discover the desktop hub.
- **Three paths are public**, answered to any caller without a credential: `GET /health`, `GET /v1/models` and the hub discovery document (`AppConfig.hubPath`, `/api/pistisai/hub`). They return the list of model ids the router can serve, the product name and the ports; no conversation data.
- **Every other path is private** (chat, speech, voices, avatar state and traits, and the rest). With no secret configured, which is the case in the app today, a private path answers **only a caller on the same machine** (Hermes, the app itself). Any other address gets `403`.
- **A token mode exists in the router** but nothing in the app enables it. When the router is built with an `authSecret`, every private path requires `Authorization: Bearer <secret>` from any address: no header is `403`, a wrong token is `401`. Until the app sets a secret, a private path cannot be used from another machine at all.

What this means:

- A device on the local network can see that a Pistisai router exists and which model ids it lists, and nothing more.
- Cloud model providers are registered only when a build supplies their key, so by default `/v1/models` lists models of the providers that are actually available.
- Not done, tracked in pistisAI/pistisai-app#645: binding to loopback only (which would also stop hub discovery from other devices), or an app setting that supplies the token so that other devices can use private paths with authentication.

Both access outcomes are covered by `test/services/router_server_test.dart`.

Current provider adapter files:

| Adapter | File |
| --- | --- |
| Base models/interface | `lib/services/providers/base_provider.dart` |
| Zhipu | `lib/services/providers/zhipu_adapter.dart` |
| Google | `lib/services/providers/google_adapter.dart` |
| Moonshot | `lib/services/providers/moonshot_adapter.dart` |
| Hermes | `lib/services/providers/hermes_adapter.dart` |

Provider configuration and discovery for local support model services are handled separately by `ProviderConfigurationManager`, `ProviderDiscoveryService`, and `LLMProviderManager`.

## Agent Runtime Contract

The main secure channel connects to an agent runtime. See [Agent Runtime Contract](AGENT_RUNTIME_CONTRACT.md).

Minimum runtime capabilities include health, session lifecycle, chat streaming, agent status, tool listing, desktop action requests, and vision context requests. Raw local model providers must not satisfy agent runtime setup unless they are wrapped by a compatible agent gateway.

## Data Storage

| Store | Use |
| --- | --- |
| Drift/SQLite | Local brain, conversations, avatar state, memories, rate-limit data |
| IndexedDB/web storage | Web-safe client storage paths |
| PostgreSQL | Optional backend persistence for authenticated cloud features |
| Markdown sync | Avatar/personality backup. Hermes receives the personality over HTTP. Startup does not create an OpenClaw skill folder |

## Secure Device Mesh

Tailscale is the preferred private transport for multi-device Pistisai.

```text
Client UI / web / phone
        |
Optional per-user Pistisai cloud connector
        |
User's Tailscale tailnet
        |
Pistisai desktop apps and user-selected agent runtimes
```

The intended cloud connector shape is one isolated container per user. The connector joins only that user's tailnet, coordinates secure channel sync and device presence, and must not bypass local desktop permissions.

Custom SSH/WebSocket tunnel infrastructure should be treated as legacy or fallback unless a task explicitly targets it.

After changing Drift schema or queries, run:

```bash
dart run build_runner build --delete-conflicting-outputs
```

## Backend Services

| Service | Directory | Notes |
| --- | --- | --- |
| API backend | `services/api-backend/` | Express 5, Cloudflare Access JWT, PostgreSQL, admin routes, tunnel/proxy APIs |
| Streaming proxy | `services/streaming-proxy/` | WebSocket/HTTP proxy container with TypeScript modules under `src/`; legacy/fallback for tunnel-heavy paths |
| Tailscale relay | `services/tailscale-relay/` | Relay service using Express 4 |
| Auth backend | `backend/auth/` | Quarantined. `handlers.js` fails closed and does not validate Auth0 tokens |
| SDK | `services/sdk/` | TypeScript SDK published from `dist/` |
| OpenClaw skills | `services/openclaw-skills/pistisai/` | Optional harness. Avatar personality skill. The Hermes path does not load it |

## Platform Boundaries

The app uses conditional imports for web/native splits. Do not import `dart:io` in shared code.

Examples in the repo use:

- `dart.library.io`
- `dart.library.html`
- `dart.library.js_interop`

Match nearby file patterns when adding platform-specific code.

## Related Documentation

- [Documentation Hub](../README.md)
- [Agent Runtime Contract](AGENT_RUNTIME_CONTRACT.md)
- [Secure Device Mesh](SECURE_DEVICE_MESH.md)
- [Avatar System](AVATAR_SYSTEM.md)
- [Desktop Control](DESKTOP_CONTROL.md)
- [Vision System](VISION_SYSTEM.md)
- [Tunnel System](../archive/historical-reports/architecture/TUNNEL_SYSTEM.md)
- [Service Lifecycle](service_lifecycle.md)
