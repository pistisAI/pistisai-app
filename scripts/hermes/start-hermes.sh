#!/usr/bin/env bash
# Start the installed Hermes gateway API on loopback and leave it running for
# acceptance tests. Unlike health-check-hermes.sh (which starts, checks and
# stops) this keeps the process alive and writes its connection details to
# --state-dir for later steps. Fails (never skips) when Hermes is absent,
# exits early or is not healthy at exactly the supported version in time.
#
# The pistisai plugin is copied into the throwaway Hermes home and enabled the
# way the app installer does.
#
# Model route: when ACCEPTANCE_MODEL_API_KEY is set, ACCEPTANCE_MODEL_ID and
# ACCEPTANCE_MODEL_BASE_URL are required and written to the throwaway Hermes
# config as an OpenAI-compatible endpoint. Without a key, Hermes still starts
# (so runtime health is tested) and the state file says model_route=none.
# The key is only ever written to the throwaway config, never printed.
#
# Usage: scripts/hermes/start-hermes.sh --venv DIR --state-dir DIR [--port N] [--timeout SECONDS]
# Writes: DIR/env (KEY=value lines: url, key of the throwaway local server,
#         pid, home, version, model route), DIR/gateway.log
# Stop:   scripts/hermes/stop-hermes.sh --state-dir DIR
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
manifest="${HERMES_MANIFEST:-$root/assets/pistisai/hermes/supported-hermes.json}"
venv=""
state=""
port=""
timeout_s=90

while [ $# -gt 0 ]; do
  case "$1" in
    --venv) venv="${2:?--venv needs a directory}"; shift 2 ;;
    --state-dir) state="${2:?--state-dir needs a directory}"; shift 2 ;;
    --port) port="${2:?--port needs a number}"; shift 2 ;;
    --timeout) timeout_s="${2:?--timeout needs seconds}"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
[ -n "$venv" ] || { echo "--venv DIR is required" >&2; exit 2; }
[ -n "$state" ] || { echo "--state-dir DIR is required" >&2; exit 2; }

if [ ! -x "$venv/bin/hermes" ]; then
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

mkdir -p "$state"
home="$state/hermes-home"
mkdir -p "$home/plugins"
log="$state/gateway.log"

# Plugin: same files the app installer copies.
cp -R "$root/assets/pistisai/hermes/plugins/pistisai" "$home/plugins/pistisai"
if ! HERMES_HOME="$home" "$venv/bin/hermes" plugins enable pistisai \
  --no-allow-tool-override >"$state/plugin-enable.log" 2>&1; then
  echo "FAIL: could not enable the pistisai plugin" >&2
  cat "$state/plugin-enable.log" >&2
  exit 1
fi

model_route="none"
if [ -n "${ACCEPTANCE_MODEL_API_KEY:-}" ]; then
  : "${ACCEPTANCE_MODEL_ID:?ACCEPTANCE_MODEL_ID (the pinned model id) is required when a model key is set}"
  : "${ACCEPTANCE_MODEL_BASE_URL:?ACCEPTANCE_MODEL_BASE_URL is required when a model key is set}"
  python3 -I - "$home/config.yaml" <<'PY'
import json, os, sys
cfg = {
    "model": {
        "default": os.environ["ACCEPTANCE_MODEL_ID"],
        "provider": "custom",
        "base_url": os.environ["ACCEPTANCE_MODEL_BASE_URL"],
        "api_key": os.environ["ACCEPTANCE_MODEL_API_KEY"],
    }
}
# JSON is valid YAML; avoids needing a YAML library and quoting bugs.
fd = os.open(sys.argv[1], os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
with os.fdopen(fd, "w") as f:
    json.dump(cfg, f)
PY
  model_route="configured"
fi

key="psk_$(python3 -I -c 'import secrets; print(secrets.token_hex(32))')"
HERMES_HOME="$home" API_SERVER_ENABLED=true API_SERVER_KEY="$key" \
  API_SERVER_HOST="$host" API_SERVER_PORT="$port" \
  nohup "$venv/bin/hermes" gateway run >"$log" 2>&1 &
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
  kill "$pid" 2>/dev/null || true
  cat "$log" >&2
  exit 1
fi

if ! python3 -I - "$body" "$version" <<'PY'
import json, sys
data = json.loads(sys.argv[1])
if data.get("status") != "ok":
    sys.exit(f"FAIL: status is {data.get('status')!r}, expected 'ok'")
if data.get("version") != sys.argv[2]:
    sys.exit(f"FAIL: running version {data.get('version')!r}, supported {sys.argv[2]!r}")
PY
then
  kill "$pid" 2>/dev/null || true
  exit 1
fi

umask 077
cat >"$state/env" <<ENV
HERMES_URL=http://$host:$port
HERMES_API_KEY=$key
HERMES_PID=$pid
HERMES_HOME=$home
HERMES_VERSION=$version
HERMES_MODEL_ROUTE=$model_route
ENV
echo "OK: Hermes $version healthy on http://$host:$port (model route: $model_route)"
