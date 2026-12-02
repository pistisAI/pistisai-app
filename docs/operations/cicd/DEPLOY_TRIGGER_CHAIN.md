# Deploy trigger chain

Production is reached only by a version tag, behind an approval ([#1340](https://github.com/pistisAI/pistisai-app/issues/1340)). A merge to `main` deploys nothing.

```text
push to main
  -> tests, analysis and the web build in test.yml (no deploy)

dispatch "Auto Version Bump" (owner or Zoid decides to release)
  -> pushes tag vX.Y.Z+BUILD
     -> Web Deploy        (tag push)
     -> Backend Deploy    (tag push)
     -> Desktop Build     (tag push)
     -> Mobile Build      (tag push)
```

- **Web Deploy** and **Backend Deploy** run on a push of a `v*` tag, or on `workflow_dispatch` whose ref is a tag. A dispatch on a branch fails in its first job.
- Each starts by checking the tag against `assets/version.json` and `pubspec.yaml` with `scripts/release/release_version.py resolve`. They must agree, and no other release tag may have an equal or higher build number.
- The job that publishes the production image tags (`build_and_push` in Web Deploy, `build_images` in Backend Deploy) uses the GitHub Environment `production`. It waits there for approval. `deploy_dokploy` and `purge_cache` need that job, so nothing reaches Dokploy or Cloudflare before the approval.
- `deploy_dokploy` calls `scripts/ci/trigger_dokploy_deploy.sh` ([#1056](https://github.com/pistisAI/pistisai-app/issues/1056)). `purge_cache` waits until the host serves the new version, then purges the whole Cloudflare zone. The deploy fails if the purge fails.
- Backend Deploy no longer follows Web Deploy through `workflow_run`. The two start from the same tag and are approved separately.
- A tag build of the backend builds all three images. Web builds the image from the tagged commit.

## One-time setup: the `production` environment

The environment and its reviewers are repository settings that only the owner can change. Until it exists, GitHub creates an environment with no reviewers on the first run, which would not gate anything.

1. Repository **Settings** > **Environments** > **New environment**, name it exactly `production`.
2. Tick **Required reviewers** and add at least one reviewer. Tick **Prevent self-review** if the person pushing the tag must not approve their own deploy.
3. Under **Deployment branches and tags**, choose **Selected branches and tags** and add the tag pattern `v*`. Do not add `main`.
4. Leave **Wait timer** off unless a delay is wanted. Do not add environment secrets: the deploy secrets stay repository secrets (their names are in [Dokploy](../../deployment/DOKPLOY.md)).
5. Check on the first real release: both deploy runs must stop at **Review deployments** before any image is pushed.

## Releasing

1. Run **Auto Version Bump** (`workflow_dispatch`). It pushes `vX.Y.Z+BUILD`.
2. Open the Web Deploy and Backend Deploy runs for that tag and choose **Review deployments** > `production` > **Approve and deploy**.
3. Watch `deploy_dokploy` and `purge_cache` finish. The public site and backend report the new version once the purge step passes.

## Rolling back

Go forward, not back. The release check refuses a tag whose build number is not the highest, so re-running an older tag fails by design.

1. Revert the faulty change in a pull request to `main`.
2. Run **Auto Version Bump** again to cut a new, higher tag, and approve its deploy as above.

If a deploy is wrong and a new tag is too slow, reject the pending `production` approval to stop a release that has not started. A deploy that already ran cannot be cancelled by the workflow; the owner decides how to proceed, and no one deploys by hand (AGENTS.md).

Manual override: `gh workflow run "🌐 Web Deploy" --ref vX.Y.Z+BUILD` (the highest tag only).
