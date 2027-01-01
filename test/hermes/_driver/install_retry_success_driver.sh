#!/usr/bin/env bash
# Test driver for scripts/hermes/retry_install_download.sh (#1605).
#
# Scenario A: the raw host returns HTTP 429 on the first attempt and
# succeeds on the second. The wrapper must:
#   - call curl twice (one retry),
#   - return 0 (the second attempt succeeded),
#   - write "install download retry 2/4 after HTTP 429" to the log,
#   - write "transport unavailable" NOT in the log (we recovered).
#
# Reverting the retry logic turns this test red: without the wrapper
# the first attempt's failure would propagate, curl would only be
# called once, and the log would not mention a retry.
set -e

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
HELPER="$ROOT/scripts/hermes/retry_install_download.sh"

LOG="$(mktemp -t retry_install_log_A.XXXXXX)"
SUMMARY="$(mktemp -t retry_install_summary_A.XXXXXX)"
CALLS="$(mktemp -t retry_install_calls_A.XXXXXX)"
trap 'rm -f "$LOG" "$SUMMARY" "$CALLS"' EXIT
export GITHUB_STEP_SUMMARY="$SUMMARY"
echo 0 >"$CALLS"

# Stub curl that mimics raw.githubusercontent.com: 429 on the first
# call, 200 on the second. Mirrors the stub shape used by
# scripts/tests/test_install_hermes_url.sh so the helper sees a real
# curl exit code (0) on success and a real http_code on the wire.
STUB_OUT="$(mktemp -t stub_out_A.XXXXXX)"
cat >"$STUB_OUT" <<'BODY'
#!/usr/bin/env bash
# fake installer body; install-hermes.sh only needs the file to exist
# before it tries to bash it. We never reach that step in this driver —
# we call download_installer_with_retry directly.
echo "#!/usr/bin/env bash"
echo "exit 0"
BODY

STUB_BIN="$(mktemp -d -t stub_bin_A.XXXXXX)"
cat >"$STUB_BIN/curl" <<EOF
#!/usr/bin/env bash
n=\$(cat "$CALLS")
echo \$((n + 1)) >"$CALLS"
if [ "\$n" -eq 0 ]; then
  printf '%s\\n' 'rate limit exceeded'
  echo "HTTP_STATUS:429"
else
  cat "$STUB_OUT"
  echo "HTTP_STATUS:200"
fi
EOF
chmod +x "$STUB_BIN/curl"
trap 'rm -f "$LOG" "$SUMMARY" "$CALLS" "$STUB_OUT"; rm -rf "$STUB_BIN"' EXIT

# shellcheck source=/dev/null
. "$HELPER"

set +e
PATH="$STUB_BIN:$PATH" download_installer_with_retry \
  "https://raw.githubusercontent.com/NousResearch/hermes-agent/v1.0.3/scripts/install.sh" \
  "$STUB_OUT" 2>"$LOG"
rc=$?
set -e

if [ "$rc" -ne 0 ]; then
  echo "FAIL: expected download_installer_with_retry to return 0 after recovery, got $rc" >&2
  echo "--- log ---" >&2
  cat "$LOG" >&2
  exit 1
fi
calls=$(cat "$CALLS")
if [ "$calls" -ne 2 ]; then
  echo "FAIL: expected curl to be called twice, got $calls" >&2
  echo "--- log ---" >&2
  cat "$LOG" >&2
  exit 1
fi
if ! grep -q 'install download retry 2/4 after HTTP 429' "$LOG"; then
  echo "FAIL: expected log to mention the retry attempt and HTTP 429, got:" >&2
  cat "$LOG" >&2
  exit 1
fi
if ! grep -q 'install download retry' "$SUMMARY"; then
  echo "FAIL: expected summary to mention the retry, got:" >&2
  cat "$SUMMARY" >&2
  exit 1
fi
if grep -q 'transport unavailable' "$LOG"; then
  echo "FAIL: expected log to NOT mention 'transport unavailable' on recovery, got:" >&2
  cat "$LOG" >&2
  exit 1
fi
if ! [ -s "$STUB_OUT" ]; then
  echo "FAIL: expected output file to be written, but it is empty" >&2
  exit 1
fi

echo "PASS: scenario A — infra retry recovered (HTTP 429)"
exit 0
