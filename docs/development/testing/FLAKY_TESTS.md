# Known test failures and the nightly full run

A failing test is a failing test. Nothing in this repository retries a test to
make a red run green, and nothing skips a failing test silently. What a known
failure gets is an **owner** and an **expiry date**, so it cannot sit unnoticed
in the suite.

## The register

`test/known-failures.json` lists every test that fails on `main` today and that
we have consciously not fixed yet. Each entry has:

| Field | Meaning |
| --- | --- |
| `id` | Short stable name, unique in the file |
| `suite` | Path of the test file, from the repo root |
| `test` | Optional: the exact Jest `fullName`. Leave it out to register a whole suite that fails to run |
| `owner` | Who fixes it: a GitHub team (`maintainers`) or an agent name. **Never a person's name** — this repository is public |
| `first_seen` | `YYYY-MM-DD`, the day it started failing |
| `expires` | `YYYY-MM-DD`. When it passes, CI fails and the entry must be fixed, or extended in a PR that says why |
| `reason` | The actual error, not "flaky" |
| `tracking` | Issue number that carries the fix |

`scripts/ci/check_known_failures.py` enforces the register in two modes:

```bash
# Validate the register alone (owner, dates, expiry, duplicate ids)
python3 scripts/ci/check_known_failures.py --register test/known-failures.json

# Compare a Jest run to the register
python3 scripts/ci/check_known_failures.py --register test/known-failures.json \
  --report /tmp/jest-full.json --root .
```

It exits `1` when an entry has expired, when a failing suite or test is **not**
in the register (named on the line), or when the report cannot be read. It
exits `0` when every failure is registered. A register entry whose test now
passes is printed as a `::warning::` — the row is stale and should be removed,
because a register that only grows stops being read.

## The nightly full run

`.github/workflows/nightly-full.yml` runs at 05:35 UTC every day on `main`:

1. validates the register;
2. runs `npm run test:full` from the repo root with `--json`, no retries, no
   `--onlyFailures`, no re-run on failure;
3. compares the report to the register.

The nightly is green when every failure in the run is registered and no entry
has expired. It goes red, naming the test, the day a new failure appears.

### What the full run covers, and what it does not

`npm run test:full` runs every suite the root `jest.config.js` matches:
145 suites and 2752 tests on 2026-12-02. It still honours that file's
`testPathIgnorePatterns`, so the tunnel, `-properties`, `-integration` and
`test/archive/` suites are **not** in the nightly. Those need Postgres or a
tunnel to run and are not part of any CI job today; removing one from the
ignore list is a separate decision.

The Flutter suites are not duplicated here: `.github/workflows/extended-tests.yml`
already runs them on every push to `main`, and `test.yml` runs the smoke gate on
every PR.

## Adding a failure

1. Read the failure, not the retry: run the suite twice, note whether it is
   deterministic.
2. Add an entry with today's `first_seen`, an expiry no more than four weeks
   out, and the real error in `reason`.
3. Open the tracking issue, or point `tracking` at the one that already exists.

## Fixing one

Fix the test, delete the entry in the same PR, and let the nightly prove it.
Deleting an entry without a green run is the same silent skip the register
exists to prevent.
