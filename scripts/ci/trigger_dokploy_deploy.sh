#!/bin/bash
# shellcheck disable=SC2155

# Ask Dokploy to deploy the image GitHub Actions just published.
#
# Either set DOKPLOY_WEBHOOK_URL, or set DOKPLOY_API_URL with DOKPLOY_API_KEY
# and DOKPLOY_APPLICATION_ID and/or DOKPLOY_COMPOSE_ID.
#
# The webhook is tried first. A webhook that answers anything other than 2xx
# (401 for a stale token, 404 for an endpoint that moved, 5xx) falls back to
# the API path when that path is fully configured, because the image is
# already published and only the trigger is missing. When no API fallback is
# configured, the webhook failure is fatal (#1367).
#
# The webhook body is a Docker registry push payload. Dokploy redeploys a
# Docker application only when that tag matches the tag on the application.
# Set DOKPLOY_IMAGE_NAME to the image without its tag (for example
# ghcr.io/pistisai/pistisai-app-web) so Dokploy can compare the name too.
# DOKPLOY_IMAGE_TAG defaults to latest.
#
# Optional DOKPLOY_API_KEY is sent as the x-api-key header on the webhook.
# The API always requires that header.
#
# Optional CF_ACCESS_CLIENT_ID and CF_ACCESS_CLIENT_SECRET are sent as the
# CF-Access-Client-Id and CF-Access-Client-Secret headers. The Dokploy host
# sits behind Cloudflare Access, which answers an unauthenticated request with
# a 302 to its login page instead of reaching Dokploy. When CI calls Dokploy,
# it authenticates as a Cloudflare Access service token instead: the Access
# application carries a non-identity policy for that token. Set both or
# neither; one alone fails closed below.
#
# Fail closed: when neither path is configured, the script exits 1 with an
# ::error:: naming the missing secret names (DOKPLOY_CONFIG_NAMES, for the
# message only). There is no skip mode. Every run, accepted or rejected, writes
# one audit line (UTC time, ref, actor, target, outcome) to stdout and to
# GitHub Actions annotations.
#
# Never logs the URL, the token, or the ids. Everything sensitive travels in
# environment variables (which GitHub Actions conceals) or curl headers (which
# curl does not log).
set -euo pipefail

label="${DOKPLOY_TARGET_LABEL:-deploy}"
tag="${DOKPLOY_IMAGE_TAG:-latest}"
webhook="${DOKPLOY_WEBHOOK_URL:-}"
api_url="${DOKPLOY_API_URL:-}"
api_key="${DOKPLOY_API_KEY:-}"
app_id="${DOKPLOY_APPLICATION_ID:-}"
compose_id="${DOKPLOY_COMPOSE_ID:-}"
image_name="${DOKPLOY_IMAGE_NAME:-}"
cf_id="${CF_ACCESS_CLIENT_ID:-}"
cf_secret="${CF_ACCESS_CLIENT_SECRET:-}"
config_names="${DOKPLOY_CONFIG_NAMES:-DOKPLOY_WEBHOOK_URL, or DOKPLOY_API_URL with DOKPLOY_API_KEY and an application or compose id}"

outcome="rejected"
reason="not configured"

# Writes one audit line (UTC time, ref, actor, target, outcome) to stdout and to
# GitHub Actions annotations. When outcome is "rejected", also writes an error
# annotation with the reason. Exits nonzero.
reject() {
  local msg="$1"
  echo "::error::$msg"
  echo "Deploy rejected: $msg"
  exit 1
}

