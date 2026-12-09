#!/usr/bin/env bash
# Coverage for scripts/hermes/install-hermes.sh's installer-URL resolution
# (#1526). Before the fix, the default was the vendor's
# "install the current stable" landing page, and the manifest's tag only
# decided the pass/fail line afterwards; when upstream cut a new release,
# the installer quietly followed it while the product still pinned the old
# release, so every Acceptance leg failed the version check.
#
# The fix derives the default installer URL from the manifest's `tag`
# (raw.githubusercontent.com/NousResearch/hermes-agent/<tag>/scripts/install.sh)
# and keeps HERMES_INSTALL_URL as the explicit CI / mirror override. This
# test exercises both paths against the bundled manifest and a custom one.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
INSTALLER="$PROJECT_ROOT/scripts/hermes/install-hermes.sh"
BUNDLED_MANIFEST="$PROJECT_ROOT/assets/pistisai/hermes/supported-hermes.json"

[ -f "$INSTALLER" ] || { echo "Missing $INSTALLER" >&2; exit 1; }
[ -f "$BUNDLED_MANIFEST" ] || { echo "Missing $BUNDLED_MANIFEST" >&2; exit 1; }

fail() { echo "FAIL: $*" >&2; exit 1; }

# Read a manifest field without invoking the installer. Mirrors the `field`
# helper in install-hermes.sh so the test does not depend on the path under
# test.
manifest_field() {
  python3 -I - "$1" "$2" <<'PY'
import json, sys
node = json.load(open(sys.argv[1]))
for part in sys.argv[2].split("."):
    node = node[part]
print(node)
PY
}

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Default (no override) must point at raw.githubusercontent.com with the
# manifest's `tag` baked in. This is the acceptance criterion #1 from #1526.
set +e
default_out="$(bash "$INSTALLER" --print-url 2>&1)"
default_status=$?
set -e
[ "$default_status" -eq 0 ] || fail "--print-url exited $default_status: $default_out"
expected_tag="$(manifest_field "$BUNDLED_MANIFEST" tag)"
expected_url="https://raw.githubusercontent.com/NousResearch/hermes-agent/${expected_tag}/scripts/install.sh"
echo "$default_out" | grep -q "INSTALL_URL=$expected_url" \
  || fail "default URL did not pin the manifest tag. got: $(echo "$default_out" | grep INSTALL_URL=)"
echo "$default_out" | grep -q "tag=$expected_tag" \
  || fail "tag line missing or wrong in --print-url output"
# And it must not be the moving URL anymore.
echo "$default_out" | grep -q "hermes-agent.nousresearch.com" \
  && fail "default still references the moving hermes-agent.nousresearch.com URL"
echo "ok - default URL pins the manifest's tag ($expected_url)"

# The default path must also resolve the manifest tag to its commit SHA so the
# vendor installer can pin to it (--commit <SHA>). Without this, install.sh
# queries the releases/latest endpoint and follows whatever is latest today
# (#1526 acceptance criterion #2).
echo "$default_out" | grep -qE "^commit_sha=[0-9a-f]{40}$" \
  || fail "default did not print a commit_sha line: $default_out"
resolved_sha="$(echo "$default_out" | sed -nE 's/^commit_sha=([0-9a-f]{40})$/\1/p')"
[ -n "$resolved_sha" ] || fail "commit_sha was empty"
# Cross-check: git ls-remote agrees on the SHA.
live_sha="$(git ls-remote --quiet \
  "https://github.com/NousResearch/hermes-agent.git" \
  "refs/tags/${expected_tag}^{}" 2>/dev/null | awk 'NR==1{print $1}')"
[ -n "$live_sha" ] || live_sha="$(git ls-remote --quiet \
  "https://github.com/NousResearch/hermes-agent.git" \
  "refs/tags/${expected_tag}" 2>/dev/null | awk 'NR==1{print $1}')"
[ "$resolved_sha" = "$live_sha" ] \
  || fail "commit_sha $resolved_sha != git ls-remote $live_sha for $expected_tag"
echo "ok - default resolves $expected_tag to commit $resolved_sha"

