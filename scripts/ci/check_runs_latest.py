#!/usr/bin/env python3
"""Decide whether a pull-request head SHA's checks are green (#1575).

The auto-merge workflow used ``?filter=latest`` on
``repos/{owner}/{repo}/commits/{sha}/check-runs``. That filter only
dedupes by check suite, so a single SHA that has multiple suites with
the same check name (a re-run, a flaky test that was retried, the
"Conventional PR title" job re-running after a webhook glitch) returns
multiple rows for that name. ``filter=latest`` returned one row per
suite but did not collapse them across suites, so the older aggregator
saw every conclusion and refused to merge on a superseded red even when
the latest run for that name was green.

This script is the testable replacement for that logic. It loads the
check runs and the workflow runs for a SHA, groups by name, picks the
latest run per name, and returns one decision line so the workflow can
act on it.

Run from the workflow:

    python3 scripts/ci/check_runs_latest.py \\
        --check-runs-file "$CHECKS_FILE" \\
        --workflow-runs-file "$WORKFLOW_RUNS_FILE" \\
        --own-check-name "$OWN_CHECK_NAME" \\
        --workflow-file "$WORKFLOW_FILE" \\
        --own-run-ids-file "$OWN_RUN_IDS_FILE"

Prints ``"<decision> <code> <message>"`` and exits 0. Decision is one of
``passed``, ``failed``, ``pending``, ``none``. Code mirrors the old
``decide.py`` output so the workflow poll loop does not change shape.

A name whose latest run concluded ``success``, ``skipped``, or
``neutral`` is green regardless of any earlier failure. A name whose
latest run is still in progress (``status != "completed"``) is not
green. Anything else (``failure``, ``cancelled``, ``timed_out``,
``action_required``) is red.

``--self-test`` runs the inline assertions and exits 0 on pass.
"""

from __future__ import annotations

import argparse
import json
import sys
from datetime import datetime, timezone

# Completed conclusions that may merge. Everything else fails closed.
ALLOWED_CONCLUSIONS = {"success", "skipped", "neutral"}


def parse_time(value):
    """Return a timezone-aware datetime, or None when the value is missing or unparseable."""
    if not value:
        return None
    text = str(value).replace("Z", "+00:00")
    try:
        parsed = datetime.fromisoformat(text)
    except ValueError:
        return None
    if parsed.tzinfo is None:
        return parsed.replace(tzinfo=timezone.utc)
    return parsed


def one_line(text):
    """Collapse a message to a single line so the workflow log stays readable."""
    cleaned = str(text).replace("\r", " ").replace("\n", " ").replace("::", ": :")
    return cleaned[:500]


def load_jsonl(path):
    """Read JSONL (one JSON object per line). Blank lines are skipped."""
    rows = []
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            line = line.strip()
            if line:
                rows.append(json.loads(line))
    return rows


def latest_per_name(runs):
    """Group ``runs`` by name and return the latest run for each name.

    "Latest" means the greatest ``started_at``; ties break on
    ``completed_at``, then on ``id`` (so a re-run with the same start
    time but a later id wins). A run with no ``started_at`` falls back
    to ``completed_at``, then to ``id``. A run with none of those is
    treated as older than any run that has them.
    """
    epoch = datetime.min.replace(tzinfo=timezone.utc)
    best = {}
    for run in runs:
        name = str(run.get("name") or "").strip()
        if not name:
            continue
        run_id = int(run.get("id") or 0)
        started_at = parse_time(run.get("started_at")) or epoch
        completed_at = parse_time(run.get("completed_at")) or epoch
        rank = (started_at, completed_at, run_id)
        current = best.get(name)
        if current is None or rank > current[0]:
            best[name] = (rank, run)
    return {name: pair[1] for name, pair in best.items()}


def latest_per_path(runs):
    """Group ``runs`` by path and return the latest run for each path.

    The workflow-runs side mirrors the same "latest" idea but keys by
    workflow file path because two workflow files can share a job name.
    """
    best = {}
    for run in runs:
        path = str(run.get("path") or run.get("id") or "").strip()
        if not path:
            continue
        run_id = int(run.get("id") or 0)
        current = best.get(path)
        if current is None or run_id > int(current.get("id") or 0):
            best[path] = run
    return best


