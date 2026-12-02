#!/usr/bin/env python3
"""Check the register of known test failures, and compare a Jest run to it.

Two modes:

    check_known_failures.py --register test/known-failures.json
        Validate the register: every entry has an owner, a first-seen date and
        an expiry, the expiry has not passed, and no id is used twice.

    check_known_failures.py --register test/known-failures.json \\
        --report /tmp/jest-full.json
        Read a `jest --json --outputFile` report and fail on any failing suite
        or test that the register does not name. A register entry whose suite
        (or named test) passes is reported as stale: the register must shrink,
        never accumulate dead rows.

Exit code 0 means "nothing unregistered and nothing expired". Anything the
register does not explain exits 1 with the failing item named. No test is
retried and no failure is skipped: a known failure is still a failure, it just
has an owner and a date by which it has to be fixed (issue #1344).
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from datetime import date

REQUIRED_FIELDS = ("id", "suite", "owner", "first_seen", "expires", "reason", "tracking")


def parse_date(value: str, field: str, entry_id: str) -> date:
    try:
        return date.fromisoformat(value)
    except (TypeError, ValueError):
        raise ValueError(f"{entry_id}: {field} must be YYYY-MM-DD, got {value!r}")


def load_register(path: str) -> list[dict]:
    with open(path, encoding="utf-8") as handle:
        data = json.load(handle)
    entries = data.get("entries")
    if not isinstance(entries, list):
        raise ValueError(f"{path}: top-level 'entries' must be a list")
    return entries


def validate(entries: list[dict], today: date) -> list[str]:
    problems: list[str] = []
    seen: set[str] = set()
    for entry in entries:
        entry_id = str(entry.get("id") or "").strip()
        if not entry_id:
            problems.append("entry without an id")
            continue
        if entry_id in seen:
            problems.append(f"{entry_id}: duplicate id")
        seen.add(entry_id)
        for field in REQUIRED_FIELDS:
            if not str(entry.get(field) or "").strip():
                problems.append(f"{entry_id}: missing {field}")
        if problems and problems[-1].startswith(entry_id):
            continue
        try:
            first_seen = parse_date(str(entry.get("first_seen")), "first_seen", entry_id)
            expires = parse_date(str(entry.get("expires")), "expires", entry_id)
        except ValueError as error:
            problems.append(str(error))
            continue
        if expires < first_seen:
            problems.append(f"{entry_id}: expires ({expires}) is before first_seen ({first_seen})")
        elif expires < today:
            problems.append(
                f"{entry_id}: expired on {expires} (owner {entry.get('owner')}); "
                "fix the test or extend the expiry with a reason in the PR"
            )
    return problems


def relative(path: str, root: str) -> str:
    return os.path.relpath(path, root).replace(os.sep, "/")


def compare(entries: list[dict], report: dict, root: str) -> tuple[list[str], list[str]]:
    """Return (unregistered failures, stale register entries)."""
    by_suite: dict[str, list[dict]] = {}
    for entry in entries:
        by_suite.setdefault(str(entry["suite"]).strip("/"), []).append(entry)

    failures: list[str] = []
    matched: set[str] = set()

    for suite in report.get("testResults", []):
        suite_path = relative(str(suite.get("name") or ""), root).rstrip("/")
        failed_assertions = [
            assertion
            for assertion in suite.get("assertionResults", [])
            if assertion.get("status") == "failed"
        ]
        suite_broken = suite.get("status") == "failed" and not suite.get("assertionResults")
        if suite.get("status") != "failed":
            continue

        registered = by_suite.get(suite_path, [])
        registered_tests = {str(e["test"]) for e in registered if e.get("test")}
        registered_suite = [e for e in registered if not e.get("test")]

        if suite_broken and not registered_suite:
            failures.append(f"{suite_path}: suite failed to run and is not registered")

        for assertion in failed_assertions:
            name = str(assertion.get("fullName") or assertion.get("title") or "")
            entry = next((e for e in registered_suite), None)
            if entry is None:
                entry = next((e for e in registered if e.get("test") == name), None)
            if entry is None:
                failures.append(f"{suite_path} -> {name}: failing and not registered")
            else:
                matched.add(str(entry["id"]))

        if registered_suite:
            matched.add(str(registered_suite[0]["id"]))
        if registered_tests:
            passing = {
                str(a.get("fullName"))
                for a in suite.get("assertionResults", [])
                if a.get("status") == "passed"
            }
            for entry in registered:
                if entry.get("test") in passing:
                    matched.add(str(entry["id"]))

    stale = [
        f"{entry['id']} ({entry['suite']}): registered but not failing — fixed, renamed or removed; drop the row"
        for entry in entries
        if str(entry.get("id")) not in matched
    ]
    return failures, stale


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--register", default="test/known-failures.json")
    parser.add_argument("--report", help="Jest --json output file to compare against the register")
    parser.add_argument("--root", default=".", help="repo root used to relativise Jest paths")
    parser.add_argument("--today", help="override today's date (YYYY-MM-DD), for tests")
    parser.add_argument("--strict-stale", action="store_true", help="fail when a registered failure passes")
    args = parser.parse_args()

    today = date.fromisoformat(args.today) if args.today else date.today()
    root = os.path.abspath(args.root)

    try:
        entries = load_register(args.register)
    except (OSError, ValueError, json.JSONDecodeError) as error:
        print(f"::error::cannot read {args.register}: {error}")
        return 1

    problems = validate(entries, today)
    for problem in problems:
        print(f"::error::{problem}")

    failures: list[str] = []
    stale: list[str] = []
    if args.report:
        try:
            with open(args.report, encoding="utf-8") as handle:
                report = json.load(handle)
        except (OSError, json.JSONDecodeError) as error:
            print(f"::error::cannot read Jest report {args.report}: {error}")
            return 1
        failures, stale = compare(entries, report, root)
        for failure in failures:
            print(f"::error::unregistered failure: {failure}")
        for item in stale:
            print(f"::warning::stale register entry: {item}")
        total = report.get("numTotalTests")
        failed = report.get("numFailedTests")
        print(
            f"Jest: {failed} failing test(s) of {total}, "
            f"{len(entries)} registered known failure(s), {len(failures)} unregistered"
        )

    print(f"register: {len(entries)} entr{'y' if len(entries) == 1 else 'ies'}, {len(problems)} problem(s)")

    if problems or failures:
        return 1
    if stale and args.strict_stale:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
