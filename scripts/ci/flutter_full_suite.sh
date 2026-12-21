#!/usr/bin/env bash
# The Q95 full Flutter suite (issue #1639): every *_test.dart under test/.
#
# This is the suite that constitutes "the full suite" for Q95 item 1 — see
# docs/ci/FULL_SUITE_GATE.md. It runs ALL of them in one job, in one command,
# with no path filter and no exclusion list:
#
#   * every test/**/*_test.dart, including the five e2e files that self-skip on
#     a plain runner (they guard themselves with
#     PISTISAI_HARDWARE_E2E / PISTISAI_NETWORK_E2E / PISTISAI_NATIVE_E2E /
#     PISTISAI_LIVE_HERMES). A file that can run on a plain runner is not
#     excluded, so a new test file is covered automatically.
#   * device-only integration_test/**/*_test.dart are NOT part of this suite:
#     they need an emulator/device and are covered by the desktop-e2e Tier B
#     job on release tags. That boundary is stated in
#     docs/ci/FULL_SUITE_GATE.md, not left implicit.
#
# Usage:
#   bash scripts/ci/flutter_full_suite.sh           # run the suite
#   bash scripts/ci/flutter_full_suite.sh --list     # print the file list only
set -euo pipefail

cd "$(dirname "$0")/../.."

files=()
while IFS= read -r file; do
  files+=("$file")
done < <(find test -name '*_test.dart' -type f | LC_ALL=C sort)

if [ "${#files[@]}" -eq 0 ]; then
  echo "No Flutter tests found under test/" >&2
  exit 1
fi

if [ "${1:-}" = "--list" ]; then
  printf '%s\n' "${files[@]}"
  exit 0
fi

echo "Full Flutter suite: ${#files[@]} test files under test/."
flutter test \
  --dart-define=BRAND=pistisai \
  "${files[@]}" \
  --reporter expanded \
  --timeout 30s