#!/usr/bin/env bash
# WP-10a spike (issue #1350): unattended, non-root install of the three things
# the setup wizard must provide, with timing, disk use and a network/admin
# ledger. Linux half. Output: $WORK/results.tsv (stage, seconds, MiB on disk,
# status, note) plus the raw logs under $WORK/logs.
#
# Stages: hermes | tesseract | model | all (default)
# Usage:  scripts/spikes/install/linux-install-spike.sh [--work DIR] [--stage S]
#
# Run it as an ordinary user (it refuses root). Nothing here is product code.
# The Hermes pin is assets/pistisai/hermes/supported-hermes.json (read by
# scripts/hermes/install-hermes.sh); the other pins are below.
set -uo pipefail

root="$(cd "$(dirname "$0")/../../.." && pwd)"
work="${TMPDIR:-/tmp}/pistisai-install-spike"
stage="all"
while [ $# -gt 0 ]; do
  case "$1" in
    --work) work="${2:?}"; shift 2 ;;
    --stage) stage="${2:?}"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
[ "$(id -u)" -ne 0 ] || { echo "refusing to run as root: the spike proves a non-admin install" >&2; exit 2; }

# Pins for the parts that are not Hermes.
LLAMA_TAG="b6000"
LLAMA_URL="https://github.com/ggml-org/llama.cpp/releases/download/${LLAMA_TAG}/llama-${LLAMA_TAG}-bin-ubuntu-x64.zip"
# Smallest model that answered in French in the spike. Whether Hermes accepts
# it as its model (context-window floor) is NOT measured; see INSTALL_SPIKE.md.
MODEL_REPO="${MODEL_REPO:-ai/llama3.2}"
MODEL_TAG="${MODEL_TAG:-1B-Q4_0}"
MODEL_SHA256="${MODEL_SHA256:-d09a21b91cf510e0a71724bf0d3427bf91189b0efa6372d182e8d42d40a7b9d8}"
MODEL_CTX="${MODEL_CTX:-65536}"
TESSDATA_BASE="https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/4.1.0"
LLAMA_PORT="${LLAMA_PORT:-18080}"

mkdir -p "$work/logs"
results="$work/results.tsv"
[ -f "$results" ] || printf 'stage\tseconds\tMiB_on_disk\tstatus\tnote\n' >"$results"

