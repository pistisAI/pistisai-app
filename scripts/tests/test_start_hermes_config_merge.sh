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
assert cfg["model"] == {
    "default": "test-model-id",
    "provider": "custom",
    "base_url": "https://example.com/v1",
    "api_key": "test-placeholder",
}, cfg["model"]
assert set(cfg) == {"plugins", "model"}, sorted(cfg)
print("ok: plugins kept, model replaced")
PY

mode="$(stat -c '%a' "$cfg")"
[ "$mode" = "600" ] || fail "config mode is $mode, expected 600"
echo "ok: config mode is 600"

# Case 2: no config yet. The helper creates one with only the model block.
fresh="$TMP/fresh/config.yaml"
mkdir -p "$TMP/fresh"
"$PY" -I "$MERGE" "$fresh" || fail "merge into a missing file exited non-zero"
"$PY" -I -c 'import sys, yaml; c = yaml.safe_load(open(sys.argv[1])); assert list(c) == ["model"], c' "$fresh" \
  || fail "new config should contain only the model block"
echo "ok: missing config is created with the model block"

# Case 3: start-hermes.sh must call the helper and must not overwrite the file itself.
grep -q 'merge_model_config.py' "$START" || fail "start-hermes.sh does not call merge_model_config.py"
if grep -q 'O_TRUNC' "$START"; then
  fail "start-hermes.sh still truncates config.yaml itself"
fi
echo "ok: start-hermes.sh delegates the merge"

echo "PASS: test_start_hermes_config_merge.sh"
