#!/usr/bin/env bash
# Install exactly the Hermes version the product supports, by running the
# vendor's official installer for the manifest's pinned tag. The vendor
# installer knows how to fetch uv, the Python interpreter, the Python deps
# and the tool binaries (Chromium, cua-driver, ...). We pin its channel and
# the install location, then verify the result with `hermes --version`.
#
# The default installer URL is derived from the manifest's `tag` field so the
# pin actually controls which bytes are installed. The previous default
# (`https://hermes-agent.nousresearch.com/install.sh`) is the vendor's
# "install the current stable" landing page and only verified the pin
# afterwards — so when upstream cut a new release, the installer quietly
# followed it while the product still pinned the old release (#1526). HERMES_INSTALL_URL
# stays available as the CI / mirror override.
#
# Layout under DIR:
#   DIR/hermes-agent                  the checkout (the installer's --dir)
#   DIR/hermes-agent/.hermes/bin/hermes   the launcher
#   DIR/home                          HERMES_HOME (the installer's private HOME)
#   DIR/tools                         HERMES_RUNTIME_DIR (the installer's tool store)
#
# Integrity anchor: the VERSION STRING read back from `hermes --version`, and
# the source it is installed from. The installer is fetched from the tag named
# in supported-hermes.json rather than the moving vendor host, so what gets
# installed only changes when the manifest changes (#1526). The pin is a FLOOR,
# never a ceiling: after install this script parses the launcher's version and
# fails only when it is older than the pin — a newer Hermes is the normal state,
# must never be rejected, and must never trigger a downgrade. That is the same
# rule the app applies in lib/services/hermes/hermes_pin.dart (`newerThanPin`
# is supported). cua-driver (desktop control, J5) is also checked.
#
# Usage: scripts/hermes/install-hermes.sh --venv DIR [--verify-only|--print-url]
# Env:   HERMES_MANIFEST    alternative manifest path
#        HERMES_INSTALL_URL override the installer URL (CI / mirror)
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"

# Infrastructure-aware download retry (#1605): raw.githubusercontent.com
# answers 429/5xx often enough that one transient failure used to fail
# the acceptance leg indistinguishable from a product regression.
# shellcheck source=scripts/hermes/retry_install_download.sh
. "$root/scripts/hermes/retry_install_download.sh"

manifest="${HERMES_MANIFEST:-$root/assets/pistisai/hermes/supported-hermes.json}"
dir=""
verify_only=0
print_url=0

while [ $# -gt 0 ]; do
  case "$1" in
    --venv) dir="${2:?--venv needs a directory}"; shift 2 ;;
    --verify-only) verify_only=1; shift ;;
    --print-url) print_url=1; shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
[ -n "$dir" ] || [ "$print_url" -eq 1 ] \
  || { echo "--venv DIR is required" >&2; exit 2; }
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
tag="$(field tag)"
channel="$(field channel)"

# Fail loudly on a malformed manifest before doing anything.
: "${package:?manifest \"package\" is empty}"
: "${version:?manifest \"version\" is empty}"
: "${tag:?manifest \"tag\" is empty}"
: "${channel:?manifest \"channel\" is empty}"

# The default installer URL is the pinned tag's installer on the vendor's
# source tree, so the manifest's tag governs which bytes are fetched and run.
# HERMES_INSTALL_URL stays as the explicit override for CI / mirrors.
INSTALL_URL="${HERMES_INSTALL_URL:-https://raw.githubusercontent.com/NousResearch/hermes-agent/${tag}/scripts/install.sh}"

# Resolve the manifest tag to its commit SHA so the vendor installer can pin
# the install to that exact commit (--commit <SHA>). Without this, install.sh's
# --channel stable queries the releases/latest endpoint and follows whatever
# is latest today (#1526). git ls-remote does not need a token and has no rate
# limit on public repos.
#
# The commit pin only applies to the default install path: when the operator
# has set HERMES_INSTALL_URL, they are explicitly taking responsibility for
# what gets installed (a CI mirror, a vendored installer) and the commit
# resolution can fail or be misleading.
hermes_repo="${HERMES_REPO_URL:-https://github.com/NousResearch/hermes-agent.git}"
commit_sha=""
if [ -z "${HERMES_INSTALL_URL:-}" ]; then
  if command -v git >/dev/null 2>&1; then
    # refs/tags/${tag}^{} peels annotated tags to the commit; empty for
    # lightweight tags (fall back to refs/tags/${tag}).
    commit_sha="$(git ls-remote --quiet "$hermes_repo" "refs/tags/${tag}^{}" 2>/dev/null \
      | awk 'NR==1{print $1}')"
    if [ -z "$commit_sha" ]; then
      commit_sha="$(git ls-remote --quiet "$hermes_repo" "refs/tags/${tag}" 2>/dev/null \
        | awk 'NR==1{print $1}')"
    fi
  fi
  if [ -z "$commit_sha" ]; then
    cat <<EOF >&2