now() { date +%s.%N; }
mib() { du -sk "$1" 2>/dev/null | awk '{printf "%.1f", $1/1024}'; }
record() { printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" | tee -a "$results" >&2; }
elapsed() { awk -v a="$1" -v b="$2" 'BEGIN{printf "%.1f", b-a}'; }

stage_hermes() {
  local t0 t1 venv="$work/hermes-venv"
  rm -rf "$venv"
  t0=$(now)
  if bash "$root/scripts/hermes/install-hermes.sh" --venv "$venv" >"$work/logs/hermes-install.log" 2>&1; then
    t1=$(now); record hermes-install "$(elapsed "$t0" "$t1")" "$(mib "$venv")" ok "venv, pinned wheel, dependencies from PyPI"
  else
    t1=$(now); record hermes-install "$(elapsed "$t0" "$t1")" "$(mib "$venv")" FAIL "see logs/hermes-install.log"; return 1
  fi
  t0=$(now)
  if bash "$root/scripts/hermes/health-check-hermes.sh" --venv "$venv" --port "${HERMES_PORT:-18642}" >"$work/logs/hermes-health.log" 2>&1; then
    t1=$(now); record hermes-health "$(elapsed "$t0" "$t1")" "-" ok "$(tail -1 "$work/logs/hermes-health.log")"
  else
    t1=$(now); record hermes-health "$(elapsed "$t0" "$t1")" "-" FAIL "see logs/hermes-health.log"
  fi
}

# Tesseract without admin rights: no apt install. Simulate the install to learn
# which packages are missing, fetch them with `apt-get download` (works for an
# ordinary user), unpack with `dpkg -x` into a private prefix. The language
# data comes straight from the upstream tessdata_fast repository.
stage_tesseract() {
  local t0 t1 prefix="$work/tesseract" dl="$work/tesseract-debs"
  rm -rf "$prefix" "$dl"; mkdir -p "$prefix" "$dl"
  t0=$(now)
  (
    set -e
    cd "$dl"
    pkgs=$(apt-get install -s --no-install-recommends tesseract-ocr 2>/dev/null | awk '/^Inst /{print $2}')
    # shellcheck disable=SC2086
    apt-get download $pkgs
    for d in ./*.deb; do dpkg -x "$d" "$prefix"; done
  ) >"$work/logs/tesseract-debs.log" 2>&1 || { t1=$(now); record tesseract-engine "$(elapsed "$t0" "$t1")" "-" FAIL "see logs/tesseract-debs.log"; return 1; }
  t1=$(now); record tesseract-engine "$(elapsed "$t0" "$t1")" "$(mib "$prefix")" ok "apt-get download + dpkg -x, no admin"

  local tessdata="$prefix/share/tessdata"
  mkdir -p "$tessdata"
  t0=$(now)
  for lang in eng fra; do
    curl -fsSL --retry 3 -o "$tessdata/$lang.traineddata" "$TESSDATA_BASE/$lang.traineddata" \
      || { record "tesseract-data-$lang" 0 - FAIL download; return 1; }
  done
  t1=$(now); record tesseract-langdata "$(elapsed "$t0" "$t1")" "$(mib "$tessdata")" ok "eng+fra tessdata_fast 4.1.0"

  local bin
  bin="$(find "$prefix/usr/bin" -name tesseract | head -1)"
  export LD_LIBRARY_PATH="$prefix/usr/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
  export TESSDATA_PREFIX="$tessdata"
  "$bin" --version >"$work/logs/tesseract-version.log" 2>&1
  "$bin" --list-langs >"$work/logs/tesseract-langs.log" 2>&1
  # Render one English and one French line, then OCR them.
  python3 -I - "$work" <<'PY' || true
import sys
work = sys.argv[1]
from PIL import Image, ImageDraw, ImageFont
for lang, text in (("eng", "The quick brown fox jumps"), ("fra", "Où êtes-vous allé après déjeuner")):
    img = Image.new("L", (1100, 120), 255)
    d = ImageDraw.Draw(img)
    try:
        f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 48)
    except OSError:
        f = ImageFont.load_default(size=48)
    d.text((20, 30), text, fill=0, font=f)
    img.save(f"{work}/ocr-{lang}.png")
PY
  if [ -f "$work/ocr-eng.png" ]; then
    t0=$(now)
    local e f
    e="$("$bin" "$work/ocr-eng.png" - -l eng 2>/dev/null | tr -s '\n ' ' ')"
    f="$("$bin" "$work/ocr-fra.png" - -l fra 2>/dev/null | tr -s '\n ' ' ')"
    t1=$(now)
    record tesseract-ocr "$(elapsed "$t0" "$t1")" "-" ok "eng: '$e' fra: '$f'"
  else
    record tesseract-ocr 0 - SKIPPED "Pillow not available to render a test image"
  fi
}

# Local model without admin rights: llama.cpp prebuilt server + a small GGUF
# fetched from a Docker Hub OCI artifact (the only model host reachable from
# the spike sandbox; Hugging Face and the Ollama registry were blocked there).
stage_model() {
  local t0 t1 dir="$work/model" bin
  rm -rf "$dir"; mkdir -p "$dir"
  t0=$(now)
  curl -fsSL --retry 3 -o "$dir/llama.zip" "$LLAMA_URL" \
    || { t1=$(now); record llama-server-download "$(elapsed "$t0" "$t1")" - FAIL "$LLAMA_URL"; return 1; }
  python3 -I -m zipfile -e "$dir/llama.zip" "$dir/llama" >/dev/null
  rm -f "$dir/llama.zip"
  bin="$(find "$dir/llama" -name llama-server | head -1)"
  chmod +x "$bin" "$(dirname "$bin")"/llama-* 2>/dev/null
  t1=$(now); record llama-server-install "$(elapsed "$t0" "$t1")" "$(mib "$dir/llama")" ok "llama.cpp $LLAMA_TAG prebuilt release asset"

  t0=$(now)
  local tok digest size
  tok="$(curl -fsS "https://auth.docker.io/token?service=registry.docker.io&scope=repository:$MODEL_REPO:pull" | python3 -I -c 'import sys,json;print(json.load(sys.stdin)["token"])')"
  digest="$(curl -fsS -H "Authorization: Bearer $tok" -H 'Accept: application/vnd.oci.image.manifest.v1+json' \
    "https://registry-1.docker.io/v2/$MODEL_REPO/manifests/$MODEL_TAG" |
    python3 -I -c 'import sys,json;print([l["digest"] for l in json.load(sys.stdin)["layers"] if l["mediaType"].endswith("gguf.v3")][0])')"
  curl -fsSL --retry 3 -H "Authorization: Bearer $tok" -o "$dir/model.gguf" "https://registry-1.docker.io/v2/$MODEL_REPO/blobs/$digest" \
    || { t1=$(now); record model-download "$(elapsed "$t0" "$t1")" - FAIL "blob download"; return 1; }
  t1=$(now)
  size="$(du -k "$dir/model.gguf" | awk '{printf "%.1f", $1/1024}')"
  if [ "$(sha256sum "$dir/model.gguf" | awk '{print $1}')" = "$MODEL_SHA256" ] && [ "$digest" = "sha256:$MODEL_SHA256" ]; then
    record model-download "$(elapsed "$t0" "$t1")" "$size" ok "$MODEL_REPO:$MODEL_TAG, SHA-256 verified"
  else
    record model-download "$(elapsed "$t0" "$t1")" "$size" FAIL "SHA-256 mismatch"; return 1
  fi

  t0=$(now)
  "$bin" -m "$dir/model.gguf" --host 127.0.0.1 --port "$LLAMA_PORT" -c "$MODEL_CTX" --jinja >"$work/logs/llama-server.log" 2>&1 &
  local pid=$! ok=0
  for _ in $(seq 1 120); do
    if curl -fsS --max-time 2 "http://127.0.0.1:$LLAMA_PORT/health" >/dev/null 2>&1; then ok=1; break; fi
    kill -0 "$pid" 2>/dev/null || break
    sleep 1
  done
  t1=$(now)
  if [ "$ok" -ne 1 ]; then
    kill "$pid" 2>/dev/null
    record model-load "$(elapsed "$t0" "$t1")" - FAIL "see logs/llama-server.log"; return 1
  fi
  record model-load "$(elapsed "$t0" "$t1")" - ok "server healthy on 127.0.0.1:$LLAMA_PORT"
  curl -fsS "http://127.0.0.1:$LLAMA_PORT/v1/models" >"$work/logs/llama-models.json" 2>&1
  t0=$(now)
  curl -fsS --max-time 120 "http://127.0.0.1:$LLAMA_PORT/v1/chat/completions" -H 'Content-Type: application/json' \
    -d '{"messages":[{"role":"user","content":"Say hello in French."}],"max_tokens":24,"temperature":0}' \
    >"$work/logs/llama-chat.json" 2>&1
  local rc=$?
  t1=$(now)
  kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
  if [ "$rc" -eq 0 ]; then
    record model-chat "$(elapsed "$t0" "$t1")" - ok "$(python3 -I -c 'import sys,json;d=json.load(open(sys.argv[1]));print(repr(d["choices"][0]["message"]["content"]), d.get("usage"))' "$work/logs/llama-chat.json")"
  else
    record model-chat "$(elapsed "$t0" "$t1")" - FAIL "see logs/llama-chat.json"
  fi
}

rc=0
case "$stage" in
  hermes) stage_hermes || rc=1 ;;
  tesseract) stage_tesseract || rc=1 ;;
  model) stage_model || rc=1 ;;
  all) stage_hermes || rc=1; stage_tesseract || rc=1; stage_model || rc=1 ;;
  *) echo "unknown stage: $stage" >&2; exit 2 ;;
esac
echo "results: $results" >&2
exit "$rc"
