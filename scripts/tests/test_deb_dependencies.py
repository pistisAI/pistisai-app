#!/usr/bin/env python3
"""Assert the Debian package declares every runtime library and installs a working launcher.

The Linux bundle is a Flutter GTK app that needs OpenGL/EGL (and GLES) for
rendering. Those must be declared, or a clean Debian install can run the binary
and fail at startup with "could not load libEGL" / missing GLES symbols. The
list also pins the existing runtime dependencies so a future edit cannot quietly
drop one.

The layout test builds a throwaway .deb from a fake bundle and checks the real
paths, including the case-sensitive executable name.
"""

from pathlib import Path
import os
import re
import shutil
import subprocess
import tempfile
import unittest


REQUIRED_DEPENDENCIES = {
    "libgtk-3-0",
    "libglib2.0-0",
    "libayatana-appindicator3-1",
    "liblzma5",
    "libsecret-1-0",
    "libcurl4",
    "libgstreamer-plugins-base1.0-0",
    "libegl1",
    "libgles2",
    "wmctrl",
}


class DebianDependenciesTest(unittest.TestCase):
    def test_all_runtime_dependencies_are_declared(self):
        script = Path(__file__).resolve().parents[1] / "packaging" / "build_deb.sh"
        control = script.read_text()
        match = re.search(r"^Depends: (.+)$", control, re.MULTILINE)
        self.assertIsNotNone(match, "build_deb.sh has no Depends: line")
        dependencies = {part.strip() for part in match.group(1).split(",")}
        missing = REQUIRED_DEPENDENCIES - dependencies
        self.assertEqual(
            missing,
            set(),
            f"build_deb.sh is missing runtime dependencies: {sorted(missing)}",
        )


class DebianPackageLayoutTest(unittest.TestCase):
    def test_wrapper_points_at_the_installed_executable(self):
        if shutil.which("dpkg-deb") is None:
            self.skipTest("dpkg-deb is not installed")

        script = Path(__file__).resolve().parents[1] / "packaging" / "build_deb.sh"
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            build_dir = tmp_path / "bundle"
            dist_dir = tmp_path / "dist"
            build_dir.mkdir()
            dist_dir.mkdir()

            binary = build_dir / "pistisai"
            binary.write_text("#!/bin/sh\nexit 0\n")
            binary.chmod(0o755)

            env = os.environ.copy()
            env["BUILD_DIR"] = str(build_dir)
            env["DIST_DIR"] = str(dist_dir)
            subprocess.run(
                ["bash", str(script)],
                check=True,
                env=env,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
            )

            deb = next(dist_dir.glob("*.deb"))
            listing = subprocess.check_output(
                ["dpkg-deb", "-c", str(deb)], text=True
            )
            self.assertIn("./usr/lib/Pistisai/pistisai", listing)
            self.assertIn("./usr/bin/Pistisai", listing)

            root = tmp_path / "root"
            subprocess.run(["dpkg-deb", "-x", str(deb), str(root)], check=True)
            launcher = (root / "usr/bin/Pistisai").read_text()
            self.assertIn('exec "/usr/lib/Pistisai/pistisai" "$@"', launcher.splitlines())
            self.assertTrue(os.access(root / "usr/bin/Pistisai", os.X_OK))
            depends = subprocess.check_output(["dpkg-deb", "-f", str(deb), "Depends"], text=True)
            self.assertFalse(REQUIRED_DEPENDENCIES - {dep.strip() for dep in depends.split(",")})

            installed_binary = root / "usr/lib/Pistisai/pistisai"
            self.assertTrue(installed_binary.is_file())
            self.assertTrue(os.access(installed_binary, os.X_OK))


if __name__ == "__main__":
    unittest.main()