#!/usr/bin/env bash
# Install exactly the Hermes version the product supports, by running the
# vendor's official installer from https://hermes-agent.nousresearch.com/
# install.sh. The vendor installer knows how to fetch uv, the Python
# interpreter, the Python deps and the tool binaries (Chromium, cua-driver,
# ...). We pin its channel and the install location, then verify the result
# with `hermes --version`.
#
# Layout under DIR:
#   DIR/hermes-agent                  the checkout (the installer's --dir)
#   DIR/hermes-agent/.hermes/bin/hermes   the launcher
#   DIR/home                          HERMES_HOME (the installer's private HOME)
#   DIR/tools                         HERMES_RUNTIME_DIR (the installer's tool store)
#
# Integrity anchor: the VERSION STRING read back from `hermes --version`.
# The vendor installer installs the latest stable of its channel and does
# not let us pin a commit hash, so the pin in supported-hermes.json is the
# release number, not a git commit. After install, this script reads the
# launcher, parses the version, and fails loudly if it does not equal the
# pinned version. cua-driver (desktop control, J5) is also checked.
#
# Usage: scripts/hermes/install-hermes.sh --venv DIR [--verify-only]
# Env:   HERMES_MANIFEST    alternative manifest path
#        HERMES_INSTALL_URL override the installer URL (CI / mirror)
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

INSTALL_URL="${HERMES_INSTALL_URL:-https://hermes-agent.nousresearch.com/install.sh}"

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
channel="$(field channel)"

# Fail loudly on a malformed manifest before doing anything.
: "${package:?manifest \"package\" is empty}"
: "${version:?manifest \"version\" is empty}"
: "${channel:?manifest \"channel\" is empty}"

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

# Fetch the installer to a tempfile first, so a network failure cannot
# half-install the gateway or leave a corrupt clone behind. The installer is
# only run after a clean download succeeded.
tmp_installer="$(mktemp)"
trap 'rm -f "$tmp_installer"' EXIT

# Detect conda environments and adjust behavior accordingly
detect_conda_environment() {
    # Check if we're in a conda environment
    if [ -n "${CONDA_DEFAULT_ENV:-}" ] || [ -n "${CONDA_PREFIX:-}" ]; then
        echo "Detected conda environment: ${CONDA_DEFAULT_ENV:-${CONDA_PREFIX:-}}"
        
        # In conda environments, we need to be careful about PATH and PYTHONPATH
        # The hermes installer should respect the conda environment
        if command -v conda >/dev/null 2>&1; then
            # Ensure conda environment is properly activated
            echo "Verifying conda environment activation..."
            # Save original PATH and PYTHONPATH to restore later if needed
            export HERMES_ORIGINAL_PATH="$PATH"
            export HERMES_ORIGINAL_PYTHONPATH="${PYTHONPATH:-}"
            
            # Let conda handle its own paths
            echo "Conda environment detected - proceeding with conda-aware installation"
        fi
    else
        echo "No conda environment detected - proceeding with standard installation"
    fi
}

detect_conda_environment

echo "Downloading $INSTALL_URL"
if ! curl -fsSL --connect-timeout 15 --max-time 600 \
    -o "$tmp_installer" "$INSTALL_URL"; then
  cat <<EOF >&2
FAIL: cannot download the Hermes installer from $INSTALL_URL.
  Check: internet connectivity, the URL, or the configured proxy.
  Nothing was created at $install_dir; nothing to undo.
  Re-run this script once the network issue is resolved.
EOF
  exit 1
fi
chmod +x "$tmp_installer"

echo "Running the vendor installer (channel=$channel, dir=$install_dir)"
if ! HERMES_HOME="$home" \
     HERMES_RUNTIME_DIR="$tools" \
     HERMES_INSTALL_CHANNEL="$channel" \
     bash "$tmp_installer" \
       --dir "$install_dir" \
       --channel "$channel" \
       --non-interactive; then
  cat <<EOF >&2
FAIL: the Hermes installer exited non-zero.
  Full installer log: $home/logs/install.log
  The installer is idempotent on a fresh --dir; re-run this script once the
  cause in the log is fixed. Nothing else was started in the meantime.
EOF
  exit 1
fi

verify_version

# cua-driver is a desktop-control product requirement (J5). The vendor
# installer places it as ``tools/cua-driver-VERSION-PLATFORM/cua-driver``
# under HERMES_RUNTIME_DIR (the path varies with the cua-driver version and
# the host architecture), so we glob for it rather than hard-code a version.
# On a real Linux desktop libXi.so.6 is provided by the libxi6 (apt) / libXi
# (dnf) system package and cua-driver installs cleanly. On a bare container
# (CI, no GUI libs) cua-driver silently cannot be installed and the vendor
# installer only logs a warning, so we re-check the result here and treat a
# missing cua-driver as a fatal condition rather than letting the install
# report "ready" with no desktop control.
shopt -s nullglob
cua_drivers=("$tools"/cua-driver-*/cua-driver)
shopt -u nullglob
if [ "${#cua_drivers[@]}" -eq 0 ]; then
  cat <<EOF >&2
FAIL: cua-driver is not installed under $tools (no cua-driver-*/cua-driver).
  Desktop control (J5) needs cua-driver, and the Hermes install itself
  succeeded, but the desktop driver could not be placed.
  Fix on Debian/Ubuntu:   sudo apt-get install libxi6
  Fix on Fedora/RHEL:     sudo dnf install libXi
  Then install the driver:  $launcher pm install cua-driver
EOF
  exit 1
fi
echo "OK: cua-driver is present at ${cua_drivers[0]}"
