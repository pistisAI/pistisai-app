# Notification templates

Defines what a Dokploy notification says. Decision A of #1174, template design tracked in #1272.

**State: defined here, not yet implemented.** `ops/dokploy-notify/dokploy_notify.py`
relays whatever Dokploy's custom webhook sends — `title`, `message`, `projectName`,
`applicationName`, `applicationType`, `buildLink`, `domains`, `status`, `date`. It
has no notion of commit, duration, branch, artifacts or backup size, so today's
messages meet none of the four field sets in #1272. This document is the target
shape; the notifier must be changed before the templates are true.

## The rule that decides every line

A field that is not reported is **omitted**, never invented and never filled with a
placeholder that could be mistaken for a measurement. A notification that says
`duration: 0s` because the value was missing is worse than one that says nothing:
it is a false claim about a deploy.

## Envelope (every notification)

```
{icon} *{event} — {status}*
{target}                       project / application, plus type
{one-line summary}
{field lines for the event type, below}
{issue refs}                   Refs #1234, #1256
{link}                         the run or build link
```

- Icon: `:white_check_mark:` success, `:x:` failure, `:large_blue_circle:` other.
- `{target}` is `projectName / applicationName` (`applicationType` in parentheses).
- `{issue refs}` is the only line that appears on **every** template — it is what
  makes a notification traceable back to the work. Extracted from the commit
  message (`Refs #n`, `Closes #n`) or, when the commit is unavailable, taken from
  the deploy payload's message field.
- Timezone: `America/Toronto` for IAClé and personal channels; UTC in the link
  timestamps. Never print a naive time without a zone.

## 1. Deploy notification

| Line | Source | Notes |
|---|---|---|
| `repo: pistisAI/pistisai-app` | notifier config | literal per deployment |
| `commit: a1b2c3d` | commit message / workflow | short SHA, linked to the commit |
| `duration: 3m 42s` | Dokploy `buildLink` timing or workflow | computed, not guessed |
| `status: success` | payload `status` | `success` / `failure` / `cancelled` |
| `version: v1.6.41+42` | release tag | the deploy runs from a tag, never `main` (#1340) |
| `environment: production` | workflow | dev/staging/production |

Example (illustrative values, field list is the requirement):

```
:white_check_mark: *Deploy — success*
`pistisai / api-backend`  (application)
commit a1b2c3d · duration 3m 42s · version v1.6.41+42 · production
Refs #1340
https://github.com/pistisAI/pistisai-app/commit/a1b2c3d
```

## 2. Build notification

| Line | Source | Notes |
|---|---|---|
| `branch: main` | workflow | branch, not tag |
| `commit: a1b2c3d` | commit message / workflow | short SHA |
| `duration: 1m 08s` | workflow | computed |
| `artifacts: 3 changed` | diff against the previous build | names when ≤ 3, count otherwise |
| `status: success` | payload `status` | |

Example (illustrative):

```
:white_check_mark: *Build — success*
`pistisai / web`  (application)
branch main · commit a1b2c3d · duration 1m 08s · artifacts 3 changed
Refs #1272
https://github.com/pistisAI/pistisai-app/actions/runs/47000000000
```

## 3. Backup notification

| Line | Source | Notes |
|---|---|---|
| `type: full` | backup service | `full` today; `incremental` only if it exists |
| `size: 25.6 KB` | verify step | measured size of the written file |
| `age: 4h` | previous verified backup | age of the *previous* backup, not this one |
| `location: /app/backups (named volume)` | `BACKUP_DIR` | see the limit below |
| `verified: yes / no` | SHA-256 + gzip check | never `yes` on an unverified file |
| `status: success` | | |

Example (size taken from the verified backup of 2026-12-02):

```
:white_check_mark: *Backup — success*
`pistisai / api-backend`  (application)
type full · size 25.6 KB · age 4h · location /app/backups (named volume) · verified yes
Refs #1275
```

**Honest limit:** `BACKUP_DIR=/app/backups` is a named volume on the same host as
the database, and the Dokploy instance has no Volume Backup destination
(`destination.all` returned `[]` when checked on 2026-12-02). A backup notification therefore tells you a backup
exists, **not** that it would survive losing the host. Until a host-surviving
destination exists, every backup notification carries:

```
:warning: same-host backup — not off-site (see #1275)
```

That line is removed only when the destination is real and the first backup there
verifies.

## 4. Failure alert (same envelope, different emphasis)

Any failed deploy, build or backup sends the failure template:

```
:x: *Deploy — failure*
`pistisai / api-backend`  (application)
commit a1b2c3d · failed after 2m 11s · production
reason: <first error line from the log, trimmed to 200 chars>
Refs #1340
https://github.com/pistisAI/pistisai-app/actions/runs/47000000000
```

Failure notifications always carry the link and the reason line; a failure notice
without both is not actionable and should not be sent.

## Where notifications go

- PistisAI and IAClé operational events: whichever channel the notifier's
  `SLACK_CHANNEL` environment variable names — the doc does not hard-code a channel.
- In-product events use the in-app notification path, not Slack. Slack is a
  connector, never the product's notification bus.

## Implementation gaps this document creates

1. The notifier must accept optional `commit`, `duration`, `branch`, `artifacts`,
   `backup` fields and omit the line when absent.
2. The deploy workflows must send `commit`, tag and duration, or the notifier must
   read them from the workflow run — they are not in Dokploy's payload today.
3. `_cleanupOldBackups()` deletes by age unconditionally, so a retention window
   must stay off until the last verified backup is protected (#1275).
4. Issue references come from the commit message; commits without `Refs #n` will
   produce notifications with no trail, which is a reason to keep the convention.
