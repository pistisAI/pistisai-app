#!/usr/bin/env bash
# Clean-install gate entry point for a published Pistisai desktop release
# (issue #1638 / Q95 item 3).
#
#   scripts/release/clean_install_test.sh <sha> linux [--tag vX.Y.Z+N] [--keep]
#   scripts/release/clean_install_test.sh <sha> windows [--tag vX.Y.Z+N]
#
# Installs the PUBLISHED release asset (never a dev build) from a clean
# environment: Linux reaches chat through a loopback fake Hermes and proves
# the fake received the probe message; Windows installs silently and proves
# the app window comes up. Any failure exits non-zero, so the CI job fails.
#
# <sha> is resolved to the newest v* release tag pointing at it; pass --tag
# to skip that lookup. Linux runs under a private virtual display (xvfb-run,
# never the caller's desktop :0) and needs xdotool.
#
# Exit codes: 0 pass, 1 leg failed, 2 usage/tag resolution error.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PY="$ROOT/scripts/release/clean_install_test.py"
EVIDENCE_DIR="${CLEAN_INSTALL_EVIDENCE_DIR:-$ROOT/build/clean-install}"

usage() {
  cat <<'USAGE' >&2
Usage: clean_install_test.sh <sha|tag> <linux|windows> [--tag <tag>] [--keep]

  <sha>     commit the release tag points at (resolved to a v* tag)
  <os>      linux | windows
  --tag     release tag to install (skips the sha -> tag lookup)
  --validate-source-tag  require tag version/build to match checked-out source
  --validate-tag-commit  require tag commit and source metadata to match <sha>
  --keep    keep the install/temp directory for inspection
USAGE
}

[[ $# -ge 2 ]] || { usage; exit 2; }
REF="$1"
OS="$2"
shift 2

TAG_ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --tag)  TAG_ARGS+=(--tag "$2"); shift 2 ;;
    --validate-source-tag) TAG_ARGS+=(--validate-source-tag); shift ;;
    --validate-tag-commit) TAG_ARGS+=(--validate-tag-commit); shift ;;
    --keep) TAG_ARGS+=(--keep); shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "::error::unknown option: $1" >&2; usage; exit 2 ;;
  esac
done

case "$OS" in
  linux|windows) ;;
  *) echo "::error::os must be linux or windows, got '$OS'" >&2; exit 2 ;;
esac

if [[ "$OS" == "windows" ]]; then
  PY_BIN="${PYTHON:-python}"
else
  PY_BIN="${PYTHON:-python3}"
fi
command -v "$PY_BIN" >/dev/null 2>&1 || {
  echo "::error::$PY_BIN is required to run the clean-install check" >&2
  exit 2
}

mkdir -p "$EVIDENCE_DIR"
EVIDENCE="$EVIDENCE_DIR/evidence-${OS}.json"

common=(--sha "$REF" --os "$OS" --evidence "$EVIDENCE" "${TAG_ARGS[@]}")

if [[ "$OS" == "linux" ]]; then
  command -v xvfb-run >/dev/null 2>&1 || {
    echo "::error::xvfb-run is required for the Linux leg (run under a virtual display)" >&2
    exit 1
  }
  command -v xdotool >/dev/null 2>&1 || {
    echo "::error::xdotool is required for the Linux leg" >&2
    exit 1
  }
  if [[ -n "${DISPLAY:-}" ]]; then
    echo "::warning::ignoring inherited DISPLAY; starting a private Xvfb for clean-install GUI work" >&2
  fi
  exec env -u DISPLAY -u WAYLAND_DISPLAY -u WAYLAND_SOCKET -u XDG_RUNTIME_DIR \
    -u DBUS_SESSION_BUS_ADDRESS -u SESSION_MANAGER -u XAUTHORITY -u GDK_BACKEND \
    xvfb-run -a -s "-screen 0 1280x900x24" "$PY_BIN" "$PY" "${common[@]}"
fi

exec "$PY_BIN" "$PY" "${common[@]}"