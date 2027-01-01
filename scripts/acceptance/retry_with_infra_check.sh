#!/usr/bin/env bash
# Infrastructure-aware retry wrapper for the acceptance runner (#1523).
#
# The personal acceptance leg calls a hosted model through Hermes. The model
# provider may rate-limit (HTTP 429) or refuse on credit (HTTP 402); both
# look identical to a product defect in the test output (an empty model
# answer, a "the model did not answer 17 + 25 correctly" reason). Without a
# retry, a flaky provider reads as a regression.
#
# This helper is sourced by scripts/run_acceptance_real_hermes.sh. It
# exposes two functions and writes a single, greppable line to both stdout
# (visible in CI console output) and the GitHub step summary, so CI can
# surface infrastructure failures by name rather than misread them as a
# product defect.
#
# Public API:
#   is_infra_failure <log_path>
#       Echoes the matched signal on stdout and returns 0 when <log_path>
#       contains an HTTP 402 or 429 signal from the model provider,
#       returns 1 otherwise.
#
#   retry_run_flutter <log_path>
#       Calls run_flutter (a function the caller defines) once. If it
#       fails and is_infra_failure is true, prints a "model route
#       unavailable" line and calls run_flutter once more. Returns 0 on
#       success, the final flutter test exit code on failure (so a
#       permanent product failure still fails the script the same way it
#       would have without the wrapper).
#
# Environment:
#   GITHUB_STEP_SUMMARY  Path to the GitHub Actions step summary file.
#                        Optional. When unset, summary lines are skipped.
#
# Patterns detected (broad on purpose; OpenRouter's "can only afford" text
# is included so the existing 402 case is recognised without depending on
# exact wording the provider may change):
#   - HTTP 402, HTTP 429
#   - "402 Payment Required", "429 Too Many Requests"
#   - "status code" followed by 402 or 429 (with optional JSON punctuation)
#   - "can only afford <n>" (OpenRouter's 402 body text)
retry_with_infra_check_loaded=1

# Patterns are intentionally broad; grep -E handles JSON punctuation and
# whitespace without a hand-rolled parser.
_RETRY_INFRA_PATTERNS='HTTP (402|429)|402 Payment Required|429 Too Many Requests|status code["=: ]+(402|429)|can only afford [0-9]+'

# is_infra_failure <log_path>
# Echoes the matched signal on stdout (so the caller can include it in
# log/summary lines) and returns 0 when found, 1 otherwise.
is_infra_failure() {
  local log_path="$1"
  if [ -z "$log_path" ] || [ ! -f "$log_path" ]; then
    return 1
  fi
  local hit
  hit=$(grep -m1 -oE "$_RETRY_INFRA_PATTERNS" "$log_path" 2>/dev/null || true)
  if [ -n "$hit" ]; then
    printf '%s' "$hit"
    return 0
  fi
  return 1
}

# Internal: write a line to the GitHub step summary when one is configured.
# Falls back silently so local dev runs do not error.
_retry_summary() {
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    printf '%s\n' "$1" >>"$GITHUB_STEP_SUMMARY"
  fi
}

# retry_run_flutter <log_path>
# Runs run_flutter once. On a failure that looks like an HTTP 402/429 from
# the model provider, writes a clear "model route unavailable" line and
# calls run_flutter once more. Returns 0 on success, the final flutter
# test exit code on failure (so a permanent product failure still fails
# the script the same way it would have without the wrapper).
#
# Issue #1523 acceptance criterion 1: the log/summary line names both the
# provider status (HTTP 402 / HTTP 429) AND the model id, so an operator
# reading the CI summary can tell at a glance which route failed. The
# model id is read from ACCEPTANCE_MODEL_ID, which scripts/hermes/
# merge_model_config.py exports from the CI variables. When the variable
# is empty (local model leg, fork PR without the secret) the suffix is
# omitted and the original "HTTP <code> — …" line is preserved verbatim,
# so older log scrapers and the existing tests still match.
retry_run_flutter() {
  local log_path="$1"
  local max_attempts=2
  local attempt=1
  local rc=0
  local infra_hit=""
  local model_id="${ACCEPTANCE_MODEL_ID:-}"
  local model_suffix=""
  if [ -n "$model_id" ]; then
    model_suffix=" (model: ${model_id})"
  fi

  while [ $attempt -le $max_attempts ]; do
    # Capture run_flutter's exit code BEFORE any if-fi block. The exit
    # code of an `if cmd; then ... fi` block is always 0 (the conditional
    # itself succeeded); the conditional's true/false result is reachable
    # only via the if branch, not via $?.
    local flutter_rc=0
    run_flutter
    flutter_rc=$?
    if [ "$flutter_rc" -eq 0 ]; then
      # A retry that recovered also leaves a marker, so an operator
      # reviewing the log can see the first attempt was an infra failure
      # and not a flaky product failure. $attempt is the successful
      # attempt number (1-based, <= max_attempts).
      if [ -n "$infra_hit" ]; then
        local recovered
        recovered="model route unavailable: ${infra_hit}${model_suffix} — recovered on retry (attempt $attempt/$max_attempts)"
        printf '%s\n' "$recovered"
        _retry_summary "- **${recovered}** — reporting as transient infrastructure."
      fi
      return 0
    fi
    rc=$flutter_rc
    if [ $attempt -eq $max_attempts ]; then
      break
    fi
    # Only treat infrastructure failures as retryable. A product assertion
    # failure (e.g. wrong model answer, missing egress line) is not a
    # transient provider issue; retrying would just hide a real defect.
    local hit
    hit=$(is_infra_failure "$log_path" || true)
    if [ -z "$hit" ]; then
      break
    fi
    infra_hit="$hit"
    local msg
    msg="model route unavailable: ${hit}${model_suffix} — retrying once (attempt $attempt/$max_attempts)"
    printf '%s\n' "$msg"
    _retry_summary "- **${msg}**"
    attempt=$((attempt + 1))
  done

  if [ -n "$infra_hit" ]; then
    # The retry also failed (or this was the final attempt). Surface the
    # infrastructure signal one more time so the CI summary reports the
    # cause by name, not as an empty model answer.
    local final
    final="model route unavailable: ${infra_hit}${model_suffix} — retry exhausted after $max_attempts attempts"
    printf '%s\n' "$final"
    _retry_summary "- **${final}** — reporting as infrastructure, not product."
  fi
  return $rc
}
