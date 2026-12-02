#!/usr/bin/env bash
# Stop the Hermes gateway started by start-hermes.sh and remove its throwaway
# home (which holds the model key when one was configured).
# Usage: scripts/hermes/stop-hermes.sh --state-dir DIR
set -euo pipefail
state=""
while [ $# -gt 0 ]; do
  case "$1" in
    --state-dir) state="${2:?--state-dir needs a directory}"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
[ -n "$state" ] || { echo "--state-dir DIR is required" >&2; exit 2; }
if [ -f "$state/env" ]; then
  pid="$(sed -n 's/^HERMES_PID=//p' "$state/env")"
  if [ -n "$pid" ]; then
    kill "$pid" 2>/dev/null || true
    for _ in 1 2 3 4 5; do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
  fi
fi
rm -rf "$state/hermes-home" "$state/env"
