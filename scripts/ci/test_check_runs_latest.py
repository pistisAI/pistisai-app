#!/usr/bin/env python3
"""Fixture-driven tests for scripts/ci/check_runs_latest.py.

Each fixture is a JSON file under ``scripts/ci/fixtures/check_runs_latest/``
that describes a set of check runs (and optional workflow runs) on a
head SHA, the workflow's own run ids and check name, and the expected
decision and code the auto-merge poll loop should see.

The test loads every fixture, runs ``evaluate_all`` against it, and
asserts ``(decision, code)`` matches the expected pair. Exits 0 when
every fixture passes, 1 when any fixture fails.

Run from anywhere:

    python3 scripts/ci/test_check_runs_latest.py

Or, with the script's self-test:

    python3 scripts/ci/check_runs_latest.py --self-test

The fixture names match the four cases named in issue #1575 plus a
tie-break case:

    01_failure_then_success_is_green.json
    02_success_then_failure_is_red.json
    03_only_success_is_green.json
    04_in_progress_latest_is_pending.json
    05_tie_breaks_on_completed_at_then_id.json
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
FIXTURES_DIR = HERE / "fixtures" / "check_runs_latest"

# Make the sibling script importable regardless of cwd.
sys.path.insert(0, str(HERE))

import check_runs_latest as crl  # noqa: E402


def load_fixtures():
    if not FIXTURES_DIR.is_dir():
        raise SystemExit("fixtures dir not found: %s" % FIXTURES_DIR)
    fixtures = []
    for path in sorted(FIXTURES_DIR.glob("*.json")):
        with open(path, encoding="utf-8") as handle:
            fixtures.append((path.name, json.load(handle)))
    if not fixtures:
        raise SystemExit("no fixtures in %s" % FIXTURES_DIR)
    return fixtures


def run_fixture(name, fixture):
    desc = fixture.get("description", name)
    checks = fixture.get("check_runs", [])
    runs = fixture.get("workflow_runs", [])
    own_ids = fixture.get("own_run_ids", [])
    own_name = fixture.get("own_check_name", "") or ""
    workflow_file = fixture.get("workflow_file", "") or ""
    exp_decision = fixture.get("expected_decision")
    exp_code = fixture.get("expected_code")
    if exp_decision is None or exp_code is None:
        raise SystemExit("%s: missing expected_decision or expected_code" % name)

    decision, code, message = crl.evaluate_all(checks, runs, own_ids, own_name, workflow_file)
    ok = decision == exp_decision and code == exp_code
    marker = "ok" if ok else "FAIL"
    print(
        "  %s %s: %s | got=%s/%s expected=%s/%s | %s"
        % (marker, name, desc, decision, code, exp_decision, exp_code, message)
    )
    return ok


def main():
    fixtures = load_fixtures()
    failures = 0
    for name, fixture in fixtures:
        if not run_fixture(name, fixture):
            failures += 1
    total = len(fixtures)
    print("fixtures: %d/%d passed" % (total - failures, total))
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
