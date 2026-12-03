# Pistisai — ΠΙΣΤΙΣΑΙ

**A local-first companion and desktop capability layer for your AI agent. Private, secure, yours.**

![Pistisai desktop hub](docs/assets/screenshots/desktop-main-hub.png)

*Screenshots show an in-development desktop build (`v1.6.0+641`). The interface is changing while the core features are being hardened.*

> **Status: in development, pre-launch.** No customers to date. This is working software with known rough edges — not a finished product. See [Known rough edges](#known-rough-edges) and the [launch notes](docs/LAUNCH.md) before relying on it for production work.

---

## What this is for

Your AI runs on your hardware. Pistisai gives it a desktop home: a chat hub, permissioned access to your machine, screen awareness, a private channel across your devices, and a setup flow that keeps cloud services off by default.

Desktop and mobile chat history stays on your device unless you sign in and enable cloud sync — which is off by default. The hosted web app keeps chat history on our server while you are signed in; see the [privacy policy](docs/governance/legal/PRIVACY.md).

> *Πίστις (Pistis) — the ancient spirit of trust, honesty, and good faith. After fleeing Pandora's box, she returned to Olympus. Pistisai builds a Stoa worthy of her return.* Read the [manifesto](docs/governance/manifesto.md) for the Four Pillars behind the design.

---

## What it can do

| Layer | What it gives you | State |
|-------|-------------------|-------|
| **Agent channel** | Direct line to your Hermes agent, with session and tool visibility | Core |
| **Desktop control** | Permissioned access to apps, windows, keyboard and files — one action at a time | In development (backends not implemented yet) |
| **Vision** | Screen awareness and OCR with explicit consent per action | Core |
| **Voice** | Natural conversation alongside text | In development |
| **Avatar** | Sidecar presence with personality and memory | Experimental — parked until core features work 100% |
| **Device mesh** | Tailscale-first private network across your machines | Core |
| **Runtime manager** | Manage agents, skills, sessions, tools and diagnostics | Core |

Capabilities grow by adding documentation nodes, not by making this page bigger. Start from the [documentation map](#documentation-map).

---

## Quick start

1. **Install the desktop app first.** Your first desktop install is the **hub**; web, mobile, and other desktops connect through it. See [Your devices, one hub](#your-devices-one-hub).
2. **Connect an agent runtime.** Hermes is the primary harness and the only one the setup wizard connects to. OpenClaw remains optional via `services/openclaw-skills/`; the app does not discover or control its gateway.
3. **Decide on cloud services.** The setup wizard leaves cloud services **off by default** — no cloud models, no cloud storage, no crash reports, no device registration, no billing calls.

| Platform | Status |
|----------|--------|
| 🐧 Linux | AppImage + auto-update daemon — rolling out |
| 🪟 Windows | Installer (InnoSetup) + CI |
| 🍎 macOS | Installer + CI |
| 📱 Android | APK builds from CI — see [Releases](https://github.com/pistisAI/pistisai-app/releases/latest) |
| 🌐 Web | [pistisai.app](https://pistisai.app) — for a quick look; real multi-device use goes through your desktop hub |

Full steps: [Setup Guide](docs/user-guide/SETUP_GUIDE.md). If something looks wrong: [Troubleshooting](docs/user-guide/TROUBLESHOOTING.md).

---

## How it fits together

```text
  Your desktop app  ← install first: this is the hub
        │
        │  local or Tailscale
        ▼
  Web · Mobile · Other desktops   ← connect through the hub
        │
        ▼
  Hermes agent runtime
        │
        ├── local providers (Ollama, LM Studio, local model runtimes)
        └── permitted tools (desktop control, vision, voice)
```

The agent talks to messaging apps (Telegram, Slack, Discord) directly. The desktop hub is for **your devices**, not for messaging. Hosted web and API are optional; GitHub Actions publishes the images and [Dokploy](docs/deployment/DOKPLOY.md) pulls them. Coolify was removed; Kubernetes is not the hosted path.

---

## Documentation map

| Node | What you will find |
|------|--------------------|
| [Start](docs/user-guide/SETUP_GUIDE.md) | Installation and first-run wizard |
| [Use](docs/user-guide/USER_GUIDE.md) | Features and everyday usage |
| [Architecture](docs/architecture/SYSTEM_ARCHITECTURE.md) | System shape and runtime contracts |
| [Privacy / local-first](docs/governance/legal/PRIVACY.md) | What stays local, what can leave, and why |
| [Connectors](docs/DOCUMENTATION_INDEX.md) | Where connector and integration docs live |
| [IT / backups](docs/operations/backend/BACKUP_RECOVERY_QUICK_REFERENCE.md) | Backup and recovery quick reference |
| [Deploy](docs/deployment/DEPLOYMENT_OVERVIEW.md) | Self-hosting and deployment paths |
| [Integrations](docs/user-guide/FEATURES_GUIDE.md) | Feature-level integration guide |
| [Legal scope](docs/governance/legal/TERMS.md) | Terms and boundaries |
| [Contributing](CONTRIBUTING.md) | How to work on the project |

Every documentation node should link back to this map.

---

## Security and privacy

Cloud services are off by default. Desktop control and vision ask for permission per action. The device mesh is Tailscale-first. Outbound cloud flows are documented in [Cloud provider data flow](docs/governance/legal/CLOUD_PROVIDER_DATA_FLOW.md), and can be removed.

![Cloud services off by default](docs/assets/screenshots/desktop-cloud-services-off.png)

![Setup review](docs/assets/screenshots/desktop-setup-review.png)

Report a vulnerability privately through [GitHub security advisories](https://github.com/pistisAI/pistisai-app/security/advisories). See [SECURITY.md](SECURITY.md) for the reporting policy.

---

## Known rough edges

These are tracked openly. Do not treat them as working features yet:

- [Local model capability must not treat system RAM as VRAM](https://github.com/pistisAI/pistisai-app/issues/1220)
- [Welcome wizard does not adapt to short viewports](https://github.com/pistisAI/pistisai-app/issues/1225)
- [Wizard still promotes the experimental avatar](https://github.com/pistisAI/pistisai-app/issues/1227)
- [Wizard step count differs between builds](https://github.com/pistisAI/pistisai-app/issues/1228)

They are gated by the [desktop wizard bug sweep](https://github.com/pistisAI/pistisai-app/issues/1229) before a new release.

---

## Contributing

Issues are the source of truth. Work flows from a Basecamp todo to a self-assigned GitHub issue to a linked PR; the status protocol is documented in [issue #1231](https://github.com/pistisAI/pistisai-app/issues/1231). Start with [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Business Source License 1.1 — see [LICENSE](LICENSE).
