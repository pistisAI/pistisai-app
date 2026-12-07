#!/usr/bin/env bash
# Regression test for the Tier B release gate: a workflow_dispatch run must
# never satisfy it. A dispatched visual-regression run with update_goldens=true
# regenerates instead of comparing, so it can be green while the committed
# goldens are stale — that is how v1.6.45+765 published with a red tag leg.
#
# The test drives scripts/release/verify_tier_b.sh with a stub `gh` on PATH, so
# it needs no network, no token and no repository.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$ROOT/scripts/release/verify_tier_b.sh"
[ -x "$SCRIPT" ] || chmod +x "$SCRIPT" 2>/dev/null || true

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/gh" <<'STUB'
#!/usr/bin/env bash
# `gh auth status` is asked once before polling; `gh run list` supplies data.
case "$1 $2" in
  "auth status") exit 0 ;;
  "run list") cat "$STUB_RUNS"; exit 0 ;;
esac
echo "stub gh: unsupported args: $*" >&2
exit 1
STUB
chmod +x "$TMP/gh"

fail=0
run_case() {
  local name="$1" json="$2" expect="$3"
  printf '%s' "$json" > "$TMP/runs.json"
  local out status
  out=$(PATH="$TMP:$PATH" STUB_RUNS="$TMP/runs.json" \
        POLL_INTERVAL_SECONDS=0 MAX_POLLS=1 \
        bash "$SCRIPT" deadbeef --repo example/example 2>&1)
  status=$?
  if [[ "$expect" == "fail" && "$status" -eq 0 ]]; then
    echo "FAIL [$name]: gate passed but should have refused"; printf '%s\n' "$out" | tail -4; fail=1; return
  fi
  if [[ "$expect" == "pass" && "$status" -ne 0 ]]; then
    echo "FAIL [$name]: gate refused but should have passed"; printf '%s\n' "$out" | tail -4; fail=1; return
  fi
  echo "ok [$name]: exit=$status"
}

# A green dispatch next to a red tag run: the tag run is what counts.
run_case "dispatch green + push red" \
  '[{"displayTitle":"Device-level visual test","status":"completed","conclusion":"success","event":"workflow_dispatch"},
    {"displayTitle":"Device-level visual test","status":"completed","conclusion":"failure","event":"push"}]' fail

# Only a dispatch run: nothing proves the committed tree.
run_case "dispatch only" \
  '[{"displayTitle":"Device-level visual test","status":"completed","conclusion":"success","event":"workflow_dispatch"}]' fail

# The honest case.
run_case "push green" \
  '[{"displayTitle":"Device-level visual test","status":"completed","conclusion":"success","event":"push"}]' pass

if [[ "$fail" -ne 0 ]]; then
  echo "test_verify_tier_b_gate: FAILED"
  exit 1
fi
echo "test_verify_tier_b_gate: PASSED"
