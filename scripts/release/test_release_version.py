import json
import os
import tempfile
import unittest

import release_version as rv


def files(version, build, pub_build=None):
    d = tempfile.mkdtemp()
    j, p = os.path.join(d, "version.json"), os.path.join(d, "pubspec.yaml")
    with open(j, "w") as fh:
        json.dump({"version": version, "build_number": str(build)}, fh)
    with open(p, "w") as fh:
        fh.write(f"name: x\nversion: {version}+{pub_build or build}\n")
    return j, p


class ReleaseVersionTest(unittest.TestCase):
    def test_next_is_above_highest_tag_even_when_file_is_lower(self):
        # main sits at +246 while tags reach +641
        builds = rv.tag_builds(
            ["v1.6.0+638", "v1.6.0+641", "v1.6.23+231", "mobile-v1.1.100", "latest"]
        )
        self.assertEqual(
            rv.next_release("1.6.38", 246, "patch", builds.values()),
            ("1.6.39", 642, "v1.6.39+642"),
        )

    def test_next_uses_file_build_when_it_is_highest(self):
        self.assertEqual(rv.next_release("1.2.3", 50, "minor", [10]), ("1.3.0", 51, "v1.3.0+51"))
        self.assertEqual(rv.next_release("1.2.3", 50, "major", []), ("2.0.0", 51, "v2.0.0+51"))

    def test_next_never_decreases(self):
        for file_build in (0, 5, 100):
            for tags in ([], [3], [99], [500]):
                _, nb, _ = rv.next_release("1.0.0", file_build, "patch", tags)
                self.assertGreater(nb, max([file_build, *tags]))

    def test_tag_names(self):
        self.assertEqual(rv.parse_tag("v1.6.38+246"), ("1.6.38", 246))
        for bad in ("1.6.38+246", "v1.6.38", "mobile-v1.6.38+246", "v1.6+2"):
            with self.assertRaises(rv.ReleaseError):
                rv.parse_tag(bad)
        self.assertEqual(rv.tag_builds(["refs/tags/v1.0.0+7"]), {"v1.0.0+7": 7})

    def test_check_pr(self):
        rv.check_pr(("1.0.0", 5), ("1.0.0", 5))
        rv.check_pr(("1.0.0", 5), ("1.0.1", 6))
        with self.assertRaises(rv.ReleaseError):
            rv.check_pr(("1.0.0", 5), ("1.0.0", 4))
        with self.assertRaises(rv.ReleaseError):
            rv.check_pr(("1.0.0", 5), ("1.0.1", 5))

    def test_resolve_files_and_tag(self):
        j, p = files("1.6.39", 642)
        self.assertEqual(rv.resolve(j, p), ("1.6.39", 642))
        self.assertEqual(
            rv.resolve(j, p, "v1.6.39+642", ["v1.6.0+641", "v1.6.39+642"]), ("1.6.39", 642)
        )
        with self.assertRaises(rv.ReleaseError):
            rv.resolve(j, p, "v1.6.39+641")
        with self.assertRaises(rv.ReleaseError):  # a higher release tag already exists
            rv.resolve(j, p, "v1.6.39+642", ["v1.6.0+700"])
        with self.assertRaises(rv.ReleaseError):  # an equal build on another tag
            rv.resolve(j, p, "v1.6.39+642", ["v1.6.0+642"])

    def test_files_must_agree(self):
        j, p = files("1.6.39", 642, pub_build=641)
        with self.assertRaises(rv.ReleaseError):
            rv.resolve(j, p)

    def test_cli_exit_codes(self):
        j, p = files("1.0.0", 5)
        self.assertEqual(rv.main(["check-pr", "--base-json", j, "--head-json", j, "--pubspec", p]), 0)
        j2, p2 = files("1.0.0", 4)
        self.assertEqual(rv.main(["check-pr", "--base-json", j, "--head-json", j2, "--pubspec", p2]), 1)


if __name__ == "__main__":
    unittest.main()
