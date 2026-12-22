#!/usr/bin/env bash
# Run the acceptance tests (integration_test/acceptance/) against a REAL Hermes
# that scripts/hermes/start-hermes.sh started, through the app's own client.
#
# Usage: scripts/run_acceptance_real_hermes.sh --state-dir DIR --profile personal|sealed
# Env:   LOG_DIR  where the test log goes (default build/acceptance)
#        ACCEPTANCE_MODEL_PATH  "hosted" or "local": which model route the job
#        set up (only used for labels; default "unspecified")
#
# The profile is the app's DeploymentProfile (lib/services/deployment_profile.dart).
# The job runs this once per profile; each run asserts the profile's cloud
# policy and one real model answer through Hermes.
#
# A missing or unhealthy runtime fails here by name; it is never skipped.
# When Hermes has no hosted model route, the chat-turn test is reported as
# "skipped: no model key" in the log and in the job summary, so a run without
# a key cannot read as a full pass.
#
# Infrastructure retry (#1523): the hosted model route may rate-limit (HTTP
# 429) or refuse on credit (HTTP 402); both look identical to a product
# defect in the test log (an empty model answer). The retry helper from
# scripts/acceptance/retry_with_infra_check.sh wraps the flutter test call
# so a single transient provider failure is retried once and reported by
# name ("model route unavailable: HTTP 429") instead of as a regression.
# Product failures are not retried; only HTTP 402/429 patterns are.
set -euo pipefail

cd "$(dirname "$0")/.."

# shellcheck source=scripts/acceptance/retry_with_infra_check.sh
. "$(dirname "$0")/acceptance/retry_with_infra_check.sh"

state=""
profile=""
while [ $# -gt 0 ]; do
  case "$1" in
    --state-dir) state="${2:?--state-dir needs a directory}"; shift 2 ;;
    --profile) profile="${2:?--profile needs personal or sealed}"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
[ -n "$state" ] || { echo "--state-dir DIR is required" >&2; exit 2; }
case "$profile" in
  personal|sealed) ;;
  *) echo "--profile personal|sealed is required (got '$profile')" >&2; exit 2 ;;
esac
model_path="${ACCEPTANCE_MODEL_PATH:-unspecified}"

if [ ! -f "$state/env" ]; then
  echo "FAIL: runtime not started: $state/env is missing (run scripts/hermes/start-hermes.sh)" >&2
  exit 1
fi
# shellcheck disable=SC1091
. "$state/env"

if ! curl -fsS --max-time 5 "$HERMES_URL/health" >/dev/null; then
  echo "FAIL: Hermes runtime is not answering /health at $HERMES_URL" >&2
  exit 1
fi

LOG_DIR="${LOG_DIR:-build/acceptance}"
mkdir -p "$LOG_DIR"
log="$LOG_DIR/acceptance.log"

summary() {
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then echo "$1" >>"$GITHUB_STEP_SUMMARY"; fi
}

defines=(
  --dart-define=BRAND=pistisai
  --dart-define=ACCEPTANCE_HERMES_URL="$HERMES_URL"
  --dart-define=ACCEPTANCE_HERMES_API_KEY="$HERMES_API_KEY"
  --dart-define=ACCEPTANCE_HERMES_VERSION="$HERMES_VERSION"
  --dart-define=ACCEPTANCE_MODEL_ROUTE="$HERMES_MODEL_ROUTE"
  --dart-define=ACCEPTANCE_MODEL_ID="${ACCEPTANCE_MODEL_ID:-}"
  --dart-define=ACCEPTANCE_PROFILE="$profile"
  --dart-define=ACCEPTANCE_MODEL_PATH="$model_path"
)

# The UI journey (ui_journey_test.dart) needs a first start: the setup wizard
# only opens on clean app data. The app keeps its data under XDG_DATA_HOME, so a
# new temporary folder gives every run a clean install, also on a dev machine.
app_data="$(mktemp -d)"
trap 'rm -rf "$app_data"' EXIT
export XDG_DATA_HOME="$app_data"
# A CI runner has no OS keyring, and the app refuses to open its encrypted
# database without a key. Give this run a throwaway key (never stored, never
# printed); the app reads it from this variable (local_brain_key_store.dart).
PISTISAI_LOCAL_BRAIN_KEY="$(od -An -tx1 -N32 /dev/urandom | tr -d ' \n')"
export PISTISAI_LOCAL_BRAIN_KEY

