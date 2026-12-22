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
- The job that publishes the production image tags (`build_and_push` in Web Deploy, `build_images` in Backend Deploy) uses the GitHub Environment `production`. That environment has no required reviewer: its only protection is a deployment tag policy that admits `v*` and nothing else. A release tag therefore deploys web and backend immediately, in the same push that builds the desktop and mobile apps, so the app and the site are always the same version. `deploy_dokploy` and `purge_cache` need that job, so nothing reaches Dokploy or Cloudflare unless the image build succeeded.
- `deploy_dokploy` calls `scripts/ci/trigger_dokploy_deploy.sh` ([#1056](https://github.com/pistisAI/pistisai-app/issues/1056)). `purge_cache` waits until the host serves the new version, then purges the whole Cloudflare zone. The deploy fails if the purge fails.
- Backend Deploy no longer follows Web Deploy through `workflow_run`. The two start from the same tag push and run in parallel.
- A tag build of the backend builds all three images. Web builds the image from the tagged commit.

## One-time setup: the `production` environment

The environment and its policy are repository settings that only the owner can change.

1. Repository **Settings** > **Environments** > **New environment**, name it exactly `production`.
2. Leave **Required reviewers** empty. A release tag deploys without a manual approval (owner decision, 3 December 2026): the release is the gate, and a human click between the tag and the site is what made the app and the web drift out of alignment.
3. Under **Deployment branches and tags**, choose **Selected branches and tags** and add the tag pattern `v*`. Do not add `main`. This is the only protection the environment carries.
4. Leave **Wait timer** off. Do not add environment secrets: the deploy secrets stay repository secrets (their names are in [Dokploy](../../deployment/DOKPLOY.md)).
5. Check on the first real release: both deploy runs must start their image build without stopping at **Review deployments**, and a dispatch on a branch must still fail in its first job.

## Tier A / Tier B CI split (owner decision, 2026-12-04)

CI is split into two tiers so a test we do not rely on does not slow every PR:

- **Tier A (every-PR, fast):** analyze, unit tests, smoke, J3 Triage vs real IMAP (`triage-real-imap.yml`), and the fast headless acceptance tests J2 / J4 / J5.
- **Tier B (nightly canary + release tag, NOT every PR):**
  - `full-suite.yml` — Q95 full Flutter suite (every `test/**/*_test.dart`), on the release tag push.
  - `desktop-e2e.yml` — J6, ~25 min cold-cache.
  - `visual-regression-device.yml` — device visual leg, ~25 min.
  - `acceptance-real-hermes.yml` — real-Hermes acceptance legs.
  - `clean-install.yml` — clean install of the published Linux artifact
    (proved to reach chat and send a probe message) and the Windows installer
    (proved to reach chat and send the same probe), #1638.

  These five workflows have no `pull_request` trigger. They run on `schedule`
  (staggered 01:01, 03:05, 04:17 UTC) and on the release tag push
  (`push: tags: v*`). `workflow_dispatch` remains for ad-hoc runs. The
  internal relevance gate in `desktop-e2e.yml` is kept — on schedule and tag
  push there is no PR diff, the gate falls through to the heavy job.

**Tier B is the release gate.** The release may not be tagged (and
`scripts/release/create_github_release.sh` will refuse to publish) until all
five Tier B workflows are green on the tag's commit, including the Q95 full
Flutter suite (#1639). Verify with
`scripts/release/verify_tier_b.sh <tag-commit-sha>`, or directly:

```bash
gh run list --commit <sha> --workflow full-suite.yml
gh run list --commit <sha> --workflow desktop-e2e.yml
gh run list --commit <sha> --workflow visual-regression-device.yml
gh run list --commit <sha> --workflow acceptance-real-hermes.yml
```

Each row's `status` must be `completed` and `conclusion` must be `success`.
See [RELEASE_WORKFLOW](../../development/release/RELEASE_WORKFLOW.md) for the
full release steps.

## Releasing

1. Run **Auto Version Bump** (`workflow_dispatch`) on a green `main`. It pushes `vX.Y.Z+BUILD`.
2. Nothing else to approve: the same tag push builds Desktop, Mobile, Web and Backend.
3. Watch `deploy_dokploy` and `purge_cache` finish. The public site and backend report the new version once the purge step passes.

## Rolling back

Go forward, not back. The release check refuses a tag whose build number is not the highest, so re-running an older tag fails by design.

1. Revert the faulty change in a pull request to `main`.
2. Run **Auto Version Bump** again to cut a new, higher tag, and approve its deploy as above.

A deploy that already ran cannot be cancelled by the workflow; the owner decides how to proceed, and no one deploys by hand (AGENTS.md). Because there is no approval step left, the only stop before production is the image build itself: cut the next tag only on a green `main`, and treat a bad release as a new tag, not a hand edit.

Manual override: `gh workflow run "🌐 Web Deploy" --ref vX.Y.Z+BUILD` (the highest tag only).
