#!/usr/bin/env bash
# Test driver for scripts/acceptance/retry_with_infra_check.sh (#1523).
#
# Scenario D (backward compatibility): the helper is invoked WITHOUT
# ACCEPTANCE_MODEL_ID set. The local model leg and a fork PR without the
# secret reach this code path. The wrapper must:
#   - still detect the HTTP 429 signal and retry once,
#   - write "model route unavailable: HTTP 429" to the step summary,
#   - write "recovered on retry" to the step summary,
#   - NOT include "(model:" in the line — the original "HTTP <code> — …"
#     format is preserved verbatim so older log scrapers still match.
#
# Reverting the model-suffix change still passes this test (the suffix is
# only added when ACCEPTANCE_MODEL_ID is set, so the unset path is the
# pre-change behaviour). The purpose of this scenario is to pin the
# backward-compat promise: future refactors must keep the unset path
# quiet.
set -e

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
HELPER="$ROOT/scripts/acceptance/retry_with_infra_check.sh"

LOG="$(mktemp -t retry_log_D.XXXXXX)"
SUMMARY="$(mktemp -t retry_summary_D.XXXXXX)"
CALLS="$(mktemp -t retry_calls_D.XXXXXX)"
trap 'rm -f "$LOG" "$SUMMARY" "$CALLS"' EXIT
export GITHUB_STEP_SUMMARY="$SUMMARY"
# Intentionally NOT exporting ACCEPTANCE_MODEL_ID: scenario D pins the
# unset path.
unset ACCEPTANCE_MODEL_ID
echo 0 >"$CALLS"

# Fake run_flutter: first call returns 1 with a 429 signal in the log,
# second call returns 0 with a success line. Identical to scenario A
# apart from the unset model id.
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
# Backward-compat pin: when ACCEPTANCE_MODEL_ID is unset the line must
# not contain "(model:". A future refactor that always appends the suffix
# (or that errors on an empty var) would turn this red.
if grep -q '(model:' "$SUMMARY"; then
  echo "FAIL: expected summary to NOT contain '(model:' when ACCEPTANCE_MODEL_ID is unset, got:" >&2
  cat "$SUMMARY" >&2
  exit 1
fi

echo "PASS: scenario D — backward compat, no model suffix when ACCEPTANCE_MODEL_ID is unset"
exit 0
