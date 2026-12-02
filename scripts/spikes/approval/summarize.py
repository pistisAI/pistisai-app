#!/usr/bin/env python3
"""Print a Markdown summary of <out>/evidence.json (used for the CI job summary)."""
import json
import sys

with open(sys.argv[1], encoding="utf-8") as f:
    e = json.load(f)
ok = sum(1 for c in e["checks"] if c["ok"])
print(f"{ok}/{len(e['checks'])} checks passed\n")
for c in e["checks"]:
    print(("- PASS " if c["ok"] else "- FAIL ") + c["name"])
print("\nMeasurements: `" + json.dumps(e["measurements"]) + "`")
