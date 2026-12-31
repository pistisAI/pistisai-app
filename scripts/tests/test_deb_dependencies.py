#!/usr/bin/env python3
"""Assert that the Debian package installs its required GStreamer runtime."""

from pathlib import Path
import re
import unittest


class DebianDependenciesTest(unittest.TestCase):
    def test_gstreamer_runtime_is_declared(self):
        script = Path(__file__).resolve().parents[1] / "packaging" / "build_deb.sh"
        control = script.read_text()
        match = re.search(r"^Depends: (.+)$", control, re.MULTILINE)
        self.assertIsNotNone(match)
        dependencies = {part.strip() for part in match.group(1).split(",")}
        self.assertIn("libgstreamer-plugins-base1.0-0", dependencies)
        self.assertIn("libegl1", dependencies)
        self.assertIn("libgles2", dependencies)


if __name__ == "__main__":
    unittest.main()
