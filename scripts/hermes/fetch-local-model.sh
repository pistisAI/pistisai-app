#!/usr/bin/env bash
# CI-only: run a pinned local model for the acceptance job when no hosted model
# key is available (fork pull requests, or a repository without the secret).
# Downloads the pinned llama.cpp release and the pinned GGUF, verifies the
# model's SHA-256, starts llama-server on loopback with temperature 0 and a
# fixed seed, and waits until it answers. Fails by name if any step fails; it
# never skips. Nothing here ships in the app.
#
# Downloads (CI only): the llama.cpp release asset from its GitHub release page,
# and one GGUF layer from the Docker Hub model registry (auth.docker.io,
# registry-1.docker.io and the registry's blob CDN).
#
# Usage: fetch-local-model.sh --work DIR [--port N]
# Output: DIR/llama-server.log, DIR/pins.txt, DIR/llama-server.pid,
#         DIR/env (LOCAL_MODEL_BASE_URL, LOCAL_MODEL_ID, LOCAL_MODEL_CTX)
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
# model registry. The GGUF layer digest IS the SHA-256 of the file.
MODEL_REPO="ai/qwen2.5"
MODEL_TAG="3B-Q4_K_M"
MODEL_SHA256="48f4925de3417c3e259c5b460024ec9907458c52c9a7aab81269a4befd473e5e"
MODEL_ID="qwen2.5-3b-instruct-q4_k_m"
MODEL_CTX=65536   # Hermes refuses a model with a context window below 64000

fail() { echo "FAIL (local model): $*" >&2; exit 1; }

mkdir -p "$work"
curl -fsSL --retry 3 -o "$work/llama.zip" "$LLAMA_URL" || fail "could not download llama.cpp $LLAMA_TAG"
llama_sha="$(sha256sum "$work/llama.zip" | awk '{print $1}')"
python3 -I -m zipfile -e "$work/llama.zip" "$work/llama" >/dev/null
rm -f "$work/llama.zip"
bin="$(find "$work/llama" -name llama-server | head -1)"
[ -n "$bin" ] || fail "llama-server is not in the llama.cpp release asset"
chmod +x "$bin" "$(dirname "$bin")"/llama-* 2>/dev/null || true

tok="$(curl -fsS --retry 3 "https://auth.docker.io/token?service=registry.docker.io&scope=repository:$MODEL_REPO:pull" |
  python3 -I -c 'import sys,json;print(json.load(sys.stdin)["token"])')" || fail "no registry token for $MODEL_REPO"
curl -fsSL --retry 3 -H "Authorization: Bearer $tok" -o "$work/model.gguf" \
  "https://registry-1.docker.io/v2/$MODEL_REPO/blobs/sha256:$MODEL_SHA256" || fail "could not download the model"
got="$(sha256sum "$work/model.gguf" | awk '{print $1}')"
[ "$got" = "$MODEL_SHA256" ] || fail "model SHA-256 mismatch: got $got, pinned $MODEL_SHA256"
{
  echo "llama.cpp $LLAMA_TAG asset sha256 (recorded, not pinned): $llama_sha"
  echo "model $MODEL_REPO:$MODEL_TAG sha256 (pinned, verified): $got"
  echo "sampling: temperature 0, seed 1"
} | tee "$work/pins.txt"

setsid nohup "$bin" -m "$work/model.gguf" --host 127.0.0.1 --port "$port" -c "$MODEL_CTX" \
  --jinja -np 1 --alias "$MODEL_ID" --temp 0 --seed 1 >"$work/llama-server.log" 2>&1 </dev/null &
pid=$!
echo "$pid" >"$work/llama-server.pid"
for _ in $(seq 1 240); do
  if curl -fsS --max-time 2 "http://127.0.0.1:$port/health" >/dev/null 2>&1; then
    printf 'LOCAL_MODEL_BASE_URL=http://127.0.0.1:%s/v1\nLOCAL_MODEL_ID=%s\nLOCAL_MODEL_CTX=%s\n' "$port" "$MODEL_ID" "$MODEL_CTX" >"$work/env"
    echo "OK: llama-server healthy on 127.0.0.1:$port (model $MODEL_ID, temperature 0)"
    exit 0
  fi
  kill -0 "$pid" 2>/dev/null || { tail -20 "$work/llama-server.log" >&2; fail "llama-server exited"; }
  sleep 1
done
tail -20 "$work/llama-server.log" >&2
fail "llama-server did not become healthy"
