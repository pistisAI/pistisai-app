#!/usr/bin/env bash
# CI-only helper for the model-fidelity mode of the approval spike (issue #1351).
# Downloads the pinned llama.cpp release and the pinned model, verifies the
# model's SHA-256, starts llama-server on loopback and waits until it is healthy.
# Same hosts and pinning style as scripts/spikes/install/linux-install-spike.sh.
# Nothing here is product code, and nothing is downloaded outside CI.
#
# Downloads (CI only): the llama.cpp release asset from its GitHub release page,
# and one GGUF layer from the Docker Hub model registry (auth.docker.io,
# registry-1.docker.io, and the registry's blob CDN).
#
# Usage: fetch_local_model.sh --work DIR [--port N]
# Output: DIR/llama-server.log, DIR/pins.txt (what was fetched, with checksums).
set -euo pipefail

work=""; port=18080
while [ $# -gt 0 ]; do
  case "$1" in
    --work) work="${2:?}"; shift 2 ;;
    --port) port="${2:?}"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
[ -n "$work" ] || { echo "--work is required" >&2; exit 2; }

LLAMA_TAG="b6000"
LLAMA_URL="https://github.com/ggml-org/llama.cpp/releases/download/${LLAMA_TAG}/llama-${LLAMA_TAG}-bin-ubuntu-x64.zip"
# Qwen2.5 3B Instruct, Q4_K_M, as published under ai/qwen2.5 on the Docker Hub
# model registry. The GGUF layer digest below IS the SHA-256 of the file.
MODEL_REPO="ai/qwen2.5"
MODEL_TAG="3B-Q4_K_M"
MODEL_SHA256="48f4925de3417c3e259c5b460024ec9907458c52c9a7aab81269a4befd473e5e"
MODEL_CTX=65536   # Hermes refuses a model with a context window below 64000

mkdir -p "$work"
curl -fsSL --retry 3 -o "$work/llama.zip" "$LLAMA_URL"
llama_sha="$(sha256sum "$work/llama.zip" | awk '{print $1}')"
python3 -I -m zipfile -e "$work/llama.zip" "$work/llama" >/dev/null
rm -f "$work/llama.zip"
bin="$(find "$work/llama" -name llama-server | head -1)"
chmod +x "$bin" "$(dirname "$bin")"/llama-* 2>/dev/null || true

tok="$(curl -fsS "https://auth.docker.io/token?service=registry.docker.io&scope=repository:$MODEL_REPO:pull" |
  python3 -I -c 'import sys,json;print(json.load(sys.stdin)["token"])')"
curl -fsSL --retry 3 -H "Authorization: Bearer $tok" -o "$work/model.gguf" \
  "https://registry-1.docker.io/v2/$MODEL_REPO/blobs/sha256:$MODEL_SHA256"
got="$(sha256sum "$work/model.gguf" | awk '{print $1}')"
if [ "$got" != "$MODEL_SHA256" ]; then
  echo "model SHA-256 mismatch: got $got, pinned $MODEL_SHA256" >&2
  exit 1
fi
{
  echo "llama.cpp $LLAMA_TAG asset sha256 (recorded, not pinned): $llama_sha"
  echo "model $MODEL_REPO:$MODEL_TAG sha256 (pinned, verified): $got"
} | tee "$work/pins.txt"

setsid nohup "$bin" -m "$work/model.gguf" --host 127.0.0.1 --port "$port" -c "$MODEL_CTX" --jinja \
  --temp 0.3 --seed 1 >"$work/llama-server.log" 2>&1 </dev/null &
pid=$!
echo "$pid" >"$work/llama-server.pid"
for _ in $(seq 1 180); do
  if curl -fsS --max-time 2 "http://127.0.0.1:$port/health" >/dev/null 2>&1; then
    echo "llama-server healthy on 127.0.0.1:$port"
    exit 0
  fi
  kill -0 "$pid" 2>/dev/null || { echo "llama-server exited" >&2; tail -20 "$work/llama-server.log" >&2; exit 1; }
  sleep 1
done
echo "llama-server did not become healthy" >&2
exit 1
