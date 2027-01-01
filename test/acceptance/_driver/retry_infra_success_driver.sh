#!/usr/bin/env bash
# Test driver for scripts/acceptance/retry_with_infra_check.sh (#1523).
#
# Scenario A: the hosted model returns HTTP 429 on the first attempt and
# succeeds on the second. The wrapper must:
#   - call run_flutter twice (one retry),
#   - return 0 (the second attempt succeeded),
#   - write "model route unavailable: HTTP 429" to the step summary,
#   - write "recovered on retry" to the step summary.
#
# Reverting the retry logic turns this test red: without the wrapper the
# first attempt's failure would propagate, run_flutter would only be called
# once, and the summary would not mention "recovered on retry".
set -e

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
HELPER="$ROOT/scripts/acceptance/retry_with_infra_check.sh"

LOG="$(mktemp -t retry_log_A.XXXXXX)"
SUMMARY="$(mktemp -t retry_summary_A.XXXXXX)"
CALLS="$(mktemp -t retry_calls_A.XXXXXX)"
trap 'rm -f "$LOG" "$SUMMARY" "$CALLS"' EXIT
export GITHUB_STEP_SUMMARY="$SUMMARY"
# #1523 acceptance criterion 1: the retry helper must name the model id in
# the summary line alongside the provider status. The acceptance workflow
# exports ACCEPTANCE_MODEL_ID from the CI variables; the helper picks it
# up directly, so we set it here the same way.
export ACCEPTANCE_MODEL_ID="nvidia/nemotron-3-ultra-550b-a55b:free"
echo 0 >"$CALLS"

# Fake run_flutter: first call returns 1 with a 429 signal in the log,
# second call returns 0 with a success line.
run_flutter() {
  local n
  n=$(cat "$CALLS")
  echo $((n + 1)) >"$CALLS"
  if [ "$n" -eq 0 ]; then
    echo "fake flutter test: upstream returned HTTP 429 Too Many Requests" >>"$LOG"
    echo "ACCEPTANCE model answer (personal, hosted): \"\"" >>"$LOG"
    return 1
  fi
  echo "fake flutter test: success" >>"$LOG"
  echo "ACCEPTANCE model answer (personal, hosted): \"42\"" >>"$LOG"
  return 0
}

# shellcheck source=/dev/null
. "$HELPER"

set +e
retry_run_flutter "$LOG"
rc=$?
set -e

if [ "$rc" -ne 0 ]; then
  echo "FAIL: expected retry_run_flutter to return 0 after recovery, got $rc" >&2
  exit 1
fi
calls=$(cat "$CALLS")
if [ "$calls" -ne 2 ]; then
  echo "FAIL: expected run_flutter to be called twice, got $calls" >&2
  exit 1
fi
if ! grep -q 'HTTP 429' "$SUMMARY"; then
  echo "FAIL: expected summary to mention HTTP 429, got:" >&2
  cat "$SUMMARY" >&2
  exit 1
fi
if ! grep -q 'recovered on retry' "$SUMMARY"; then
  echo "FAIL: expected summary to mention 'recovered on retry', got:" >&2
  cat "$SUMMARY" >&2
  exit 1
fi
if ! grep -q 'model route unavailable' "$SUMMARY"; then
  echo "FAIL: expected summary to mention 'model route unavailable', got:" >&2
  cat "$SUMMARY" >&2
  exit 1
fi
# #1523 acceptance criterion 1: the line must also name the model id so an
# operator can tell which route failed. Reverting the model-suffix change
# in retry_with_infra_check.sh turns this assertion red because the
# helper would fall back to "HTTP 429 — …" with no model id.
if ! grep -q 'nvidia/nemotron-3-ultra-550b-a55b:free' "$SUMMARY"; then
  echo "FAIL: expected summary to name the model id, got:" >&2
  cat "$SUMMARY" >&2
  exit 1
fi

echo "PASS: scenario A — infra retry recovered (HTTP 429)"
exit 0
