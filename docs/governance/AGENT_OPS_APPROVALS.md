# Agent ops approvals

Scope: actions taken by development agents (Zoid, Claude, other coding agents) on this repository: builds, version bumps, lint fixes, deploys, data purges. This is **not** the in-app product approval gate (`lib/services/approval_gate_service.dart`); it changes no product behaviour.

Related rules: `AGENTS.md` (deploys run only through GitHub Actions, no manual deploys, never merge with failing or pending CI). Zoid may review and merge most pull requests and asks the owner when unsure (product scope, pricing, deploy or production infrastructure, irreversible actions); that judgement call is separate from the mechanism below.

## Categories

The machine-readable policy is [`agent-ops-policy.json`](agent-ops-policy.json). The tooling reads it; this table is a copy for people.

| Category | Decision | Examples | Action ids |
| --- | --- | --- | --- |
| routine-build | pre-approved | `flutter build linux`, `flutter build web`, local docker build | `build-flutter-linux`, `build-flutter-web`, `build-flutter-desktop`, `build-sdk`, `build-docker-local` |
| routine-config | pre-approved | SDK floor bump, lint fix, formatter run | `sdk-floor-bump`, `lint-fix`, `format-fix` |
| deploy | approval required | web, backend, release publish, cache purge | `deploy-*`, `release-publish`, `cache-purge` |
| data-purge | approval required | backup cleanup, volume pruning, deletions | `purge-*`, `backup-cleanup`, `volume-prune`, `delete-*` |
| anything else | approval required | | default deny |

Rules: ids are matched case-insensitively; a trailing `*` is a prefix match; if an action matches both a pre-approved and an approval-required entry, approval is required. Malformed ids are treated as unlisted. To pre-approve a new category, change the JSON in a pull request (reviewed like any other change).

## How it works

`.github/workflows/ops-approval.yml` is a reusable workflow (`workflow_call`, also runnable by `workflow_dispatch`). Inputs: `action` (an id from the policy), `reason`, optional `timeout_hours`.

1. **classify** reads the policy. Pre-approved: the workflow succeeds with `approved=true` and writes an audit line.
2. **request** (other actions): sends a message to Slack and/or Telegram, but only for a channel whose secrets exist. With no secrets no outbound call is made.
3. **approve**: the job uses the GitHub Environment `ops-approval`, so it does not start until a required reviewer approves in GitHub. A reject (or cancelled run) blocks the action.
4. **decide**: records `pre-approved`, `approved`, `rejected` or `expired`, sets the outputs `approved` and `decision`, and fails the workflow when not approved.

A caller uses it like:

```yaml
jobs:
  gate:
    uses: ./.github/workflows/ops-approval.yml
    with: { action: deploy-web, reason: "release 1.2.3" }
    secrets: inherit
  deploy:
    needs: gate   # runs only if the gate succeeded
```

No existing workflow calls it yet; wiring deploy workflows to it is a separate change.

### Audit

Each request produces: a line `OPS_AUDIT {json}` in the job log, an entry in the run's job summary, and one artifact per phase (`ops-approval-audit-<run id>-classify|request|decision`, JSON lines with `ts`, `request_id`, `action`, `requester` (the GitHub actor), `category`, `decision`, `channels`, `deadline`). Artifacts follow the repository's artifact retention setting. The log of who approved is also in GitHub's own deployment review history.

### What GitHub cannot do exactly (read before relying on it)

- **Slack and Telegram only notify.** The message links to the workflow run; the yes/no is given in GitHub (web or mobile app) by a required reviewer. Replying in Slack or Telegram does nothing.
- **24 h timeout is enforced at decision time.** GitHub keeps a run waiting for reviewers until its own limit (30 days) and has no per-environment 24 h expiry. The workflow stamps a deadline (default 24 h) when it classifies; if a reviewer approves after it, the `approve` job fails and the decision is `expired`. A request nobody answers is not closed at 24 h; it stays pending until someone opens it or GitHub cancels it. The action is blocked throughout.
- **"Extend"** means re-running with a larger `timeout_hours` (a new request and a new run attempt). There is no in-place extension.
- Environment protection applies to the `approve` job; the `ops-approval` environment must exist with required reviewers, otherwise GitHub creates it with no protection and the gate would pass. Check the setup below first.

## Owner setup (cannot be done from this repository)

1. Settings > Environments > New environment `ops-approval`; add the owner as **required reviewer**; enable "Prevent self-review" if agents run under the owner's login.
2. Optional, for notifications, add repository (or environment) secrets:
   - `OPS_APPROVAL_SLACK_WEBHOOK`: an incoming-webhook URL.
   - `OPS_APPROVAL_TELEGRAM_BOT_TOKEN` and `OPS_APPROVAL_TELEGRAM_CHAT_ID`: both are needed for Telegram.
3. Live check: Actions > Ops Approval > Run workflow with `action=deploy-test`. Confirm the message arrives, the run waits, approving lets it pass, rejecting blocks it, and the three audit artifacts exist. Repeat with `action=build-flutter-web` and confirm it passes without waiting.

## Privacy note

Notifications are sent from GitHub Actions runners by the repository's CI, only when the owner adds the secrets; they carry the action id, requester, reason and run link, no user data. This is development tooling, not the app, so no new outbound host is added to the product.

## Tests

`test/policy/ops-approval.test.js` (run by the "Repository policy" step of `extended-tests.yml`) covers the classifier, default deny, no outbound call without secrets, message sending, the deadline, and audit records. It does not cover GitHub's environment gate or real Slack/Telegram delivery; those need the live check above.
