# Always-reporting acceptance gates (J1, J3, J6)

The three Tier A acceptance workflows whose heavy job does not apply to every
pull request — `acceptance-j1-cold-start.yml`, `triage-real-imap.yml` and
`desktop-e2e.yml` — now each carry a companion `acceptance-gate` job whose
display name is what branch protection can require. The companion always
reports; on a PR where the change is not relevant, it reports success with a
one-line "not affected" reason. On a PR where the change is relevant, it
waits for the heavy job and reflects its result. The check name is stable
across both cases ([#1483](https://github.com/pistisAI/pistisai-app/issues/1483)).

## Why

A required status check that does not report on a pull request blocks every
merge into `main`. The J1, J3 and J6 acceptance workflows are heavy (cold
runner, GreenMail, xvfb) and must not run on every PR. The companion gate
turns the heavy job's result — or its deliberate absence — into a check that
is reported on every PR under a stable name.

## The pattern

Each workflow carries three jobs after this change:

1. **`changed`** (always runs) — computes `relevant: true|false` from the PR
   diff against the base SHA. On `schedule`, `workflow_dispatch` and
   `push: tags: v*` events, the PR diff does not exist, so it sets
   `relevant=true` and the heavy job runs in full.
2. **Heavy job** (runs only when `relevant=true`, with workflow-specific
   additional gates) — the real acceptance test. Same name and same steps as
   before; only the trigger and gate expression change.
3. **`acceptance-gate`** (always runs, `if: always()`) — the required branch-
   protection check. It waits for both upstreams, then:

   - Succeeds when the heavy job succeeded.
   - Succeeds with a one-line "not affected" reason when the heavy job was
     skipped because the change is not relevant.
   - Fails when the relevance check itself did not pass.
   - Fails when the heavy job ran and did not pass.

The companion's display name follows the existing Acceptance (J<n>, Linux)
pattern used by J2 / J4 / J5:

| Workflow                   | Heavy job's gate                              | Companion check name                                       |
|----------------------------|------------------------------------------------|------------------------------------------------------------|
| `acceptance-j1-cold-start` | `relevant == 'true'`                            | `Acceptance (J1 install to model ready, Linux)`            |
| `triage-real-imap`         | `relevant == 'true'`                            | `Acceptance (J3 mailboxes triage drafts, Linux)`           |
| `desktop-e2e`              | `relevant == 'true' && event != 'pull_request'` | `Acceptance (J6 desktop backup wipe restore, Linux)`       |

The companion is intentionally cheap (`timeout-minutes: 1`, no checkout, no
network) so an irrelevant PR finishes the whole workflow in roughly the same
time it took before — the changed job still runs, the heavy is still skipped,
and the companion runs in a few seconds.

## J1 specifics

`acceptance-j1-cold-start.yml` used to be `pull_request:`-triggered with a
`paths:` filter, so the workflow itself never started on most PRs. The
`pull_request:` trigger is kept (without `paths:`) and the path set moved
into the new `changed` job. The patterns are the same five entries that the
old `paths:` filter used:

- `assets/pistisai/hermes/supported-hermes.json`
- `scripts/hermes/**`
- `scripts/acceptance/j1_cold_start.sh`
- `scripts/spikes/install/fixtures/ocr-sample.png`
- `.github/workflows/acceptance-j1-cold-start.yml`

A PR whose diff touches none of those still fast-skips the cold runner in
under 60 seconds (the changed job's runner time).

## J6 specifics

`desktop-e2e.yml` is a Tier B workflow: its heavy `desktop-e2e` job is
explicitly kept off every-PR CI ([#1453](https://github.com/pistisAI/pistisai-app/issues/1453))
and runs only on the nightly canary, `workflow_dispatch` and the release
tag (`push: tags: v*`). A `pull_request:` trigger is added back only so the
companion runs on every PR; the heavy additionally requires
`github.event_name != 'pull_request'`, so the Tier B guarantee is preserved.
On a PR the heavy is skipped (= green for branch protection) and the gate
reports success with the line `J6 not affected: Tier B runs on nightly/tag,
not on PR.`

## Why not delete the `changed` job from J3 and reuse J6's

`changed` stays because the companion reads its `relevant` output to write
the right "not affected" line. Removing it would couple the companion's
message to whichever pattern matched, which is harder to keep honest than a
short bash test that already knows the answer.

## Verification

After this change is on `main`, every PR reports the three check names above
as `success` (irrelevant PRs) or the result of the real heavy job (relevant
PRs). The owner adds the three new contexts to the branch-protection
required-status-checks list with:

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

(Adding the three J1 / J3 / J6 contexts to branch protection is the owner's
call — the workflow change makes them reliably reportable.)

## References

- [#1483](https://github.com/pistisAI/pistisai-app/issues/1483) — this issue
- [#1453](https://github.com/pistisAI/pistisai-app/issues/1453) — Tier B release-gate decision
- [#1447](https://github.com/pistisAI/pistisai-app/issues/1447) — J3 / J6 relevance gate (precursor)
- [`relevance-gate.md`](./relevance-gate.md) — the fast-skip proof that lives under `docs/`
