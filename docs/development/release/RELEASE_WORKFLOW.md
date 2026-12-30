# Pistisai Release Workflow

## Overview

This document provides the complete, tested workflow for creating Pistisai releases. Follow these steps exactly to ensure successful releases with all assets properly uploaded.

> **Verified against code / policy (2026-11-28):** image builds and publishes run **only** through GitHub Actions (`.github/workflows/deploy-web.yml`, `.github/workflows/deploy-backend.yml`). Each workflow asks Dokploy to deploy the new image (`deploy_dokploy`), waits until the host serves that version, then runs a full-zone Cloudflare cache purge (`purge_cache`). There is no manual VPS/SSH deploy step. The old VPS sections below are retained as historical reference and are labelled as such.

## Prerequisites

### Required Tools

- [x] **PowerShell 5.1+** (Windows) or **PowerShell Core 7+** (cross-platform)
- [x] **Flutter SDK** (latest stable version)
- [x] **Git** with repository access
- [x] **GitHub CLI** (`gh`) installed and authenticated
- [x] **GitHub Actions** deploy workflows available (no manual VPS/SSH access is used)

### Authentication Setup

```bash
# Authenticate GitHub CLI (one-time setup)
gh auth login

# Verify authentication
gh auth status
```

### Environment Verification

```powershell
# Run this before starting any release
.\scripts\powershell\version_manager.ps1 get
flutter doctor
gh auth status
git status
```

## Release Workflow Steps

### Step 1: Pre-Release Preparation

1. **Ensure Clean Working Directory**:

   ```bash
   git status
   # Should show "working tree clean"
   ```

2. **Verify Current Version**:

   ```powershell
   .\scripts\powershell\version_manager.ps1 get
   ```

3. **Test Build Locally**:

   ```powershell
   .\scripts\powershell\Build-GitHubReleaseAssets.ps1 -Clean
   ```

### Step 2: Version Management

1. **Update Version Number**:

   ```powershell
   # For new major/minor release
   .\scripts\powershell\version_manager.ps1 set X.Y.Z
   
   # Example for v1.5.60
   .\scripts\powershell\version_manager.ps1 set 1.5.60
   ```

2. **Verify Version Update**:

   ```powershell
   .\scripts\powershell\version_manager.ps1 get
   # Check that all files are updated consistently
   ```

### Step 3: Build Release Assets

1. **Clean Build with Asset Creation**:

   ```powershell
   .\scripts\powershell\Build-GitHubReleaseAssets.ps1 -Clean
   ```

2. **Verify Build Output**:

   ```powershell
   Get-ChildItem dist\windows\Pistisai-*.zip*
   # Should show both .zip and .sha256 files
   ```

### Step 4: Create GitHub Release

> **Release gate:** the release may not be tagged (and `create_github_release.sh`
> will refuse to publish) until the five Tier B workflows are green on the
> tag's commit. Tier B workflows are intentionally off every-PR CI and live on
> nightly + release-tag triggers only:
>
> - `.github/workflows/full-suite.yml` — Q95 full Flutter suite (every
>   `test/**/*_test.dart`), ~30 min cold-cache; required by #1639.
> - `.github/workflows/desktop-e2e.yml` — J6, ~25 min cold-cache.
> - `.github/workflows/visual-regression-device.yml` — device visual leg, ~25 min.
> - `.github/workflows/acceptance-real-hermes.yml` — real-Hermes acceptance legs.
> - `.github/workflows/clean-install.yml` — clean install of the published
>   Linux artifact and the Windows installer; on a run it drives the
>   onboarding-to-chat path and sends one probe to a loopback fake Hermes
>   (not yet run at the time of writing), required by #1638.
>
> Verify before tagging (one line per workflow, status success):
>
> ```bash
> gh run list --commit <sha> --workflow full-suite.yml
> gh run list --commit <sha> --workflow desktop-e2e.yml
> gh run list --commit <sha> --workflow visual-regression-device.yml
> gh run list --commit <sha> --workflow acceptance-real-hermes.yml
> gh run list --commit <sha> --workflow clean-install.yml
> ```
>
> Or, equivalently, run the bundled verifier (it polls for up to 60 min and
> exits 0 only when all five are green; a finished red leg fails it at once):
>
> ```bash
> scripts/release/verify_tier_b.sh <tag-commit-sha>
> ```
>
> `create_github_release.sh` calls this verifier by default. It refuses to
> push the tag, create the GitHub release, or upload assets unless the gate
> is green. To override (you almost never want this) pass `--skip-tier-b`.

