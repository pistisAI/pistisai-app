#!/usr/bin/env bash
# Desktop end-to-end test (#1191, journey J6 #1337): first start, onboarding, one chat, encrypted
# agent backup, local data wipe, restore, then a check that conversations,
# Trash and the audit log are intact; then export to a file and delete all local data.
#
# Runs the Flutter integration test on Linux desktop. Without a display it uses
# xvfb-run. The Hermes runtime is a loopback fake; nothing leaves 127.0.0.1.
#
# Usage:
#   bash scripts/run_desktop_e2e.sh            # one run
#   RUNS=2 bash scripts/run_desktop_e2e.sh     # repeat; every run must pass
#   LOG_DIR=out bash scripts/run_desktop_e2e.sh
set -euo pipefail

cd "$(dirname "$0")/.."

RUNS="${RUNS:-1}"
LOG_DIR="${LOG_DIR:-build/desktop-e2e}"
mkdir -p "$LOG_DIR"

run_flutter() {
  command -v xvfb-run >/dev/null 2>&1 || {
    echo "xvfb-run is required to isolate Linux desktop E2E from the live desktop" >&2
    return 1
  }
  env -u DISPLAY -u WAYLAND_DISPLAY -u WAYLAND_SOCKET -u XDG_RUNTIME_DIR \
    -u DBUS_SESSION_BUS_ADDRESS -u SESSION_MANAGER -u XAUTHORITY -u GDK_BACKEND \
    xvfb-run -a -s "-screen 0 1280x900x24" flutter test integration_test/desktop_e2e_test.dart -d linux \
      --dart-define=BRAND=pistisai
}

for i in $(seq 1 "$RUNS"); do
  log="$LOG_DIR/run-$i.log"
  echo "== desktop e2e run $i of $RUNS (log: $log)"
  # Pass or fail is the exit code of flutter test, not its output text: the
  # reporter prints different words in different environments. pipefail (set
  # above) makes the pipeline carry that exit code through tee.
  if ! run_flutter 2>&1 | tee "$log"; then
    echo "== desktop e2e run $i FAILED"
    exit 1
  fi
  echo "== desktop e2e run $i PASSED"
done
