#!/usr/bin/env bash
# Coverage for scripts/hermes/check_python_version.py and the gate's call in
# install-hermes.sh.
#
# The range is enforced, the manifest is resolved from the repo rather than
# from the caller's working directory, and a missing manifest is reported as a
# manifest error instead of a version verdict.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
CHECK="$PROJECT_ROOT/scripts/hermes/check_python_version.py"
INSTALLER="$PROJECT_ROOT/scripts/hermes/install-hermes.sh"

for file in "$CHECK" "$INSTALLER"; do
  [[ -f "$file" ]] || { echo "Missing $file" >&2; exit 1; }
done

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

# expect_version <expected-exit> <version> <label>
expect_version() {
  local expected="$1" version="$2" label="$3" out status
  set +e
  out="$(python3 "$CHECK" --version "$version" 2>&1)"
  status=$?
  set -e
  [[ "$status" -eq "$expected" ]] \
    || fail "$label: $version exited $status, expected $expected ($out)"
  echo "ok - $label ($version -> exit $status)"
}

# The manifest pins min 3.11 and maxExclusive 3.15.
expect_version 1 "3.10.14" "below the minimum"
expect_version 0 "3.11.0" "at the minimum"
expect_version 0 "3.14.9" "inside the range"
expect_version 1 "3.15.0" "at the exclusive maximum"
expect_version 1 "4.0.0" "above the maximum"

# A Desktop launch and a CI step both run from an arbitrary directory: the
# manifest must come from the repo, not from the cwd.
set +e
out="$(cd "$TMP" && python3 "$CHECK" --version 3.14.9 2>&1)"
status=$?
set -e
[[ "$status" -eq 0 ]] || fail "run from $TMP exited $status: $out"
echo "ok - resolves the manifest outside the repo root"

# A missing manifest is exit 2, never "your Python is wrong".
set +e
out="$(python3 "$CHECK" --version 3.14.9 --manifest "$TMP/missing.json" 2>&1)"
status=$?
set -e
[[ "$status" -eq 2 ]] || fail "missing manifest exited $status, expected 2 ($out)"
echo "ok - missing manifest exits 2"

# install-hermes.sh must reach the download step from a foreign cwd. Before
# the fix it died on a relative script path and blamed the interpreter.
set +e
out="$(cd "$TMP" && HERMES_INSTALL_URL="file://$TMP/no-such-installer.sh" \
  bash "$INSTALLER" --venv "$TMP/venv" 2>&1)"
status=$?
set -e
[[ "$status" -ne 0 ]] || fail "installer should fail on the absent installer URL"
grep -q "cannot download the Hermes installer" <<<"$out" \
  || fail "installer did not reach the download step: $out"
if grep -q "System Python version is incompatible" <<<"$out"; then
  fail "installer blamed the Python version instead of the download: $out"
fi
echo "ok - installer reaches the download step from a foreign cwd"

echo "PASS: python range gate"
