# Hosted deploys with Dokploy

The desktop app is the hub. Web, mobile, and other desktops connect through that first desktop install. Hosted web and API are the optional cloud path, and they run on [Dokploy](https://dokploy.com). GitHub Actions builds the images and Dokploy pulls them. Nobody deploys by SSH.

Coolify was removed in [#668](https://github.com/pistisAI/pistisai-app/issues/668). Kubernetes and k3s manifests under `config/kubernetes/` and `services/*/k8s/` are legacy and unmaintained. They are not this path.

`docker-compose.prod.yml` and `config/docker/docker-compose.web.yml` are not Dokploy files. Each of those files says so at the top. The backend Compose file for Dokploy is [`config/docker/docker-compose.dokploy-backend.yml`](../../config/docker/docker-compose.dokploy-backend.yml).

## What to create in Dokploy

Two services, in one Dokploy project:

| Service | Dokploy type | Image or file | Container port |
| --- | --- | --- | --- |
| Web | Application | `ghcr.io/pistisai/pistisai-app-web:latest` | 80 |
| Backend | Compose | `config/docker/docker-compose.dokploy-backend.yml` | 8080 (`api-backend`), 3001 (`streaming-proxy`) |

Attach each public hostname in the Dokploy Domains tab. Dokploy's Traefik terminates TLS and routes to the container port. Do not publish host ports, and do not put Traefik labels in the Compose file. Dokploy adds the routing labels when you save the domain.

Both Compose services join the external `dokploy-network` that Dokploy creates, which is how Traefik reaches them. Do not set `container_name`.

### GHCR registry credential

In Dokploy, add a registry credential the host uses to pull:

- Registry: `ghcr.io`
- Username: a GitHub account that can read the `pistisai` packages
- Password: a personal access token with the `read:packages` scope

The web Application and the backend Compose service both need that credential. GitHub Actions pushes with `GITHUB_TOKEN`. The Dokploy host pulls with the token above. Those are different credentials.

Images the workflows publish:

- Web (`.github/workflows/deploy-web.yml`): `ghcr.io/pistisai/pistisai-app-web:<version>` and `:latest`. `<version>` is the `version` field in `assets/version.json`.
- API (`.github/workflows/deploy-backend.yml`): `ghcr.io/pistisai/pistisai-app/api-backend` tagged `latest`, `v<version>`, and `build-<version>-<shortsha>`.
- Streaming proxy: `ghcr.io/pistisai/pistisai-app/streaming-proxy` with the same three tags.
- That workflow also publishes `ghcr.io/pistisai/pistisai-app/postgres`. This Compose file does not run it.

## Backend Compose

[`config/docker/docker-compose.dokploy-backend.yml`](../../config/docker/docker-compose.dokploy-backend.yml) starts two services from those GHCR images:

- `api-backend` listens on 8080. The image healthcheck is `curl --fail http://127.0.0.1:8080/health`. The process opens a PostgreSQL pool from `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USER`, and `DB_PASSWORD` (`services/api-backend/database/db-pool.js`).
- `streaming-proxy` listens on 3001 and runs `proxy-server.js`. Its image has no `curl`, so the Compose healthcheck uses Node's `fetch` against `http://127.0.0.1:3001/health`.

`IMAGE_TAG` selects the tag for both images. Leave it unset to pull `latest`.

Redis is not in the file. Neither service opens a Redis client. Rate limiting and the polling bridge keep their state in process memory.

Postgres is not in the file. Point `DB_*` at the database you already run in Dokploy (or another Postgres the containers can reach on `dokploy-network`). `DATABASE_URL` is optional and is read by the webhook route and the seed script, not by the pool.

### Environment on the Compose service

Set these in the Dokploy environment for the Compose service. They are interpolated into the containers. Do not commit the values.

| Variable | Used by | Required |
| --- | --- | --- |
| `IMAGE_TAG` | both images | No. Defaults to `latest`. Set to `vX.Y.Z` or `build-X.Y.Z-<shortsha>` to roll back. |
| `DB_HOST` | api-backend pool | Yes |
| `DB_PORT` | api-backend pool | No. Defaults to `5432`. |
| `DB_NAME` | api-backend pool | Yes |
| `DB_USER` | api-backend pool | Yes |
| `DB_PASSWORD` | api-backend pool | Yes |
| `DB_SSL` | api-backend pool | No. Set to `true` to verify the server certificate. |
| `DATABASE_URL` | webhook route and seeds | No |
| `CF_ACCESS_TEAM_DOMAIN` | api-backend auth, streaming-proxy | Yes for any route that checks Cloudflare Access |
| `CF_ACCESS_AUD` | api-backend auth, streaming-proxy | Yes for any route that checks Cloudflare Access |
| `SENTRY_DSN` | both | No |
| `PROXY_STATS_TOKEN` | streaming-proxy `/stats` | Yes if anything calls `/stats`. Empty token fail-closes that route with 401. |
| `OPENCLAW_WEBHOOK_SECRET` | api-backend OpenClaw webhook route | No. The route reads it when present. |

The streaming-proxy verifies the Cloudflare Access token itself (in addition to Access in front of the hostname) when `CF_ACCESS_TEAM_DOMAIN` and `CF_ACCESS_AUD` are both set. If both are empty it does not validate and logs a startup warning; if only one is set the container exits at startup.

### Backup volume

`api-backend` writes database backups and `backup-metadata.json` to `BACKUP_DIR`. The Compose file sets `BACKUP_DIR=/app/backups` and mounts the Docker named volume `pistisai_backups` there, so backups survive container recreation and redeploys. It is a named volume, not a bind mount, because Dokploy Volume Backups only work on named volumes. Dokploy prefixes the actual volume name with the Compose project name; pick the volume from the list in the Dokploy UI.

The Compose file only provides the volume. Nothing is copied off the host until the operator configures a Volume Backup in Dokploy:

1. In the Compose service, open Volume Backups and add one for `pistisai_backups`.
2. Choose an S3 destination (configured under Dokploy destinations), a schedule and a retention count. Credentials and bucket details live in Dokploy only, never in this repository.
3. Run it once manually and confirm the run is recorded as successful.

Restore procedure:

1. Stop the `api-backend` service in Dokploy.
2. Restore the `pistisai_backups` volume from the chosen Volume Backup using Dokploy's restore action.
3. Start `api-backend`.
4. Call `GET /backup/status` (see [Backup and recovery quick reference](../operations/backend/BACKUP_RECOVERY_QUICK_REFERENCE.md)) and check that the expected backups are listed and their files are not `missing`.

Until the operator has configured the Volume Backup and run a restore test, the volume protects against container recreation only, not against loss of the host.

Validate the file locally before changing it:

```bash
docker compose -f config/docker/docker-compose.dokploy-backend.yml config
```

Unset variables render as empty strings. `IMAGE_TAG` renders as `latest`.

## GitHub Actions trigger

Deploys run only through GitHub Actions. Pushing a `v*` version tag starts [Web Deploy](../operations/cicd/WEB_DEPLOY.md) and [Backend Deploy](../../.github/workflows/deploy-backend.yml), each behind approval in the `production` environment. Pushing to `main` does not deploy. See [Deploy trigger chain](../operations/cicd/DEPLOY_TRIGGER_CHAIN.md).

Each of those workflows has a `deploy_dokploy` job that calls `scripts/ci/trigger_dokploy_deploy.sh` ([#1056](https://github.com/pistisAI/pistisai-app/issues/1056)). The job runs after the image push and before the full-zone Cloudflare purge, so the purge waits until Dokploy has been asked to pull. This document describes that job.

Repository secrets:

| Name | Role |
| --- | --- |
| `DOKPLOY_WEBHOOK_URL` | Deploy webhook for the web Application. `deploy-web.yml` posts here. |
| `DOKPLOY_BACKEND_WEBHOOK_URL` | Deploy webhook for the backend Compose service. `deploy-backend.yml` posts here. |
| `DOKPLOY_API_URL` | Optional. Dokploy API base URL, used to confirm the deploy after the webhook. |
| `DOKPLOY_API_KEY` | Optional. API key for that confirmation. |
| `DOKPLOY_WEB_APPLICATION_ID` | Optional. Dokploy id of the web Application. |
| `CF_ACCESS_CLIENT_ID` | Optional. Cloudflare Access service token id. With `CF_ACCESS_CLIENT_SECRET`, sent as `CF-Access-Client-Id` / `CF-Access-Client-Secret` so CI can pass the Access login gate in front of the Dokploy host. Set both or neither. |
| `CF_ACCESS_CLIENT_SECRET` | Optional. Cloudflare Access service token secret, paired with `CF_ACCESS_CLIENT_ID`. |
| `DOKPLOY_BACKEND_COMPOSE_ID` | Optional. Dokploy id of the backend Compose service. |

### Fail-closed behaviour

The script fails closed. If neither a webhook URL nor the API values (`DOKPLOY_API_URL`, `DOKPLOY_API_KEY`, and an application or compose id) are configured for that job, `deploy_dokploy` exits non-zero before it sends any request. It prints an `::error::` annotation that names the missing secrets (never their values) and says nothing was deployed. Because `purge_cache` needs `deploy_dokploy`, the purge does not run either. There is no skip mode: the former `DOKPLOY_REQUIRED` repository variable is no longer read and can be deleted.

Every run, accepted or rejected, writes one audit line to the job log and to the job summary (`$GITHUB_STEP_SUMMARY`): UTC time, ref, commit, actor, target (`web` or `backend`), outcome (`accepted` or `rejected`) and a short reason. Requests that fail (non-2xx, no response, non-http endpoint) are recorded as `rejected` too. The log lines never contain webhook URLs, API keys or ids.

`scripts/tests/test_dokploy_deploy_trigger.sh` covers this and runs in CI.

Copy the webhook URL from the Dokploy service (Deployments → Webhook) into the matching secret. The optional API values are only for the confirmation step. The webhook is what tells Dokploy to pull.

`CLOUDFLARE_CACHE_PURGE_TOKEN` and `CF_ZONE_ID` still gate the purge. The purge fails the deploy when either is missing or Cloudflare does not return `success`. See [Secrets Management](SECRETS_MANAGEMENT.md).

## Rollback

Roll back by tag. Do not SSH to a host and do not rewrite `main` to force an old image.

Web Application: set the image tag from `latest` to the previous `assets/version.json` `version` (the tag `deploy-web.yml` pushed) and redeploy the Application in Dokploy.

Backend Compose: set `IMAGE_TAG` to the previous `vX.Y.Z` or `build-X.Y.Z-<shortsha>` tag and redeploy the Compose service. Both services move together because they share `IMAGE_TAG`.

## Verification

After Dokploy marks the deploy healthy:

1. Web: open the hostname attached to the Application. The Flutter shell loads from port 80. The image healthcheck requests `http://127.0.0.1/` with `wget`.
2. API: request `/health` on the hostname attached to `api-backend` (container port 8080). Expect a JSON health document.
3. Streaming proxy: request `/health` on the hostname attached to `streaming-proxy` (container port 3001). Expect `{"status":"healthy",...}`.
4. Actions: `gh run list --workflow=deploy-web.yml --limit 3` and the same for `deploy-backend.yml`. Both the `deploy_dokploy` job and the purge job succeed once the secrets are configured. The job summary of `deploy_dokploy` carries the audit line.

A registry pull error in the Dokploy logs means the GHCR credential is missing `read:packages`, or the image tag does not exist. A database error in the api-backend logs means `DB_HOST` / `DB_USER` / `DB_PASSWORD` / `DB_NAME` are empty or the database is not on `dokploy-network`.

## Notifications

Deploy, build-error and backup events post to the ops Slack channel. Dokploy's own `slack` channel needs an incoming webhook URL, which cannot be created from this repository, so the notification uses Dokploy's `custom` channel against a small relay on the host: [ops/dokploy-notify](../../ops/dokploy-notify/README.md). The relay authenticates the request by a secret path and posts to Slack with the bot token.

Two things to keep in mind:

- The custom payload carries no repo, commit, branch, duration or artifact list, and no backup size, age or location. Notifications render what Dokploy sends; anything more needs a Dokploy source change or a second data source.
- The email channel has no SMTP credential in this project. Until one exists, Slack is the only notification channel.
