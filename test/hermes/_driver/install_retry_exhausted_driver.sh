#!/usr/bin/env bash
# Test driver for scripts/hermes/retry_install_download.sh (#1605).
#
# Scenario B: raw.githubusercontent.com returns HTTP 429 on every
# attempt (persistent rate limit). The wrapper must:
#   - call curl the configured number of times (4 by default),
#   - return non-zero (the download did not succeed),
#   - write "install download transport unavailable" with HTTP 429 and
#     the URL, labelled as infrastructure rather than a test failure,
#   - write "reporting as infrastructure, not product" in the summary.
#
# Reverting the retry logic turns this test red on two counts: without
# the wrapper the first attempt's failure would propagate immediately
# (one curl call, no "transport unavailable" line), and the summary
# would not mark the failure as infrastructure.
set -e

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
HELPER="$ROOT/scripts/hermes/retry_install_download.sh"

LOG="$(mktemp -t retry_install_log_B.XXXXXX)"
SUMMARY="$(mktemp -t retry_install_summary_B.XXXXXX)"
CALLS="$(mktemp -t retry_install_calls_B.XXXXXX)"
STUB_OUT="$(mktemp -t stub_out_B.XXXXXX)"
STUB_BIN="$(mktemp -d -t stub_bin_B.XXXXXX)"
trap 'rm -f "$LOG" "$SUMMARY" "$CALLS" "$STUB_OUT"; rm -rf "$STUB_BIN"' EXIT
export GITHUB_STEP_SUMMARY="$SUMMARY"
echo 0 >"$CALLS"

cat >"$STUB_BIN/curl" <<EOF
#!/usr/bin/env bash
n=\$(cat "$CALLS")
echo \$((n + 1)) >"$CALLS"
printf '%s\\n' 'rate limit exceeded'
echo "HTTP_STATUS:429"
EOF
chmod +x "$STUB_BIN/curl"

# shellcheck source=/dev/null
. "$HELPER"

# Pin attempts to 4 so the assertion is exact regardless of future
# tuning of HERMES_INSTALL_DOWNLOAD_MAX_ATTEMPTS.
set +e
PATH="$STUB_BIN:$PATH" \
  HERMES_INSTALL_DOWNLOAD_MAX_ATTEMPTS=4 \
  download_installer_with_retry \
    "https://raw.githubusercontent.com/NousResearch/hermes-agent/v1.0.3/scripts/install.sh" \
    "$STUB_OUT" 2>"$LOG"
rc=$?
set -e

if [ "$rc" -eq 0 ]; then
  echo "FAIL: expected download_installer_with_retry to return non-zero on persistent 429, got 0" >&2
  echo "--- log ---" >&2
  cat "$LOG" >&2
  exit 1
fi
calls=$(cat "$CALLS")
if [ "$calls" -ne 4 ]; then
  echo "FAIL: expected curl to be called 4 times (the default max attempts), got $calls" >&2
  cat "$LOG" >&2
  exit 1
fi
if ! grep -q 'install download transport unavailable: HTTP 429' "$LOG"; then
  echo "FAIL: expected log to mention 'transport unavailable: HTTP 429', got:" >&2
  cat "$LOG" >&2
  exit 1
fi
if ! grep -q 'raw.githubusercontent.com/NousResearch/hermes-agent/v1.0.3/scripts/install.sh' "$LOG"; then
  echo "FAIL: expected log to name the URL, got:" >&2
  cat "$LOG" >&2
  exit 1
fi
if ! grep -q 'reporting as infrastructure, not product' "$LOG"; then
  echo "FAIL: expected log to mark the failure as infrastructure, got:" >&2
  cat "$LOG" >&2
  exit 1
fi
if ! grep -q 'reporting as infrastructure, not product' "$SUMMARY"; then
  echo "FAIL: expected summary to mark the failure as infrastructure, got:" >&2
  cat "$SUMMARY" >&2
  exit 1
fi

echo "PASS: scenario B — persistent HTTP 429 reported as infrastructure"
exit 0