# A foreign cwd must produce the same default URL (the install script runs
# from arbitrary directories in CI and on the user's desktop).
set +e
foreign_out="$(cd "$TMP" && bash "$INSTALLER" --print-url 2>&1)"
foreign_status=$?
set -e
[ "$foreign_status" -eq 0 ] || fail "foreign-cwd --print-url exited $foreign_status: $foreign_out"
echo "$foreign_out" | grep -q "INSTALL_URL=$expected_url" \
  || fail "foreign cwd produced a different URL: $foreign_out"
echo "ok - default URL is stable across cwd"

# HERMES_INSTALL_URL must still be honoured: an explicit override wins.
set +e
override_out="$(HERMES_INSTALL_URL="file://$TMP/mirror/install.sh" bash "$INSTALLER" --print-url 2>&1)"
override_status=$?
set -e
[ "$override_status" -eq 0 ] || fail "override --print-url exited $override_status: $override_out"
echo "$override_out" | grep -q "INSTALL_URL=file://$TMP/mirror/install.sh" \
  || fail "HERMES_INSTALL_URL was not honoured: $override_out"
echo "ok - HERMES_INSTALL_URL override wins"

# A different manifest must produce a different default URL. This is what
# makes the pin the actual authority: changing the manifest tag moves the
# download even when the override is unset.
cat > "$TMP/manifest-1.0.0.json" <<EOF
{
  "schema": 1,
  "package": "hermes-agent",
  "version": "1.0.0",
  "tag": "v1.0.0",
  "channel": "stable",
  "source": "https://github.com/NousResearch/hermes-agent/releases/tag/v1.0.0",
  "python": {"min": "3.11", "maxExclusive": "3.15"},
  "extraRequirements": [],
  "apiHost": "127.0.0.1",
  "apiPort": 8642
}
EOF
set +e
pinned_out="$(HERMES_MANIFEST="$TMP/manifest-1.0.0.json" bash "$INSTALLER" --print-url 2>&1)"
pinned_status=$?
set -e
[ "$pinned_status" -eq 0 ] || fail "pinned-tag --print-url exited $pinned_status: $pinned_out"
echo "$pinned_out" | grep -q "INSTALL_URL=https://raw.githubusercontent.com/NousResearch/hermes-agent/v1.0.0/scripts/install.sh" \
  || fail "manifest tag did not drive the URL: $pinned_out"
echo "ok - manifest tag drives the URL (v1.0.0 -> v1.0.0 path)"

# A malformed manifest must still fail loudly on the download step (the
# pre-fix regression test). Before the fix, a missing tag was silently
# ignored and the script still resolved to a URL.
cat > "$TMP/manifest-no-tag.json" <<'EOF'
{
  "schema": 1,
  "package": "hermes-agent",
  "version": "0.23.6",
  "channel": "stable",
  "python": {"min": "3.11", "maxExclusive": "3.15"},
  "extraRequirements": []
}
EOF
set +e
missing_tag_out="$(HERMES_MANIFEST="$TMP/manifest-no-tag.json" bash "$INSTALLER" --print-url 2>&1)"
missing_tag_status=$?
set -e
[ "$missing_tag_status" -ne 0 ] || fail "missing tag should have failed: $missing_tag_out"
echo "$missing_tag_out" | grep -q "tag" \
  || fail "missing-tag failure did not name the field: $missing_tag_out"
echo "ok - manifest without a tag fails loudly"

echo "PASS: installer URL is pinned to the manifest tag"

# The vendor installer must be invoked with --commit <SHA> when the default
# install path is taken. Without it, the installer's --channel stable would
# follow the moving releases/latest endpoint (#1526 acceptance #2). The
# conditional expansion is bash's standard "set this argument iff the var is
# non-empty"; assert the source uses that exact form so a refactor cannot
# silently drop the pin.
grep -q '${commit_sha:+--commit "$commit_sha"}' "$INSTALLER" \
  || fail "install-hermes.sh does not pass --commit \$commit_sha conditionally; the moving-host fix would silently regress"
# And HERMES_INSTALL_URL must skip the resolution (so a CI mirror is not
# forced to handle --commit).
grep -q 'if \[ -z "${HERMES_INSTALL_URL:-}" \]; then' "$INSTALLER" \
  || fail "commit resolution must be gated on HERMES_INSTALL_URL being unset"
