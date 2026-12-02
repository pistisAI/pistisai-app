#!/usr/bin/env python3
"""Daily check: issues closed without an evidence comment (#1348, WP-06).

Owner decision, 1 December 2026: an issue closes with an evidence comment that
names the command or test, the commit, and the result. This script lists the
issues closed in the last N hours, decides which of them has no such comment,
and (unless --dry-run) opens one tracking issue that names them.

Run: python3 scripts/ci/check_issue_evidence.py [--window-hours 24] [--dry-run]
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from datetime import datetime, timedelta, timezone

REPO = "pistisAI/pistisai-app"
TRACKING_PREFIX = "🚨 Daily check:"

# A commit hash, short or long, inside a word boundary.
SHA_RE = re.compile(r"\b[0-9a-f]{7,40}\b", re.IGNORECASE)
# A command or test the person actually ran.
COMMAND_RE = re.compile(
    r"(flutter\s+(analyze|test|build)|npm\s+(test|run)|pytest|dart\s+(run|test)|"
    r"bash\s+scripts/|gh\s+pr|gh\s+run|curl\s|node\s)",
    re.IGNORECASE,
)
# A result stated plainly.
RESULT_RE = re.compile(
    r"(passed|passing|succeeded|success|failed|failing|verified|all green|exit code 0)",
    re.IGNORECASE,
)
# A closure that is not a completion: a duplicate, a superseded item or a
# decision not to do it. Those do not need an evidence comment.
EXEMPT_RE = re.compile(
    r"(duplicate of|duplicate of #|closing as a duplicate|superseded|not planned|won'?t fix)",
    re.IGNORECASE,
)


def gh(*args: str) -> str:
    result = subprocess.run(
        ["gh", *args],
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        raise RuntimeError(
            "gh %s failed (%d): %s" % (" ".join(args), result.returncode, result.stderr.strip())
        )
    return result.stdout


def closed_issues(window_hours: int) -> list[dict]:
    since = datetime.now(timezone.utc) - timedelta(hours=window_hours)
    raw = gh(
        "issue",
        "list",
        "--repo",
        REPO,
        "--state",
        "closed",
        "--limit",
        "200",
        "--json",
        "number,title,closedAt",
    )
    issues = json.loads(raw or "[]")
    kept = []
    for issue in issues:
        closed_at = issue.get("closedAt") or ""
        try:
            when = datetime.fromisoformat(closed_at.replace("Z", "+00:00"))
        except ValueError:
            continue
        if when >= since:
            kept.append(issue)
    return kept


def comments_of(number: int) -> str:
    raw = gh("issue", "view", str(number), "--repo", REPO, "--json", "comments")
    data = json.loads(raw or "{}")
    return "\n\n".join((c.get("body") or "") for c in data.get("comments") or [])


def has_evidence(text: str) -> bool:
    """A comment counts when it names a commit and a result, and says what ran."""
    return bool(SHA_RE.search(text) and RESULT_RE.search(text) and COMMAND_RE.search(text))


def open_tracking_issue(missing: list[dict]) -> str:
    title = "%s %d issue(s) closed without evidence (%s)" % (
        TRACKING_PREFIX,
        len(missing),
        datetime.now(timezone.utc).strftime("%Y-%m-%d"),
    )
    lines = [
        "## Issues closed without an evidence comment",
        "",
        "Owner decision of 1 December 2026: closing requires a comment naming the",
        "command or test, the commit, and the result.",
        "",
        "| Issue | Title | Closed |",
        "| --- | --- | --- |",
    ]
    for issue in missing:
        lines.append(
            "| #%d | %s | %s |"
            % (issue["number"], issue["title"].replace("|", "\\|"), issue.get("closedAt", ""))
        )
    lines += [
        "",
        "Add the evidence comment to each issue above, or reopen it if the work is",
        "not actually done.",
        "",
        "This issue is opened and closed by `scripts/ci/check_issue_evidence.py`;",
        "see `.github/workflows/daily-issue-evidence-check.yml`.",
    ]
    body = "\n".join(lines)
    return gh(
        "issue",
        "create",
        "--repo",
        REPO,
        "--title",
        title,
        "--body",
        body,
        "--label",
        "status:needs-review",
    )


def existing_tracking_issue() -> dict | None:
    raw = gh(
        "issue",
        "list",
        "--repo",
        REPO,
        "--state",
        "open",
        "--search",
        "%s in:title" % TRACKING_PREFIX,
        "--json",
        "number,title",
    )
    for issue in json.loads(raw or "[]"):
        if issue.get("title", "").startswith(TRACKING_PREFIX):
            return issue
    return None


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--window-hours", type=int, default=24)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    issues = closed_issues(args.window_hours)
    print("Closed in the last %d h: %d" % (args.window_hours, len(issues)))

    missing = []
    for issue in issues:
        text = comments_of(issue["number"])
        if has_evidence(text):
            print("  #%d has an evidence comment" % issue["number"])
        elif EXEMPT_RE.search(text):
            print("  #%d closed as duplicate, superseded or not planned; exempt" % issue["number"])
        else:
            print("  #%d is missing an evidence comment" % issue["number"])
            missing.append(issue)

    print("Missing evidence: %d" % len(missing))
    if not missing or args.dry_run:
        return 0

    existing = existing_tracking_issue()
    if existing:
        print("Tracking issue already open: #%d (%s)" % (existing["number"], existing["title"]))
        return 0

    url = open_tracking_issue(missing).strip()
    print("Opened tracking issue: %s" % url)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except RuntimeError as error:
        print("::error::%s" % error, file=sys.stderr)
        sys.exit(1)