FAIL: could not resolve $tag to a commit SHA on $hermes_repo.
  Without a commit, the vendor installer's --channel stable would query
  https://api.github.com/repos/NousResearch/hermes-agent/releases/latest and
  follow whatever the latest release is today (#1526).
  Set HERMES_INSTALL_URL (CI / mirror) to bypass the default install,
  or verify the manifest tag in $manifest.
EOF
    exit 1
  fi
fi

# Print the resolved URL (with provenance: the manifest path + tag read from
# it) and exit 0. Useful for tests and for Acceptance CI logs that need to
# prove the pin actually controls the download (#1526).
if [ "$print_url" -eq 1 ]; then
  echo "manifest=$manifest"
  echo "tag=$tag"
  echo "INSTALL_URL=$INSTALL_URL"
  if [ -n "$commit_sha" ]; then
    echo "commit_sha=$commit_sha"
  fi
  exit 0
fi

install_dir="$dir/hermes-agent"
launcher="$install_dir/.hermes/bin/hermes"
home="$dir/home"
tools="$dir/tools"

installed_version() {
  [ -x "$launcher" ] || return 1
  HERMES_HOME="$home" HERMES_RUNTIME_DIR="$tools" "$launcher" --version 2>/dev/null \
    | sed -nE 's/^Hermes Agent v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p'
}

# version_ge GOT WANT — true when GOT >= WANT, comparing dotted numbers so
# 1.0.0 >= 0.23.6 but 0.9.0 < 0.23.6. Numeric on purpose: string order says
# "0.9.0" > "0.23.6", which is wrong.
version_ge() {
  python3 -I - "$1" "$2" <<'PY'
import sys

def parts(v):
    out = []
    for chunk in v.split('.'):
        digits = ''.join(ch for ch in chunk if ch.isdigit())
        out.append(int(digits) if digits else 0)
    return out

got, want = parts(sys.argv[1]), parts(sys.argv[2])
width = max(len(got), len(want))
got += [0] * (width - len(got))
want += [0] * (width - len(want))
sys.exit(0 if got >= want else 1)
PY
}

verify_version() {
  local got
  got="$(installed_version || true)"
  if [ -z "$got" ]; then
    echo "FAIL: $package is not installed — no version read back from $launcher" >&2
    return 1
  fi
  if [ "$got" = "$version" ]; then
    echo "OK: $package $got matches the supported version"
    return 0
  fi
  if version_ge "$got" "$version"; then
    echo "OK: $package $got is newer than the supported $version — newer is supported, never downgraded"
    return 0
  fi
  echo "FAIL: $package installed version is '$got', older than the supported version '$version'" >&2
  return 1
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

# Check Python version compatibility before downloading. Both paths are
# resolved from this script's root: the caller's cwd is arbitrary (a Desktop
# launch, a CI step), and a cwd-relative gate reported a missing file as a
# bad interpreter.
if ! HERMES_MANIFEST="$manifest" python3 "$root/scripts/hermes/check_python_version.py"; then
  echo "FAIL: the Python version gate above did not pass; Hermes was not installed." >&2
  exit 1
fi

echo "Downloading $INSTALL_URL"
if ! download_installer_with_retry "$INSTALL_URL" "$tmp_installer"; then
  cat <<EOF >&2
FAIL: cannot download the Hermes installer from $INSTALL_URL.
  Check: internet connectivity, the URL, or the configured proxy.
  Nothing was created at $install_dir; nothing to undo.
  Re-run this script once the network issue is resolved.
EOF
  exit 1
fi
chmod +x "$tmp_installer"

echo "Running the vendor installer (channel=$channel, dir=$install_dir, commit=$commit_sha)"
if ! HERMES_HOME="$home" \
     HERMES_RUNTIME_DIR="$tools" \
     HERMES_INSTALL_CHANNEL="$channel" \
     bash "$tmp_installer" \
       --dir "$install_dir" \
       --channel "$channel" \
       ${commit_sha:+--commit "$commit_sha"} \
       --skip-browser \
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
