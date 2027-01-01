#!/usr/bin/env bash
# Test driver for scripts/hermes/retry_install_download.sh (#1605).
#
# Scenario C: the helper must NOT retry non-429/5xx failures. A
# permanent misconfiguration (HTTP 404, DNS error, curl --max-time)
# must surface immediately on the first attempt — retrying would just
# hide the real defect and waste CI minutes on backoff sleep.
#
# Reverting the non-retryable guard turns this test red: without the
# `break` on a 404 the helper would call curl four times and emit the
# backoff-sleep lines that scenario A and B rely on for evidence.
set -e

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
HELPER="$ROOT/scripts/hermes/retry_install_download.sh"

LOG="$(mktemp -t retry_install_log_C.XXXXXX)"
SUMMARY="$(mktemp -t retry_install_summary_C.XXXXXX)"
CALLS="$(mktemp -t retry_install_calls_C.XXXXXX)"
STUB_OUT="$(mktemp -t stub_out_C.XXXXXX)"
STUB_BIN="$(mktemp -d -t stub_bin_C.XXXXXX)"
trap 'rm -f "$LOG" "$SUMMARY" "$CALLS" "$STUB_OUT"; rm -rf "$STUB_BIN"' EXIT
export GITHUB_STEP_SUMMARY="$SUMMARY"
echo 0 >"$CALLS"

cat >"$STUB_BIN/curl" <<EOF
#!/usr/bin/env bash
n=\$(cat "$CALLS")
echo \$((n + 1)) >"$CALLS"
printf '%s\\n' 'not found'
echo "HTTP_STATUS:404"
EOF
chmod +x "$STUB_BIN/curl"

# shellcheck source=/dev/null
. "$HELPER"

set +e
PATH="$STUB_BIN:$PATH" \
  HERMES_INSTALL_DOWNLOAD_MAX_ATTEMPTS=4 \
  download_installer_with_retry \
    "https://raw.githubusercontent.com/NousResearch/hermes-agent/v9.9.9/scripts/install.sh" \
    "$STUB_OUT" 2>"$LOG"
rc=$?
set -e

if [ "$rc" -eq 0 ]; then
  echo "FAIL: expected download_installer_with_retry to return non-zero on 404, got 0" >&2
  exit 1
fi
calls=$(cat "$CALLS")
if [ "$calls" -ne 1 ]; then
  echo "FAIL: expected curl to be called exactly once on 404 (no retry), got $calls" >&2
  echo "--- log ---" >&2
  cat "$LOG" >&2
  exit 1
fi
if grep -q 'install download retry' "$LOG"; then
  echo "FAIL: expected log to NOT mention a retry on 404, got:" >&2
  cat "$LOG" >&2
  exit 1
fi
if grep -q 'transport unavailable' "$LOG"; then
  echo "FAIL: expected log to NOT say 'transport unavailable' for a 404 (this is a product/config error, not infrastructure), got:" >&2
  cat "$LOG" >&2
  exit 1
fi

echo "PASS: scenario C — non-429/5xx (404) was NOT retried"
exit 0
