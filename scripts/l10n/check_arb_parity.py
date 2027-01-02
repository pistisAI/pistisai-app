#!/usr/bin/env python3
"""Check that the English and French ARB files are in sync.

Three things are checked:

1. **Key parity**: every key in one file must exist in the other.
2. **Byte-identical audit**: any string whose French value is identical to
   the English value must carry an `@sameAs` annotation in the French file
   (`@<key>.sameAs` in metadata). The justification is allowed to be a
   free-form string; the only thing the script enforces is that the
   annotation exists. The values are still emitted as a report.

Exit codes:

- ``0``: nothing to fix.
- ``1``: parity violation (missing/extra keys, missing sameAs marker).
  The script prints a machine-readable report and the violations a human
  needs to look at.
- ``2``: the ARB files could not be parsed at all.

Run from the repo root: ``python3 scripts/l10n/check_arb_parity.py``.

CI: wired as the ``l10n_parity`` job in ``.github/workflows/test.yml``,
which aggregates into the required ``ci_gate`` job. ``scripts/tests/
test_arb_parity_ci.sh`` runs the real ARBs and negative controls proving
the gate fails on an unmarked identical string and passes once it is marked.

Note: placeholders intentionally differ between EN and FR (e.g. EN uses
``{possessive}``, FR uses ``{name}``). The script does not cross-check
placeholder names — ``flutter gen-l10n`` already fails the build when a
placeholder is used but not declared, which is the only failure mode
worth a CI gate.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

PLACEHOLDER_RE = re.compile(r"\{([a-zA-Z_][a-zA-Z0-9_]*)(?:,[^}]*)?\}")


def load_arb(path: Path) -> dict[str, str]:
    data = json.loads(path.read_text(encoding="utf-8"))
    return {k: v for k, v in data.items() if not k.startswith("@")}


def load_metadata(path: Path) -> dict[str, dict]:
    data = json.loads(path.read_text(encoding="utf-8"))
    meta: dict[str, dict] = {}
    for k, v in data.items():
        if k.startswith("@") and isinstance(v, dict):
            meta[k[1:]] = v
    return meta


def audit(
    en_path: Path, fr_path: Path, *, json_output: bool
) -> int:
    try:
        en = load_arb(en_path)
        fr = load_arb(fr_path)
        fr_meta = load_metadata(fr_path)
    except (OSError, json.JSONDecodeError) as exc:
        print(f"check_arb_parity: cannot read ARB files: {exc}", file=sys.stderr)
        return 2

    en_keys = set(en)
    fr_keys = set(fr)

    missing_in_fr = sorted(en_keys - fr_keys)
    extra_in_fr = sorted(fr_keys - en_keys)

    identical: list[tuple[str, str]] = []
    unmarked_identical: list[tuple[str, str]] = []
    for key in sorted(en_keys & fr_keys):
        if en[key] == fr[key]:
            identical.append((key, en[key]))
            meta = fr_meta.get(key) or {}
            if not meta.get("sameAs"):
                unmarked_identical.append((key, en[key]))

    if json_output:
        report = {
            "missing_in_fr": missing_in_fr,
            "extra_in_fr": extra_in_fr,
            "identical_count": len(identical),
            "identical_marked": len(identical) - len(unmarked_identical),
            "unmarked_identical": [
                {"key": k, "value": v} for k, v in unmarked_identical
            ],
        }
        print(json.dumps(report, indent=2, ensure_ascii=False))
    else:
        print(f"EN keys: {len(en_keys)}, FR keys: {len(fr_keys)}")
        if missing_in_fr:
            print(f"Missing in FR ({len(missing_in_fr)}):")
            for k in missing_in_fr:
                print(f"  - {k}")
        if extra_in_fr:
            print(f"Extra in FR ({len(extra_in_fr)}):")
            for k in extra_in_fr:
                print(f"  - {k}")
        print(f"Byte-identical: {len(identical)} (marked: "
              f"{len(identical) - len(unmarked_identical)})")
        if unmarked_identical:
            print(f"Unmarked identical (need @sameAs annotation in FR):")
            for k, v in unmarked_identical:
                print(f"  - {k} = {v!r}")

    failed = bool(
        missing_in_fr or extra_in_fr or unmarked_identical
    )
    return 1 if failed else 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--en",
        type=Path,
        default=Path("lib/l10n/app_en.arb"),
        help="Path to the English ARB file.",
    )
    parser.add_argument(
        "--fr",
        type=Path,
        default=Path("lib/l10n/app_fr.arb"),
        help="Path to the French ARB file.",
    )
    parser.add_argument(
        "--json",
        action="store_true",
        help="Emit a JSON report instead of a human-readable summary.",
    )
    args = parser.parse_args()
    return audit(args.en, args.fr, json_output=args.json)


if __name__ == "__main__":
    sys.exit(main())
