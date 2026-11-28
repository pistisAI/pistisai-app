"""aigent-watch — deterministic project-state scanner.

Reads one git working tree and prints a report only when tracked state has
drifted. Empty stdout means all-clear: a no-agent cron run then stays silent.

Project root is AIGENT_PROJECT_ROOT. This script does not walk the user home,
a vault, or a personal notes folder, and it does not call a model.
"""

from __future__ import annotations

import os
import subprocess
import sys


def _personal_root(root: str) -> bool:
    """True when [root] is the user home, a vault, or a personal notes folder."""
    home = os.path.realpath(os.path.expanduser("~"))
    if os.path.normcase(os.path.realpath(root)) == os.path.normcase(home):
        return True
    parts = [part.casefold() for part in root.replace("\\", "/").split("/") if part]
    if "vault" in parts:
        return True
    for index in range(len(parts) - 1):
        if parts[index] == "docs" and parts[index + 1] == "personal":
            return True
    return False


def project_root() -> str | None:
    """The configured project directory, or None when there is nothing to scan."""
    raw = os.environ.get("AIGENT_PROJECT_ROOT", "").strip()
    if not raw:
        return None
    root = os.path.realpath(raw)
    if not os.path.isdir(root) or _personal_root(root):
        return None
    git_marker = os.path.join(root, ".git")
    if not (os.path.isdir(git_marker) or os.path.isfile(git_marker)):
        return None
    return root


def _git(root: str, args: list[str]) -> subprocess.CompletedProcess[str] | None:
    try:
        return subprocess.run(
            ["git", "-C", root, *args],
            check=False,
            capture_output=True,
            text=True,
            timeout=30,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None


def _changed_paths(porcelain: str) -> list[str]:
    paths: list[str] = []
    for line in porcelain.splitlines():
        if len(line) < 4:
            continue
        path = line[3:].strip()
        if " -> " in path:
            path = path.split(" -> ", 1)[1].strip()
        if path.startswith('"') and path.endswith('"') and len(path) >= 2:
            path = path[1:-1]
        if path:
            paths.append(path)
    return paths


def scan_project(root: str) -> str:
    """Return a report of tracked drift, or an empty string when the tree is clear."""
    status = _git(root, ["status", "--porcelain=v1", "--untracked-files=no"])
    if status is None:
        return "Project drift: git could not read the project state."
    if status.returncode != 0:
        return "Project drift: git could not read the project state."

    lines = [f"Project drift ({os.path.basename(root)}):"]
    changed = _changed_paths(status.stdout)
    for path in changed:
        lines.append(f"- changed: {path}")

    upstream = _git(root, ["rev-parse", "--abbrev-ref", "@{upstream}"])
    if upstream is not None and upstream.returncode == 0:
        counts = _git(root, ["rev-list", "--left-right", "--count", "HEAD...@{upstream}"])
        if counts is not None and counts.returncode == 0:
            parts = counts.stdout.split()
            if len(parts) == 2 and parts[0].isdigit() and parts[1].isdigit():
                ahead = int(parts[0])
                behind = int(parts[1])
                if ahead:
                    lines.append(f"- {ahead} commit(s) ahead of upstream")
                if behind:
                    lines.append(f"- {behind} commit(s) behind upstream")

    if len(lines) == 1:
        return ""
    return "\n".join(lines)


def main() -> int:
    root = project_root()
    if root is None:
        return 0
    report = scan_project(root)
    if report:
        print(report)
    return 0


if __name__ == "__main__":
    sys.exit(main())
