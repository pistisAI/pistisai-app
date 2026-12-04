#!/usr/bin/env bash
# Journey J1 (#1332): "install to model ready in 30 minutes", timed.
#
# Runs the install steps one after the other on a cold machine and times each
# with a monotonic clock:
#   1. runtime-install   scripts/hermes/install-hermes.sh
#   2. ocr-install       Tesseract with the fra and eng language data, then one
#                        OCR read of a fixture image
#   3. model-fetch       scripts/hermes/fetch-local-model.sh, until the pinned
#                        GGUF is downloaded and its SHA-256 verified
#   4. model-server-up   the same script, from there until llama-server answers
#   5. hermes-healthy    scripts/hermes/start-hermes.sh (plugin, gateway, /health
#                        at exactly the pinned version)
#   6. first-answer      one real model answer through Hermes (POST
#                        /v1/chat/completions, "17 + 25", must contain 42)
# It prints a per-phase table and one verdict line:
#   J1 TOTAL <seconds>s budget <budget>s result=PASS|FAIL
# and exits non-zero when a phase fails or the total is over the budget.
#
# It only CALLS the install scripts, it does not reimplement them, so it keeps
# working when their internals change. The contract it relies on:
#   install-hermes.sh --venv DIR
#   start-hermes.sh   --venv DIR --state-dir DIR   (env ACCEPTANCE_MODEL_*)
#   fetch-local-model.sh --work DIR                (writes DIR/env, DIR/llama-server.pid)
# The model-fetch / model-server-up split reads the "(pinned, verified)" line
# of fetch-local-model.sh; without that line both are reported as one phase.
#
# Cold start: pass an empty or new --work. Package caches are switched off
# (PIP_NO_CACHE_DIR, UV_NO_CACHE). On a developer machine the OS file cache and
# the apt lists are still warm, so only a fresh runner (the workflow) is a true
# cold start. Nothing here ships in the app.
#
# Usage: scripts/acceptance/j1_cold_start.sh [--work DIR] [--budget SECONDS]
#                                            [--hard-cap SECONDS] [--skip-ocr]
#   --budget    the J1 promise, default 1800
#   --hard-cap  a phase is killed when the whole run reaches this many seconds,
#               default budget + 900, so a slow machine still gets a measured
#               total and a FAIL instead of a hang
#   --skip-ocr  leave the Tesseract phase out (reported as SKIPPED, never PASS)
set -uo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
work="${TMPDIR:-/tmp}/pistisai-j1-cold-start"
budget=1800
hard_cap=""
skip_ocr=0
while [ $# -gt 0 ]; do
  case "$1" in
    --work) work="${2:?--work needs a directory}"; shift 2 ;;
    --budget) budget="${2:?--budget needs seconds}"; shift 2 ;;
    --hard-cap) hard_cap="${2:?--hard-cap needs seconds}"; shift 2 ;;
    --skip-ocr) skip_ocr=1; shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
hard_cap="${hard_cap:-$((budget + 900))}"

if [ -e "$work" ] && [ -n "$(ls -A "$work" 2>/dev/null)" ]; then
  echo "FAIL: --work $work is not empty; a cold start needs a new directory" >&2
  exit 2
fi
mkdir -p "$work/logs"
work="$(cd "$work" && pwd)"
logs="$work/logs"
venv="$work/hermes-venv"
model_dir="$work/model"
state="$work/state"
rows="$work/rows.tsv"
: >"$rows"

export PIP_NO_CACHE_DIR=1 UV_NO_CACHE=1 PIP_DISABLE_PIP_VERSION_CHECK=1

