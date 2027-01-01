#!/usr/bin/env bash
# Regression test for the release publish gate (#1638): build-desktop publishes
# only after scripts/release/wait_for_clean_install_gate.sh sees a green
# clean-install leg. A red, cancelled, or missing leg must exit non-zero so the
# release stays a draft. Drives the gate with a stub `gh` on PATH: no network,
# no token, no repository.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$ROOT/scripts/release/wait_for_clean_install_gate.sh"
[ -f "$SCRIPT" ] || { echo "FAIL: $SCRIPT not found"; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

pass=0
fail=0
ok()  { echo "  ok: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

cat > "$TMP/gh" <<'STUB'
#!/usr/bin/env bash
# `gh run list` supplies a conclusion. STUB_MODE: success | failure |
# cancelled | progress (first call in_progress, then STUB_TERM).
case "$1 $2" in
  "run list")
    if [ -n "${STUB_JSON:-}" ]; then
      # Run the caller's --jq filter over canned JSON, like the real gh.
      jq_expr=""
      prev=""
      for a in "$@"; do
        [ "$prev" = "--jq" ] && jq_expr="$a"
        prev="$a"
      done
      printf '%s' "$STUB_JSON" | jq -r "$jq_expr"
      exit 0
    fi
    nfile="${STUB_COUNTER:-$TMP/n}"
    n=1
    [ -f "$nfile" ] && n=$(cat "$nfile")
    echo $((n + 1)) > "$nfile"
    if [ "${STUB_MODE:-success}" = "progress" ]; then
      if [ "$n" -eq 1 ]; then echo "in_progress"; else echo "${STUB_TERM:-success}"; fi
    else
      echo "${STUB_MODE:-success}"
    fi
    exit 0
    ;;
  *)
    exit 0
    ;;
esac
STUB
chmod +x "$TMP/gh"

run_gate() {
  # $1 = timeout seconds; rest are env assignments for the stub
  local timeout="$1"; shift
  env PATH="$TMP:$PATH" POLL_SECONDS=1 STUB_COUNTER="$TMP/n" "$@" \
    bash "$SCRIPT" "abcdef1234567890" "$timeout" >"$TMP/out" 2>&1
  echo $?
}

echo "green leg exits 0:"
code=$(run_gate 5 env STUB_MODE=success)
[ "$code" -eq 0 ] && ok "success -> 0" || bad "success -> $code (expected 0): $(cat "$TMP/out")"

echo "red leg exits 1:"
code=$(run_gate 5 env STUB_MODE=failure)
[ "$code" -eq 1 ] && ok "failure -> 1" || bad "failure -> $code (expected 1): $(cat "$TMP/out")"
grep -q "refusing to publish" "$TMP/out" && ok "failure message says refusing to publish" \
  || bad "failure message missing: $(cat "$TMP/out")"

echo "cancelled leg exits 1:"
code=$(run_gate 5 env STUB_MODE=cancelled)
[ "$code" -eq 1 ] && ok "cancelled -> 1" || bad "cancelled -> $code (expected 1)"

echo "in progress then green exits 0:"
code=$(run_gate 10 env STUB_MODE=progress STUB_TERM=success)
[ "$code" -eq 0 ] && ok "in_progress -> success -> 0" || bad "in_progress -> $code (expected 0): $(cat "$TMP/out")"

echo "still in progress when the deadline passes exits 1:"
code=$(run_gate 3 env STUB_MODE=progress STUB_TERM=in_progress)
[ "$code" -eq 1 ] && ok "timeout -> 1" || bad "timeout -> $code (expected 1)"
grep -q "has not reported within" "$TMP/out" && ok "timeout message says has not reported" \
  || bad "timeout message missing: $(cat "$TMP/out")"

echo "green workflow_dispatch run is ignored while no push run has completed:"
code=$(run_gate 3 env STUB_JSON='[{"event":"workflow_dispatch","status":"completed","conclusion":"success"}]')
[ "$code" -eq 1 ] && ok "dispatch-only green -> 1" || bad "dispatch-only green -> $code (expected 1): $(cat "$TMP/out")"

code=$(run_gate 3 env STUB_JSON='[{"event":"workflow_dispatch","status":"completed","conclusion":"success"},{"event":"push","status":"in_progress","conclusion":null}]')
[ "$code" -eq 1 ] && ok "dispatch green + push in progress -> 1" || bad "dispatch green + push in progress -> $code (expected 1)"

echo "green workflow_dispatch run does not mask a failed push run:"
code=$(run_gate 5 env STUB_JSON='[{"event":"workflow_dispatch","status":"completed","conclusion":"success"},{"event":"push","status":"completed","conclusion":"failure"}]')
[ "$code" -eq 1 ] && ok "dispatch green + push failure -> 1" || bad "dispatch green + push failure -> $code (expected 1)"
grep -q "refusing to publish" "$TMP/out" && ok "push failure reports refusing to publish" || bad "message missing: $(cat "$TMP/out")"

echo "push success is honoured even with a newer dispatch run:"
code=$(run_gate 5 env STUB_JSON='[{"event":"workflow_dispatch","status":"completed","conclusion":"failure"},{"event":"push","status":"completed","conclusion":"success"}]')
[ "$code" -eq 0 ] && ok "push success -> 0" || bad "push success -> $code (expected 0)"

echo
echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]