def owned_check(check, own_run_ids, own_check_name):
    """Return True when a check row belongs to this workflow and must be excluded."""
    name = str(check.get("name") or "")
    if own_check_name and name == own_check_name:
        return True
    details = str(check.get("details_url") or "")
    for run_id in own_run_ids:
        if "/actions/runs/%s/" % run_id in details:
            return True
    return False


def owned_workflow(run, own_run_ids, workflow_file):
    """Return True when a workflow-run row belongs to this workflow and must be excluded."""
    path = str(run.get("path") or "")
    if path == ".github/workflows/%s" % workflow_file or path.endswith("/" + workflow_file):
        return True
    return str(run.get("id") or "") in own_run_ids


def evaluate_check_runs(runs, own_run_ids, own_check_name):
    """Return ``(decision, code, message)`` for the latest-per-name check runs.

    Returns ``None`` when nothing on this side is relevant — that means
    "no input", not "all red". The caller combines sides.
    """
    own_check_ids = {str(run_id) for run_id in own_run_ids if str(run_id)}
    visible = [r for r in runs if not owned_check(r, own_check_ids, own_check_name)]
    latest = latest_per_name(visible)
    if not latest:
        return None

    problems = []
    pending = []
    for name, run in sorted(latest.items()):
        status = str(run.get("status") or "").lower()
        conclusion = str(run.get("conclusion") or "").lower()
        if status != "completed":
            pending.append("%s is %s" % (name, status or "incomplete"))
            continue
        if conclusion not in ALLOWED_CONCLUSIONS:
            problems.append("%s concluded %s" % (name, conclusion or "empty"))

    if problems:
        return "failed", "not_green", one_line("; ".join(problems))
    if pending:
        return "pending", "in_progress", one_line("; ".join(pending))
    return "passed", "green", "%d check run(s) completed success, skipped, or neutral" % len(latest)


def evaluate_workflow_runs(runs, own_run_ids, workflow_file):
    """Return ``(decision, code, message)`` for the latest-per-path workflow runs.

    Returns ``None`` when nothing on this side is relevant.
    """
    own_run_id_set = {str(run_id) for run_id in own_run_ids if str(run_id)}
    visible = [r for r in runs if not owned_workflow(r, own_run_id_set, workflow_file)]
    latest = latest_per_path(visible)
    if not latest:
        return None

    problems = []
    pending = []
    for path, run in sorted(latest.items()):
        status = str(run.get("status") or "").lower()
        conclusion = str(run.get("conclusion") or "").lower()
        kind = run.get("name") or path or "(workflow)"
        if status != "completed":
            pending.append("%s is %s" % (kind, status or "incomplete"))
            continue
        if conclusion not in ALLOWED_CONCLUSIONS:
            problems.append("%s concluded %s" % (kind, conclusion or "empty"))

    if problems:
        return "failed", "not_green", one_line("; ".join(problems))
    if pending:
        return "pending", "in_progress", one_line("; ".join(pending))
    return "passed", "green", "%d workflow run(s) completed success, skipped, or neutral" % len(latest)


# Decision precedence: failed > pending > passed. None is "no input".
DECISION_ORDER = {"failed": 0, "pending": 1, "passed": 2}


def combine(left, right):
    """Combine two ``(decision, code, message)`` triples, ``None`` for missing sides.

    Returns the more-severe of the two non-None sides, or the only
    non-None side, or ``None`` when both sides are missing.
    """
    if left is None:
        return right
    if right is None:
        return left
    if DECISION_ORDER.get(left[0], 99) <= DECISION_ORDER.get(right[0], 99):
        return left
    return right


def evaluate_all(check_runs, workflow_runs, own_run_ids, own_check_name, workflow_file):
    """Combine the check-runs and workflow-runs decisions into one triple.

    Returns a special ``("none", "unchecked", ...)`` only when both
    sides are empty; otherwise the most-severe of the two sides wins.
    A non-None side wins outright when the other side is empty, so an
    empty workflow-runs side does not pretend a green check-run set is
    still pending (#1575).
    """
    checks_decision = evaluate_check_runs(check_runs, own_run_ids, own_check_name)
    runs_decision = evaluate_workflow_runs(workflow_runs, own_run_ids, workflow_file)
    if checks_decision is None and runs_decision is None:
        return "none", "unchecked", "no check runs or workflow runs on this SHA"
    return combine(checks_decision, runs_decision)


