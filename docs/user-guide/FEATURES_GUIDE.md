# Pistisai Features Guide

Product description: [README](../../README.md).

Pistisai is a local-first companion shell and desktop capability layer for a user-selected agent runtime. The setup wizard connects to Hermes. OpenClaw is not a supported runtime; a legacy skill package remains in the repository but is not a wizard choice. The app gives Hermes a secure connection channel to your desktop, combined with structured permissions for GUI automation, voice conversation, vision capabilities, and multi-device Tailscale mesh coordination.

---

## 🎯 Product Scope

The current scope is a universal baseline that works for any business. It is not built around one sector. The table shows what the code does today and what is still planned work.

| Capability | Status today |
|------------|--------------|
| Local-first chat with business context | **Available:** chat with the selected agent runtime, with conversations stored on the device (section 1). **Planned:** a business profile that gives the agent standing context about your business. |
| Business knowledge over your own documents | **Available on desktop** (hidden on web): Settings > Knowledge indexes a folder of `.txt`, `.md`, `.markdown` and text-layer `.pdf` files on the device, with optional embeddings from a loopback embedding server. When "use documents in chat" is on, matching passages go to the agent with `[n]` markers and the chat shows the cited sources. Scanned PDFs without a text layer are not indexed. |
| Email triage (a person sends) | **Partly available:** a connected mail account (IMAP or Google Workspace connector) is read-only; triage classifies messages, and a person can write an in-app draft reply when drafts are turned on for the account. Nothing is sent and nothing is written to the mailbox. **Planned:** sending. (The Admin Center email settings only configure outgoing mail for a self-hosted server.) |
| Bookkeeping basics (a person approves) | **Partly available:** Settings > Bookkeeping imports receipts and scanned invoices (images through local OCR, PDFs) and bank CSV files, parses vendor, date, total, GST and QST as guesses, and a person reviews, edits and confirms each draft before the confirmed ones are exported as CSV. Nothing leaves the device. **Planned:** a ledger and invoice issuing. (The Admin Center financial reports cover the service's own subscriptions, not your bookkeeping.) |
| Document intake and retrieval | **Available on desktop:** local folder indexing and cited retrieval (see business knowledge above), plus on-demand screen capture and OCR (section 4). |
| Tasks and follow-ups | **Partly available:** scheduled agent jobs (section 5). **Planned:** a task and follow-up list. |
| Digests | **Planned.** |
| Approval, audit, export and delete | **Partly available:** a person approves sensitive actions taken in the app (exporting settings or audit logs, revoking a device); an audit log records agent tool use reported by the runtime, approval decisions and data deletion; local data export and verified deletion ([LOCAL_DATA_EXPORT_DELETION.md](LOCAL_DATA_EXPORT_DELETION.md)); on desktop, an encrypted local backup and restore in Settings. **Planned:** approval of actions that the agent itself starts. |
| Local model routing with explicit cloud consent | **Partly available:** the embedded router on port `1337` passes chat to the local Hermes gateway. Cloud model providers (Zhipu, Gemini, Moonshot) are off by default; they need your consent in Settings and an API key set when the app is built. Local model servers (Ollama, LM Studio) are detected during setup. **Planned:** routing requests to a local model first. |
| Onboarding and admin | **Available:** the setup wizard and the Admin Center (section 9). |

The app does not send email, issue invoices or make payments on your behalf today. When those actions are added, a person will approve each one before it runs.

**Phase 2:** the avatar and voice companion (section 2) are deferred until chat works well. The code described in section 2 is in the app today, but it is not part of the current core scope.

---

## 🗺️ Application Map

The Pistisai interface is divided into functional modules designed around a secure conversation model:

```
Pistisai App Shell
├── 💬 Chat Interface (Home)
│   ├── Streaming Timeline & Thinking Previews
│   ├── Model Selector (Exposed by Active Runtime)
│   └── Session Selector (Historical Conversation Contexts)
├── 📊 Navigation Dashboard
│   ├── Overview (App & Connection Health Metrics)
│   ├── Channels (Configuration of Secure API Endpoints)
│   ├── Sessions (Management of Conversations & Timelines)
│   ├── Runtimes (Detailed Node Latency & Capability Review)
│   └── Usage (Token Utilization, System Resources & Request Counters)
├── ⚙️ Management Panels
│   ├── Agents (List & Toggle Active Run Configurations)
│   ├── Skills (Hermes skill folders read from disk)
│   ├── Nodes (Mesh Connection Nodes & Tailscale Peers)
│   └── Cron Jobs (Scheduled Background Agent Workflows)
├── 🛡️ Admin Center (Authorized Access Only)
│   ├── User Management, Roles & Custom Permissions
│   ├── Payments & Subscriptions Audit logs
│   ├── Financial Reports & Analytics Charts
│   └── Email Configurations, Metrics & DNS Settings
└── 🛠️ Settings & Advanced Config
    ├── General, Appearance & Themes
    ├── Desktop Permissions & Vision Settings
    └── Debugging Dashboard & Live App Logs
```

---

## 💬 1. Secure Agent Channel (Chat)

The primary interface is a direct, secure line of communication to your active agent runtime.

*   **Streaming Responses:** Direct token-by-token message rendering with real-time stream state tracking.
*   **Thinking Artifact Previews:** Shows model "thinking" timelines and artifact states inline before output generation (for supported reasoning runtimes).
*   **Model Selection:** Dynamic model switching based on models exposed by the connected Hermes runtime.
*   **Session Management:** Create, delete, search, and toggle sessions directly from the sidebar.
*   **Local Storage:** All conversations are persisted locally in your encrypted [LocalBrain SQLite](../../lib/database/drift_local_brain.dart) database (SQLCipher-compatible AES-256 on desktop/mobile; see [LOCAL_BRAIN_ENCRYPTION.md](../governance/security/LOCAL_BRAIN_ENCRYPTION.md)).

---

## 2. Avatar & Voice Companion

The avatar and voice companion provide presence and a hands-free conversational interface. The companion can be popped out into an independent sidecar window.

### 🎭 Visual Avatar & Trait-Based Pulsing
The companion features an expressive avatar that reacts dynamically to the agent's personality traits and conversational states:
*   **Agent States:** `idle`, `listening`, `thinking`, `speaking`, `working`, `error`, `success`.
*   **Trait-Driven Aesthetics:**
    *   **Color (HSL):** Derived from personality traits. Empathy controls hue, enthusiasm controls saturation, and humor controls lightness.
    *   **Pulse Speed:** Enthusiasm controls the speed of the visual pulsing animation (ranging from 1.0s down to 0.2s).
    *   **Bounce Scale:** Humor controls the scale of the avatar's bounce animation.
*   **State Emojis:** Custom emoji states adapt based on traits (e.g. high-humor agents use `😜`/`🤪`/`🎉` while high-empathy agents use `🤗`/`💭`/`🥰`).

### 🧬 Evolution & Traits
The avatar evolves along four stages based on the complexity and depth of your conversations:
1.  `curious_explorer` (Initial stage)
2.  `knowledge_seeker`
3.  `wise_companion`
4.  `enlightened_guide`
*   **Evolution Criteria:** Monitored collaboratively. Requires at least **5 deep conversations** (complexity score > 0.7) and an **average novelty score > 0.5** to upgrade stages.

### 🏆 Achievements
Earn visual achievements based on conversation history and evolution:
*   **First Conversation:** Completed first conversation with the avatar.
*   **Getting to Know You:** Achieved 5 deep conversations.
*   **Deep Thinker:** Achieved 15 deep conversations.
*   **Conversational Master:** Achieved 30 deep conversations.
*   **Novelty Seeker:** Maintained high novelty (60%+) across conversations.
*   **Evolution Tiers:** Unlocked as the avatar evolves to `knowledge_seeker`, `wise_companion`, or `enlightened_guide`.

### 🎙️ Voice & Audio
*   **Speech Input:** Microphone capture with Voice Activity Detection (VAD) and push-to-talk capability.
*   **Text-to-Speech (TTS):** Local Piper TTS is the implemented path. Microsoft online speech (`edge-tts`) is an opt-in setting, off by default; it is the only cloud TTS provider wired here. No Google TTS provider is present in this repository.

---

## 🖥️ 3. Desktop Control (GUI Automation)

Today nothing controls your screen. The agent runtime's own computer-use tool is blocked, and the app does not move your mouse or type on your keyboard itself. It includes a native screen-region capture component, which the vision settings only initialize and report on; no feature uses it to take screenshots yet. App-owned desktop control, with your consent and approval for each action, is planned but not available. See [Desktop Control](../architecture/DESKTOP_CONTROL.md).

*   **Hermes:** its own computer-use tool is blocked. Desktop control is meant to go through the PistisAI plugin, where you approve each action in the app; no screen or input backend is built yet, so it does nothing today.
*   **OpenClaw or another harness:** that harness's own GUI plugin. If it has none, GUI control stays off.
*   **This app:** harness selection, consent before the first use, and the audit log.

---

## 👁️ 4. Vision Capabilities

Pistisai allows the agent runtime to "see" and interpret the environment on your device.

*   **Full Screen Capture:** Captures complete desktop viewports for multimodal analysis.
*   **Region Selection:** Select and crop specific screen regions.
*   **Multilingual OCR Engine:** Extract text from screen regions using an integrated [Tesseract OCR Service](../../lib/services/vision/ocr_engine_service.dart). Supports multi-language configs (default: English `eng` + Simplified Chinese `chi_sim`).
*   **On-demand Region Capture:** Select and capture specific screen regions. Continuous screen watching is not implemented in this repository.

---

## ⏰ 5. Scheduled Tasks (Cron Jobs)

Automate routine interactions and data checks using scheduled agent workflows.

*   **Active Job Registry:** View lists of all scheduled background jobs.
*   **Interval Triggers:** Configure cron schedules to run tasks at defined intervals.
*   **Immediate Execution:** Manually run any scheduled background job instantly.
*   **Status Toggles:** Enable or disable scheduled tasks at any time.

---

## 🔗 6. Agent Runtimes & Node Management

Define and monitor where the active agent computing actually takes place.

*   **Tailscale Integration:** Connect securely to agent runtimes running on other computers, home servers, or VPS instances inside your private Tailscale network mesh.
*   **Hermes Gateway:** Configures custom endpoint connections for the Hermes agent runtime.
*   **OpenClaw:** Optional harness. Not the default, not discovered, and not selected in the setup wizard. The skill package lives in `services/openclaw-skills/pistisai/`. `http://localhost:18789` is not an app backend.
*   **Health & Latency Checkers:** Monitor gateway status, latency, available system tools, and connection availability.

---

## 🧠 7. Local Intelligence Support

Optional local model servers can be configured to support app-owned background intelligence tasks without routing traffic to external APIs.

*   **LM Studio support:** Connects to `http://localhost:1234` for local text models.
*   **Ollama support:** Connects to `http://localhost:11434` for local models and embeddings.
*   **Core Uses:**
    *   **Memory Embeddings:** Generates vector embeddings for your memory service.
    *   **Summaries:** Compiles and summarizes long chat histories locally.
    *   **Semantic Search:** Indexes local brain tables for keyword search.
    *   **Lightweight Classification:** Performs category tagging.

---

## 📊 8. Usage & Resource Metrics

Keep track of the costs and resource utilization on your device.

*   **Rate Limit Utilization:** Monitors your current token usage relative to model concurrent limits.
*   **API Performance:** Measures requests per minute, latency, and success rates.
*   **Resource Monitoring:** Real-time feedback on CPU and Memory usage for local model execution.
*   **Historical Trends:** Displays usage charts segmented by Day, Week, or Month.

---

## 🛡️ 9. Admin Center

A centralized workspace for project owners and system administrators. On the web build, access is limited to the admin allow-list compiled in at build time.

*   **Dashboard Overview:** Displays high-level platform stats.
*   **User Management:** Edit, search, and assign user roles or admin permissions (`viewUsers`, `viewPayments`, `viewConfiguration`, etc.).
*   **Audit Logs Viewer:** Real-time log of administrative actions.
*   **Email Setup:** Configure custom SMTP, SendGrid, or mail relay hosts, edit templates, and track delivery metrics.
*   **DNS Configuration:** Manage domains, records, and hostname redirects.
*   **Backups (read-only):** Shows whether the server can be restored, how old the last backup is and the result of the last verification. It only reads the status; it does not start, restore or delete backups.

---

## ⚙️ 10. Settings & Preferences

Fine-tune your local workspace appearance and parameters:

*   **Appearance:** Toggle light/dark/system themes, customize color schemes, and adjust UI text scale.
*   **Vision & Desktop:** Configure screenshot storage locations, OCR defaults, and automation permission toggles.
*   **Daemon Settings:** Manage the background processes that run Tailscale relays or local proxy servers.
*   **Database Diagnostics:** Review the SQLite local database size, table rows, and connection states.
