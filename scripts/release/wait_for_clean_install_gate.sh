#!/usr/bin/env bash
# Wait for the clean-install leg on a commit and exit non-zero unless it is
# green. build-desktop.yml calls it before publishing a draft release, so a
# release cannot publish while the Q95 clean-install gate is red, cancelled,
# or has not run on that commit (issue #1638).
#
#   scripts/release/wait_for_clean_install_gate.sh <sha> [timeout-seconds]
#
# Exit codes: 0 the leg is green; 1 red/cancelled, or no green leg in time.
set -euo pipefail

SHA="${1:?usage: wait_for_clean_install_gate.sh <sha> [timeout-seconds]}"
TIMEOUT="${2:-3600}"
WORKFLOW="clean-install.yml"
POLL_SECONDS="${POLL_SECONDS:-15}"

if ! [[ "$TIMEOUT" =~ ^[0-9]+$ ]]; then
  echo "::error::timeout must be seconds, got '$TIMEOUT'" >&2
  exit 2
fi

deadline=$(( $(date +%s) + TIMEOUT ))

while :; do
  # Newest non-workflow_dispatch run: a manual dispatch proves nothing about
  # the tagged commit. Stubs/runs without .event count as push; without
  # .status, a non-empty conclusion counts as completed.
  conclusion=$(gh run list --workflow "$WORKFLOW" --commit "$SHA" --limit 20 \
    --json event,status,conclusion \
    --jq '[.[] | select((.event // "push") != "workflow_dispatch")][0]
          | if . == null then empty
            elif (.status // (if ((.conclusion // "") != "" and .conclusion != "in_progress") then "completed" else "in_progress" end)) != "completed" then empty
            else (.conclusion // empty) end' 2>/dev/null || true)
  last="none"
  if [ -n "$conclusion" ]; then
    last="$conclusion"
  fi

  case "$last" in
    success)
      echo "clean-install leg ($WORKFLOW @ ${SHA:0:12}): success"
      exit 0
      ;;
    failure|cancelled|timed_out|action_required|stale)
      echo "::error::clean-install leg ($WORKFLOW @ ${SHA:0:12}) is '$last'; refusing to publish"
      exit 1
      ;;
  esac

  if [ "$(date +%s)" -ge "$deadline" ]; then
    echo "::error::clean-install leg has not reported within ${TIMEOUT}s (last: '$last'); refusing to publish"
    exit 1
  fi
  sleep "$POLL_SECONDS"
done