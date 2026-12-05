#!/usr/bin/env python3
"""Check that the system Python satisfies the range in supported-hermes.json.

The manifest is resolved relative to this script, not to the caller's working
directory: install-hermes.sh is run from wherever the user happens to be, and a
gate that only works from the repo root blames the interpreter for a missing
file. HERMES_MANIFEST overrides the path with the same variable
install-hermes.sh honours.

Exit codes: 0 in range, 1 out of range, 2 the range could not be determined.
"""

import json
import os
import re
import subprocess
import sys

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DEFAULT_MANIFEST = os.path.join(
    REPO_ROOT, "assets", "pistisai", "hermes", "supported-hermes.json"
)


def parse_version(text):
    """'3.14.9' -> (3, 14, 9). A pre-release suffix is ignored."""
    parts = []
    for chunk in text.strip().split(".")[:3]:
        match = re.match(r"\d+", chunk)
        if not match:
            raise ValueError(f"cannot parse {text!r} as a Python version")
        parts.append(int(match.group()))
    if len(parts) < 2:
        raise ValueError(f"cannot parse {text!r} as a Python version")
    return tuple(parts)


def detected_version():
    result = subprocess.run(
        [sys.executable, "--version"], capture_output=True, text=True
    )
    output = (result.stdout or "") + (result.stderr or "")
    match = re.search(r"Python\s+(\d+(?:\.\d+){1,2}[^\s]*)", output)
    if not match:
        raise ValueError(f"cannot read a Python version from {output.strip()!r}")
    return match.group(1)


def read_range(manifest_path):
    with open(manifest_path) as handle:
        manifest = json.load(handle)
    python_range = manifest["python"]
    return python_range["min"], python_range["maxExclusive"]


def main():
    manifest_path = DEFAULT_MANIFEST
    version_text = None

    args = sys.argv[1:]
    while args:
        arg = args.pop(0)
        if arg == "--manifest" and args:
            manifest_path = args.pop(0)
        elif arg.startswith("--manifest="):
            manifest_path = arg.split("=", 1)[1]
        elif arg == "--version" and args:
            version_text = args.pop(0)
        elif arg.startswith("--version="):
            version_text = arg.split("=", 1)[1]
        else:
            print(f"FAIL: unknown or incomplete argument {arg}", file=sys.stderr)
            return 2

    manifest_path = os.environ.get("HERMES_MANIFEST", manifest_path)

    try:
        min_text, max_text = read_range(manifest_path)
        min_version = parse_version(min_text)
        max_version = parse_version(max_text)
    except (OSError, KeyError, ValueError) as exc:
        print(
            f"FAIL: cannot read the Python range from {manifest_path}: {exc}",
            file=sys.stderr,
        )
        return 2

    try:
        version_text = version_text or detected_version()
        actual = parse_version(version_text)
    except ValueError as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 2

    if min_version <= actual < max_version:
        print(
            f"OK: System Python {version_text} satisfies Hermes requirement "
            f"{min_text} <= v < {max_text}"
        )
        return 0

    print(
        f"FAIL: System Python {version_text} does not satisfy Hermes requirement "
        f"{min_text} <= v < {max_text}"
    )
    return 1


if __name__ == "__main__":
    sys.exit(main())
