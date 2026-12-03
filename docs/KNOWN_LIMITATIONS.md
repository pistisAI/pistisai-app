# Known limitations

This documents the current known limitations of Pistisai v1. These are working software with known rough edges — not a finished product. Some limitations will be fixed before v1 launch; others may remain after launch.

## Desktop capabilities

- **Desktop control:** The app-owned desktop control service exists with consent store, policy, per-act approval and audit, but no OS backend is implemented yet. The bridge and plugin tools exist but report every capability as unsupported, so no screen or input works. See [Desktop Control Architecture](architecture/DESKTOP_CONTROL.md).

## Agent runtime

- **Hermes:** The only harness the setup wizard connects to. OpenClaw and other compatible gateways stay optional; the app does not discover or control their gateways.
- **Cloud model providers (Zhipu, Gemini, Moonshot):** Off by default. They need your consent in Settings and an API key set when the app is built.
- **Local model routing:** The embedded router on port `1337` passes chat to the local Hermes gateway. Routing requests to a local model first is planned but not available.

## Features not yet available

- **Business profiles:** A business profile that gives the agent standing context about your business is planned but not available. Today, chat with the selected agent runtime has conversations stored on the device.
- **Business knowledge over your own documents:** Indexing and searching your own documents is not wired yet.
- **Email triage:** The Admin Center email settings configure outgoing mail for a self-hosted server; they do not read or triage your mailbox.
- **Bookkeeping basics:** The Admin Center financial reports cover the service's own subscriptions, not your bookkeeping. The app does not issue invoices or make payments on your behalf.
- **Document intake and retrieval:** On-demand screen capture and OCR is available. Taking documents into a searchable local store is planned but not available.
- **Tasks and follow-ups:** Scheduled agent jobs (section 5) are available. A task and follow-up list is planned but not available.
- **Digests:** Not yet available.
- **Approval of agent-initiated actions:** A person approves sensitive actions taken in the app (exporting settings or audit logs, revoking a device); an audit log records agent tool use reported by the runtime, approval decisions and data deletion. Approval of actions that the agent itself starts is planned but not available.

## Known rough edges

- [Local model capability must not treat system RAM as VRAM](https://github.com/pistisAI/pistisai-app/issues/1220)
- [Welcome wizard does not adapt to short viewports](https://github.com/pistisAI/pistisai-app/issues/1225)
- [Wizard still promotes the experimental avatar](https://github.com/pistisAI/pistisai-app/issues/1227)
- [Wizard step count differs between builds](https://github.com/pistisAI/pistisai-app/issues/1228)

These are gated by the [desktop wizard bug sweep](https://github.com/pistisAI/pistisai-app/issues/1229) before a new release.

## Evidence

- Last updated: 2026-12-02
- Commit: `dd97493e` (pistisai-dev worker, issue #1349)
- Verified: `git diff origin/main...HEAD` shows only the files listed in the PR.
