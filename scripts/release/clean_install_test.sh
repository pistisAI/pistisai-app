#!/usr/bin/env bash
# Documented entry point for the clean-install gate (issue #1638).
# Installs the published release artifact clean on Linux or Windows in CI
# and drives it to the chat/model-ready state.
#
# Usage:
#   scripts/release/clean_install_test.sh <sha> <os> [extra args...]
# Example:
#   scripts/release/clean_install_test.sh HEAD linux

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$REPO_ROOT"

if [[ $# -lt 2 ]]; then
    echo "::error::usage: $0 <sha> <os> [extra args...]" >&2
    exit 2
fi

COMMIT_SHA="$1"
OS_NAME="$2"
shift 2

echo "==> Running clean-install test for sha=$COMMIT_SHA on os=$OS_NAME"

if [[ "$OS_NAME" == "linux" ]]; then
    if ! command -v xvfb-run >/dev/null 2>&1; then
        echo "::error::xvfb-run is required for Linux clean-install tests" >&2
        exit 1
    fi
    exec xvfb-run -a python3 scripts/release/clean_install_test.py --sha "$COMMIT_SHA" --os linux "$@"
elif [[ "$OS_NAME" == "windows" ]]; then
    exec python3 scripts/release/clean_install_test.py --sha "$COMMIT_SHA" --os windows "$@"
else
    echo "::error::unknown os: $OS_NAME (expected linux or windows)" >&2
    exit 2
fi
