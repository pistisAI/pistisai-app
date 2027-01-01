#!/usr/bin/env bash
# Regression test for the Tier B release gate, including the Q95 full-suite
# gate (#1639) and the clean-install leg (#1638): a workflow_dispatch run must
# never satisfy it, a missing run must never satisfy it, and a red FULL SUITE
# or a red CLEAN INSTALL must fail the release even when the other legs are
# green. The test drives scripts/release/verify_tier_b.sh with a stub `gh` on
# PATH, so it needs no network, no token and no repository.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$ROOT/scripts/release/verify_tier_b.sh"
[ -x "$SCRIPT" ] || chmod +x "$SCRIPT" 2>/dev/null || true

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/gh" <<'STUB'
#!/usr/bin/env bash
# `gh auth status` is asked once before polling; `gh run list` supplies data.
# Fixtures are per workflow so a test can make one leg red while the others
# stay green: STUB_RUNS_FULL_SUITE / _DESKTOP / _VISUAL / _HERMES /
# _CLEAN_INSTALL.
case "$1 $2" in
  "auth status") exit 0 ;;
  "run list")
    wf=""
    prev=""
    for a in "$@"; do
      if [ "$prev" = "--workflow" ]; then wf="$a"; fi
      prev="$a"
    done
    case "$wf" in
      full-suite.yml)                 f="${STUB_RUNS_FULL_SUITE:-$STUB_RUNS}" ;;
      desktop-e2e.yml)                f="${STUB_RUNS_DESKTOP:-$STUB_RUNS}" ;;
      visual-regression-device.yml)   f="${STUB_RUNS_VISUAL:-$STUB_RUNS}" ;;
      acceptance-real-hermes.yml)     f="${STUB_RUNS_HERMES:-$STUB_RUNS}" ;;
      clean-install.yml)              f="${STUB_RUNS_CLEAN_INSTALL:-$STUB_RUNS}" ;;
      *)                              f="$STUB_RUNS" ;;
    esac
    if [ -f "${f:-}" ]; then cat "$f"; else echo '[]'; fi
    exit 0
    ;;
esac
echo "stub gh: unsupported args: $*" >&2
exit 1
STUB
chmod +x "$TMP/gh"

fail=0
run_case() {
  local name="$1" expect="$2" full="$3" desktop="$4" visual="$5" hermes="$6" clean="$7"
  printf '%s' "$full" > "$TMP/full.json"
  printf '%s' "$desktop" > "$TMP/desktop.json"
  printf '%s' "$visual" > "$TMP/visual.json"
  printf '%s' "$hermes" > "$TMP/hermes.json"
  printf '%s' "$clean" > "$TMP/clean.json"
  local out status
  out=$(PATH="$TMP:$PATH" \
        STUB_RUNS_FULL_SUITE="$TMP/full.json" \
        STUB_RUNS_DESKTOP="$TMP/desktop.json" \
        STUB_RUNS_VISUAL="$TMP/visual.json" \
        STUB_RUNS_HERMES="$TMP/hermes.json" \
        STUB_RUNS_CLEAN_INSTALL="$TMP/clean.json" \
        POLL_INTERVAL_SECONDS=0 MAX_POLLS=1 \
        bash "$SCRIPT" deadbeef --repo example/example 2>&1)
  status=$?
  if [[ "$expect" == "fail" && "$status" -eq 0 ]]; then
    echo "FAIL [$name]: gate passed but should have refused"; printf '%s\n' "$out" | tail -6; fail=1; return
  fi
  if [[ "$expect" == "pass" && "$status" -ne 0 ]]; then
    echo "FAIL [$name]: gate refused but should have passed"; printf '%s\n' "$out" | tail -6; fail=1; return
  fi
  echo "ok [$name]: exit=$status"
}

GREEN='[{"displayTitle":"Full Flutter suite","status":"completed","conclusion":"success","event":"push"}]'
RED='[{"displayTitle":"Full Flutter suite","status":"completed","conclusion":"failure","event":"push"}]'
IN_PROGRESS='[{"displayTitle":"Full Flutter suite","status":"in_progress","conclusion":null,"event":"push"}]'
DISPATCH_GREEN='[{"displayTitle":"Full Flutter suite","status":"completed","conclusion":"success","event":"workflow_dispatch"}]'
NONE='[]'

# A green dispatch next to a red tag run: the tag run is what counts.
run_case "dispatch green + push red (all legs)" fail \
  "$RED" "$RED" "$RED" "$RED" "$RED"

# Only a dispatch run: nothing proves the committed tree.
run_case "dispatch only (all legs)" fail \
  "$DISPATCH_GREEN" "$DISPATCH_GREEN" "$DISPATCH_GREEN" "$DISPATCH_GREEN" "$DISPATCH_GREEN"

# The honest case: every leg green on a push.
run_case "all five green" pass \
  "$GREEN" "$GREEN" "$GREEN" "$GREEN" "$GREEN"

# Q95 (#1639): a red full suite blocks the release even though the other legs
# are green.
run_case "full suite red, others green" fail \
  "$RED" "$GREEN" "$GREEN" "$GREEN" "$GREEN"

# Q95 (#1639): a missing full-suite run blocks the release.
run_case "full suite missing, others green" fail \
  "$NONE" "$GREEN" "$GREEN" "$GREEN" "$GREEN"

# Q95 (#1639): a full-suite dispatch run does not prove the committed tree,
# even when the older legs are green.
run_case "full suite dispatch only, others green" fail \
  "$DISPATCH_GREEN" "$GREEN" "$GREEN" "$GREEN" "$GREEN"

# Q95 (#1639): a full suite still running must not be read as green, but it
# also must not fail instantly; with the poll cap exhausted it refuses.
run_case "full suite in progress, others green" fail \
  "$IN_PROGRESS" "$GREEN" "$GREEN" "$GREEN" "$GREEN"

# #1638: a red clean-install leg blocks the release even when every other
# workflow is green.
run_case "clean install red, others green" fail \
  "$GREEN" "$GREEN" "$GREEN" "$GREEN" "$RED"

# #1638: a missing clean-install run blocks the release.
run_case "clean install missing, others green" fail \
  "$GREEN" "$GREEN" "$GREEN" "$GREEN" "$NONE"

# #1638: a clean-install dispatch run does not prove the committed tree.
run_case "clean install dispatch only, others green" fail \
  "$GREEN" "$GREEN" "$GREEN" "$GREEN" "$DISPATCH_GREEN"

if [[ "$fail" -ne 0 ]]; then
  echo "test_verify_tier_b_gate: FAILED"
  exit 1
fi
echo "test_verify_tier_b_gate: PASSED"