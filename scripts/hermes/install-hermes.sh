#!/usr/bin/env bash
# Install exactly the Hermes release the product supports, into a private
# directory, via the real channel: a shallow git clone at the pinned tag, then
# the repo's own setup-hermes.sh in --runtime-only mode (no interactive steps,
# no .env edit, no launchers in ~/.local/bin).
#
# The version, tag and commit all come from
# assets/pistisai/hermes/supported-hermes.json. The commit hash is the
# integrity anchor: the script refuses to run setup unless the clone is at it.
#
# Layout under DIR: DIR/hermes-agent (the clone), DIR/home (HERMES_HOME),
# DIR/tools (HERMES_RUNTIME_DIR); the launcher is
# DIR/hermes-agent/.hermes/bin/hermes.
#
# Usage: scripts/hermes/install-hermes.sh --venv DIR [--verify-only]
# Env:   HERMES_MANIFEST  alternative manifest path (used by CI to prove the
#                         check fails on a version that differs from the pin)
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
manifest="${HERMES_MANIFEST:-$root/assets/pistisai/hermes/supported-hermes.json}"
dir=""
verify_only=0

while [ $# -gt 0 ]; do
  case "$1" in
    --venv) dir="${2:?--venv needs a directory}"; shift 2 ;;
    --verify-only) verify_only=1; shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
[ -n "$dir" ] || { echo "--venv DIR is required" >&2; exit 2; }
[ -f "$manifest" ] || { echo "manifest not found: $manifest" >&2; exit 1; }

field() {
  python3 -I - "$manifest" "$1" <<'PY'
import json, sys
node = json.load(open(sys.argv[1]))
for part in sys.argv[2].split("."):
    node = node[part]
print(node)
PY
}

package="$(field package)"
version="$(field version)"
commit="$(field commit)"
tag="v$version"
repo_url="https://github.com/NousResearch/hermes-agent"

# Fail loudly on a malformed manifest before doing anything.
: "${package:?manifest \"package\" is empty}"
: "${version:?manifest \"version\" is empty}"
: "${commit:?manifest \"commit\" is empty}"

install_dir="$dir/hermes-agent"
launcher="$install_dir/.hermes/bin/hermes"
home="$dir/home"
tools="$dir/tools"

installed_version() {
  [ -x "$launcher" ] || return 1
  HERMES_HOME="$home" HERMES_RUNTIME_DIR="$tools" "$launcher" --version 2>/dev/null \
    | sed -nE 's/^Hermes Agent v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p'
}

verify_version() {
  local got
  got="$(installed_version || true)"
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

echo "Cloning $package $tag ($commit) from $repo_url"
rm -rf "$install_dir"
git clone --depth 1 --branch "$tag" "$repo_url" "$install_dir"

echo "Verifying the clone is at the pinned commit"
if [ "$(git -C "$install_dir" rev-parse HEAD)" != "$commit" ]; then
  echo "FAIL: cloned commit $(git -C "$install_dir" rev-parse HEAD) does not match $commit" >&2
  rm -rf "$install_dir"
  exit 1
fi

echo "Running the repo's setup-hermes.sh --runtime-only into the app-private home"
HERMES_HOME="$home" HERMES_RUNTIME_DIR="$tools" \
  bash "$install_dir/setup-hermes.sh" --runtime-only

verify_version
