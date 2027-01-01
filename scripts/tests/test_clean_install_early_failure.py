#!/usr/bin/env python3
"""An unavailable release must fail with evidence, not crash during cleanup."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


class CleanInstallEarlyFailureTest(unittest.TestCase):
    def test_missing_assets_write_evidence(self):
        runner = Path(__file__).resolve().parents[1] / "release" / "clean_install_test.py"
        with tempfile.TemporaryDirectory() as directory:
            evidence = Path(directory) / "evidence.json"
            missing = Path(directory) / "missing-assets"
            proc = subprocess.run(
                [sys.executable, str(runner), "--os", "windows", "--artifact-dir", str(missing),
                 "--evidence", str(evidence)],
                capture_output=True, text=True, timeout=20, check=False,
            )
            self.assertEqual(proc.returncode, 1, proc.stderr)
            self.assertNotIn("UnboundLocalError", proc.stderr)
            self.assertTrue(evidence.exists(), proc.stderr)
            result = json.loads(evidence.read_text())
            self.assertFalse(result["ok"])
            self.assertIn("missing-assets", result["error"])


if __name__ == "__main__":
    unittest.main()
