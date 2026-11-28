# Pistisai — ΠΙΣΤΙΣΑΙ

**A local-first companion and desktop capability layer for your AI agent. Private, secure, yours.**

> *Πίστις (Pistis) — the ancient spirit of trust, honesty, and good faith. After fleeing Pandora's box, she returned to Olympus. Pistisai builds a Stoa worthy of her return.*

Your AI runs on your hardware. The app gives it voice, vision, desktop control, and a secure channel across all your devices — no data leaves your network unless you decide otherwise. (Desktop and mobile chat history stays on your device unless you sign in and turn on cloud sync, which is off by default. The hosted web app keeps your chat history on our server while you are signed in; see the [privacy policy](docs/governance/legal/PRIVACY.md).)

---

## Try It Now

🖥️ **Start with the desktop app.** Your first Pistisai desktop install is the **hub** — your web, mobile, and other desktop devices connect through it. See [Your devices, one hub](#your-devices-one-hub).

🌐 **[pistisai.app](https://pistisai.app)** — Web app, works in any browser. Handy for a quick look; for real multi-device use it connects through your desktop hub, not straight to your agent.

🐧 **Linux** — `curl -fsSL https://pistisai.app/install.sh | bash` (AppImage + auto-update daemon; rolling out).

📱 **Android** — APK builds from CI. Grab the latest from [Releases](https://github.com/pistisAI/pistisai-app/releases/latest).

**You need an agent runtime.** Hermes is the primary harness. The setup wizard connects to Hermes only. OpenClaw stays an optional harness (the skill package under `services/openclaw-skills/`); the app does not discover it or control its gateway. Your desktop hub connects to Hermes; your other Pistisai devices connect to the hub.

> ℹ️ **Status: pre-launch.** No customers to date. The launch material is preparation, not a live public launch. Quick-start, supported runtimes, and self-hosting steps → [docs/LAUNCH.md](docs/LAUNCH.md).
>
> 🏛️ **Why we exist** → [docs/governance/manifesto.md](docs/governance/manifesto.md) — the meaning of Πίστις and the Four Pillars behind the product.

---

## What Sets It Apart

| Layer | What it gives you |
|-------|-------------------|
| **Secure Channel** | Direct line to your agent, synced across devices |
| **Voice + Avatar** | Sidecar companion with personality, memory, natural conversation |
| **Desktop Control** | Permissioned access to apps, windows, keyboard, files |
| **Vision** | Screen awareness, OCR, camera — explicit per-action consent |
| **Device Mesh** | Tailscale-first private network across all your machines |
| **Runtime Manager** | Manage agents, skills, sessions, tools, diagnostics |

---

## Architecture

```
┌────────────────────────────────────────────────────────┐
│                  Pistisai App                     │
│  ┌──────────┐  ┌──────────┐  ┌────────────────────┐    │
│  │  Agent   │  │  Avatar  │  │  Desktop Control   │    │
│  │  Channel │  │  Voice   │  │  Vision            │    │
│  └────┬─────┘  └────┬─────┘  └───────┬────────────┘    │
│       └──────────────┼────────────────┘                  │
│                      ▼                                   │
│           ┌──────────────────────┐                       │
│           │   Agent Adapter     │                        │
│           │       Hermes        │                        │
│           └──────────┬──────────┘                        │
└──────────────────────┼───────────────────────────────────┘
                       │
              ┌────────┴────────┐
              │                 │
         ┌────▼────┐     ┌─────▼──────┐
         │  Local  │     │  Model     │
         │  Agent  │     │  Providers │
         │  Runtime│     │  (Ollama,  │
         │         │     │  LM Studio)│
         └─────────┘     └────────────┘
```

### Your devices, one hub

```text
  Your desktop app                ← install this first — it's the hub
        │
        │  (local or Tailscale)
        ▼
  Web app · Mobile app · Other desktops     ← connect through the hub
```

- Install the **desktop app** on the machine that stays on — it connects to your agent and becomes the **hub** for everything else.
- Your **web, mobile, and other desktop devices** connect *through* that hub, not straight to your agent. Your data stays in your network.
- Your agent still talks to messaging apps (Telegram, Slack, Discord) directly — the desktop hub is for your *devices*, not for messaging.
- Hosted web and API are optional. GitHub Actions publishes the images, and [Dokploy](docs/deployment/DOKPLOY.md) pulls them. Coolify was removed. Kubernetes is not the hosted path.

---

## Platforms

| Platform | Status |
|----------|--------|
| 🐧 Linux | ✅ AppImage + auto-update daemon |
| 🌐 Web | [pistisai.app](https://pistisai.app) |
| 📱 Android | ✅ APK builds from CI |
| 🪟 Windows | ✅ Installer (InnoSetup) + CI |
| 🍎 macOS | ✅ Installer + CI |

---

## Documentation

📖 [docs.pistisai.app](https://docs.pistisai.app)

| Guide | What's in it |
|-------|-------------|
| [User Guide](docs/user-guide/USER_GUIDE.md) | Features and usage |
| [Setup Guide](docs/user-guide/SETUP_GUIDE.md) | Step-by-step installation |
| [Troubleshooting](docs/user-guide/TROUBLESHOOTING.md) | Common issues |
| [Security Guide](SECURITY.md) | Reporting policy + security posture |

---

## License

Business Source License 1.1 — see [LICENSE](LICENSE).

Developers: see [CONTRIBUTING.md](CONTRIBUTING.md).
