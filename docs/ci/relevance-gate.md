# CI relevance gate (J1, J3, J6)

The `acceptance-j1-cold-start.yml` (J1), `triage-real-imap.yml` (J3) and
`desktop-e2e.yml` (J6) workflows used to be `pull_request`-triggered with a
`paths:` filter, so they would never run on most PRs and therefore could
never satisfy branch protection.

All three now trigger on every `pull_request`, but each inserts a small first
`Detect relevant changes` job that diffs the PR against its base SHA and
greps for the original path globs. The heavy job depends on it and runs
only when `needs.changed.outputs.relevant == 'true'`. Irrelevant PRs finish
green on a small `ubuntu-24.04` runner that just diffs names — well under
60s. Relevant PRs execute the same cold-start / GreenMail / `xvfb` test as
before.

The `changed` job itself always runs and always succeeds; the heavy
job is the one that gets `skipped` (= success for branch protection) on
irrelevant diffs.

This document exists to prove the docs-only fast-skip path: changing a
file under `docs/` (none of the J1 / J3 / J6 patterns) must yield a green
workflow run in seconds, not minutes. See
[`always-reporting-acceptance-gate.md`](./always-reporting-acceptance-gate.md)
for the companion `acceptance-gate` job that makes each workflow a
reportable required check.
