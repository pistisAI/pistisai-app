#!/usr/bin/env python3
"""Merge the acceptance model route into an existing Hermes config.yaml.

Only the top-level `model` key is replaced. Every other key is kept, for
example the `plugins` section that `hermes plugins enable` writes, so the
approval plugin survives when a model key is set.

Usage: python3 -I merge_model_config.py CONFIG_PATH

The model values come from the environment, not argv, so the key never
appears in the process list:
  ACCEPTANCE_MODEL_ID, ACCEPTANCE_MODEL_BASE_URL, ACCEPTANCE_MODEL_API_KEY
  and, optionally, ACCEPTANCE_MODEL_CONTEXT_LENGTH

Needs PyYAML. Hermes depends on it, so run this with the Hermes venv's python.
The file is replaced atomically and ends with mode 600.

Verification (#1509): after the atomic replace, the script reads the file back
through the same YAML parser and asserts the model section has all four
required keys (default, provider, base_url, api_key) with non-empty values.
This catches a strip-the-secret class of bugs (wrong file, partial write,
permissions) before the gateway tries to resolve a provider with no
credentials. The failure mode is exit 1 with one diagnostic line on stderr —
the key is never echoed, only the model id and base URL host, so the verifier
line is safe to publish in CI logs.
"""
import os
import sys
import tempfile

import yaml


def load_config(path):
    try:
        with open(path, encoding="utf-8") as f:
            data = yaml.safe_load(f)
    except FileNotFoundError:
        return {}
    if data is None:
        return {}
    if not isinstance(data, dict):
        raise SystemExit(f"FAIL: {path} is not a YAML mapping")
    return data


def merge(path):
    cfg = load_config(path)
    cfg["model"] = {
        "default": os.environ["ACCEPTANCE_MODEL_ID"],
        "provider": "custom",
        "base_url": os.environ["ACCEPTANCE_MODEL_BASE_URL"],
        "api_key": os.environ["ACCEPTANCE_MODEL_API_KEY"],
    }
    # Optional: for a model whose server reports less than its true window
    # (the pinned local model does). Hermes needs at least 64K.
    ctx = os.environ.get("ACCEPTANCE_MODEL_CONTEXT_LENGTH", "")
    if ctx:
        cfg["model"]["context_length"] = int(ctx)
    directory = os.path.dirname(os.path.abspath(path))
    # mkstemp creates the file with mode 600, so the key is never readable by others.
    fd, tmp = tempfile.mkstemp(dir=directory, prefix=".config-", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            yaml.safe_dump(cfg, f, sort_keys=False, default_flow_style=False)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, 0o600)
        os.replace(tmp, path)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise
    _verify(path)


def _verify(path):
    """Read back the just-merged file and assert the model credentials survive.

    Exits non-zero with a redacted diagnostic on failure. The api_key itself is
    never printed — only its presence (length) and a host label. This guards
    against a strip-the-secret class of bug that #1509 surfaced: the merged
    config looks correct to the writer but the gateway then reports
    ``provider 'custom' resolved without credentials``.
    """
    cfg = load_config(path)
    model = cfg.get("model")
    if not isinstance(model, dict):
        sys.exit(f"FAIL: {path} has no model mapping after merge (got {type(model).__name__})")
    required = ("default", "provider", "base_url", "api_key")
    missing = [k for k in required if not str(model.get(k, "") or "").strip()]
    if missing:
        sys.exit(f"FAIL: {path} merged model is missing: {', '.join(missing)}")
    api_key = str(model["api_key"])
    base_url = str(model["base_url"])
    # Host label only (no scheme/port/key), safe to print.
    try:
        from urllib.parse import urlparse
        host = urlparse(base_url).hostname or "(unknown)"
    except Exception:
        host = "(unparseable)"
    # Redacted line: model id + host + key length. Never the key bytes.
    print(
        f"merge_model_config: model.default={model['default']!r} "
        f"model.provider={model['provider']!r} base_url_host={host!r} "
        f"api_key_len={len(api_key)}",
        file=sys.stderr,
    )


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: merge_model_config.py CONFIG_PATH")
    merge(sys.argv[1])
