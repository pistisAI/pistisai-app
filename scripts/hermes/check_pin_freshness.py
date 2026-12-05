#!/usr/bin/env python3
"""Check that the pinned Hermes release is not behind the newest Hermes tag.

Reads ``assets/pistisai/hermes/supported-hermes.json`` and compares its
``version`` against the newest ``vX.Y.Z`` tag in
github.com/NousResearch/hermes-agent. Exits non-zero (with a clear message)
when the pin is behind, so a scheduled workflow can fail and open an issue.

Tags are filtered to ``vX.Y.Z`` semver tags only: the repository also carries
date-based tags (``v2026.M.D``) and canary build tags which are not Hermes
release versions, so they would always make any semver pin look "behind" if
included.

Offline-testable: pass ``--latest TAG`` to skip the network call.
``--self-test`` runs the comparison assertions and exits 0.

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
import tempfile
import urllib.error
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
GITHUB_TAGS_API = (
    "https://api.github.com/repos/NousResearch/hermes-agent/tags"
)
# Hermes version tags are `vX.Y.Z` (one- or two-digit major, never four).
# The same repo also carries date stamps `vYYYY.M.D`, which we exclude so a
# real Hermes release number cannot be beaten by a date stamp.
SEMVER_TAG_RE = re.compile(r"^v(\d{1,2}(?:\.\d+){1,3})$")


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


def fetch_tags() -> list[dict]:
    """Every ``vX.Y.Z`` semver tag in the repo, across GitHub's pagination.

    The default ``/tags`` page is 30 entries sorted newest-first, and the
    first page is dominated by date and canary tags, so a real Hermes release
    may not appear on it. Walk the ``Link: rel="next"`` header until exhausted
    and keep the semver entries only.
    """
    tags: list[dict] = []
    url: str | None = GITHUB_TAGS_API + "?per_page=100"
    # Anonymous GitHub API calls are rate limited per runner IP (60/h) and a
    # shared runner hits 403 regularly. With a token the budget is 5000/h, which
    # is why the workflow passes GITHUB_TOKEN to this step.
    token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    base_headers = {"Accept": "application/vnd.github+json"}
    if token:
        base_headers["Authorization"] = f"Bearer {token}"
    while url is not None:
        request = urllib.request.Request(url, headers=base_headers)
        with urllib.request.urlopen(request, timeout=30) as response:
            page = json.loads(response.read().decode())
            link = response.headers.get("Link", "")
        for entry in page:
            if not isinstance(entry, dict):
                continue
            name = entry.get("name")
            if isinstance(name, str) and SEMVER_TAG_RE.match(name):
                tags.append(entry)
        url = _next_link(link)
    return tags


def _next_link(header: str) -> str | None:
    """Parse the ``rel="next"`` URL out of a GitHub ``Link`` header, if any."""
    if not header:
        return None
    for part in header.split(","):
        section = part.split(";")
        if len(section) < 2:
            continue
        if 'rel="next"' not in section[1]:
            continue
        url = section[0].strip().lstrip("<").rstrip(">")
        return url
    return None


def newest_semver_tag(tags: list[dict]) -> str | None:
    """Highest ``vX.Y.Z`` tag in the (typically newest-first) tag list."""
    best: tuple[int, ...] | None = None
    best_name: str | None = None
    for entry in tags:
        name = entry.get("name")
        if not isinstance(name, str):
            continue
        match = SEMVER_TAG_RE.match(name)
        if not match:
            continue
        parts = tuple(int(p) for p in match.group(1).split("."))
        if best is None or parts > best:
            best = parts
            best_name = name
    return best_name


def _emit_behind(behind: bool) -> None:
    """Tell the workflow whether the failure (if any) is real staleness.

    ``$GITHUB_OUTPUT`` is how a step result reaches the next step; the
    workflow only opens a pin-bump issue when ``behind`` is ``true``. An empty
    value means "no comparison happened", which is deliberately not a bump
    signal: an API rate limit is not a stale pin.
    """
    path = os.environ.get("GITHUB_OUTPUT")
    if not path:
        return
    with open(path, "a", encoding="utf-8") as handle:
        handle.write(f"behind={'true' if behind else 'false'}\n")


def self_test() -> None:
    assert parse_version("v0.23.6") == (0, 23, 6)
    assert parse_version("0.19.0") == (0, 19, 0)
    assert parse_version("nightly") is None
    assert parse_version("") is None
    assert compare_versions("0.19.0", "0.23.6") < 0
    assert compare_versions("0.23.6", "0.23.6") == 0
    assert compare_versions("v0.23.6", "0.23.6") == 0
    assert compare_versions("0.24.0", "0.23.6") > 0
    # newest_semver_tag ignores date and canary tags.
    fake_tags = [
        {"name": "v2026.9.24"},
        {"name": "v0.23.6"},
        {"name": "v0.23.5"},
        {"name": "canary.20261204T064749Z-v0.23.6"},
        {"name": "abandoned-rc.1-v0.23.0"},
    ]
    assert newest_semver_tag(fake_tags) == "v0.23.6"
    assert newest_semver_tag([{"name": "v2026.9.24"}]) is None

    # A failed tag fetch is "unknown", not "behind": exit 2 (never 1) so the
    # workflow cannot file a pin-bump issue for a rate limit or an outage.
    def _unreachable() -> list[dict]:
        raise urllib.error.URLError("HTTP Error 403: rate limit exceeded")

    original_fetch = globals()["fetch_tags"]
    globals()["fetch_tags"] = _unreachable
    try:
        with tempfile.TemporaryDirectory() as tmp:
            manifest = Path(tmp) / "supported-hermes.json"
            manifest.write_text(json.dumps({"version": "0.23.6"}))
            assert main(["--manifest", str(manifest)]) == 2
    finally:
        globals()["fetch_tags"] = original_fetch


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
    parser.add_argument(
        "--latest",
        help="newest semver tag (offline); skips the GitHub API call",
    )
    parser.add_argument(
        "--tags-from",
        help="GitHub API tag-list JSON file (offline); skips the network call",
    )
    args = parser.parse_args(argv)

    if args.self_test:
        self_test()
        print("self-test ok")
        return 0

    pin = read_pin_version(Path(args.manifest))
    if args.latest:
        latest = args.latest
        latest_source = f"--latest {latest}"
    elif args.tags_from:
        latest = newest_semver_tag(json.loads(Path(args.tags_from).read_text()))
        latest_source = f"--tags-from {args.tags_from}"
        if latest is None:
            print(
                f"FAIL: no vX.Y.Z semver tag found in {args.tags_from}",
                file=sys.stderr,
            )
            return 1
    else:
        try:
            latest = newest_semver_tag(fetch_tags())
        except (urllib.error.HTTPError, urllib.error.URLError) as exc:
            # No comparison happened: the pin may be fine. Exit 2 so the
            # workflow reports an API problem instead of a stale pin.
            print(
                "ERROR: could not read the Hermes tag list "
                f"({exc}); the pin {pin} was NOT compared.",
                file=sys.stderr,
            )
            return 2
        latest_source = "github.com/NousResearch/hermes-agent/tags"
        if latest is None:
            print(
                "FAIL: no vX.Y.Z semver tag found at "
                f"{latest_source}; cannot compare pin {pin}.",
                file=sys.stderr,
            )
            return 1

    print(f"newest semver tag at {latest_source}: {latest}")
    order = compare_versions(pin, latest)
    if order < 0:
        _emit_behind(True)
        print(
            f"FAIL: supported-Hermes pin {pin} is behind the newest semver "
            f"tag {latest}; update {args.manifest}.",
            file=sys.stderr,
        )
        return 1
    _emit_behind(False)
    print(
        f"OK: supported-Hermes pin {pin} is not behind the newest semver "
        f"tag {latest}."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
