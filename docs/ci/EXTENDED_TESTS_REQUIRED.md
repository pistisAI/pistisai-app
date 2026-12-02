# Extended Tests Required Check

This document records the change made to make the Extended Tests workflow a required check.

## Change

Added `🧪 Extended tests` as a required status check on the `main` branch.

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
    "🧪 Extended tests"
  ]
}
EOF
```

## Verification

```bash
gh api repos/pistisAI/pistisai-app/branches/main/protection/required_status_checks
```

Response shows `🧪 Extended tests` in the contexts list.

## Workflow

The Extended Tests workflow is defined in `.github/workflows/extended-tests.yml` and runs on every pull request to main with no path filter.

## References

- Issue #1342: ci: make the extended Flutter suite a required check
- Workflow: `.github/workflows/extended-tests.yml`