mono() { python3 -I -c 'import time; print(f"{time.monotonic():.3f}")'; }
elapsed() { awk -v a="$1" -v b="$2" 'BEGIN{printf "%.1f", b-a}'; }
group() { if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::group::$1"; else echo "== $1"; fi; }
endgroup() { if [ -n "${GITHUB_ACTIONS:-}" ]; then echo "::endgroup::"; fi; }
add_row() { printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" >>"$rows"; }

t_start="$(mono)"
# Seconds left until the hard cap, at least 1, for `timeout`.
cap_left() { awk -v s="$t_start" -v n="$(mono)" -v c="$hard_cap" 'BEGIN{r=c-(n-s); if (r<1) r=1; printf "%d", r}'; }
capped() { timeout -k 10 "$(cap_left)" "$@"; }

failed=0
note_file="$work/note.txt"

# phase NAME FUNCTION: run FUNCTION (in a subshell, its output teed to the log),
# time it, record a row. After a failure every later phase is "NOT RUN".
phase() {
  local name="$1" fn="$2" t0 t1 rc note
  if [ "$failed" -ne 0 ]; then add_row "$name" "-" "NOT RUN" "an earlier phase failed"; return 1; fi
  group "$name"
  : >"$note_file"
  t0="$(mono)"
  "$fn" 2>&1 | tee "$logs/$name.log"
  rc="${PIPESTATUS[0]}"
  t1="$(mono)"
  endgroup
  note="$(head -c 300 "$note_file" | tr '\n\t' '  ')"
  if [ "$rc" -eq 0 ]; then
    add_row "$name" "$(elapsed "$t0" "$t1")" "ok" "$note"
  else
    add_row "$name" "$(elapsed "$t0" "$t1")" "FAIL" "${note:-exit $rc, see logs/$name.log}"
    failed=1
    return 1
  fi
}

cleanup() {
  bash "$root/scripts/hermes/stop-hermes.sh" --state-dir "$state" >/dev/null 2>&1 || true
  if [ -f "$model_dir/llama-server.pid" ]; then kill "$(cat "$model_dir/llama-server.pid")" 2>/dev/null || true; fi
}
trap cleanup EXIT

# ---- phases -----------------------------------------------------------------

p_runtime_install() {
  capped bash "$root/scripts/hermes/install-hermes.sh" --venv "$venv"
}

# Tesseract: with admin rights (a CI runner, or sudo without a password) the
# distribution packages are installed; otherwise they are unpacked into a
# private prefix, like the wizard has to do without admin (#1350). The language
# data comes from the distribution packages too: no host beyond the apt mirror.
p_ocr_install() {
  local pkgs=(tesseract-ocr tesseract-ocr-eng tesseract-ocr-fra) tess=tesseract
  if [ "$(id -u)" -eq 0 ] || sudo -n true 2>/dev/null; then
    local sudo_cmd=()
    [ "$(id -u)" -eq 0 ] || sudo_cmd=(sudo -n)
    capped "${sudo_cmd[@]}" apt-get update -qq || return 1
    capped "${sudo_cmd[@]}" env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends "${pkgs[@]}" || return 1
    echo "tesseract via apt (admin)" >"$note_file"
  else
    local prefix="$work/tesseract" dl="$work/tesseract-debs" all d libdir
    mkdir -p "$prefix" "$dl"
    all="$(apt-get install -s --no-install-recommends "${pkgs[@]}" 2>/dev/null | awk '/^Inst /{print $2}')"
    [ -n "$all" ] || { echo "FAIL: apt cannot resolve ${pkgs[*]}" >&2; return 1; }
    # shellcheck disable=SC2086
    (cd "$dl" && capped apt-get download $all) || return 1
    for d in "$dl"/*.deb; do dpkg -x "$d" "$prefix" || return 1; done
    libdir="$(find "$prefix/usr/lib" -maxdepth 1 -type d -name '*-linux-gnu' | head -1)"
    export LD_LIBRARY_PATH="$libdir${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    TESSDATA_PREFIX="$(dirname "$(find "$prefix" -name fra.traineddata | head -1)")"
    export TESSDATA_PREFIX
    tess="$prefix/usr/bin/tesseract"
    echo "tesseract via apt-get download + dpkg -x (no admin)" >"$note_file"
  fi
  local langs text l
  langs="$("$tess" --list-langs 2>&1)"
  for l in eng fra; do
    echo "$langs" | grep -qx "$l" || { echo "FAIL: tesseract language '$l' missing" >&2; echo "$langs" >&2; return 1; }
  done
  # fra+eng, not eng+fra: with eng first the accent in the fixture is misread
  # (docs/development/spikes/INSTALL_SPIKE.md).
  text="$("$tess" "$root/scripts/spikes/install/fixtures/ocr-sample.png" - -l fra+eng 2>/dev/null | tr -s '\n ' ' ')"
  echo "OCR read: $text"
  case "$text" in
    *"Invoice total 125"*"réglée à Québec"*) echo "$(cat "$note_file"); fra+eng read ok" >"$note_file" ;;
    *) echo "FAIL: OCR of the fixture did not return the expected text" >&2; return 1 ;;
  esac
}

# Model fetch and server start are one script; the split is the moment the
# pinned GGUF has been downloaded and verified. Runs in the main shell.
phase_model() {
  if [ "$failed" -ne 0 ]; then
    add_row model-fetch - "NOT RUN" "an earlier phase failed"
    add_row model-server-up - "NOT RUN" "an earlier phase failed"
    return 1
  fi
  group "model-fetch + model-server-up"
  local marker="$work/model-downloaded.at" rcf="$work/fetch.rc" t0 tm t1 rc line pins=""
  rm -f "$marker" "$rcf"
  t0="$(mono)"
  while IFS= read -r line; do
    printf '%s\n' "$line" | tee -a "$logs/model.log"
    case "$line" in
      *"(pinned, verified)"*) [ -f "$marker" ] || mono >"$marker" ;;
    esac
  done < <(capped bash "$root/scripts/hermes/fetch-local-model.sh" --work "$model_dir" 2>&1; echo "$?" >"$rcf")
  t1="$(mono)"
  endgroup
  rc="$(cat "$rcf" 2>/dev/null || echo 1)"
  if [ -f "$model_dir/pins.txt" ]; then pins="$(grep -m1 '^model ' "$model_dir/pins.txt" | head -c 200)"; fi
  if [ -f "$marker" ]; then
    tm="$(cat "$marker")"
    add_row model-fetch "$(elapsed "$t0" "$tm")" ok "$pins"
    if [ "$rc" -eq 0 ]; then
      add_row model-server-up "$(elapsed "$tm" "$t1")" ok "llama-server healthy on loopback, temperature 0"
    else
      add_row model-server-up "$(elapsed "$tm" "$t1")" FAIL "see logs/model.log"
      failed=1
      return 1
    fi
  elif [ "$rc" -eq 0 ]; then
    add_row "model-fetch+server-up" "$(elapsed "$t0" "$t1")" ok "marker line not seen, phases not split"
  else
    add_row model-fetch "$(elapsed "$t0" "$t1")" FAIL "see logs/model.log"
    add_row model-server-up - "NOT RUN" "the fetch failed"
    failed=1
    return 1
  fi
}

p_hermes_healthy() {
  [ -f "$model_dir/env" ] || { echo "FAIL: $model_dir/env is missing" >&2; return 1; }
  local base_url model_id ctx
  base_url="$(sed -n 's/^LOCAL_MODEL_BASE_URL=//p' "$model_dir/env")"
  model_id="$(sed -n 's/^LOCAL_MODEL_ID=//p' "$model_dir/env")"
  ctx="$(sed -n 's/^LOCAL_MODEL_CTX=//p' "$model_dir/env")"
  # The local server needs no key; start-hermes.sh only wants a non-empty value.
  ACCEPTANCE_MODEL_API_KEY="local-model-no-key" ACCEPTANCE_MODEL_ID="$model_id" \
    ACCEPTANCE_MODEL_BASE_URL="$base_url" ACCEPTANCE_MODEL_CONTEXT_LENGTH="$ctx" \
    capped bash "$root/scripts/hermes/start-hermes.sh" --venv "$venv" --state-dir "$state" || return 1
  sed -n 's/^HERMES_VERSION=/Hermes /p' "$state/env" >"$note_file"
}

# The prompt and the check are fixed. The model server samples at temperature 0
# with a fixed seed (fetch-local-model.sh); the request says so as well.
p_first_answer() {
  local url key
  url="$(sed -n 's/^HERMES_URL=//p' "$state/env")"
  key="$(sed -n 's/^HERMES_API_KEY=//p' "$state/env")"
  H_URL="$url" H_KEY="$key" H_WAIT="$(cap_left)" python3 -I - <<'PY' || return 1
import json, os, re, sys, urllib.request
body = json.dumps({
    "model": "default",
    "temperature": 0,
    "messages": [{"role": "user", "content": "What is 17 + 25? Reply with only the number."}],
}).encode()
req = urllib.request.Request(
    os.environ["H_URL"] + "/v1/chat/completions", data=body, method="POST",
    headers={"Content-Type": "application/json", "Authorization": "Bearer " + os.environ["H_KEY"]},
)
try:
    with urllib.request.urlopen(req, timeout=int(os.environ["H_WAIT"])) as r:
        data = json.load(r)
    text = (data["choices"][0]["message"]["content"] or "").strip()
except Exception as e:  # any failure is a FAIL with its reason
    sys.exit(f"FAIL: no answer from Hermes: {type(e).__name__}: {e}")
print("model answer:", repr(text[:200]))
if not re.search(r"(?<!\d)42(?!\d)", text):
    sys.exit("FAIL: the answer does not contain 42")
print("OK: answer contains 42")
PY
  echo "17+25 -> 42 via /v1/chat/completions" >"$note_file"
}

# ---- run --------------------------------------------------------------------

echo "J1 cold start: budget ${budget}s, hard cap ${hard_cap}s, work dir $work"
echo "machine: $(nproc) CPUs, $(awk '/MemTotal/{printf "%.1f GiB RAM", $2/1048576}' /proc/meminfo 2>/dev/null)," \
  "$(grep -m1 'model name' /proc/cpuinfo 2>/dev/null | sed 's/.*: //')"
echo "pip cache before the run: $(du -sk "${HOME:-/nonexistent}/.cache/pip" 2>/dev/null | awk '{print $1" KiB"}')" \
  "(caches are disabled for this run either way)"

phase runtime-install p_runtime_install
if [ "$skip_ocr" -eq 1 ]; then
  add_row ocr-install - SKIPPED "--skip-ocr"
else
  phase ocr-install p_ocr_install
fi
phase_model
phase hermes-healthy p_hermes_healthy
phase first-answer p_first_answer

# ---- report -----------------------------------------------------------------

t_end="$(mono)"
total="$(elapsed "$t_start" "$t_end")"
over="$(awk -v t="$total" -v b="$budget" 'BEGIN{print (t > b) ? 1 : 0}')"
if [ "$failed" -eq 0 ] && [ "$over" -eq 0 ]; then result=PASS; else result=FAIL; fi

table="$(
  printf '%-22s %9s  %-8s %s\n' phase seconds status note
  while IFS=$'\t' read -r n s st note; do printf '%-22s %9s  %-8s %s\n' "$n" "$s" "$st" "$note"; done <"$rows"
)"
verdict="J1 TOTAL ${total}s budget ${budget}s result=$result"
echo
echo "$table"
echo "$verdict"
[ "$failed" -eq 0 ] || echo "FAIL: a phase failed (the total above stops at the failing phase)"
[ "$over" -eq 0 ] || echo "FAIL: over budget by $(elapsed "$budget" "$total")s"
cp "$rows" "$work/results.tsv"
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### J1 cold start (install to model ready)"
    echo '```'
    echo "$table"
    echo "$verdict"
    echo '```'
  } >>"$GITHUB_STEP_SUMMARY"
fi
[ "$result" = PASS ]
