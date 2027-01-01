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
# Exit codes: 0 ready; 1 not ready before the deadline; 2 usage error.
set -euo pipefail

TAG="${1:?usage: wait_for_release_assets.sh <tag> [timeout-seconds]}"
TIMEOUT="${2:-3300}"
POLL_SECONDS="${POLL_SECONDS:-15}"
REPO="${GITHUB_REPOSITORY:-pistisAI/pistisai-app}"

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

while :; do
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
