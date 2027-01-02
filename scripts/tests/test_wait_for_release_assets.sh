#!/usr/bin/env bash
# Unit test for scripts/release/wait_for_release_assets.sh (#1638). Uses a stub
# `gh` on PATH: no network, no token. The stub serves STUB_SEQ (a
# space-separated list of fixture names) one per call; the last one repeats.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$ROOT/scripts/release/wait_for_release_assets.sh"
[ -f "$SCRIPT" ] || { echo "FAIL: $SCRIPT not found"; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
pass=0; fail=0
ok()  { echo "  ok: $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

DEB='{"name":"Pistisai_1.0.0_amd64.deb","state":"uploaded","size":100}'
EXE='{"name":"Pistisai-Windows-1.0.0-x64-Setup.exe","state":"uploaded","size":100}'
echo "{\"assets\":[$DEB]}" > "$TMP/linux_only"
echo "{\"assets\":[$EXE]}" > "$TMP/windows_only"
echo "{\"assets\":[$DEB,{\"name\":\"Pistisai-Windows-1.0.0-x64-Setup.exe\",\"state\":\"starter\",\"size\":0}]}" > "$TMP/starter"
echo "{\"assets\":[$DEB,{\"name\":\"Pistisai-Windows-1.0.0-x64-Setup.exe\",\"state\":\"uploaded\",\"size\":0}]}" > "$TMP/zero"
echo "{\"assets\":[$DEB,$EXE]}" > "$TMP/both"
echo "{\"assets\":[{\"name\":\"PISTISAI.APPIMAGE\",\"size\":5},{\"name\":\"x-PORTABLE.ZIP\",\"size\":5}]}" > "$TMP/caseless"
echo "404" > "$TMP/missing"

cat > "$TMP/gh" <<'STUB'
#!/usr/bin/env bash
[ "$1 $2" = "release view" ] || exit 0
nfile="$STUB_DIR/n"; n=1
[ -f "$nfile" ] && n=$(cat "$nfile")
echo $((n + 1)) > "$nfile"
read -r -a seq <<< "$STUB_SEQ"
i=$((n - 1)); [ "$i" -ge "${#seq[@]}" ] && i=$(( ${#seq[@]} - 1 ))
name="${seq[$i]}"
if [ "$name" = "missing" ]; then
  echo "release not found" >&2
  exit 1
fi
cat "$STUB_DIR/$name"
STUB
chmod +x "$TMP/gh"

run() { # $1 timeout, $2 sequence
  rm -f "$TMP/n"
  env PATH="$TMP:$PATH" POLL_SECONDS=1 STUB_DIR="$TMP" STUB_SEQ="$2" GITHUB_REPOSITORY=example/repo \
    bash "$SCRIPT" v1.0.0 "$1" > "$TMP/out" 2>&1
  echo $?
}
expect() { # desc expected actual
  [ "$3" -eq "$2" ] && ok "$1 -> $3" || bad "$1 -> $3 (expected $2): $(cat "$TMP/out")"
}

echo "404 -> linux only -> starter -> complete:"
expect "progression reaches ready" 0 "$(run 20 'missing linux_only starter both')"
echo "already complete:"
expect "immediately ready" 0 "$(run 5 'both')"
echo "case-insensitive names:"
expect "AppImage + portable.zip" 0 "$(run 5 'caseless')"
echo "deadline expiry:"
expect "release never appears" 1 "$(run 2 'missing')"
expect "missing Windows asset" 1 "$(run 2 'linux_only')"
expect "missing Linux asset" 1 "$(run 2 'windows_only')"
expect "stuck starter asset" 1 "$(run 2 'starter')"
grep -q "not ready within" "$TMP/out" && ok "timeout message" || bad "timeout message missing: $(cat "$TMP/out")"
expect "zero-byte asset" 1 "$(run 2 'zero')"
expect "bad timeout arg" 2 "$(env PATH="$TMP:$PATH" bash "$SCRIPT" v1 abc >/dev/null 2>&1; echo $?)"

echo
echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
