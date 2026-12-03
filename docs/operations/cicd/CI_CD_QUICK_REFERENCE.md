# CI/CD Quick Reference

Release automation starts with a version tag. [Auto Version Bump](../../../.github/workflows/auto-version-bump.yml) is run by hand (`workflow_dispatch`) and pushes `vX.Y.Z+BUILD`. Pushing to `main` deploys nothing (see [Deploy trigger chain](DEPLOY_TRIGGER_CHAIN.md)).

```text
dispatch Auto Version Bump
  -> tag vX.Y.Z+BUILD
    -> Web Deploy, Backend Deploy (approval in the production environment)
    -> Desktop Build, Mobile Build
```

Web Deploy and Backend Deploy accept a tag push or a `workflow_dispatch` on a tag. Desktop and Mobile also accept `workflow_dispatch`.

| Workflow | File | What it ships |
| --- | --- | --- |
| Auto Version Bump | `.github/workflows/auto-version-bump.yml` | `assets/version.json` and `pubspec.yaml` |
| Web Deploy | `.github/workflows/deploy-web.yml` | `ghcr.io/pistisai/pistisai-app-web`, then Dokploy, then a Cloudflare purge after the new version is served |
| Desktop Build | `.github/workflows/build-desktop.yml` | Linux, Windows, and macOS artifacts |
| Mobile Build | `.github/workflows/build-mobile.yml` | Android APKs. iOS only when dispatched and the `ios/` project exists |
| Backend Deploy | `.github/workflows/deploy-backend.yml` | Backend containers |

Flutter CI pins the exact version in root `pubspec.yaml` `environment.flutter` (currently `3.47.9`, stable). Web and Android runners are `ubuntu-24.04`.

There is no `deployment.yml` or `build-pipeline.yml` in `.github/workflows/`. [Unified Deployment Workflow](../../archive/historical-reports/operations/cicd/UNIFIED_DEPLOYMENT_WORKFLOW.md) describes that older pipeline and is not the current path.

## Runner Security

Pistisai uses GitHub-hosted runners (`ubuntu-24.04`) for all CI jobs. This provides:

- **Per-job isolation**: Fresh VM for each job
- **Ephemeral state**: No data persists between jobs
- **GitHub-managed security**: Infrastructure patches and isolation

For details, see [CI Runner Security](CI_RUNNER_SECURITY.md).

## Commands

```bash
# Re-run the web deploy for the highest release tag (no approval step: the tag is the gate)
gh workflow run "🌐 Web Deploy" --ref vX.Y.Z+BUILD

# Android APKs only (the default)
gh workflow run "📱 Mobile Build & Release" --ref main

# Follow the latest web deploy
gh run list --workflow="deploy-web.yml" --limit 3
```

## Where to read next

- [Web Deploy](WEB_DEPLOY.md) — image, nginx cache, Docker Compose health
- [Android Build Guide](../../development/ANDROID_BUILD_GUIDE.md) — SDK 37, signing secrets, APK job
