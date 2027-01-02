#!/usr/bin/env bash
# Journey J1 (#1332) — headless witness for the setup wizard.
#
# Drives the shipped Linux AppImage of Pistisai under Xvfb + xdotool + a
# throwaway gnome-keyring, walks the wizard Welcome -> What is this
# computer -> This device -> Install Hermes -> Connect -> Connection
# test -> Hermes package -> Completion -> chat hub, captures one PNG per
# step, and writes a per-step PASS/FAIL table to the job summary.
#
# The job fails when the wizard never reaches the chat hub (or the
# "Ready. Hermes X.Y.Z is running on this computer" line on the Completion
# step), or when a step screenshot is blank/empty (the screen froze or the
# wizard never advanced).
#
# Coordinates and behaviour are tuned for a 1280x800 virtual display and
# proven in the pi2 container 2026-12-15 (the standalone witness there
# surfaced a real regression where the Install button does not respond
# to clicks — see j1-witness-153/RESULT.md). On a 1280x800 display the
# observed click targets are: Next ≈ (951,769), Back ≈ (326,769),
# 'Install Hermes 1.0.0' button ≈ (136,254), 'Save and Continue' ≈ (640,375).
#
# Usage: scripts/acceptance/j1_witness.sh --appimage PATH [--work DIR]
#                                          [--hard-cap SECONDS]
#                                          [--display N]
#
# This is the orchestrator that .github/workflows/j1-witness.yml calls.
# The actual click + screenshot loop lives in j1_witness_drive.py so the
# step table and screenshot blank-check can be unit-tested on a dev box.

set -uo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"

usage() {
  sed -n '2,/^set -uo/p' "$0" | sed -e '$d' -e 's/^# \{0,1\}//'
  exit "${1:-0}"
}

appimage=""
work="${TMPDIR:-/tmp}/pistisai-j1-witness"
hard_cap=1800
display_num=99
while [ $# -gt 0 ]; do
  case "$1" in
    --appimage)  appimage="${2:?--appimage needs a path}"; shift 2 ;;
    --work)      work="${2:?--work needs a directory}"; shift 2 ;;
    --hard-cap)  hard_cap="${2:?--hard-cap needs seconds}"; shift 2 ;;
    --display)   display_num="${2:?--display needs an X display number}"; shift 2 ;;
    -h|--help)   usage 0 ;;
    *) echo "unknown argument: $1" >&2; usage 2 ;;
  esac
done

[ -n "$appimage" ] || { echo "FAIL: --appimage PATH is required" >&2; usage 2; }
[ -x "$appimage" ] || { echo "FAIL: AppImage not executable: $appimage" >&2; exit 2; }

if [ -e "$work" ] && [ -n "$(ls -A "$work" 2>/dev/null)" ]; then
  echo "FAIL: --work $work is not empty; the witness needs a fresh directory" >&2
  exit 2
fi
mkdir -p "$work/screens" "$work/logs"
work="$(cd "$work" && pwd)"
screens="$work/screens"
logs="$work/logs"

export DISPLAY=":$display_num"