> ### Q95 item 3 — clean install: what CI proves, and what stays witnessed
>
> The clean-install leg proves one thing precisely: the **published release
> artifact**, installed on a clean runner (fresh `ubuntu-24.04` /
> `windows-latest`, throwaway `HOME`/`XDG`), installs, launches, reaches chat,
> and sends one probe message that the loopback fake Hermes logs. A failure
> fails the job, and the release gate refuses to publish while the leg is
> missing or red (`verify_tier_b.sh` exits 2).
>
> It does not prove a clean install on real hardware. CI runners are not the
> validated machines: driver and edge-case behaviour on real Linux and real
> Windows hardware is a different claim, and Q95 item 3 requires it. The
> residual is tracked as witnessed evidence, per validated OS (Linux, Windows;
> macOS is not validated and is not in the gate):
>
> - one witnessed clean install on real Linux hardware;
> - a Windows VM clean install of the published artifact, witnessed by an
>   agent, counts as the real-machine evidence for Windows (owner decision of
>   2026-12-20); there is no separate manual Windows slot;
> - each recorded on the release issue (or its PR) as one line — `command`,
>   `commit`, `result`, and the date;
> - the CI leg and the witnessed install are not the same evidence. CI proves
>   the shipped installer produces a running app that reaches chat on a clean
>   runner; the witness covers real hardware or a real VM. A green CI leg does
>   not close Q95 item 3 on its own, and the gap is stated here so it is not
>   read as if it did.
>
> Status as of 2026-12-24 (#1638): the CI legs are defined and regression-tested
> but have not run on a GitHub runner, and the Windows VM witness has not been run
> or recorded. This change lands the automation half only; Q95 item 3 stays open
> until both witnessed installs exist.

1. **Create Release via GitHub CLI**:

   ```bash
   # scripts/release/create_github_release.sh will:
   #   1. resolve the commit the tag will point at
   #   2. wait for the five Tier B workflows (incl. the Q95 full suite) to be green on that commit
   #   3. push the tag and create the GitHub release with the assets
   ./scripts/release/create_github_release.sh
   ```

### Step 5: Upload Assets to GitHub Release

**Option A: Integrated Build + Upload (Recommended)**

```powershell
# Build and upload in one step
.\scripts\powershell\Build-GitHubReleaseAssets.ps1 -Clean -UploadToGitHub -ReleaseId <release-id>
```

**Option B: Separate Upload**

```powershell
# Upload to existing release
.\scripts\powershell\Upload-GitHubReleaseAssets.ps1 -ReleaseId <release-id>
```

**Option C: GitHub CLI Upload**

```bash
# Upload specific files
gh release upload v1.5.60 dist/windows/Pistisai-1.5.60-portable.zip
gh release upload v1.5.60 dist/windows/Pistisai-1.5.60-portable.zip.sha256
```

### Step 6: Commit and Push Changes

1. **Commit Version Changes**:

   ```bash
   git add .
   git commit -m "Release v1.5.60: [Brief description of main features]
   
   - [Feature 1 description]
   - [Feature 2 description]
   - Update version to 1.5.60+182"
   ```

2. **Push to Repository**:

   ```bash
   git push origin main
   ```

### Step 7: Deploy via GitHub Actions (not manual VPS)

> **Verified against code / policy:** image builds and publishes run only through `.github/workflows/deploy-web.yml` and `.github/workflows/deploy-backend.yml`, triggered from `main`. No SSH/VPS step exists or is permitted; the manual VPS instructions that followed this heading were removed.

1. **Push the release commit to `main`** (Step 6) — the image-build workflows run automatically; `deploy-web.yml` purges the full Cloudflare zone after publishing, and the host must still pull the new image (`docker compose up -d`).

2. **Verify the deployment** from the Actions run and the public version endpoint:

   ```bash
   gh run list --workflow=deploy-web.yml --limit 3
   curl -s https://app.example.com/version.json
   # Should show the new version number
   ```

### Step 8: Post-Release Verification

1. **Verify GitHub Release**:
   - [ ] Release page accessible
   - [ ] Assets downloadable
   - [ ] Release notes complete
   - [ ] Version tags correct

2. **Verify GitHub Actions Deployment**:
   - [ ] `deploy-web.yml` / `deploy-backend.yml` image builds succeeded (`deploy-web.yml` also completed its full-zone Cloudflare cache purge)
   - [ ] Application accessible at example.com
   - [ ] Version number updated
   - [ ] New features functional

3. **Test Download and Installation**:
   - [ ] Download ZIP package
   - [ ] Verify SHA256 checksum
   - [ ] Test application startup
   - [ ] Verify new features work

## Error Handling

### Common Issues and Solutions

#### GitHub CLI Not Authenticated

```bash
# Error: authentication required
gh auth login
gh auth refresh
```

#### Asset Upload Fails

```powershell
# Retry with standalone upload script
.\scripts\powershell\Upload-GitHubReleaseAssets.ps1 -ReleaseId <id>
```

#### Build Fails

```powershell
# Clean everything and retry
flutter clean
flutter pub get
.\scripts\powershell\Build-GitHubReleaseAssets.ps1 -Clean
```

#### GitHub Actions Deployment Fails

```bash
# Inspect the failing run and its logs (deploys are Actions-only)
gh run list --workflow=deploy-web.yml --limit 5
gh run view <run-id> --log-failed
# Fix the cause on main and let the workflow re-run; never deploy manually over SSH
```

### Rollback Procedures

#### Rollback GitHub Release

```bash
# Delete release if needed
gh release delete v1.5.60 --yes

# Or mark as pre-release
gh release edit v1.5.60 --prerelease
```

#### Rollback Deployment

```bash
# Revert the release commit on main via a normal PR (never force-push main)
# The deploy workflows then run against the reverted main automatically.
gh run list --workflow=deploy-web.yml --limit 5
```

## Quality Checklist

### Pre-Release Checklist

- [ ] All tests passing
- [ ] Documentation updated
- [ ] Version numbers consistent
- [ ] Build artifacts verified
- [ ] GitHub CLI authenticated
- [ ] **Tier B release gate green on the tag's commit** —
      `scripts/release/verify_tier_b.sh <tag-commit-sha>` exits 0
      (the five Tier B workflows each report at least one push/schedule run
      with `status: success` on `<sha>`, including the Q95 full Flutter
      suite). See Step 4 above.

### Release Checklist

- [ ] GitHub release created
- [ ] Assets uploaded successfully
- [ ] Release notes comprehensive
- [ ] Version committed and pushed
- [ ] GitHub Actions deployment successful

### Post-Release Checklist

- [ ] Download links functional
- [ ] Application starts correctly
- [ ] New features working
- [ ] Version displayed correctly
- [ ] No critical issues reported

## Automation Opportunities

### Future Improvements

1. **GitHub Actions Workflow**: Automate entire release process
2. **Automated Testing**: Run tests before release creation
3. **Multi-Platform Builds**: Automate Linux package creation
4. **Release Notes Generation**: Auto-generate from commit messages
5. **Deployment Verification**: Automated post-deployment testing

### Monitoring

- Set up alerts for failed deployments
- Monitor download statistics
- Track user feedback on new releases
- Monitor application performance post-release

## Contact and Support

For questions about the release process:

- Check this documentation first
- Review post-mortem documents for known issues
- Create GitHub issue for process improvements
- Update this documentation when process changes
