#!/usr/bin/env bash
# Regression test for #1677: check_arb_parity.py must be a CI gate, and it
# must fail on an unmarked identical EN/FR string. Runs the real script on
# the real ARBs and on temp fixtures; no network, no Flutter, no release.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$ROOT/scripts/l10n/check_arb_parity.py"
WORKFLOW="$ROOT/.github/workflows/test.yml"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail=0
expect_exit() {
  local name="$1" want="$2" got="$3"
  if [[ "$want" != "$got" ]]; then
    echo "FAIL [$name]: expected exit $want, got $got"
    fail=1
  else
    echo "ok [$name]: exit=$got"
  fi
}

expect_contains() {
  local name="$1" needle="$2" file="$3"
  if grep -qF -- "$needle" "$file"; then
    echo "ok [$name]: found $(printf '%q' "$needle")"
  else
    echo "FAIL [$name]: missing $(printf '%q' "$needle") in $(basename "$file")"
    fail=1
  fi
}

# Run the gate and echo its exit code; keep the output for assertions.
run_gate() {
  python3 "$SCRIPT" "$@" >"$TMP/last.out" 2>&1
  echo $?
}

# --- real ARB pair must pass ------------------------------------------------
expect_exit "real app_en/app_fr pass" 0 "$(run_gate --json)"
expect_contains "real report has no unmarked strings" '"unmarked_identical": []' "$TMP/last.out"

# --- fixtures: a fresh ARB pair per case ------------------------------------
new_pair() {
  cp "$ROOT/lib/l10n/app_en.arb" "$1/en.arb"
  cp "$ROOT/lib/l10n/app_fr.arb" "$1/fr.arb"
}

add_identical_pair() {
  python3 - "$1/en.arb" "$1/fr.arb" <<'PY'
import json
import sys

en_path, fr_path = sys.argv[1], sys.argv[2]
key = "zzParityNegativeControl"
value = "parity gate must fail on this unmarked string"
with open(en_path, encoding="utf-8") as fh:
    en = json.load(fh)
with open(fr_path, encoding="utf-8") as fh:
    fr = json.load(fh)
en[key] = value
fr[key] = value  # byte-identical; metadata is added separately
with open(en_path, "w", encoding="utf-8") as fh:
    json.dump(en, fh, ensure_ascii=False, indent=2)
with open(fr_path, "w", encoding="utf-8") as fh:
    json.dump(fr, fh, ensure_ascii=False, indent=2)
PY
}

mark_same_as() {
  python3 - "$1/fr.arb" <<'PY'
import json
import sys

path = sys.argv[1]
with open(path, encoding="utf-8") as fh:
    fr = json.load(fh)
fr["@zzParityNegativeControl"] = {"sameAs": "cognate"}
with open(path, "w", encoding="utf-8") as fh:
    json.dump(fr, fh, ensure_ascii=False, indent=2)
PY
}

# --- negative control: identical string without @sameAs must fail ------------
mkdir "$TMP/unmarked"
new_pair "$TMP/unmarked"
add_identical_pair "$TMP/unmarked"
expect_exit "unmarked identical fails" 1 \
  "$(run_gate --en "$TMP/unmarked/en.arb" --fr "$TMP/unmarked/fr.arb")"
expect_contains "negative control names the key" "zzParityNegativeControl" "$TMP/last.out"
expect_contains "negative control calls it unmarked" "Unmarked identical" "$TMP/last.out"

# --- marked control: the same string with @sameAs must pass -------------------
mkdir "$TMP/marked"
new_pair "$TMP/marked"
add_identical_pair "$TMP/marked"
mark_same_as "$TMP/marked"
expect_exit "marked identical passes" 0 \
  "$(run_gate --en "$TMP/marked/en.arb" --fr "$TMP/marked/fr.arb" --json)"

# --- key parity: a missing FR key fails --------------------------------------
mkdir "$TMP/missing"
new_pair "$TMP/missing"
python3 - "$TMP/missing/en.arb" "$TMP/missing/fr.arb" <<'PY'
import json
import sys

en_path, fr_path = sys.argv[1], sys.argv[2]
with open(en_path, encoding="utf-8") as fh:
    en = json.load(fh)
with open(fr_path, encoding="utf-8") as fh:
    fr = json.load(fh)
key = "commonCancel"
if key not in en:
    sys.exit(f"fixture error: {key} missing from the English ARB")
fr.pop(key, None)
with open(fr_path, "w", encoding="utf-8") as fh:
    json.dump(fr, fh, ensure_ascii=False, indent=2)
PY

expect_exit "missing FR key fails" 1 \
  "$(run_gate --en "$TMP/missing/en.arb" --fr "$TMP/missing/fr.arb" --json)"

# --- workflow wiring: the gate runs in CI, ungated, and ci_gate requires it --
strip_comments() { sed -E 's/[[:space:]]#.*$//'; }

job_block() {
  awk -v want="$1" '
    $0 ~ "^  " want ":" { injob = 1; next }
    injob && /^  [A-Za-z0-9_-]+:/ { injob = 0 }
    injob { print }
  ' "$WORKFLOW"
}

workflow="$(strip_comments < "$WORKFLOW")"
parity_job="$(job_block l10n_parity)"
if grep -q "check_arb_parity.py" <<<"$parity_job"; then
  echo "ok [test.yml runs the parity script]"
else
  echo "FAIL [test.yml runs the parity script]: l10n_parity job does not call check_arb_parity.py"
  fail=1
fi
if grep -q "test_arb_parity_ci.sh" <<<"$parity_job"; then
  echo "ok [test.yml runs the negative-control test]"
else
  echo "FAIL [test.yml runs the negative-control test]: l10n_parity job does not call the test"
  fail=1
fi
if grep -qE "^[[:space:]]*continue-on-error:" <<<"$parity_job"; then
  echo "FAIL [l10n_parity has no continue-on-error]"
  fail=1
else
  echo "ok [l10n_parity has no continue-on-error]"
fi

ci_gate_block="$(job_block ci_gate)"
if grep -q "l10n_parity" <<<"$ci_gate_block"; then
  echo "ok [ci_gate requires l10n_parity]"
else
  echo "FAIL [ci_gate requires l10n_parity]: a red parity job would not fail the gate"
  fail=1
fi
if grep -q "L10N_PARITY" <<<"$ci_gate_block"; then
  echo "ok [ci_gate checks l10n_parity result]"
else
  echo "FAIL [ci_gate checks l10n_parity result]"
  fail=1
fi

if [[ "$fail" -ne 0 ]]; then
  echo "test_arb_parity_ci: FAILED"
  exit 1
fi
echo "test_arb_parity_ci: PASSED"