echo "ok - --commit pin is wired into the vendor installer invocation"

# End-to-end smoke test: intercept the vendor-installer download with a fake
# curl that returns a stub installer. The stub records its argv (so we can
# assert --commit was passed) and creates a launcher that reports the pinned
# version (so verify_version passes and install-hermes.sh exits 0).
if command -v git >/dev/null 2>&1; then
  STUB_BIN="$TMP/stub-bin"
  mkdir -p "$STUB_BIN" "$TMP/fake-launcher/.hermes/bin"
  cat > "$TMP/fake-launcher/.hermes/bin/hermes" <<'EOF'
#!/usr/bin/env bash
echo "Hermes Agent v0.23.6"
EOF
  chmod +x "$TMP/fake-launcher/.hermes/bin/hermes"

  cat > "$STUB_BIN/curl" <<'EOF'
#!/usr/bin/env bash
# Parse -o FILE so the stub installer's content lands where the install script
# expects (it later `bash "$tmp_installer"`s the file, so the file must exist).
out_file=""
args=()
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out_file="$2"; args+=("$1" "$2"); shift 2 ;;
    *) args+=("$1"); shift ;;
  esac
done
echo "${args[*]}" >> "$STUB_URLS"
if [ -n "$out_file" ]; then
  cat "$STUB_INSTALLER" > "$out_file"
else
  cat "$STUB_INSTALLER"
fi
EOF
  chmod +x "$STUB_BIN/curl"

  cat > "$TMP/stub-installer.sh" <<'EOF'
#!/usr/bin/env bash
echo "$@" >> "$STUB_INVOCATION"
# Synthesise the launcher verify_version expects: the install script passes
# --dir <path>, so the launcher must live at <path>/.hermes/bin/hermes.
dir=""
while [ $# -gt 0 ]; do
  case "$1" in
    --dir) dir="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -n "$dir" ]; then
  mkdir -p "$dir/.hermes/bin"
  cp "$FAKE_LAUNCHER" "$dir/.hermes/bin/hermes"
  chmod +x "$dir/.hermes/bin/hermes"
fi
exit 0
EOF
  chmod +x "$TMP/stub-installer.sh"

  STUB_URLS="$TMP/urls.log"
  STUB_INVOCATION="$TMP/invocation.log"
  FAKE_LAUNCHER="$TMP/fake-launcher/.hermes/bin/hermes"
  rm -f "$STUB_URLS" "$STUB_INVOCATION"
  PATH="$STUB_BIN:$PATH" \
    STUB_URLS="$STUB_URLS" STUB_INSTALLER="$TMP/stub-installer.sh" \
    STUB_INVOCATION="$STUB_INVOCATION" FAKE_LAUNCHER="$FAKE_LAUNCHER" \
    bash "$INSTALLER" --venv "$TMP/hermes-venv" >"$TMP/install.log" 2>&1 \
    || echo "install-hermes.sh exited non-zero (tail: $(tail -3 "$TMP/install.log" | tr '\n' '|'))"

  # Assert the URL that was actually downloaded pins the manifest tag.
  [ -s "$STUB_URLS" ] || fail "stub curl was not invoked; the fake install did not run"
  grep -q "https://raw.githubusercontent.com/NousResearch/hermes-agent/${expected_tag}/scripts/install.sh" "$STUB_URLS" \
    || fail "downloaded URL did not pin the manifest tag: $(cat "$STUB_URLS")"
  # Assert the vendor installer was invoked with --commit <SHA>.
  [ -s "$STUB_INVOCATION" ] || fail "stub installer was not invoked"
  grep -qE "\-\-commit [0-9a-f]{40}" "$STUB_INVOCATION" \
    || fail "vendor installer was not invoked with --commit <SHA>: $(cat "$STUB_INVOCATION")"
  # And the SHA matches what we resolved for the tag.
  grep -q -- "--commit $resolved_sha" "$STUB_INVOCATION" \
    || fail "vendor installer --commit SHA does not match resolved SHA: $(cat "$STUB_INVOCATION")"
  echo "ok - install pins the vendor installer to commit $resolved_sha via --commit"
fi
