# Dokploy → Slack notification relay

Dokploy can notify a **custom webhook** with a plain JSON POST. It can also post to
Slack directly, but that channel needs a Slack *incoming webhook URL*, which can only
be created from the Slack app configuration — not from this repository and not from
the Dokploy panel.

This relay closes that gap without a third-party account: Dokploy posts to the host,
the relay validates a secret path and posts the event to a Slack channel with the bot
token we already run.

## What it sends

Dokploy's payload for a build or deploy event looks like this (from its own
`sendCustomNotification` call sites):

```json
{
  "title": "Build Success",
  "message": "Build completed successfully",
  "projectName": "PistisAI",
  "applicationName": "pistisai-backend",
  "applicationType": "compose",
  "buildLink": "http://…/dashboard/project/…/services/compose/…?tab=deployments",
  "timestamp": "2026-12-02T03:08:27.007Z",
  "date": "12/2/2026, 3:08:27 AM",
  "domains": "api.pistisai.app",
  "status": "success",
  "type": "build"
}
```

The relay renders an icon from `status`, the title in bold, the message, the
project/application pair, the domains, the build link and the timestamp.

### Fields Dokploy does not send

`#1272` asks for repo, commit, branch, duration, artifacts changed, and for backups
size, age and location. None of those are in the payload above — they are not
available to a custom webhook, so the relay cannot render them. Enriching them means
either a Dokploy source change or a second data source, and that is a decision, not a
formatting task.

## Install

1. Copy the relay and the unit:

   ```bash
   install -m 0755 dokploy_notify.py /opt/dokploy-notify/dokploy_notify.py
   install -m 0644 dokploy-notify.service /etc/systemd/system/dokploy-notify.service
   ```

2. Create `/etc/dokploy-notify.env` (mode `0600`, root only):

   ```
   SLACK_BOT_TOKEN=xoxb-…
   SLACK_CHANNEL=C…
   HOOK_SECRET=<32 random characters>
   BIND_ADDR=0.0.0.0
   BIND_PORT=9780
   ```

3. Allow the container network to reach the port. Containers on an overlay network
   reach the host through the docker gateway, not through the overlay gateway:

   ```bash
   ufw allow from 10.0.0.0/8 to any port 9780 proto tcp
   systemctl enable --now dokploy-notify
   curl -s http://127.0.0.1:9780/health   # {"ok":true}
   ```

4. Create the Dokploy destination and notification row pointing at
   `http://<docker-gateway>:9780/hook/<HOOK_SECRET>`, with `appDeploy`,
   `appBuildError`, `databaseBackup` and `volumeBackup` enabled.

5. Verify with a real event, not a manual POST: trigger a deploy and read
   `journalctl -u dokploy-notify`. A healthy run ends with
   `slack: posted ts=… channel=…`.

## Notes

- A failed Slack call is logged and still answers `200`, so a notification problem
  never fails a build.
- `GET /health` answers `{"ok":true}` and needs no secret; `POST` requires the secret
  path and answers `404` for anything else.
- The relay keeps no state and writes nothing to disk.