# --- Self-test ---------------------------------------------------------------

SELF_TEST_CASES = [
    # (description, check_runs, workflow_runs, own_run_ids, own_check_name, workflow_file,
    #  expected_decision, expected_code)
    (
        "failure then success for the same check name is green (#1575)",
        [
            {
                "name": "Conventional PR title",
                "id": 100,
                "status": "completed",
                "conclusion": "failure",
                "started_at": "2026-12-11T12:00:00Z",
                "completed_at": "2026-12-11T12:00:10Z",
                "details_url": "https://example/runs/100",
            },
            {
                "name": "Conventional PR title",
                "id": 110,
                "status": "completed",
                "conclusion": "success",
                "started_at": "2026-12-11T12:05:00Z",
                "completed_at": "2026-12-11T12:05:10Z",
                "details_url": "https://example/runs/110",
            },
        ],
        [],
        [],
        "",
        "",
        "passed",
        "green",
    ),
    (
        "success then failure for the same check name is red",
        [
            {
                "name": "Conventional PR title",
                "id": 200,
                "status": "completed",
                "conclusion": "success",
                "started_at": "2026-12-11T12:00:00Z",
                "completed_at": "2026-12-11T12:00:10Z",
            },
            {
                "name": "Conventional PR title",
                "id": 210,
                "status": "completed",
                "conclusion": "failure",
                "started_at": "2026-12-11T12:05:00Z",
                "completed_at": "2026-12-11T12:05:10Z",
            },
        ],
        [],
        [],
        "",
        "",
        "failed",
        "not_green",
    ),
    (
        "a name with only success is green",
        [
            {
                "name": "build-web",
                "id": 300,
                "status": "completed",
                "conclusion": "success",
                "started_at": "2026-12-11T12:00:00Z",
                "completed_at": "2026-12-11T12:00:30Z",
            },
        ],
        [],
        [],
        "",
        "",
        "passed",
        "green",
    ),
    (
        "a name whose latest run is still in progress is not green",
        [
            {
                "name": "build-web",
                "id": 400,
                "status": "completed",
                "conclusion": "success",
                "started_at": "2026-12-11T12:00:00Z",
                "completed_at": "2026-12-11T12:00:30Z",
            },
            {
                "name": "build-web",
                "id": 410,
                "status": "in_progress",
                "conclusion": None,
                "started_at": "2026-12-11T12:05:00Z",
                "completed_at": None,
            },
        ],
        [],
        [],
        "",
        "",
        "pending",
        "in_progress",
    ),
    (
        "an owned check name is excluded from evaluation",
        [
            {
                "name": "Auto-merge after review",
                "id": 500,
                "status": "completed",
                "conclusion": "failure",
                "started_at": "2026-12-11T12:00:00Z",
                "completed_at": "2026-12-11T12:00:10Z",
            },
        ],
        [],
        [],
        "Auto-merge after review",
        "",
        "none",
        "unchecked",
    ),
    (
        "a check linked to one of the workflow's own run ids is excluded",
        [
            {
                "name": "something-else",
                "id": 600,
                "status": "completed",
                "conclusion": "failure",
                "started_at": "2026-12-11T12:00:00Z",
                "completed_at": "2026-12-11T12:00:10Z",
                "details_url": "https://github.com/x/y/actions/runs/777/attempts/1",
            },
        ],
        [],
        ["777"],
        "",
        "auto-merge-after-review.yml",
        "none",
        "unchecked",
    ),
    (
        "ties on started_at break on completed_at, then on id",
        [
            {
                "name": "lint",
                "id": 700,
                "status": "completed",
                "conclusion": "failure",
                "started_at": "2026-12-11T12:00:00Z",
                "completed_at": "2026-12-11T12:00:10Z",
            },
            {
                "name": "lint",
                "id": 705,
                "status": "completed",
                "conclusion": "success",
                "started_at": "2026-12-11T12:00:00Z",
                "completed_at": "2026-12-11T12:00:11Z",
            },
            {
                "name": "lint",
                "id": 710,
                "status": "completed",
                "conclusion": "failure",
                "started_at": "2026-12-11T12:00:00Z",
                "completed_at": "2026-12-11T12:00:11Z",
            },
        ],
        [],
        [],
        "",
        "",
        "failed",
        "not_green",
    ),
    (
        "skipped and neutral conclusions count as green",
        [
            {
                "name": "deploy-preview",
                "id": 800,
                "status": "completed",
                "conclusion": "skipped",
                "started_at": "2026-12-11T12:00:00Z",
            },
            {
                "name": "nightly",
                "id": 810,
                "status": "completed",
                "conclusion": "neutral",
                "started_at": "2026-12-11T12:01:00Z",
            },
        ],
        [],
        [],
        "",
        "",
        "passed",
        "green",
    ),
    (
        "cancelled is not green",
        [
            {
                "name": "e2e",
                "id": 900,
                "status": "completed",
                "conclusion": "cancelled",
                "started_at": "2026-12-11T12:00:00Z",
            },
        ],
        [],
        [],
        "",
        "",
        "failed",
        "not_green",
    ),
    (
        "check-runs and workflow-runs decisions combine, more-severe wins",
        [
            {
                "name": "lint",
                "id": 1000,
                "status": "completed",
                "conclusion": "success",
                "started_at": "2026-12-11T12:00:00Z",
            },
        ],
        [
            {
                "id": 1100,
                "name": "e2e",
                "path": ".github/workflows/e2e.yml",
                "status": "completed",
                "conclusion": "failure",
            },
        ],
        [],
        "",
        "",
        "failed",
        "not_green",
    ),
]


