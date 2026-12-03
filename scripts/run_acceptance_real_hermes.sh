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
set -euo pipefail

cd "$(dirname "$0")/.."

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

run_flutter() {
  if [[ -n "${DISPLAY:-}" ]]; then
    flutter test integration_test/acceptance/all_test.dart -d linux "${defines[@]}"
  else
    xvfb-run -a flutter test integration_test/acceptance/all_test.dart -d linux "${defines[@]}"
  fi
}

summary "### Acceptance against real Hermes $HERMES_VERSION, profile: $profile, model path: $model_path"
if [ "$HERMES_MODEL_ROUTE" != "configured" ]; then
  echo "::warning title=Acceptance::skipped: no model key. The chat turn did not run; only runtime health was tested."
  summary "- **skipped: no model key** — the chat turn did NOT run; only runtime health was tested. This is not a full pass."
else
  summary "- model route configured ($model_path): the model-answer tests run."
fi

# Pass or fail is flutter test's exit code; pipefail carries it through tee.
if ! run_flutter 2>&1 | tee "$log"; then
  echo "== acceptance FAILED (profile $profile, model path $model_path)"
  summary "- **FAILED**: see the acceptance log artifact."
  exit 1
fi
# The audit line is printed by the last test in all_test.dart (#1347). A log
# without it means the audit did not run, which is a failure, not a pass.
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
