#!/usr/bin/env bash
# Regression check for scripts/hermes/merge_model_config.py, the step that
# start-hermes.sh runs when ACCEPTANCE_MODEL_API_KEY is set. The merge must keep
# the `plugins` section that `hermes plugins enable` wrote, and replace `model`.
# Uses only placeholder values and a temp directory. No Hermes install or real key.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
MERGE="$PROJECT_ROOT/scripts/hermes/merge_model_config.py"
START="$PROJECT_ROOT/scripts/hermes/start-hermes.sh"
PY="${PYTHON:-python3}"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

[ -f "$MERGE" ] || fail "missing $MERGE"
"$PY" -c 'import yaml' 2>/dev/null || fail "$PY has no PyYAML (set PYTHON to a python that has it)"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

export ACCEPTANCE_MODEL_ID="test-model-id"
export ACCEPTANCE_MODEL_BASE_URL="https://example.com/v1"
export ACCEPTANCE_MODEL_API_KEY="test-placeholder"

# Case 1: config already has a plugins section (as `hermes plugins enable` writes)
# and an old model block. Both must end up present, with the new model values.
cfg="$TMP/config.yaml"
cat >"$cfg" <<'YAML'
plugins:
  enabled:
    - pistisai
model:
  default: old-model
  provider: custom
  base_url: https://old.example.com/v1
  api_key: old-placeholder
YAML
chmod 644 "$cfg"
"$PY" -I "$MERGE" "$cfg" || fail "merge exited non-zero"

"$PY" -I - "$cfg" <<'PY' || fail "merged config is wrong (see above)"
import sys, yaml
cfg = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))
assert "plugins" in cfg, "plugins section was lost"
assert cfg["plugins"] == {"enabled": ["pistisai"]}, cfg["plugins"]
# #1509: the route must be a *named* provider. A bare `provider: custom` has no
# keyed runtime for a cloud endpoint in Hermes 0.23.6, so the gateway answers
# every turn with "resolved without credentials".
assert cfg["model"] == {
    "default": "test-model-id",
    "provider": "acceptance",
}, cfg["model"]
assert cfg["providers"] == {
    "acceptance": {
        "base_url": "https://example.com/v1",
        "api_key": "test-placeholder",
    },
}, cfg["providers"]
assert set(cfg) == {"plugins", "providers", "model"}, sorted(cfg)
print("ok: plugins kept, model routed through a named provider")
PY

mode="$(stat -c '%a' "$cfg")"
[ "$mode" = "600" ] || fail "config mode is $mode, expected 600"
echo "ok: config mode is 600"

# Case 2: no config yet. The helper creates one with only the model block.
fresh="$TMP/fresh/config.yaml"
mkdir -p "$TMP/fresh"
"$PY" -I "$MERGE" "$fresh" || fail "merge into a missing file exited non-zero"
"$PY" -I -c 'import sys, yaml; c = yaml.safe_load(open(sys.argv[1])); assert set(c) == {"providers", "model"}, c' "$fresh" \
  || fail "new config should contain only the providers and model blocks"
echo "ok: missing config is created with the providers and model blocks"

# Case 3: start-hermes.sh must call the helper and must not overwrite the file itself.
grep -q 'merge_model_config.py' "$START" || fail "start-hermes.sh does not call merge_model_config.py"
if grep -q 'O_TRUNC' "$START"; then
  fail "start-hermes.sh still truncates config.yaml itself"
fi
echo "ok: start-hermes.sh delegates the merge"

# Case 4 (#1509): after a successful merge, the helper must read back the file
# and assert the model section has all four required keys. A regression that
# drops api_key (or any other credential) must exit non-zero, not silently
# leave the gateway without a key.
merged="$TMP/verify/config.yaml"
mkdir -p "$TMP/verify"
"$PY" -I "$MERGE" "$merged" 2>"$TMP/verify.stderr" || fail "merge into verify file exited non-zero"
grep -q 'merge_model_config: model.default=' "$TMP/verify.stderr" \
  || fail "merge did not emit the verification line"
grep -q 'api_key_len=' "$TMP/verify.stderr" \
  || fail "merge verification line did not report api_key_len"
echo "ok: merge verifies and reports a redacted line"

# Case 5 (#1509): the verifier must reject a config whose model section is
# missing a required credential. The merge always writes all four keys from
# the env, so a regression in the merge itself would not show up here — but
# a future override or a re-write that strips the key must be caught. Call
# _verify() on a hand-crafted config with an empty api_key and assert it
# exits non-zero.
stripped="$TMP/strip/config.yaml"
mkdir -p "$TMP/strip"
cat >"$stripped" <<'YAML'
plugins:
  enabled:
    - pistisai
providers:
  acceptance:
    base_url: https://example.test/v1
    api_key: ""
model:
  default: keep-this
  provider: acceptance
YAML
MERGE_DIR="$(dirname "$MERGE")"
set +e
"$PY" -I - "$MERGE_DIR" "$stripped" <<'PY' >/dev/null 2>&1
import sys
sys.path.insert(0, sys.argv[1])
from merge_model_config import _verify
_verify(sys.argv[2])
PY
rc=$?
set -e
if [ "$rc" -eq 0 ]; then
  fail "verifier accepted a config with empty api_key (exit 0)"
fi
echo "ok: verifier rejects a stripped model section"

echo "PASS: test_start_hermes_config_merge.sh"
