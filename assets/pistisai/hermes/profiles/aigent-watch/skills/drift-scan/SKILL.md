---
name: drift-scan
description: "Report git drift in one project. Silent when the project is clear."
---

# drift-scan

Use when the aigent-watch routine runs, or when checking whether a project working tree has drifted.

## Scope

The scanner reads `AIGENT_PROJECT_ROOT` only. It does not scan a vault, `docs/personal`, or the user home. If that variable is unset, the script prints nothing.

## How it runs

The profile owns the cron job. Hermes runs the script with no model and delivers stdout to Bot Chat:

```bash
hermes --profile aigent-watch cron create \
  --name drift-scan \
  --deliver bot-chat \
  --no-agent \
  --script drift_scanner.py \
  "every 6h"
```

The script file is `scripts/drift_scanner.py` in this profile. Hermes resolves `--script` inside that profile's `scripts/` directory.

## Output

Stdout is the routine report. Empty stdout means the project is clear, and Bot Chat receives nothing.

A report lists relative paths of tracked changes and ahead/behind counts. It does not include file contents.
