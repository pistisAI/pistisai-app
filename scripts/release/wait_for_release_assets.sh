#!/usr/bin/env bash
# Wait until a GitHub release exists and its Linux + Windows installers are
# fully uploaded (issue #1638). build-desktop.yml takes ~20-35 minutes to build
# before it creates the draft and uploads assets, and clean-install.yml starts
# on the same tag push, so it must not download a half-uploaded release.
#
#   scripts/release/wait_for_release_assets.sh <tag> [timeout-seconds]
#
# Ready means: the release exists; every attached asset is uploaded with
# size > 0 (not ncipollo/release-action's "starter" state); at least one Linux
# installer (*.deb / *.AppImage) and one Windows installer (*Setup.exe /
# *portable.zip) is present.
#
# Fail fast: unless CHECK_DESKTOP_WORKFLOW=0, a completed build-desktop.yml run
# for the tag with conclusion failure/cancelled exits 1 immediately instead of
# waiting out the timeout. If `gh run list` itself fails, the check is ignored.
#
# Exit codes: 0 ready; 1 not ready before the deadline (or desktop build failed);
# 2 usage error.
set -euo pipefail

TAG="${1:?usage: wait_for_release_assets.sh <tag> [timeout-seconds]}"
TIMEOUT="${2:-3300}"
POLL_SECONDS="${POLL_SECONDS:-15}"
REPO="${GITHUB_REPOSITORY:-pistisAI/pistisai-app}"
CHECK_DESKTOP_WORKFLOW="${CHECK_DESKTOP_WORKFLOW:-1}"

if ! [[ "$TIMEOUT" =~ ^[0-9]+$ ]]; then
  echo "::error::timeout must be seconds, got '$TIMEOUT'" >&2
  exit 2
fi

deadline=$(( $(date +%s) + TIMEOUT ))
reason="release not found"

# Prints "ready" or a reason the release is not ready yet.
evaluate() {
  jq -r '
    (.assets // []) as $a
    | ([$a[] | select(((.state // "uploaded") != "uploaded") or ((.size // 0) <= 0)) | .name]) as $bad
    | ([$a[] | select(.name | test("(\\.deb|\\.appimage)$"; "i"))] | length) as $linux
    | ([$a[] | select(.name | test("(setup\\.exe|portable\\.zip)$"; "i"))] | length) as $win
    | if ($bad | length) > 0 then "assets still uploading or empty: " + ($bad | join(", "))
      elif $linux == 0 then "no Linux installer (.deb/.AppImage) yet"
      elif $win == 0 then "no Windows installer (Setup.exe/portable.zip) yet"
      else "ready" end'
}

# Exits 1 when the desktop build for $TAG already failed or was cancelled.
# Any gh/jq failure or empty result is ignored (fall back to polling).
check_desktop_workflow() {
  [ "$CHECK_DESKTOP_WORKFLOW" != "0" ] || return 0
  local runs info status conclusion id url
  runs=$(gh run list --repo "$REPO" --workflow build-desktop.yml --branch "$TAG" \
    --limit 1 --json status,conclusion,databaseId,url 2>/dev/null) || return 0
  info=$(printf '%s' "$runs" | jq -r '.[0] // empty | [.status, .conclusion, (.databaseId // ""), (.url // "")] | @tsv' 2>/dev/null) || return 0
  [ -n "$info" ] || return 0
  IFS=$'\t' read -r status conclusion id url <<<"$info"
  if [ "$status" = "completed" ] && { [ "$conclusion" = "failure" ] || [ "$conclusion" = "cancelled" ]; }; then
    echo "::error::build-desktop.yml run ${id} for $TAG ended with ${conclusion} (${url}); not waiting for release assets" >&2
    exit 1
  fi
  return 0
}

while :; do
  check_desktop_workflow
  if json=$(gh release view "$TAG" --repo "$REPO" --json assets 2>/dev/null); then
    reason=$(printf '%s' "$json" | evaluate 2>/dev/null || echo "could not parse release assets")
    if [ "$reason" = "ready" ]; then
      echo "release $TAG has its Linux and Windows installers uploaded (draft or published)"
      exit 0
    fi
  else
    reason="release not found"
  fi

  if [ "$(date +%s)" -ge "$deadline" ]; then
    echo "::error::release $TAG not ready within ${TIMEOUT}s ($reason)" >&2
    exit 1
  fi
  echo "waiting for release $TAG: $reason"
  sleep "$POLL_SECONDS"
done
