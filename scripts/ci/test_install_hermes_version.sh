#!/usr/bin/env bash
# The Hermes pin is a FLOOR, not a ceiling.
#
# install-hermes.sh verifies the version it installed against
# supported-hermes.json. The vendor installer tracks the channel's latest
# stable, so an upstream release (1.0.0 landed 2026-12-08) makes the read-back
# NEWER than the pin without anything changing on our side. The app already
# treats that as supported (lib/services/hermes/hermes_pin.dart:
# `newerThanPin` — "the normal, desired state, never a warning and never a
# downgrade"). The installer must agree, or every acceptance leg dies on a
# line that says the product installed a version it supports.
#
# This test drives `--verify-only` against a fake launcher, so it never
# downloads or installs anything.
set -uo pipefail

here="$(cd "$(dirname "$0")/../.." && pwd)"
installer="$here/scripts/hermes/install-hermes.sh"
[ -x "$installer" ] || { echo "FAIL: $installer not executable" >&2; exit 1; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

manifest="$tmp/manifest.json"
cat >"$manifest" <<'JSON'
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
JSON

# lay_out VERSION_OR_EMPTY — builds DIR/hermes-agent/.hermes/bin/hermes printing
# `Hermes Agent vVERSION (...)`, or no launcher at all when the argument is "".
lay_out() {
  local root="$1" version="$2"
  rm -rf "$root"
  mkdir -p "$root/home" "$root/tools"
  [ -n "$version" ] || return 0
  mkdir -p "$root/hermes-agent/.hermes/bin"
  cat >"$root/hermes-agent/.hermes/bin/hermes" <<SH
#!/usr/bin/env bash
echo "Hermes Agent v$version (abcdef1, 2026-12-08)"
SH
  chmod +x "$root/hermes-agent/.hermes/bin/hermes"
}

run_case() {
  local name="$1" installed="$2" expect_rc="$3" expect_text="$4"
  local dir="$tmp/$name"
  lay_out "$dir" "$installed"
  local out rc
  out="$(HERMES_MANIFEST="$manifest" bash "$installer" --venv "$dir" --verify-only 2>&1)"
  rc=$?
  if [ "$rc" -ne "$expect_rc" ]; then
    echo "FAIL [$name]: exit $rc, expected $expect_rc" >&2
    echo "$out" | sed 's/^/    /' >&2
    return 1
  fi
  if ! printf '%s' "$out" | grep -qi -- "$expect_text"; then
    echo "FAIL [$name]: output did not mention '$expect_text'" >&2
    echo "$out" | sed 's/^/    /' >&2
    return 1
  fi
  echo "PASS [$name]: $expect_text"
}

rc=0
run_case "exact"        "1.0.0"  0 "matches the supported version" || rc=1
run_case "newer"        "1.1.0"  0 "newer than the supported"      || rc=1
run_case "newer-major"  "2.0.0"  0 "newer than the supported"      || rc=1
run_case "older"        "0.9.0"  1 "older than the supported"      || rc=1
run_case "older-patch"  "0.23.6" 1 "older than the supported"      || rc=1
run_case "absent"       ""       1 "is not installed"              || rc=1

# Numeric, not lexical: "0.9.0" sorts above "0.23.6" as a string.
run_case "numeric-order" "0.9.0" 1 "older than the supported" || rc=1

if [ "$rc" -ne 0 ]; then
  echo "FAIL: install-hermes version verification behaves differently than the app's pin rule" >&2
  exit 1
fi
echo "OK: 7/7 — newer Hermes is accepted, older is refused"
