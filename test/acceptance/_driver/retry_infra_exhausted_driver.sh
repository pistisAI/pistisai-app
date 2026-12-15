#!/usr/bin/env bash
# Test driver for scripts/acceptance/retry_with_infra_check.sh (#1523).
#
# Scenario B: the hosted model returns HTTP 402 on the first attempt and
# HTTP 402 again on the second. The wrapper must:
#   - call run_flutter twice (one retry),
#   - return the final flutter test exit code (non-zero),
#   - write "model route unavailable: HTTP 402" to the step summary,
#   - write "retry exhausted" to the step summary, so CI reports the
#     failure as infrastructure rather than as a product regression.
#
# Reverting the retry logic turns this test red: without the wrapper the
# first attempt's failure would propagate, run_flutter would only be called
# once, and the summary would not mention "retry exhausted".
set -e

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
HELPER="$ROOT/scripts/acceptance/retry_with_infra_check.sh"

LOG="$(mktemp -t retry_log_B.XXXXXX)"
SUMMARY="$(mktemp -t retry_summary_B.XXXXXX)"
CALLS="$(mktemp -t retry_calls_B.XXXXXX)"
trap 'rm -f "$LOG" "$SUMMARY" "$CALLS"' EXIT
export GITHUB_STEP_SUMMARY="$SUMMARY"
# #1523 acceptance criterion 1: the retry helper must name the model id in
# the summary line alongside the provider status. The acceptance workflow
# exports ACCEPTANCE_MODEL_ID from the CI variables; the helper picks it
# up directly, so we set it here the same way.
export ACCEPTANCE_MODEL_ID="nvidia/nemotron-3-ultra-550b-a55b:free"
echo 0 >"$CALLS"

# Fake run_flutter: both calls return 1 with the OpenRouter "can only
# afford" wording that the wrapper is documented to recognise.
run_flutter() {
  local n
  n=$(cat "$CALLS")
  echo $((n + 1)) >"$CALLS"
  echo "fake flutter test: upstream returned can only afford 15285 tokens" >>"$LOG"
  echo "ACCEPTANCE model answer (personal, hosted): \"\"" >>"$LOG"
  return 1
}

# shellcheck source=/dev/null
. "$HELPER"

set +e
retry_run_flutter "$LOG"
rc=$?
set -e

if [ "$rc" -eq 0 ]; then
  echo "FAIL: expected retry_run_flutter to return non-zero on exhausted infra failure, got 0" >&2
  exit 1
fi
calls=$(cat "$CALLS")
if [ "$calls" -ne 2 ]; then
  echo "FAIL: expected run_flutter to be called twice, got $calls" >&2
  exit 1
fi
if ! grep -q 'can only afford' "$SUMMARY"; then
  echo "FAIL: expected summary to mention 'can only afford', got:" >&2
  cat "$SUMMARY" >&2
  exit 1
fi
if ! grep -q 'retry exhausted' "$SUMMARY"; then
  echo "FAIL: expected summary to mention 'retry exhausted', got:" >&2
  cat "$SUMMARY" >&2
  exit 1
fi
if ! grep -q 'infrastructure, not product' "$SUMMARY"; then
  echo "FAIL: expected summary to mark the failure as infrastructure, got:" >&2
  cat "$SUMMARY" >&2
  exit 1
fi
# #1523 acceptance criterion 1: the line must also name the model id so an
# operator can tell which route failed. Reverting the model-suffix change
# in retry_with_infra_check.sh turns this assertion red because the
# helper would fall back to "HTTP 402 — …" with no model id.
if ! grep -q 'nvidia/nemotron-3-ultra-550b-a55b:free' "$SUMMARY"; then
  echo "FAIL: expected summary to name the model id, got:" >&2
  cat "$SUMMARY" >&2
  exit 1
fi

echo "PASS: scenario B — infra retry exhausted (HTTP 402, 'can only afford')"
exit 0
