#!/usr/bin/env bash
# Reproduce the park-and-resume spike (plan WP-14a, issue #1351).
#
# Installs the pinned Hermes into a venv if there is none (same script the app
# and CI use), then runs the experiment. No model key and no network beyond
# the package download are needed: a scripted stub stands in for the model.
#
# Usage: scripts/spikes/approval/run_spike.sh [--venv DIR] [--out DIR]
#                                             [--idle-seconds N] [--controls]
#   --venv          Hermes venv (default: $TMPDIR/approval-spike-venv)
#   --out           evidence directory (default: $TMPDIR/approval-spike-out)
#   --idle-seconds  keep Hermes and the app dead this long before restarting
#                   (330 shows a request outliving Hermes' own timeouts)
#   --controls      also run the in-hook wait control (about 45 s)
#   --control-seconds  length of that in-hook wait (default 40; 330 crosses 300 s)
set -euo pipefail

root="$(cd "$(dirname "$0")/../../.." && pwd)"
tmp="${TMPDIR:-/tmp}"
venv="$tmp/approval-spike-venv"
out="$tmp/approval-spike-out"
extra=()

while [ $# -gt 0 ]; do
  case "$1" in
    --venv) venv="${2:?--venv needs a directory}"; shift 2 ;;
    --out) out="${2:?--out needs a directory}"; shift 2 ;;
    --idle-seconds) extra+=(--idle-seconds "${2:?--idle-seconds needs a number}"); shift 2 ;;
    --control-seconds) extra+=(--control-seconds "${2:?--control-seconds needs a number}"); shift 2 ;;
    --controls) extra+=(--controls); shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [ ! -x "$venv/bin/hermes" ]; then
  bash "$root/scripts/hermes/install-hermes.sh" --venv "$venv"
else
  bash "$root/scripts/hermes/install-hermes.sh" --venv "$venv" --verify-only
fi

exec python3 "$root/scripts/spikes/approval/run_spike.py" --venv "$venv" --out "$out" "${extra[@]}"
