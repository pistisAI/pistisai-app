#!/usr/bin/env bash
# Install exactly the Hermes release the product supports into a venv.
#
# The version, the pinned commit, the Python range and the extra requirement all
# come from assets/pistisai/hermes/supported-hermes.json, the one place the app
# installer (lib/services/hermes/hermes_installer.dart) and CI both read.
# Same steps as the app: venv, pip install of the pinned release from its GitHub
# commit, version check. Headless, no prompts.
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
commit="$(field commit)"
py_min="$(field python.min)"
py_max="$(field python.maxExclusive)"
mapfile -t extras < <(field extraRequirements)
# An empty extraRequirements list still yields one empty mapfile entry; keep
# extras empty so it cannot reach pip as a lone empty requirement (bash expands
# an empty quoted array to a single empty word, which pip rejects as '').
if [ "${#extras[@]}" -eq 1 ] && [ -z "${extras[0]}" ]; then
  extras=()
fi

# Fail loudly on a malformed manifest before asking pip to install anything.
: "${package:?manifest \"package\" is empty}"
: "${commit:?manifest \"commit\" is empty}"

# The pinned commit is the integrity anchor; the tag number only matters for the
# version check below. Hermes no longer publishes a PyPI wheel, so pip installs
# straight from the release commit.
spec="$package @ git+https://github.com/NousResearch/hermes-agent@$commit"

installed_version() {
  "$venv/bin/hermes" --version 2>/dev/null \
    | sed -nE 's/.*v?([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' | head -n 1 || true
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

echo "Installing $package from GitHub commit $commit"
if [ "${#extras[@]}" -gt 0 ]; then
  "${pip[@]}" install --quiet "$spec" "${extras[@]}"
else
  "${pip[@]}" install --quiet "$spec"
fi

verify_version
