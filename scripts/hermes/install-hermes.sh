#!/usr/bin/env bash
# Install exactly the Hermes version the product supports into a venv.
#
# The version, the wheel hash, the Python range and the extra requirement all
# come from assets/pistisai/hermes/supported-hermes.json, the one place the app
# installer (lib/services/hermes/hermes_installer.dart) and CI both read.
# Same steps as the app: venv, pip download of the pinned wheel only, SHA-256
# check, pip install of that wheel, version check. Headless, no prompts.
#
# Usage: scripts/hermes/install-hermes.sh --venv DIR [--verify-only]
# Env:   HERMES_MANIFEST  alternative manifest path (used by CI to prove the
#                         check fails on a version that differs from the pin)
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
manifest="${HERMES_MANIFEST:-$root/assets/pistisai/hermes/supported-hermes.json}"
venv=""
verify_only=0

while [ $# -gt 0 ]; do
  case "$1" in
    --venv) venv="${2:?--venv needs a directory}"; shift 2 ;;
    --verify-only) verify_only=1; shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
[ -n "$venv" ] || { echo "--venv DIR is required" >&2; exit 2; }
[ -f "$manifest" ] || { echo "manifest not found: $manifest" >&2; exit 1; }

# Read one manifest field. Dotted path, list values joined by newlines.
field() {
  python3 -I - "$manifest" "$1" <<'PY'
import json, sys
node = json.load(open(sys.argv[1]))
for part in sys.argv[2].split("."):
    node = node[part]
print("\n".join(node) if isinstance(node, list) else node)
PY
}

package="$(field package)"
version="$(field version)"
py_min="$(field python.min)"
py_max="$(field python.maxExclusive)"
wheel_sha="$(field wheelSha256)"
mapfile -t extras < <(field extraRequirements)

installed_version() {
  "$venv/bin/python" -I -c \
    "import importlib.metadata as m; print(m.version('$package'))" 2>/dev/null || true
}

verify_version() {
  local got
  got="$(installed_version)"
  if [ "$got" != "$version" ]; then
    echo "FAIL: $package installed version is '${got:-none}', supported version is '$version'" >&2
    return 1
  fi
  echo "OK: $package $got matches the supported version"
}

if [ "$verify_only" -eq 1 ]; then
  verify_version
  exit $?
fi

# Pick a Python inside [py_min, py_max).
pick_python() {
  local candidate
  for candidate in python3.13 python3.12 python3.11 python3; do
    command -v "$candidate" >/dev/null 2>&1 || continue
    if "$candidate" -I - "$py_min" "$py_max" <<'PY'
import sys
lo = tuple(int(x) for x in sys.argv[1].split("."))
hi = tuple(int(x) for x in sys.argv[2].split("."))
sys.exit(0 if lo <= sys.version_info[:2] < hi else 1)
PY
    then
      command -v "$candidate"
      return 0
    fi
  done
  return 1
}

python_bin="$(pick_python)" || {
  echo "FAIL: no Python in the supported range >=$py_min,<$py_max found" >&2
  exit 1
}
echo "Using $python_bin ($("$python_bin" --version 2>&1))"

"$python_bin" -m venv "$venv"
pip=("$venv/bin/python" -m pip --disable-pip-version-check --no-input)

download_dir="$(mktemp -d)"
trap 'rm -rf "$download_dir"' EXIT

echo "Downloading $package==$version (wheel only, no dependencies)"
"${pip[@]}" download "$package==$version" --no-deps --only-binary=:all: \
  --dest "$download_dir" --quiet

shopt -s nullglob
wheels=("$download_dir"/*.whl)
if [ "${#wheels[@]}" -ne 1 ]; then
  echo "FAIL: expected exactly one wheel, got ${#wheels[@]}" >&2
  exit 1
fi
actual_sha="$("$venv/bin/python" -I -c \
  "import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],'rb').read()).hexdigest())" "${wheels[0]}")"
if [ "$actual_sha" != "$wheel_sha" ]; then
  echo "FAIL: wheel SHA-256 mismatch: got $actual_sha, expected $wheel_sha" >&2
  exit 1
fi
echo "Wheel SHA-256 verified"

echo "Installing the verified wheel and its dependencies"
"${pip[@]}" install --quiet "${wheels[0]}" "${extras[@]}"

# The extra requirement must still be what Hermes itself pins, so a version
# bump cannot leave a stale pin behind.
for extra in "${extras[@]}"; do
  "$venv/bin/python" -I - "$package" "$extra" <<'PY'
import importlib.metadata as m, sys
package, extra = sys.argv[1], sys.argv[2].replace(" ", "")
declared = [r.split(";")[0].replace(" ", "") for r in (m.requires(package) or [])]
if extra not in declared:
    sys.exit(f"FAIL: {extra} is not a requirement declared by {package}")
PY
done

verify_version
