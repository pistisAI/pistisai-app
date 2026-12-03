#!/usr/bin/env bash
# Start the venv's Hermes gateway API on loopback with a throwaway home and
# check that GET /health answers "ok" with exactly the supported version.
# Fails (never skips) when Hermes is absent. Reads the same manifest as the
# installer; see scripts/hermes/install-hermes.sh.
#
# Usage: scripts/hermes/health-check-hermes.sh --venv DIR [--port N] [--timeout SECONDS]
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
manifest="${HERMES_MANIFEST:-$root/assets/pistisai/hermes/supported-hermes.json}"
venv=""
port=""
timeout_s=60

while [ $# -gt 0 ]; do
  case "$1" in
    --venv) venv="${2:?--venv needs a directory}"; shift 2 ;;
    --port) port="${2:?--port needs a number}"; shift 2 ;;
    --timeout) timeout_s="${2:?--timeout needs seconds}"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
[ -n "$venv" ] || { echo "--venv DIR is required" >&2; exit 2; }

launcher="$venv/hermes-agent/.hermes/bin/hermes"
if [ ! -x "$launcher" ]; then
  echo "FAIL: Hermes is not installed in $venv" >&2
  exit 1
fi

field() {
  python3 -I - "$manifest" "$1" <<'PY'
import json, sys
node = json.load(open(sys.argv[1]))
for part in sys.argv[2].split("."):
    node = node[part]
print(node)
PY
}

version="$(field version)"
host="$(field apiHost)"
port="${port:-$(field apiPort)}"

# The dependency environment lives under HERMES_HOME/installs, so the gateway
# must run with the install home (not a fresh throwaway), or its imports
# (ruamel, etc.) are not on the path.
home="$venv/home"
log="$(mktemp)"
pid=""
cleanup() {
  if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  rm -f "$log"
}
trap cleanup EXIT

key="psk_$(python3 -I -c 'import secrets; print(secrets.token_hex(32))')"
HERMES_HOME="$home" API_SERVER_ENABLED=true API_SERVER_KEY="$key" \
  API_SERVER_HOST="$host" API_SERVER_PORT="$port" \
  "$launcher" gateway run >"$log" 2>&1 &
pid=$!

body=""
for _ in $(seq 1 "$timeout_s"); do
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "FAIL: Hermes exited before answering" >&2
    cat "$log" >&2
    exit 1
  fi
  if body="$(curl -fsS --max-time 2 "http://$host:$port/health" 2>/dev/null)"; then
    break
  fi
  body=""
  sleep 1
done

if [ -z "$body" ]; then
  echo "FAIL: no /health answer on $host:$port within ${timeout_s}s" >&2
  cat "$log" >&2
  exit 1
fi
echo "health: $body"

python3 -I - "$body" "$version" <<'PY'
import json, sys
data = json.loads(sys.argv[1])
if data.get("status") != "ok":
    sys.exit(f"FAIL: status is {data.get('status')!r}, expected 'ok'")
if data.get("version") != sys.argv[2]:
    sys.exit(f"FAIL: running version {data.get('version')!r}, supported {sys.argv[2]!r}")
print(f"OK: Hermes {data['version']} is healthy on loopback")
PY
