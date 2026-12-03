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


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: merge_model_config.py CONFIG_PATH")
    merge(sys.argv[1])
