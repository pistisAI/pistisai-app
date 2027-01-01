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
# A command or test the person actually ran. `gh api` and `python3 scripts/`
# are how this repo reads check-runs and runs its own helpers, so a closing
# comment that only quotes those was previously counted as no evidence at all
# (#1483), and an issue that had one had to be re-commented to satisfy the
# checker (#1478). Each pattern requires the arguments that make it a command,
# so a file name mentioned in prose is still not evidence. The `tool/` branch
# and `git diff` head were added after #1592 and #1593 closed with prose
# mentioning `bash tool/brand.sh` and `git diff --exit-code`; the regex did
# not read either as "what ran" (#1607).
COMMAND_RE = re.compile(
    r"(flutter\s+(analyze|test|build)|npm\s+(test|run)|pytest|dart\s+(run|test)|"
    r"bash\s+(scripts|tool)/|python3?\s+(scripts/|\S+\.py)|"
    r"gh\s+(pr|run|api|issue|release|secret|label|workflow)\s|"
    r"git\s+(grep|show|ls-tree|log|rev-parse|describe|diff)\s|unzip\s|"
    r"curl\s|node\s|docker\s+(run|exec)\s)",
    re.IGNORECASE,
)
# A link to the workflow run that produced the result. A run URL names exactly
# what ran — the job, the commit and its output — but the checker only knew
# command shapes, so a verification comment that quoted a run link was reported
# as missing evidence (#1534 flagged by the daily check in #1545).
ACTION_RUN_RE = re.compile(r"actions/runs/\d+", re.IGNORECASE)
# A result stated plainly. An exit status is a result whether or not the word
# "code" is spelled out — the repo's own closing comments say `exit 0`. The
# `remains` head was added after #1592 closed with the proof line "No literal
# `pistisai.png` remains"; the previous regex had no verb for "this file is
# gone", and the comment was reported as missing evidence until a later
# re-comment quoted `flutter test` (#1607).
RESULT_RE = re.compile(
    r"(passed|passing|succeeded|success|failed|failing|verified|all green|"
    r"\bpass\b|\b0 non-green|missing evidence:\s*0|"
    r"exit\s*(code\s*)?[=:]?\s*0|\bremains?\b)",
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
    ran = COMMAND_RE.search(text) or ACTION_RUN_RE.search(text)
    return bool(SHA_RE.search(text) and RESULT_RE.search(text) and ran)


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


def tracking_closure_comment(window_hours: int, dry_output: str, commit: str) -> str:
    """The closure comment must itself carry the command, commit and result.

    The daily check closes its own report; if that comment lacks the evidence
    line, the next run flags the report it just closed and opens a new one.
    """
    return (
        "Re-ran the check over the last %d h:\n\n"
        "$ python3 scripts/ci/check_issue_evidence.py --dry-run --window-hours %d\n"
        "%s\n\n"
        "Commit: `%s`\n\n"
        "— Zoid (Hermes agent)"
        % (window_hours, window_hours, dry_output.strip(), commit)
    )


def close_tracking_issue(issue: dict, window_hours: int) -> None:
    """The check owns this issue in both directions.

    It only ever opened one: a tracking issue stayed open forever after the
    flagged issues were resolved, so the tracker showed a failure that no
    longer existed and the next reader had to re-run the check by hand to
    learn it was clear (#1485). The closure comment is itself evidence, so it
    runs the check and quotes the commit and result.
    """
    dry = subprocess.run(
        [
            "python3",
            "scripts/ci/check_issue_evidence.py",
            "--dry-run",
            "--window-hours",
            str(window_hours),
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if dry.returncode != 0:
        raise RuntimeError("dry-run failed: %s" % dry.stderr.strip())
    commit = subprocess.run(
        ["git", "rev-parse", "HEAD"],
        capture_output=True,
        text=True,
        check=False,
    ).stdout.strip()
    if not commit:
        raise RuntimeError("git rev-parse HEAD returned nothing")
    gh(
        "issue",
        "close",
        str(issue["number"]),
        "--repo",
        REPO,
        "--reason",
        "completed",
        "--comment",
        tracking_closure_comment(window_hours, dry.stdout, commit),
    )


def annotate_tracking_issue(issue: dict, missing: list[dict]) -> None:
    """A second batch of closures while the issue is open must be recorded.

    Otherwise the issue keeps naming only the first batch and the newer ones
    are never written down anywhere.
    """
    numbers = ", ".join("#%d" % i["number"] for i in missing)
    gh(
        "issue",
        "comment",
        str(issue["number"]),
        "--repo",
        REPO,
        "--body",
        "Still missing an evidence comment: %s.\n\n— Zoid (Hermes agent)" % numbers,
    )


SELF_TEST_CASES = [
    # A real closing comment that failed the old pattern: it quoted `gh api`,
    # which the command regex did not know (#1483).
    (
        "Done — PR #1484 merged as `5ac2641040`.\n"
        "Main green on the merge commit: `gh api .../commits/5ac2641040/check-runs`"
        " → 18/18 success.",
        True,
    ),
    (
        "Verified at main `5ac26410`: `python3 scripts/hermes/check_pin_freshness.py`"
        " → exit 0, `OK: pin 0.23.6 is not behind`.",
        True,
    ),
    (
        "`docker run --rm node:26-alpine3.24 pg_dump --version` → "
        "`pg_dump (PostgreSQL) 16.16`, exit 0 at `ed1fe6c9`.",
        True,
    ),
    # Three shapes that were real evidence but were reported as missing on
    # 2026-12-07 (#1521): the checker did not know `gh release`, `git grep` or
    # `unzip`, and did not read `exit=0` / `0 non-green` as a result.
    (
        "`gh release download v1.6.47+767 --pattern 'Pistisai-Windows-*-portable.zip'`"
        " at `965a1604` → all four runtime DLLs at the zip root; launch passed.",
        True,
    ),
    (
        "`git grep -n 'AppRole' origin/main -- lib` at `c50e113d` → role step present;"
        " `gh api .../commits/c50e113d/check-runs` → 19 runs, 0 non-green.",
        True,
    ),
    (
        "`unzip -l Pistisai-Windows-1.6.47-x64-portable.zip` at `965a1604` →"
        " msvcp140.dll present, exit=0",
        True,
    ),
    # The checker's own tracking issue closes with this line; without it the
    # next daily run opens a new report naming the report it just closed.
    (
        "`python3 scripts/ci/check_issue_evidence.py --dry-run` at `b1712cd8` →"
        " Closed in the last 24 h: 12 / Missing evidence: 0",
        True,
    ),
    # A run link is what ran: the verification comment on #1534 quoted the job,
    # the two test names and `All tests passed!`, but linked the run instead of
    # quoting a command, so the daily check in #1545 reported it as missing.
    (
        "Verified on `main` `5cd1beab` (PR #1537). Run [48218374784]"
        "(https://github.com/pistisAI/pistisai-app/actions/runs/48218374784), job"
        " `🧪 Flutter — smoke`: `desktop_bridge_test.dart: read two clients with"
        " different tokens produce different, stable requester names regardless of"
        " header (#1534)` → `02:52 +1739 ~2: All tests passed!`",
        True,
    ),
    # A run link alone says nothing about the outcome.
    ("See https://github.com/pistisAI/pistisai-app/actions/runs/48218374784.", False),
    # A commit and a result, but nothing that says what ran.
    ("Closed; the fix is in `718915de` and it works after deployment.", False),
    # A command-shaped word in prose is not evidence of a command.
    ("The backup service dies with `spawn pg_dump ENOENT` — fixed in `ed1fe6c9`.", False),
    # The brand-bake regression in #1593 closed with `bash tool/brand.sh` and
    # `git diff --exit-code` in the transcript; the old regex read neither as
    # "what ran" (#1607).
    (
        "Auto-closed by the merge keyword on #1595; this is the acceptance line "
        "the closure lacked, run on `origin/main` `e69b8460` in a clean detached "
        "worktree:\n\n"
        "```\n"
        "$ bash tool/brand.sh example   # Baked brand example (Example). exit 0\n"
        "$ bash tool/brand.sh pistisai  # Baked brand pistisai (Pistisai). exit 0\n"
        "$ git diff --exit-code -- web lib linux windows macos android scripts brand\n"
        "$ echo $?\n"
        "0\n"
        "```",
        True,
    ),
    # The AppImage icon-rename close in #1592 closed with the prose proof line
    # "No literal `pistisai.png` remains"; the old regex had no verb for "the
    # file is gone", so the daily check reported it as missing evidence until a
    # later re-comment quoted `flutter test` (#1607). The fenced block is the
    # verbatim first comment from #1592 — line numbers and BRAND_BINARY_NAME
    # reflect the state at that close, not the current tree.
    (
        "Auto-closed by the merge keyword on #1594; this is the evidence line the "
        "closure lacked, read on `origin/main` `e69b8460` after "
        "`bash tool/brand.sh example`:\n\n"
        "```\n"
        "linux/CMakeLists.txt:154-176  install(... RENAME \"${BRAND_BINARY_NAME}.png\")   # all five sizes\n"
        "linux/runner/my_application.cc:62  \"/usr/share/pixmaps/\" BRAND_BINARY_NAME \".png\"\n"
        "linux/runner/my_application.cc:63  \"/usr/share/icons/hicolor/128x128/apps/\" BRAND_BINARY_NAME \".png\"\n"
        "```\n\n"
        "No literal `pistisai.png` remains in either file, so a branded build "
        "installs `example.png` and the runner looks up the same name.",
        True,
    ),
    # The closure comment itself must carry the evidence line; without it the
    # next run flags the report the check just closed.
    (
        tracking_closure_comment(24, "Closed in the last 24 h: 12 / Missing evidence: 0", "b1712cd8"),
        True,
    ),
]


def self_test() -> int:
    failures = 0
    for index, (text, expected) in enumerate(SELF_TEST_CASES, start=1):
        actual = has_evidence(text)
        status = "ok" if actual == expected else "FAIL"
        if actual != expected:
            failures += 1
        print("  case %d: expected %s, got %s (%s)" % (index, expected, actual, status))
    print("self-test: %d/%d passed" % (len(SELF_TEST_CASES) - failures, len(SELF_TEST_CASES)))
    return 0 if failures == 0 else 1


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--window-hours", type=int, default=24)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument(
        "--self-test",
        action="store_true",
        help="Check the evidence patterns offline and exit.",
    )
    args = parser.parse_args()

    if args.self_test:
        return self_test()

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

    existing = existing_tracking_issue()

    if not missing:
        # Close the superseded report instead of leaving a failure on the
        # tracker that no longer exists.
        if existing and not args.dry_run:
            close_tracking_issue(existing, args.window_hours)
            print("Closed tracking issue: #%d" % existing["number"])
        return 0

    if args.dry_run:
        return 0

    if existing:
        annotate_tracking_issue(existing, missing)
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
