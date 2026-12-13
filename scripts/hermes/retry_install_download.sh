#!/usr/bin/env bash
# Infrastructure-aware retry helper for the Hermes installer download (#1605).
#
# scripts/hermes/install-hermes.sh fetches the pinned vendor installer once
# with `curl -fsSL` and no retry. raw.githubusercontent.com returns HTTP 429
# (rate limit) or 5xx (transient outage) often enough that one failure
# fails the acceptance leg, indistinguishable from a product regression in
# the release-gating leg (#1523 fixed the same shape for the model route).
#
# This helper is sourced by install-hermes.sh and exposes one function:
#
#   download_installer_with_retry <url> <output_path>
#       Downloads <url> to <output_path> with up to MAX_ATTEMPTS attempts.
#       Backoff: 2s, 5s, 10s. Only HTTP 429 and 5xx are retried — other
#       curl failures (DNS, TLS, connect timeout, --max-time) fail
#       immediately so a real configuration error is not masked by retries.
#       Echoes a one-line "retrying after HTTP N" message on each retry,
#       so the log proves a transient infra failure was treated as such.
#
#       Returns 0 on success, the final curl exit code on failure. On
#       persistent HTTP 429/5xx, also writes a "transport unavailable"
#       line that names the URL and the status so CI can report the cause
#       by name rather than misreading it as a product defect.
#
# Environment:
#   HERMES_INSTALL_DOWNLOAD_MAX_ATTEMPTS
#       Max attempts (default 4). The helper exits non-zero on the final
#       failure.
#   HERMES_INSTALL_DOWNLOAD_DISABLE_RETRY=1
#       Bypass retry entirely (CI sandbox, tests). Default unset.
#   GITHUB_STEP_SUMMARY  Optional. When set, retry lines are appended.
#
# Reverting the retry call turns the test scenarios red: scenario A (one
# 429 then 200) would fail outright, scenario B (persistent 429) would
# still fail but with no "transport unavailable" line, and scenario C
# (persistent 5xx) would not even attempt a retry. The test asserts each
# of those behaviours directly.
retry_install_download_loaded=1

# Status codes we treat as transient infrastructure: rate-limit (429) and
# any 5xx server-side error. Other failures (DNS, TLS, connect-timeout,
# --max-time) keep curl's existing exit code so they remain loud.
_RETRY_STATUS_RE='^HTTP/[0-9.]+[[:space:]]+(429|5[0-9]{2})'

# download_installer_with_retry <url> <output_path>
# See header for the contract.
download_installer_with_retry() {
  local url="$1"
  local out="$2"
  local max_attempts="${HERMES_INSTALL_DOWNLOAD_MAX_ATTEMPTS:-4}"
  local attempt=1
  local rc=0
  local last_http=""

  while [ $attempt -le $max_attempts ]; do
    # Capture both curl's exit code and the last status line so we can
    # distinguish 429/5xx (retryable) from other failures (loud).
    # -w '%{http_code}' prints the numeric code on stdout; --silent
    # suppresses the progress bar so the file content stays clean.
    local body_code
    body_code="$(curl -sSL --connect-timeout 15 --max-time 600 \
      -w '\nHTTP_STATUS:%{http_code}\n' \
      -o "$out" "$url" 2>/dev/null; echo "CURL_RC:$?")"
    local curl_rc
    curl_rc="$(printf '%s' "$body_code" | sed -nE 's/^CURL_RC:(.*)$/\1/p')"
    local http_code
    http_code="$(printf '%s' "$body_code" | sed -nE 's/^HTTP_STATUS:([0-9]{3})$/\1/p')"

    if [ "${curl_rc:-1}" -eq 0 ] && [ -n "$http_code" ] && [ "$http_code" -lt 400 ]; then
      return 0
    fi

    last_http="$http_code"
    # A logical failure (4xx/5xx with a curl_rc of 0) is still a failure:
    # use a non-zero rc so callers and the function's final return value
    # report what the wire actually said, not what curl's exit code was.
    if [ -n "$http_code" ] && [ "$http_code" -ge 400 ]; then
      rc=22
    else
      rc="${curl_rc:-1}"
    fi

    # Non-retryable: any failure that is NOT a 429/5xx. This keeps
    # configuration errors (DNS, TLS, --max-time) loud on the first
    # attempt instead of burying them under backoff sleep.
    if [ -z "$http_code" ] || { [ -n "$http_code" ] && [ "$http_code" -ne 429 ] && [ "$http_code" -lt 500 ]; }; then
      break
    fi

    if [ $attempt -eq $max_attempts ]; then
      break
    fi

    if [ -n "${HERMES_INSTALL_DOWNLOAD_DISABLE_RETRY:-}" ]; then
      break
    fi

    local sleep_s=$((attempt * attempt + 1))
    local msg="install download retry $((attempt + 1))/$max_attempts after HTTP $http_code from $url (sleep ${sleep_s}s)"
    printf '%s\n' "$msg" >&2
    if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
      printf -- '- **%s** — treating as transient infrastructure.\n' "$msg" \
        >>"$GITHUB_STEP_SUMMARY"
    fi
    sleep "$sleep_s"
    attempt=$((attempt + 1))
  done

  # Exhausted: emit a single, greppable "transport unavailable" line that
  # names the URL and the last observed status so the CI summary can
  # report the cause by name. Persistent infra failures must NEVER look
  # like a product defect (#1605 acceptance #2).
  if [ -n "$last_http" ] && { [ "$last_http" -eq 429 ] || [ "$last_http" -ge 500 ]; }; then
    local final="install download transport unavailable: HTTP $last_http from $url after $attempt attempts — reporting as infrastructure, not product"
    printf '%s\n' "$final" >&2
    if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
      printf -- '- **%s**\n' "$final" >>"$GITHUB_STEP_SUMMARY"
    fi
  fi
  return "$rc"
}
