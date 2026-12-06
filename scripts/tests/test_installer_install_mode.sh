#!/usr/bin/env bash
# The Windows installer promises an "Install Mode" dialog (all users / me only).
# That promise is only real if the destination and the protocol registration
# follow the mode the user chose, so this guards the two lines that decide it
# (#1497):
#
#   * DefaultDirName must use {autopf}, which resolves to {commonpf} for an
#     all-users install and to the per-user programs folder otherwise. A
#     hardcoded {localappdata} installs into AppData even after the user picks
#     "all users".
#   * Every {#MyAppProtocol} registry key must use HKA (HKEY_AUTO: HKLM for
#     all-users, HKCU for per-user). A fixed HKCU root registers the
#     pistisai:// handler for the installing user only.
#
# The check only applies to installers that offer the dialog: without
# PrivilegesRequiredOverridesAllowed=dialog the mode cannot change, so the
# per-user literals are correct there.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
ISS="${ISS:-$PROJECT_ROOT/windows/installer/Pistisai.iss}"

[[ -f "$ISS" ]] || { echo "Missing $ISS" >&2; exit 1; }

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

ok() { echo "ok - $*"; }

section() {
  # Body of the given [Section], comments included, up to the next header.
  awk -v want="[$1]" '$0 == want { inside = 1; next } inside && /^\[/ { exit } inside { print }' "$ISS"
}

setup_section="$(section Setup)"
registry_section="$(section Registry)"

has_dialog=0
if grep -qE '^[[:space:]]*PrivilegesRequiredOverridesAllowed[[:space:]]*=.*dialog' <<<"$setup_section"; then
  has_dialog=1
fi

if [[ "$has_dialog" -eq 0 ]]; then
  ok "no install-mode dialog; per-user destination is consistent"
  exit 0
fi
ok "install-mode dialog is offered"

dir_line="$(grep -E '^[[:space:]]*DefaultDirName[[:space:]]*=' <<<"$setup_section" || true)"
[[ -n "$dir_line" ]] || fail "no DefaultDirName line in [Setup]"

if grep -qF '{localappdata}' <<<"$dir_line"; then
  fail "DefaultDirName is hardcoded per-user ('$dir_line') while the dialog offers all-users"
fi
grep -qF '{autopf}' <<<"$dir_line" \
  || fail "DefaultDirName must use {autopf} so all-users installs leave AppData ('$dir_line')"
ok "DefaultDirName follows the chosen install mode"

protocol_lines="$(grep -cF 'Subkey: "Software\Classes\{#MyAppProtocol}' <<<"$registry_section" || true)"
[[ "$protocol_lines" -gt 0 ]] || fail "no {#MyAppProtocol} registry keys found in [Registry]"
ok "$protocol_lines protocol registry keys found"

fixed_root="$(grep -F 'Subkey: "Software\Classes\{#MyAppProtocol}' <<<"$registry_section" \
  | grep -vcE '^[[:space:]]*Root:[[:space:]]*HKA;' || true)"
[[ "$fixed_root" -eq 0 ]] \
  || fail "$fixed_root protocol key(s) use a fixed root instead of HKA; all-users installs would register per-user only"
ok "protocol keys register at the scope the user chose"

echo "PASS: installer destination and protocol registration follow the install mode"