def self_test():
    """Run the inline cases and return 0 when every assertion holds."""
    failures = 0
    for index, case in enumerate(SELF_TEST_CASES, start=1):
        (
            description,
            checks,
            runs,
            own_ids,
            own_name,
            workflow_file,
            exp_decision,
            exp_code,
        ) = case
        decision, code, message = evaluate_all(checks, runs, own_ids, own_name, workflow_file)
        ok = decision == exp_decision and code == exp_code
        marker = "ok" if ok else "FAIL"
        if not ok:
            failures += 1
        print(
            "  case %d %s: %s | got=%s/%s expected=%s/%s | %s"
            % (index, marker, description, decision, code, exp_decision, exp_code, message)
        )
    total = len(SELF_TEST_CASES)
    print("self-test: %d/%d passed" % (total - failures, total))
    return 0 if failures == 0 else 1


# --- CLI ---------------------------------------------------------------------


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check-runs-file", help="JSONL file of check-run rows.")
    parser.add_argument("--workflow-runs-file", help="JSONL file of workflow-run rows.")
    parser.add_argument(
        "--own-run-ids-file",
        default="",
        help="Optional file listing this workflow's own run ids, one per line.",
    )
    parser.add_argument("--own-check-name", default="", help="Exclude this check name from evaluation.")
    parser.add_argument(
        "--workflow-file",
        default="",
        help="Exclude this workflow file from the workflow-runs evaluation.",
    )
    parser.add_argument(
        "--self-test",
        action="store_true",
        help="Run the inline assertions and exit.",
    )
    args = parser.parse_args()

    if args.self_test:
        return self_test()

    if not args.check_runs_file or not args.workflow_runs_file:
        sys.stderr.write(
            "error: --check-runs-file and --workflow-runs-file are required (or pass --self-test)\n"
        )
        return 2

    own_run_ids = []
    if args.own_run_ids_file:
        with open(args.own_run_ids_file, encoding="utf-8") as handle:
            own_run_ids = [line.strip() for line in handle if line.strip()]

    check_runs = load_jsonl(args.check_runs_file)
    workflow_runs = load_jsonl(args.workflow_runs_file)
    decision, code, message = evaluate_all(
        check_runs,
        workflow_runs,
        own_run_ids,
        args.own_check_name,
        args.workflow_file,
    )
    print("%s %s %s" % (decision, code, message))
    return 0


if __name__ == "__main__":
    sys.exit(main())
