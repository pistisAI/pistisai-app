#!/usr/bin/env bash
# Regression tests for scripts/ci/trigger_dokploy_deploy.sh
#
# Runs the real script against a local HTTP server that answers like Dokploy
# does, and asserts the exit status and the audit line for each case.
#
# The case that matters: a webhook that answers 401 must not end the deploy
# when the API path is configured (#1367).
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/trigger_dokploy_deploy.sh"
port="${PORT:-18899}"
failures=0
tmpdir="$(mktemp -d)"
server_pid=""

cleanup() {
  [[ -n "$server_pid" ]] && kill "$server_pid" 2>/dev/null
  rm -rf "$tmpdir"
}
trap cleanup EXIT

cat >"$tmpdir/server.py" <<'PY'
import http.server, json, sys

class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        n = int(self.headers.get('content-length', 0))
        self.rfile.read(n)
        if self.path.startswith('/webhook401'):
            code = 401
        elif self.path.startswith('/webhook200'):
            code = 200
        elif self.path.startswith('/api/compose.deploy'):
            code = 200
        else:
            code = 404
        self.send_response(code)
        self.send_header('content-type', 'application/json')
        self.end_headers()
        self.wfile.write(json.dumps({'ok': code == 200}).encode())

    def log_message(self, *args):
        pass

http.server.HTTPServer(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
PY

python3 "$tmpdir/server.py" "$port" &
server_pid=$!
for _ in $(seq 1 50); do
  curl -s -o /dev/null "http://127.0.0.1:${port}/" && break
  sleep 0.1
done

# Prints captured output indented under a failing case.
indent() { printf '    %s\n' "${1//$'\n'/$'\n'    }"; }

# check <name> <expected-exit> <expected-substring> <env assignments...>
check() {
  local name="$1" want_exit="$2" want_text="$3"
  shift 3
  local out status
  out="$(env "$@" bash "$script" 2>&1)"
  status=$?
  if [[ "$status" != "$want_exit" ]]; then
    echo "FAIL ${name}: exit ${status}, expected ${want_exit}"
    indent "$out"
    failures=$((failures + 1))
    return
  fi
  if ! grep -qF -- "$want_text" <<<"$out"; then
    echo "FAIL ${name}: output does not contain: ${want_text}"
    indent "$out"
    failures=$((failures + 1))
    return
  fi
  echo "ok   ${name}"
}

base="http://127.0.0.1:${port}"

check "webhook 401 falls back to the API" 0 \
  "outcome=accepted | API deploy accepted after webhook rejected (HTTP 401)" \
  DOKPLOY_TARGET_LABEL=backend \
  DOKPLOY_WEBHOOK_URL="${base}/webhook401" \
  DOKPLOY_API_URL="$base" \
  DOKPLOY_API_KEY=test-key \
  DOKPLOY_COMPOSE_ID=test-compose \
  DOKPLOY_IMAGE_NAME=ghcr.io/pistisai/pistisai-app/api-backend

check "webhook 200 is used as-is" 0 \
  "outcome=accepted | webhook accepted" \
  DOKPLOY_TARGET_LABEL=web \
  DOKPLOY_WEBHOOK_URL="${base}/webhook200" \
  DOKPLOY_API_URL="$base" \
  DOKPLOY_API_KEY=test-key \
  DOKPLOY_COMPOSE_ID=test-compose

check "webhook 401 without API fallback fails closed" 1 \
  "no API fallback is configured" \
  DOKPLOY_TARGET_LABEL=backend \
  DOKPLOY_WEBHOOK_URL="${base}/webhook401"

check "API path alone still deploys" 0 \
  "outcome=accepted | API deploy accepted" \
  DOKPLOY_TARGET_LABEL=backend \
  DOKPLOY_API_URL="$base" \
  DOKPLOY_API_KEY=test-key \
  DOKPLOY_COMPOSE_ID=test-compose

check "nothing configured fails closed" 1 \
  "production deploy is not configured" \
  DOKPLOY_TARGET_LABEL=backend

if [[ "$failures" -ne 0 ]]; then
  echo "${failures} case(s) failed"
  exit 1
fi
echo "all cases passed"