mono() { python3 -I -c 'import time; print(f"{time.monotonic():.3f}")'; }
elapsed() { awk -v a="$1" -v b="$2" 'BEGIN{printf "%.1f", b-a}'; }
group() { if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::group::$1"; else echo "== $1"; fi; }
endgroup() { if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::endgroup::"; fi; }

t_start="$(mono)"
cap_left() { awk -v s="$t_start" -v n="$(mono)" -v c="$hard_cap" 'BEGIN{r=c-(n-s); if (r<1) r=1; printf "%d", r}'; }

cleanup() {
  if [ -n "${app_pid:-}" ] && kill -0 "$app_pid" 2>/dev/null; then
    kill "$app_pid" 2>/dev/null || true
    sleep 1
    kill -9 "$app_pid" 2>/dev/null || true
  fi
  if [ -n "${xvfb_pid:-}" ] && kill -0 "$xvfb_pid" 2>/dev/null; then
    kill "$xvfb_pid" 2>/dev/null || true
  fi
  if [ -n "${dbus_pid:-}" ] && kill -0 "$dbus_pid" 2>/dev/null; then
    kill "$dbus_pid" 2>/dev/null || true
  fi
}
trap cleanup EXIT

# ---- helpers ----------------------------------------------------------------

require_tool() {
  command -v "$1" >/dev/null 2>&1 || { echo "FAIL: $1 is not on PATH" >&2; exit 1; }
}
require_tool xdotool
require_tool import
require_tool tesseract
require_tool dbus-run-session
require_tool gnome-keyring-daemon
require_tool Xvfb
require_tool python3

# Force the X11 path: the GTK app must render on Xvfb, never on a Wayland
# socket that may leak in from the runner session.
unset WAYLAND_DISPLAY
export GDK_BACKEND=x11

# ---- Xvfb -------------------------------------------------------------------

group "Start Xvfb on :$display_num"
Xvfb ":$display_num" -ac -screen 0 1280x800x24 -nolisten tcp >"$logs/xvfb.log" 2>&1 &
xvfb_pid=$!
# Give Xvfb a moment to come up before any client connects.
for _ in $(seq 1 50); do
  if xdpyinfo -display ":$display_num" >/dev/null 2>&1; then break; fi
  sleep 0.1
done
xdpyinfo -display ":$display_num" >/dev/null 2>&1 \
  || { echo "FAIL: Xvfb did not come up on :$display_num" >&2; cat "$logs/xvfb.log" >&2; exit 1; }
endgroup

# ---- throwaway app data + keyring -------------------------------------------
#
# The wizard opens only on a clean app data folder, and the app refuses to
# read its encrypted DB without an OS keyring seed (libsecret). On a CI
# runner there is no keyring, so we run the AppImage inside a private
# D-Bus session with a throwaway unlocked gnome-keyring — same recipe as
# scripts/run_acceptance_real_hermes.sh, the proven path the wizard UI
# journey uses.

app_data="$(mktemp -d)"
export XDG_DATA_HOME="$app_data"
export XDG_CONFIG_HOME="$app_data/config"
export XDG_CACHE_HOME="$app_data/cache"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME"

# PISTISAI_LOCAL_BRAIN_KEY is the throwaway seed for the encrypted DB
# (lib/database/local_brain_key_store.dart). Same generator the existing
# acceptance runner uses; printed nowhere.
PISTISAI_LOCAL_BRAIN_KEY="$(od -An -tx1 -N32 /dev/urandom | tr -d ' \n')"
export PISTISAI_LOCAL_BRAIN_KEY

KEYRING_UNLOCK="$(od -An -tx1 -N16 /dev/urandom | tr -d ' \n')"
export KEYRING_UNLOCK

# Wrap a single command in a private D-Bus session whose secrets service
# is an unlocked throwaway gnome-keyring. Everything inside this wrapper
# sees a keyring but nothing outside it does.
in_keyring() {
  dbus-run-session -- bash -c '
    printf "%s" "$KEYRING_UNLOCK" \
      | gnome-keyring-daemon --unlock --components=secrets >/dev/null
    exec "$@"' keyring "$@"
}

# ---- launch the AppImage ----------------------------------------------------
#
# We launch the *shipped* AppImage (not a Flutter test build) so the
# witness tests what a real download would run. --appimage-extract-and-run
# works around runners that lack FUSE. The first --no-sandbox keeps the
# AppImage from trying to set up a user namespace on the runner; the
# second --disable-gpu avoids GL init under Xvfb.

group "Launch AppImage"
in_keyring bash -c '
  set -uo pipefail
  APPIMAGE_EXTRACT_AND_RUN=1 \
  exec "$1" \
    --no-sandbox \
    --disable-gpu \
    >"$2/launch.log" 2>&1
' _ "$appimage" "$logs" &
app_pid=$!

# Give the app a moment to build its window before we start polling.
for _ in $(seq 1 50); do
  if xdotool search --onlyvisible --name 'Pistisai' >/dev/null 2>&1; then break; fi
  sleep 0.2
done
echo "AppImage pid: $app_pid"
endgroup

# ---- drive the wizard -------------------------------------------------------

group "Drive the wizard"
# cap_left is in seconds; we want ms for the python driver.
cap_ms="$(awk -v s="$t_start" -v n="$(mono)" -v c="$hard_cap" 'BEGIN{r=c-(n-s); if (r<1) r=1; printf "%d", r*1000}')"

python3 -I "$root/scripts/acceptance/j1_witness_drive.py" \
  --app-pid "$app_pid" \
  --display ":$display_num" \
  --screens "$screens" \
  --logs "$logs" \
  --cap-ms "$cap_ms"
drive_rc=$?
endgroup

# The driver writes its PASS/FAIL rows to $work/rows.tsv (one per step)
# plus a final line "WIZARD result=PASS|FAIL". Build the per-step table
# here so the orchestrator owns the summary, regardless of how the
# driver exits.

rows="$work/rows.tsv"
[ -s "$rows" ] || { echo "FAIL: $rows is missing or empty" >&2; drive_rc=1; }

t_end="$(mono)"
total="$(elapsed "$t_start" "$t_end")"
table="$(
  printf '%-32s %9s  %-7s %s\n' step seconds status note
  if [ -s "$rows" ]; then
    while IFS=$'\t' read -r n s st note; do
      printf '%-32s %9s  %-7s %s\n' "$n" "$s" "$st" "$note"
    done <"$rows"
  fi
)"

# Overall verdict: PASS only when every step is PASS and the driver
# finished cleanly. The driver already encodes "wizard never reached
# Ready" as a final FAIL row, so reading the last row is enough.
verdict="FAIL"
if [ -s "$rows" ]; then
  last_status="$(tail -n1 "$rows" | awk -F'\t' '{print $3}')"
  if [ "$last_status" = "ok" ] && [ "$drive_rc" -eq 0 ]; then verdict="PASS"; fi
fi
verdict_line="J1 WITNESS TOTAL ${total}s hard-cap ${hard_cap}s result=$verdict"

echo
echo "$table"
echo "$verdict_line"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### J1 WITNESS (headless setup wizard, per-step)"
    echo '```'
    echo "$table"
    echo "$verdict_line"
    echo '```'
    echo "- **Screenshots:** \`j1-witness-screens\` artifact (\`step01..step11.png\`)"
    echo "- **AppImage:** \`$appimage\` (built in this job from \`origin/${GITHUB_SHA:-HEAD}\`)"
    echo "- **Display:** Xvfb :$display_num 1280x800x24, dbus + throwaway gnome-keyring"
    echo "- **Wizard seed:** PISTISAI_LOCAL_BRAIN_KEY (random, not printed)"
  } >>"$GITHUB_STEP_SUMMARY"
fi

[ "$verdict" = "PASS" ]
