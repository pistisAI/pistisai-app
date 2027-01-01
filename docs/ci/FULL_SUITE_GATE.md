# The Q95 full-suite gate (issue #1639)

This document is the authoritative statement of **which suite is "the full
suite" for Q95 item 1**. It is the note the acceptance criteria ask for, so
the definition cannot drift: the workflow, the script and this page must stay
in sync.

## The suite that constitutes "the full suite"

`🧪 Full Flutter suite` — the single job in
[`.github/workflows/full-suite.yml`](../.github/workflows/full-suite.yml),
running [`scripts/ci/flutter_full_suite.sh`](../scripts/ci/flutter_full_suite.sh).

It runs **every `test/**/*_test.dart` in the repository** — 301 files at the
time of #1639 — in one job, in one `flutter test` invocation, with:

* **no path filter** and **no job-level `if:`** — the job runs on every
  `pull_request` to `main`, every push to `main`, every `v*` tag, and on
  demand. There is no skip that could leave the required check unreported.
* **no exclusion list.** A new test under `test/` is picked up by the script's
  `find` automatically.

The five e2e files that need hardware, network, a live Hermes gateway or a
native device are **included and self-skip** on a plain runner; they are not
excluded from the suite:

| File | Why it is not run on a plain runner | Opt-in env |
| --- | --- | --- |
| `test/camera_probe_test.dart` | needs a camera device | `PISTISAI_HARDWARE_E2E=1` |
| `test/v4l2_capture_test.dart` | needs `/dev/video0` | `PISTISAI_HARDWARE_E2E=1` |
| `test/download_functionality_test.dart` | hits the live GitHub API | `PISTISAI_NETWORK_E2E=1` |
| `test/native/native_platform_e2e_test.dart` | needs the desktop implementation | `PISTISAI_NATIVE_E2E=1` |
| `test/services/hermes_connection_test.dart` | needs a live gateway at 127.0.0.1:8642 | `PISTISAI_LIVE_HERMES=1` |

Each carries `skip: <env> != '1'`, so a plain run reports them as skipped
rather than silently not running them. Running the suite with one of those
variables set is the opt-in e2e path, not a different suite.

**The one deliberate boundary:** `integration_test/**/*_test.dart` need an
emulator or device and are not part of this suite; they run in the
`desktop-e2e` Tier B job on release tags. That boundary is stated here so it
cannot drift into a silent exclusion. Backend Jest suites are separate
(`nightly-full.yml`, and the backend jobs in `extended-tests.yml`); Q95 item 1
is the Flutter suite, not the backend.

## Coverage: what the split workflows ran, and what this adds

The old split was `test.yml` → "🧪 Flutter — smoke"
(`scripts/ci/flutter_security_basic_tests.sh`) and `extended-tests.yml` →
"🧪 Flutter — extended" (`scripts/ci/flutter_extended_tests.sh`, with a five-file
`EXCLUDE` list).

* Every file either split job runs is also run by the full suite. The full
  suite is a strict superset: it runs all 301 files, including the five the
  extended job excludes (which self-skip).
* The full suite therefore does not depend on either job's path list or
  `EXCLUDE` list to be complete. If someone edits either script, the full
  suite's definition does not change.
* The backend and non-Flutter jobs in `extended-tests.yml` are not replaced;
  they remain additional coverage and are not part of Q95 item 1.

## How it is enforced

### 1. Required check on `main` (owner action — branch protection)

A workflow cannot require itself; branch protection or a ruleset does. The
check GitHub reports is the **job** name, `🧪 Full Flutter suite`, not the
workflow name (`🧪 Full Flutter suite (Q95 gate)`), so a ruleset entry using
the workflow name never matches.

The owner applies this PATCH (it replaces the whole `contexts` array — keep
every existing context or you will drop it):

```bash
gh api --method PATCH \
  repos/pistisAI/pistisai-app/branches/main/protection/required_status_checks \
  --input - <<'EOF'
{
  "strict": false,
  "contexts": [
    "🔍 Flutter Analyze",
    "🧪 Flutter — smoke",
    "🔒 Backend — extended auth & access",
    "🔎 actionlint",
    "🧪 CI — Test & Build Every Branch",
    "🧪 Flutter — extended",
    "🧪 Full Flutter suite",
    "Acceptance (J2 documents cited, Linux)",
    "Acceptance (J4 receipts to GST/QST CSV, Linux)",
    "Acceptance (J5 scanned invoice to receipt, one approval, Linux)",
    "Acceptance (J1 install to model ready, Linux)",
    "Acceptance (J3 mailboxes triage drafts, Linux)",
    "Acceptance (J6 desktop backup wipe restore, Linux)"
  ]
}
EOF
```

Until that PATCH is applied, the full suite is green-on-every-PR but not
required-to-merge. The release gate below is enforced regardless.

Verification:

```bash
gh api repos/pistisAI/pistisai-app/branches/main/protection/required_status_checks \
  --jq '.contexts' | grep -F "🧪 Full Flutter suite"
```

### 2. No skip can leave the required context unsatisfied

There is no `paths:` filter on `pull_request` and no `if:` on the job, so the
check is reported for every pull request, including a docs-only one. This is
the always-reporting pattern from
[`always-reporting-acceptance-gate.md`](./always-reporting-acceptance-gate.md),
applied without a skip: the job does not wait for a relevance decision
because it has none.

### 3. The release flow refuses a red or missing full suite

`scripts/release/verify_tier_b.sh` now includes `full-suite.yml` as the first
Tier B workflow. For the release commit it requires at least one
push/schedule run (a manual dispatch does not count) that is `completed` with
conclusion `success`. It exits 2 — and `create_github_release.sh` refuses to
tag/publish — when the full suite is missing, still running, red, failed or
cancelled. A finished non-success run now fails immediately instead of being
polled until the cap.

Only `--skip-tier-b` bypasses the whole Tier B gate, and that is the
operator's explicit acknowledgement of cutting a release without the full
signal; it is never the default.

## Cost and follow-up

The job runs on every pull request and takes roughly the same wall clock as
the two split Flutter jobs it subsumes: it is one `flutter test` over all 301
files instead of two runs over disjoint subsets. Because it is a strict
superset of the Flutter jobs in "🧪 Flutter — smoke" and "🧪 Flutter —
extended", those two remain today only as the pre-existing required checks;
dropping them from the required list is a separate branch-protection decision
for the owner, not something this change makes silently. Backend jobs in
`extended-tests.yml` are untouched and still run.

## Local checks

```bash
bash scripts/ci/flutter_full_suite.sh --list   # the 301-file definition
bash scripts/ci/flutter_full_suite.sh          # run the whole suite
bash scripts/tests/test_verify_tier_b_gate.sh  # release-gate wiring, no network
```

## References

* Issue #1639 — this gate.
* Issue #1342 — made the extended Flutter suite a required check (the job the
  full suite supersedes as the Q95 definition).
* `docs/ci/EXTENDED_TESTS_REQUIRED.md` — the older required-check record.