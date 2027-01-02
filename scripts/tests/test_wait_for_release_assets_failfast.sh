#!/usr/bin/env bash
# Fail-fast tests for scripts/release/wait_for_release_assets.sh: a failed or
# cancelled build-desktop.yml run for the tag must exit 1 immediately. Uses a
# stub `gh` on PATH: no network, no token.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$ROOT/scripts/release/wait_for_release_assets.sh"
[ -f "$SCRIPT" ] || { echo "FAIL: $SCRIPT not found"; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
pass=0; fail=0
ok()  { echo "  ok: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

echo '[{"status":"completed","conclusion":"failure","databaseId":111,"url":"https://example.com/runs/111"}]' > "$TMP/failure"
echo '[{"status":"completed","conclusion":"cancelled","databaseId":222,"url":"https://example.com/runs/222"}]' > "$TMP/cancelled"
echo '[{"status":"in_progress","conclusion":"","databaseId":333,"url":"https://example.com/runs/333"}]' > "$TMP/in_progress"
echo '[{"status":"completed","conclusion":"success","databaseId":444,"url":"https://example.com/runs/444"}]' > "$TMP/success"
echo '[]' > "$TMP/empty"
echo '{"assets":[{"name":"Pistisai_1.0.0_amd64.deb","state":"uploaded","size":100},{"name":"Pistisai-Windows-1.0.0-x64-Setup.exe","state":"uploaded","size":100}]}' > "$TMP/ready"
echo '{"assets":[]}' > "$TMP/noassets"

cat > "$TMP/gh" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  "run list")
    [ "${STUB_RUN_FAIL:-0}" = "1" ] && { echo "gh: offline" >&2; exit 1; }
    cat "$STUB_DIR/$STUB_RUN"
    ;;
  "release view") cat "$STUB_DIR/$STUB_RELEASE" ;;
esac
STUB
chmod +x "$TMP/gh"

run() { # $1 run fixture, $2 release fixture, $3 timeout, extra env after
  local runfix="$1" relfix="$2" timeout="$3"; shift 3
  env PATH="$TMP:$PATH" POLL_SECONDS=1 STUB_DIR="$TMP" STUB_RUN="$runfix" \
    STUB_RELEASE="$relfix" GITHUB_REPOSITORY=example/repo "$@" \
    bash "$SCRIPT" v1.0.0 "$timeout" > "$TMP/out" 2>&1
  echo $?
}
expect() { # desc expected actual
  [ "$3" -eq "$2" ] && ok "$1 -> $3" || bad "$1 -> $3 (expected $2): $(cat "$TMP/out")"
}

echo "fail fast:"
start=$(date +%s)
expect "completed/failure" 1 "$(run failure noassets 30)"
grep -q "::error::.*111.*runs/111" "$TMP/out" && ok "failure names run id and url" || bad "message missing: $(cat "$TMP/out")"
expect "completed/cancelled" 1 "$(run cancelled noassets 30)"
grep -q "::error::.*222.*cancelled" "$TMP/out" && ok "cancelled message" || bad "message missing: $(cat "$TMP/out")"
[ $(( $(date +%s) - start )) -lt 10 ] && ok "exits immediately" || bad "did not exit immediately"

echo "keeps waiting / passing:"
expect "in_progress still waits until deadline" 1 "$(run in_progress noassets 2)"
grep -q "not ready within" "$TMP/out" && ok "in_progress reaches timeout" || bad "no timeout message: $(cat "$TMP/out")"
expect "completed/success with ready release" 0 "$(run success ready 5)"
expect "completed/success, no assets waits" 1 "$(run success noassets 2)"
grep -q "not ready within" "$TMP/out" && ok "success reaches timeout" || bad "no timeout message: $(cat "$TMP/out")"
expect "no runs listed" 0 "$(run empty ready 5)"

echo "fallback:"
expect "gh run list fails, release ready" 0 "$(run failure ready 5 STUB_RUN_FAIL=1)"
expect "CHECK_DESKTOP_WORKFLOW=0 ignores failed run" 0 "$(run failure ready 5 CHECK_DESKTOP_WORKFLOW=0)"

echo
echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