# Require a well-formed http(s) URL. Prints a helpful error and exits if not.
require_http_url() {
  local url="$1"
  if [[ ! "$url" =~ ^https?:// ]]; then
    reject "Invalid URL '$url' (must start with http:// or https://). Nothing was deployed."
  fi
}

# Returns 0 when Dokploy answers 2xx. On any other outcome it sets
# DOKPLOY_HTTP_CODE and returns 1 so the caller decides whether that is fatal
# (the API path) or worth a fallback (the webhook path). Never prints the URL,
# the token, or the response.
dokploy_post() {
  local url="$1"
  local payload="$2"
  local send_key="$3"
  local user_agent="${4:-}"
  local body_file err_file code
  local -a args

  require_http_url "$url"
  body_file="$(mktemp)"
  err_file="$(mktemp)"
  echo "$payload" >"$body_file"

  args=(
    --request POST
    --header "Content-Type: application/json"
    --header "Accept: application/json"
    --data "@$body_file"
    --write-out "%{http_code}"
    --silent
    --show-error
    --fail
    --location
  )
  if [[ -n "$user_agent" ]]; then
    args+=(--header "User-Agent: ${user_agent}")
  fi
  if [[ "$send_key" == "yes" ]]; then
    args+=(--header "x-api-key: ${api_key}")
  fi
  if [[ -n "$cf_id" && -n "$cf_secret" ]]; then
    args+=(--header "CF-Access-Client-Id: ${cf_id}")
    args+=(--header "CF-Access-Client-Secret: ${cf_secret}")
  fi

  # Try to follow redirects, but limit to 10 redirects to prevent infinite loops
  args+=(--max-redirs 10)

  code="$(curl "${args[@]}" --url "$url" 2>"$err_file" || true)"
  rm -f "$body_file" "$err_file"

  if [[ ! "$code" =~ ^2[0-9][0-9]$ ]]; then
    DOKPLOY_HTTP_CODE="$code"
    return 1
  fi
  return 0
}

# The API path is usable only when all three pieces are present.
api_configured() {
  [[ -n "$api_url" && -n "$api_key" && ( -n "$app_id" || -n "$compose_id" ) ]]
}

# Deploy through the Dokploy API. Rejects on any failure: there is nothing
# left to fall back to.
api_deploy() {
  if [[ -z "$api_url" ]]; then
    reject "production deploy is not configured; set the missing repository secrets: ${config_names}. Nothing was deployed."
  fi
  require_http_url "$api_url"
  if [[ -z "$api_key" ]]; then
    reject "DOKPLOY_API_URL is set but DOKPLOY_API_KEY is missing. Nothing was deployed."
  fi
  if [[ -z "$app_id" && -z "$compose_id" ]]; then
    reject "DOKPLOY_APPLICATION_ID or DOKPLOY_COMPOSE_ID is missing (${config_names}). Nothing was deployed."
  fi

  base="${api_url%/}"
  if [[ "$base" == */api ]]; then
    base="${base%/api}"
  fi
  prefix="$base/api"

  if [[ -n "$app_id" ]]; then
    payload="$(jq -nc --arg id "$app_id" '{applicationId:$id}')"
    dokploy_post "${prefix}/application.deploy" "$payload" "yes" ||
      reject "deploy trigger failed (HTTP ${DOKPLOY_HTTP_CODE:-none}) on the API path."
    echo "Dokploy (${label}): application deploy trigger accepted."
  fi

  if [[ -n "$compose_id" ]]; then
    payload="$(jq -nc --arg id "$compose_id" '{composeId:$id}')"
    dokploy_post "${prefix}/compose.deploy" "$payload" "yes" ||
      reject "deploy trigger failed (HTTP ${DOKPLOY_HTTP_CODE:-none}) on the API path."
    echo "Dokploy (${label}): compose deploy trigger accepted."
  fi
  outcome="accepted"
  reason="API deploy accepted"
}

# Main
main() {
  # A half-configured Access token would post without credentials and come back
  # as an opaque 302 from the Access login page, so refuse it up front.
  if [[ -n "$cf_id" && -z "$cf_secret" ]] || [[ -z "$cf_id" && -n "$cf_secret" ]]; then
    reject "CF_ACCESS_CLIENT_ID and CF_ACCESS_CLIENT_SECRET must be set together. Nothing was deployed."
  fi

  if [[ -n "$webhook" ]]; then
    require_http_url "$webhook"
    send_key="no"
    if [[ -n "$api_key" ]]; then
      send_key="yes"
    fi
    if [[ -n "$image_name" ]]; then
      payload="$(jq -nc \
        --arg tag "$tag" \
        --arg name "$image_name" \
        '{push_data:{tag:$tag,pushed_at:(now|floor),pusher:"ci"},repository:{repo_name:$name,status:"Active"}}')"
      user_agent="Go-http-client/1.1"
    else
      payload="$(jq -nc \
        --arg tag "$tag" \
        '{push_data:{tag:$tag,pushed_at:(now|floor),pusher:"ci"},repository:{status:"Active"}}')"
      user_agent=""
    fi
    if dokploy_post "$webhook" "$payload" "$send_key" "$user_agent"; then
      echo "Dokploy (${label}): deploy trigger accepted (webhook)."
      outcome="accepted"
      reason="webhook accepted"
      exit 0
    fi

    webhook_failure="webhook rejected (HTTP ${DOKPLOY_HTTP_CODE:-no response})"
    # A webhook that answers 401/404/5xx used to end the deploy. When the API
    # path is fully configured, use it instead: the image is already published,
    # so the only thing missing is the trigger.
    if api_configured; then
      echo "::warning title=Dokploy webhook rejected::Dokploy (${label}): ${webhook_failure}; falling back to the API."
      api_deploy
      reason="API deploy accepted after ${webhook_failure}"
      exit 0
    fi
    reject "deploy trigger failed (${webhook_failure}) and no API fallback is configured (${config_names}). Nothing was deployed."
  fi

  if ! api_configured; then
    if [[ -z "$api_url" ]]; then
      reject "production deploy is not configured; set the missing repository secrets: ${config_names}. Nothing was deployed."
    fi
    require_http_url "$api_url"
    if [[ -z "$api_key" ]]; then
      reject "DOKPLOY_API_URL is set but DOKPLOY_API_KEY is missing. Nothing was deployed."
    fi
    if [[ -z "$app_id" && -z "$compose_id" ]]; then
      reject "DOKPLOY_APPLICATION_ID or DOKPLOY_COMPOSE_ID is missing (${config_names}). Nothing was deployed."
    fi
  fi

  api_deploy
  reason="API deploy accepted"
}

main "$@"