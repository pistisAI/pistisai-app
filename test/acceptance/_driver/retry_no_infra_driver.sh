#!/usr/bin/env bash
# Test driver for scripts/acceptance/retry_with_infra_check.sh (#1523).
#
# Scenario C: the flutter test fails for a product reason (no HTTP 402/429
# signal in the log). The wrapper must:
#   - call run_flutter exactly once (no retry — retrying would just hide a
#     real defect),
#   - return the flutter test exit code (non-zero),
#   - NOT write "model route unavailable" to the step summary.
#
# This is the negative test: it proves the wrapper does not over-reach and
# retry product failures. Without the is_infra_failure guard, every product
# failure would trigger a useless retry that could mask a regression.
set -e

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
HELPER="$ROOT/scripts/acceptance/retry_with_infra_check.sh"

LOG="$(mktemp -t retry_log_C.XXXXXX)"
SUMMARY="$(mktemp -t retry_summary_C.XXXXXX)"
CALLS="$(mktemp -t retry_calls_C.XXXXXX)"
trap 'rm -f "$LOG" "$SUMMARY" "$CALLS"' EXIT
export GITHUB_STEP_SUMMARY="$SUMMARY"
echo 0 >"$CALLS"

# Fake run_flutter: always fails with a product assertion, no infra signal.
run_flutter() {
  local n
  n=$(cat "$CALLS")
  echo $((n + 1)) >"$CALLS"
  echo "fake flutter test: assertion failed: the model did not answer 17 + 25 correctly: \"wrong\"" >>"$LOG"
  echo "ACCEPTANCE model answer (personal, hosted): \"wrong\"" >>"$LOG"
  return 1
}

# shellcheck source=/dev/null
. "$HELPER"

set +e
retry_run_flutter "$LOG"
rc=$?
set -e

if [ "$rc" -eq 0 ]; then
  echo "FAIL: expected retry_run_flutter to return non-zero on product failure, got 0" >&2
  exit 1
fi
calls=$(cat "$CALLS")
if [ "$calls" -ne 1 ]; then
  echo "FAIL: expected run_flutter to be called exactly once for a product failure, got $calls" >&2
  exit 1
fi
if grep -q 'model route unavailable' "$SUMMARY"; then
  echo "FAIL: expected summary to NOT mention 'model route unavailable' for a product failure, got:" >&2
  cat "$SUMMARY" >&2
  exit 1
fi

echo "PASS: scenario C — product failure was NOT retried"
exit 0
