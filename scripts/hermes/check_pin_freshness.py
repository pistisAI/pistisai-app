#!/usr/bin/env python3
"""Check that the pinned Hermes release is not behind the newest GitHub release.

Reads ``assets/pistisai/hermes/supported-hermes.json`` and compares its
``version`` against the newest release on github.com/NousResearch/hermes-agent.
Exits non-zero (with a clear message) when the pin is behind, so a scheduled
workflow can fail and open an issue.

Offline-testable: pass ``--latest TAG`` (or ``--latest-from FILE`` with a
GitHub API release JSON document) to skip the network call. ``--self-test``
runs the comparison assertions and exits 0.

Usage:
  scripts/hermes/check_pin_freshness.py                 # live GitHub API
  scripts/hermes/check_pin_freshness.py --latest v0.24.0  # offline
  scripts/hermes/check_pin_freshness.py --self-test
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
GITHUB_API = (
    "https://api.github.com/repos/NousResearch/hermes-agent/releases/latest"
)


def parse_version(tag: str) -> tuple[int, ...] | None:
    match = re.match(r"^v?(\d+(?:\.\d+)*)", (tag or "").strip())
    if not match:
        return None
    return tuple(int(part) for part in match.group(1).split("."))


def compare_versions(a: str, b: str) -> int:
    """Negative when ``a`` is older than ``b``, 0 when equal, positive when newer."""
    pa, pb = parse_version(a), parse_version(b)
    if pa is None or pb is None:
        raise ValueError(f"unparseable version in ({a!r}, {b!r})")
    length = max(len(pa), len(pb))
    for i in range(length):
        x = pa[i] if i < len(pa) else 0
        y = pb[i] if i < len(pb) else 0
        if x != y:
            return x - y
    return 0


def read_pin_version(manifest_path: Path) -> str:
    data = json.loads(manifest_path.read_text())
    version = data.get("version")
    if not isinstance(version, str) or parse_version(version) is None:
        raise ValueError(f"{manifest_path}: missing or unparseable 'version'")
    return version


def latest_tag_from(release: dict) -> str:
    tag = release.get("tag_name")
    if not isinstance(tag, str) or not tag:
        raise ValueError("GitHub release JSON has no 'tag_name'")
    return tag


def fetch_latest_release() -> dict:
    request = urllib.request.Request(
        GITHUB_API, headers={"Accept": "application/vnd.github+json"}
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.loads(response.read().decode())


def self_test() -> None:
    assert parse_version("v0.23.6") == (0, 23, 6)
    assert parse_version("0.19.0") == (0, 19, 0)
    assert parse_version("nightly") is None
    assert parse_version("") is None
    assert compare_versions("0.19.0", "0.23.6") < 0
    assert compare_versions("0.23.6", "0.23.6") == 0
    assert compare_versions("v0.23.6", "0.23.6") == 0
    assert compare_versions("0.24.0", "0.23.6") > 0


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--manifest",
        default=os.environ.get(
            "HERMES_MANIFEST",
            str(REPO_ROOT / "assets/pistisai/hermes/supported-hermes.json"),
        ),
        help="path to supported-hermes.json",
    )
    parser.add_argument("--self-test", action="store_true")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--latest", help="newest release tag (offline)")
    group.add_argument("--latest-from", help="GitHub API release JSON file (offline)")
    args = parser.parse_args(argv)

    if args.self_test:
        self_test()
        print("self-test ok")
        return 0

    pin = read_pin_version(Path(args.manifest))
    if args.latest_from:
        latest = latest_tag_from(
            json.loads(Path(args.latest_from).read_text())
        )
    elif args.latest:
        latest = args.latest
    else:
        latest = latest_tag_from(fetch_latest_release())

    order = compare_versions(pin, latest)
    if order < 0:
        print(
            f"FAIL: supported-Hermes pin {pin} is behind the newest GitHub "
            f"release {latest}; update {args.manifest}",
            file=sys.stderr,
        )
        return 1
    print(
        f"OK: supported-Hermes pin {pin} is not behind the newest GitHub "
        f"release {latest}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