# The app keeps its secrets (setup status, API keys) in the OS keyring, and
# the setup wizard cannot finish without one. A CI runner has none, so the run
# gets a throwaway session keyring: a private D-Bus session with an unlocked
# gnome-keyring whose data lives in the temporary XDG_DATA_HOME above.
# Run one command on a private Xvfb server, clearing the Wayland and session
# bus variables that xvfb-run otherwise inherits from a logged-in desktop.
run_isolated_linux_gui() {
  command -v xvfb-run >/dev/null 2>&1 || {
    echo "::error::xvfb-run is required to isolate Linux GUI tests from the desktop" >&2
    return 1
  }
  env -u WAYLAND_DISPLAY -u WAYLAND_SOCKET -u XDG_RUNTIME_DIR \
    -u DBUS_SESSION_BUS_ADDRESS -u SESSION_MANAGER -u GDK_BACKEND \
    xvfb-run -a -s "-screen 0 1280x900x24" \
      env GDK_BACKEND=x11 "$@"
}
keyring_wrap() {
  if command -v dbus-run-session >/dev/null 2>&1 &&
    command -v gnome-keyring-daemon >/dev/null 2>&1; then
    dbus-run-session -- bash -c '
      printf "%s" "$KEYRING_UNLOCK" | gnome-keyring-daemon --unlock --components=secrets >/dev/null
      exec "$@"' keyring "$@"
  else
    echo "::warning title=Acceptance::no dbus-run-session or gnome-keyring-daemon: the UI journey cannot finish setup without an OS keyring" >&2
    "$@"
  fi
}
KEYRING_UNLOCK="$(od -An -tx1 -N16 /dev/urandom | tr -d ' \n')"
export KEYRING_UNLOCK

run_flutter() {
  local cmd=(flutter test integration_test/acceptance/all_test.dart -d linux "${defines[@]}")
  run_isolated_linux_gui bash -c "$(declare -f keyring_wrap); keyring_wrap \"\$@\"" keyring_wrap "${cmd[@]}"
}

summary "### Acceptance against real Hermes $HERMES_VERSION, profile: $profile, model path: $model_path"
if [ "$HERMES_MODEL_ROUTE" != "configured" ]; then
  echo "::warning title=Acceptance::skipped: no model key. The chat turn did not run; only runtime health was tested."
  summary "- **skipped: no model key** — the chat turn did NOT run; only runtime health was tested. This is not a full pass."
else
  summary "- model route configured ($model_path): the model-answer tests run."
fi

# Pass or fail is flutter test's exit code; pipefail carries it through tee.
# retry_run_flutter (#1523) wraps the call so a single HTTP 402/429 from
# the model provider triggers one retry and a "model route unavailable"
# summary line; a permanent product failure still fails here.
if ! retry_run_flutter "$log" 2>&1 | tee "$log"; then
  echo "== acceptance FAILED (profile $profile, model path $model_path)"
  summary "- **FAILED**: see the acceptance log artifact."
  exit 1
fi
# The audit line is printed by the last test in all_test.dart (#1347). A log
# without it means the audit did not run, which is a failure, not a pass.
# The UI journey prints one line per screen step; a log without them means the
# journey did not run (all_test.dart includes it).
ui_steps="$(grep -c 'UI JOURNEY step [0-9]* passed' "$log" || true)"
if [ "${ui_steps:-0}" -lt 1 ]; then
  echo "== acceptance FAILED: the UI journey printed no passed step in $log"
  summary "- **FAILED**: the UI journey did not run."
  exit 1
fi
summary "- UI journey (real app, screens): $ui_steps steps passed"
audit_line="$(grep -m1 'EGRESS AUDIT profile=' "$log" || true)"
if [ -z "$audit_line" ]; then
  echo "== acceptance FAILED: the egress audit line is missing from $log"
  summary "- **FAILED**: the egress audit did not run."
  exit 1
fi
audit_line="${audit_line#*EGRESS AUDIT }"
echo "== egress audit: $audit_line"
summary "- egress audit (app process, recording proxy on loopback): \`$audit_line\`"
summary "- not covered by the audit: the Hermes runtime and the model server (separate processes)"

echo "== acceptance PASSED (profile $profile, model path $model_path)"
summary "- result: passed (runtime health$([ "$HERMES_MODEL_ROUTE" = configured ] && echo ' and chat turn'))"
