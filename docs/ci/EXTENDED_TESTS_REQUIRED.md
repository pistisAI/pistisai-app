# Extended Tests Required Check

This document records the change that makes the Extended Tests suite a required check on `main`.

## Change

The required status check is `🧪 Flutter — extended`, the **job** name in
`.github/workflows/extended-tests.yml`. GitHub reports a check under the job
name, not under the workflow name (`🧪 Extended tests`), so a ruleset or branch
protection entry that uses the workflow name never matches a reported check and
leaves every pull request blocked. `test.yml` says the same thing at its
`ci_gate` job:

> GitHub reports this job name, not the workflow name. A ruleset that requires
> checks must use this exact name.

## API Call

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
    "🧪 Full Flutter suite"
  ]
}
EOF
```

The `🧪 Full Flutter suite` entry is the Q95 full-suite gate from #1639
(`full-suite.yml`, one job running every `test/**/*_test.dart`). It is the
authoritative statement of what "the full suite" means; see
[FULL_SUITE_GATE.md](./FULL_SUITE_GATE.md). This page remains the record of
why `🧪 Flutter — extended` is required, and that job still runs as
additional coverage.

## Verification

```bash
gh api repos/pistisAI/pistisai-app/branches/main/protection/required_status_checks --jq '.contexts'
```

The response lists `🧪 Flutter — extended`. Pull requests now report that check
and reach `mergeStateStatus=CLEAN` when it passes.

## Workflow

The suite is defined in `.github/workflows/extended-tests.yml` (`name: "🧪 Extended tests"`)
and runs on every pull request to `main` with no path filter. The suite's jobs are
`🧪 Flutter — extended`, `🔒 Backend — extended auth & access`,
`🧪 Proxy, auth, SDK, policy, plugin & skill tests` and `📋 Known-failure register`.

## References

- Issue #1342: ci: make the extended Flutter suite a required check
- Workflow: `.github/workflows/extended-tests.yml`
