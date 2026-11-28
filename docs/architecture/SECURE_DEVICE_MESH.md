# Secure Device Mesh

Pistisai uses a Tailscale-first secure device mesh to connect the user's devices, selected agent runtime, and optional cloud connector.

## Goal

Give Hermes, OpenClaw, and other compatible agent runtimes secure, permissioned hands and eyes on the user's authorized desktops without exposing desktop-control APIs to the public internet.

**Current status:** The pieces named below exist in code — `TailscaleIntegrationService` (`lib/services/tailscale_integration_service.dart`) and `CloudConnectorService` (`lib/services/cloud_connector_service.dart`, described in its own source as "best-effort platform/device descriptors for cloud registration"). The topology in this document is the **intended** target; it is not a claim that a fully isolated, per-user connector container is already running.

## Core Model

The agent runtime location is chosen by setup. It can be:

- on this device
- on another private device
- on a Tailscale device
- behind a manual/private URL
- in an optional hosted agent runtime

Ollama, LM Studio, and similar local model providers are not agent runtime nodes. They can live on the same tailnet, but they support app-owned local intelligence features rather than the main secure agent channel.

Pistisai can be installed on multiple user devices. The secure agent channel can sync across those devices, while desktop control and vision remain targeted to a specific device.

## Preferred Transport

Tailscale is the preferred private network transport.

```text
Client UI / web / phone
        |
Optional per-user Pistisai cloud connector
        |
User's Tailscale tailnet
        |
Pistisai desktop apps and user-selected agent runtimes
```

## Per-User Cloud Connector

The intended cloud connector shape is one isolated container per user.

Responsibilities:

- join only that user's tailnet
- coordinate secure channel sync
- track device presence and runtime availability
- support web/mobile access to the secure channel
- relay requests to device APIs only when permitted by local app policy
- store only that user's session/sync metadata

Constraints:

- no shared multi-user connector with broad network reach
- no desktop action without target-device selection and local permission checks
- no broad tailnet scanning beyond the Pistisai device/runtime discovery scope
- no cloud connector bypass around local desktop-control prompts

## Tailscale relay device-ownership check

`services/tailscale-relay` forwards a WebSocket message to a device only after two checks: the JWT is valid, and the requested `targetIp` belongs to a device registered to the token's user.

- The relay calls api-backend at `POST /internal/relay/device-owner` (outside `/api`, so the edge proxy does not forward it). The call carries the shared secret `RELAY_INTERNAL_SECRET` in `X-Relay-Internal-Secret`; api-backend refuses the route when the secret is unset or wrong.
- api-backend answers `allowed: true` only for an active `tailscale_device` row in `cloud_devices` whose `capabilities.tailscale_ip` equals the address and whose owner is the token subject. Registration (`POST /api/cloud/devices`) accepts `tailscale_ip` only inside `100.64.0.0/10`, and an active address can be registered to one device only (migration 030).
- The relay fails closed. If `RELAY_INTERNAL_SECRET` is unset it still starts (it logs one error and `/health` reports `not_configured`) but closes every connection with 1008. Otherwise: any lookup error, timeout (3 s), non-200 answer or `allowed: false` closes the socket with code 1008 and the generic reason `Target not permitted`. Only positive answers are cached, for 30 seconds. The relay does not log user ids or addresses.

The desktop app declares its own address when it registers (only while the Cloud services switch is on): it reads `tailscale ip -4` (3 s timeout), falling back to a local interface in `100.64.0.0/10`, and sends the result as `capabilities.tailscale_ip`. A device with an address registers as `tailscale_device` (unless the caller chose another location). When no valid address is found, or the lookup fails, the field is omitted. The heartbeat repeats the lookup and registers again when the address differs from the one last sent. Web builds never send an address.

Limits today: the address is declared by the registering client and is not verified against the Tailscale control plane.

## Device Nodes

Each desktop app install can become a device node.

Responsibilities:

- expose a local Pistisai device API only on approved interfaces
- report presence and capability state
- enforce local permissions for desktop control, vision, files, clipboard, and commands
- execute only device-scoped actions
- keep audit history for sensitive operations

## Agent Runtime Nodes

The selected agent runtime can be local or remote inside the user's private network.

Examples:

- Hermes on the same workstation
- Hermes on another workstation/server
- OpenClaw Gateway on a lab machine
- compatible custom agent gateway
- Pistisai-hosted agent runtime as hosted compute

The app should present runtime location as setup state, not product destiny.

## Support Model Provider Nodes

Optional support model providers can also live on the device mesh.

Examples:

- Ollama on a local model box
- LM Studio on a workstation
- custom OpenAI-compatible model endpoint

These nodes can support memory, embeddings, summarization, classification, OCR cleanup, and speech helpers. They do not receive desktop-control authority and do not satisfy primary agent runtime setup.

## Sync Rules

Global/syncable:

- secure channel history
- selected active agent runtime metadata
- device presence
- avatar memory and companion state where user-approved
- non-sensitive preferences

Device-scoped:

- screen capture
- camera capture
- clipboard
- shell commands
- file operations
- window/app control
- local secrets

## Security Rules

- Use Tailscale ACLs/tags to narrow cloud connector access.
- Treat the cloud connector as a service device, not a user desktop.
- Use local app permissions as the final authorization layer for desktop actions.
- Keep cloud-hosted agent runtime separate from cloud connector where practical.
- Prefer explicit device targeting for every action that changes local state.
- Make active vision/desktop-control state visible to the user.

## Relationship To Legacy Tunnels

The custom SSH/WebSocket tunnel system should be treated as legacy or fallback infrastructure unless a specific task requires it. New multi-device and cloud connector design should prefer Tailscale.

Reasons:

- lower custom networking complexity
- mature NAT traversal and WireGuard transport
- tailnet identity and ACLs
- simpler per-user isolation model
- less proxy/container coordination code

## Related Docs

- [System Architecture](SYSTEM_ARCHITECTURE.md)
- [Agent Runtime Contract](AGENT_RUNTIME_CONTRACT.md)
- [Tunnel System](../archive/historical-reports/architecture/TUNNEL_SYSTEM.md)
- [Desktop Control](DESKTOP_CONTROL.md)
- [Vision System](VISION_SYSTEM.md)
- [Avatar System](AVATAR_SYSTEM.md)
- Product Specification: SPEC.md was deleted (see decision D-005).
