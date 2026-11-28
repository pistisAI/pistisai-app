# Local agent data export and deletion

Client-facing tools for on-device agent data. Use them from **Settings → Storage → Local agent data**.

Local wipe completes in seconds on a typical install (well under the “few hours” compliance target). Cloud account deletion is separate and is not part of this one-action local wipe (see [Delete your cloud account](#delete-your-cloud-account)).

## What is included

| Store | Path / location | Export | Delete |
| --- | --- | --- | --- |
| Local brain (SQLite) | App support dir `local_brain.sqlite` | Yes (all tables as JSON) | Yes (all rows) |
| Encrypted conversation file | App docs/support `Pistisai/conversations.json.enc` (desktop) | Yes (embedded under `conversationsFile`) | Yes |
| Avatar Markdown files | `personality.md`, `memory.md`, `context.md` in the agent skill folder (e.g. `~/.openclaw/skills/pistisai`); plain text | No | Yes (only these three files) |
| Temporary captures | App-owned `<temp>/pistisai-captures` folder, owner-only (0700) on macOS/Linux, falling back to the app support folder if the temp one is a symlink or owned by someone else (screenshots, camera frames, TTS audio); plain files | No | Yes (whole folder) |
| Agent runtime transcript | Kept by the runtime (e.g. Hermes) where it runs | No | No; the app stops importing messages from before the wipe, clear it in the runtime |
| App settings JSON export | Settings → System → Export | Separate settings-only export | Not cleared by this wipe |
| Auth / secure storage | Platform keychain / secure storage | Not exported (secrets) | Not cleared by this wipe |
| Cloudflare Access identity | Hosted identity provider | N/A (no app-held secret) | Managed by the identity provider, not this app |

### Local brain tables wiped

All Drift tables in `local_brain.sqlite` are cleared, including:

- Conversations and messages
- Main chat timeline records
- Agent logs, events, sync queue
- File index / content cache
- LLM provider rows and request history
- Avatar profiles, memories, achievements, personality, evolution history
- Clipboard / action history / macros
- Conscience thoughts and decisions
- Coordinator states and votes

After wipe, non-user infrastructure seeds are recreated (model capacity rate-limit rows and default agent identities) so the app keeps running. Those seeds are not your conversation or memory content.

## How to export

1. Open **Settings → Storage**.
2. Under **Local agent data**, choose **Export all local data**.
3. Save the JSON file when prompted (or download it on web).

### Export format

```json
{
  "version": "1.0",
  "format": "pistisai-local-agent-data",
  "exportedAt": "2026-11-15T12:00:00.000Z",
  "tables": { "conversations": [ ... ], "messages": [ ... ] },
  "rowCounts": { "conversations": 1, "messages": 2 },
  "conversationsFile": { "conversations": [ ... ] }
}
```

`conversationsFile` is present on desktop when the encrypted conversation store is available.

## How to delete (one action)

1. Export first if you want a copy.
2. Open **Settings → Storage → Local agent data**.
3. Choose **Delete all local data** and confirm.

The app:

1. Deletes every row in `local_brain.sqlite`
2. Clears the encrypted conversation file store (desktop)
3. Deletes the avatar Markdown files and the temporary captures folder (desktop)
4. Reseeds infrastructure defaults
5. Verifies user-content tables are empty and no conversation, Markdown or capture files remain
6. Records the wipe time so the chat no longer imports runtime messages from before it
7. Shows success with measured duration in milliseconds

## How to verify deletion

### In the app

A successful delete snackbar reports that data was deleted and verified empty, with the duration in ms. If verification finds remaining user-content rows, the incomplete-deletion message is shown instead.

### On disk (desktop)

1. Quit the app.
2. Confirm `local_brain.sqlite` user tables are empty, or delete the file and restart (the app recreates an empty DB with seeds).
3. Confirm `Pistisai/conversations.json.enc` is gone or empty under the app support/documents directory.
4. Optionally re-open the app and export again: `rowCounts` for conversations/messages/memories should be `0`, and `conversationsFile.total_conversations` should be `0` when present.

### Programmatic check

`LocalAgentDataPortabilityService.verifyDeletion()` returns `isEmpty: true` when every user-content table has zero rows and no conversation files, avatar Markdown files or temporary captures remain (`remainingPlainFiles` lists any that do). System seed tables (`model_capacity`, `agent_identities`) may still have rows after a successful wipe.

## Delete your cloud account

If you are signed in to a cloud account, you can delete it yourself from **Settings → General → Delete my account**. The button is hidden when you are not signed in.

1. Turn on **Cloud services** in **Settings → General**. While the switch is off the app sends nothing, so the deletion is not attempted and the app tells you to turn it on.
2. Choose **Delete my account** and read the explanation: the server account and its data (sessions, subscriptions, conversations, preferences, usage records) are deleted permanently and this cannot be undone.
3. Type `DELETE MY ACCOUNT` exactly as shown (the phrase stays in English in every language). The confirm button stays disabled until it matches.
4. Confirm. Only when the server confirms the deletion does the app sign you out and tell you it is done. If the server refuses or cannot be reached (too many attempts in an hour, expired sign-in, no connection), the app shows the error and you stay signed in.

This does **not** delete data stored on this device. Use **Delete all local data** (above) for that.

## Timing

| Step | Typical duration |
| --- | --- |
| Local export | Seconds |
| Local delete + verify | Seconds |
| Cloud account deletion (separate) | Immediate once the server confirms; the app signs you out |

## Related

- Privacy policy: `docs/governance/legal/PRIVACY.md` §7–8
- Settings-only export/import: Settings → System
- Admin cloud flush (operators only): admin data flush screen — not the client tool above

## Agent backup (agent state only)

**Settings → Storage → Agent backup** saves the agent's own state to one file, so the same agent can be recovered after a reinstall or a machine change. It is separate from business-data backup: an agent backup never contains business data, and restoring one does not restore business data.

### In an agent backup

- Conversations, the main chat timeline and the hub conversation channels (from `local_brain.sqlite`)
- Memories (conversation memories, avatar memory entries, conversation depth metrics)
- Personality and identity configuration (avatar profiles, personality profiles, evolution history, achievements, agent identities, agent thoughts and conscience decisions)
- A short list of agent preferences: language, theme, pro mode, active backend, support provider, maximum conversation history, and the Hermes and gateway reconnect settings (enabled flag and URL; a URL that contains a user name, password, query or fragment is left out)
- The time of the last local data wipe, so history you deleted is not re-imported from the agent runtime after a restore. A restore never moves this time earlier than the one already on the device.

### Not in an agent backup

- Secrets: API keys, tokens and passwords (the Hermes API key and the remote hub token stay in the secure store and are not backed up; enter them again after a restore)
- Business data and documents (file index and content cache, accounting records, server data)
- The account row, clipboard history, action history, macros, logs, the audit journal and the LLM provider list
- Cloud-consent and telemetry switches, proxy and window settings
- The agent runtime's own transcript (kept by the runtime, for example Hermes)

### File format and protection

The backup is one JSON file with a versioned manifest (`manifestVersion`, creation time, row counts, preference keys) and a SHA-256 checksum of the payload. **The file is not encrypted** (like the local data export), so keep it somewhere private. A file whose checksum does not match, or that comes from a newer app version, is refused.

### Restore

1. Choose **Restore agent from file** and pick a backup.
2. The app checks the format, version and checksum, then shows the backup date and record count.
3. Restoring **replaces** this device's conversations, memories, personality and agent settings with the backup. It only runs after you confirm.
4. The app then reloads the restored data in place, without a restart:
   - **Conversations and channels**: any answer being streamed is stopped, then every channel is read again from the local database. Open chat screens update.
   - **Personality**: the avatar profile (name, traits, evolution stage) is read again.
   - **Theme**: the restored light, dark or system choice is applied.
   - **Agent connection**: the restored Hermes URL, enabled flag and active backend are applied the same way the setup wizard applies them (the old connection is closed, the saved runtime is read again and tested). The connection test can still fail if the runtime at that URL is not running; the settings are applied either way.

   Memories, conversation depth, achievements and the other restored tables are not held in memory by the app; they are read from the database when needed, so they show the restored state without a reload.
5. The result message says what happened. It reports "restored and reloaded" only when every part above was reloaded. If a part could not be reloaded, the message names it and says it still shows the previous state until you restart the app; the restored data is already in the database, so a restart loads it. If no part could be reloaded at all, the message only asks for a restart.

Settings that nothing in the app reads today (for example the saved language) are restored to storage but have no running effect to refresh. The embedded router keeps the runtime address it was started with; it is not changed by a restore.

The last successful backup time and the result of the last attempt are shown in the same section.
