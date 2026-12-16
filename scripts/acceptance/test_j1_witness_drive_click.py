#!/usr/bin/env python3
"""Unit test for the click() helper in scripts/acceptance/j1_witness_drive.py.

Regression: the 2026-12-16 J1 wizard witness ran step 1 (welcome -> click
Next at (951, 769)), then step 2 (what-is-this-computer -> click Next at
the same (951, 769)). On step 2 the pointer was already at that
coordinate, so `xdotool mousemove --sync 951 769` blocked waiting for a
"pointer position changed" reply from Xvfb that never came; the call
hit its 10 s timeout, the driver raised, and the whole wizard was never
walked.

This test monkey-patches subprocess.run so no real xdotool/Xvfb is
needed and asserts:

  1. click() does NOT use `xdotool mousemove --sync ... click 1` (the
     hang source);
  2. click() is idempotent at the same coordinate: it returns None on
     success in a fraction of a second (no hang);
  3. click() catches subprocess.TimeoutExpired and returns a failure
     string instead of propagating the exception;
  4. click() catches subprocess.CalledProcessError and returns a
     failure string instead of propagating the exception;
  5. the main step loop, given a click failure, records FAIL for the
     step but does NOT abort — subsequent steps still execute.

Stdlib only (unittest); no xdotool / Xvfb / Pillow / pytest required.
Run: python3 scripts/acceptance/test_j1_witness_drive_click.py
"""
from __future__ import annotations

import os
import subprocess
import sys
import time
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import j1_witness_drive as drive  # type: ignore  # noqa: E402


class FakeRun:
    """Replacement for subprocess.run that records calls and either
    returns a canned CompletedProcess or raises a canned exception. Used
    so we can simulate the "xdotool hangs on mousemove --sync at the
    same coordinate" regression without an X server.

    Each entry in `responses` is either a CompletedProcess (returned) or
    an Exception instance (raised). The real subprocess.run raises on
    timeout (TimeoutExpired) and on non-zero exit when check=True
    (CalledProcessError); we mirror that so the driver code under test
    sees the real failure mode.
    """

    def __init__(self, *responses):
        self.responses = list(responses)
        self.calls: list[list[str]] = []
        self._i = 0

    def __call__(self, cmd, **kwargs):
        self.calls.append(list(cmd))
        if self._i >= len(self.responses):
            return subprocess.CompletedProcess(cmd, 0, b"", b"")
        resp = self.responses[self._i]
        self._i += 1
        if isinstance(resp, BaseException):
            raise resp
        return resp


def _ok(cmd):
    return subprocess.CompletedProcess(cmd, 0, b"", b"")


def _timeout(cmd, seconds=10.0):
    return subprocess.TimeoutExpired(cmd, seconds)


def _fail(cmd, code=1):
    return subprocess.CompletedProcess(cmd, code, b"", b"boom")


class ClickRegressionTest(unittest.TestCase):
    def setUp(self):
        # drive.click() reads DISPLAY from the environment.
        os.environ["DISPLAY"] = ":99"
        self._orig_run = subprocess.run

    def tearDown(self):
        subprocess.run = self._orig_run

    def test_click_does_not_pass_sync_to_mousemove(self):
        """The hang source was `--sync` on mousemove at the same coord."""
        fake = FakeRun(_ok(["xdotool", "mousemove", "951", "769"]),
                       _ok(["xdotool", "click", "1"]))
        subprocess.run = fake
        err = drive.click(951, 769, settle_ms=0)
        self.assertIsNone(err, f"click() returned {err!r}")
        self.assertGreaterEqual(len(fake.calls), 2)
        move_call = fake.calls[0]
        self.assertNotIn("--sync", move_call,
                         f"mousemove used --sync (the hang source): {move_call}")
        # The old one-shot command was `mousemove --sync X Y click 1`;
        # verify we split click into its own invocation.
        self.assertNotIn("click", move_call,
                         f"mousemove still combines click: {move_call}")
        self.assertEqual(fake.calls[-1], ["xdotool", "click", "1"])

    def test_click_is_fast_at_same_coordinate(self):
        """The pointer-already-at-(x,y) case must NOT hang."""
        fake = FakeRun(_ok(["xdotool", "mousemove", "951", "769"]),
                       _ok(["xdotool", "click", "1"]))
        subprocess.run = fake
        t0 = time.monotonic()
        err = drive.click(951, 769, settle_ms=0)
        dt = time.monotonic() - t0
        self.assertIsNone(err)
        # The regression manifested as a 10 s hang; we expect well under
        # that. 1 s is generous for a couple of fake subprocess.run
        # calls plus a 250 ms settle.
        self.assertLess(dt, 1.0, f"click() took {dt:.3f}s — likely hung")

    def test_click_timeout_returns_failure_no_raise(self):
        fake = FakeRun(subprocess.TimeoutExpired(["xdotool", "mousemove", "951", "769"], 10.0))
        subprocess.run = fake
        # Must not raise.
        err = drive.click(951, 769, settle_ms=0)
        self.assertIsNotNone(err, "click() returned None on a timeout")
        self.assertIn("timeout", err.lower())

    def test_click_calledprocesserror_returns_failure_no_raise(self):
        # Mirror what real subprocess.run does on non-zero exit when
        # check=True: raise CalledProcessError. Pass the exception
        # directly so FakeRun raises it (FakeRun ignores `check=True`).
        fake = FakeRun(subprocess.CalledProcessError(1, ["xdotool", "click", "1"]))
        subprocess.run = fake
        err = drive.click(1, 1, settle_ms=0)
        self.assertIsNotNone(err, "click() returned None on non-zero exit")
        self.assertIn("exit", err.lower())

    def test_click_subsequent_step_runs_after_first_click_fails(self):
        """A click failure must not abort the driver; later steps must
        still execute and write their rows.
        """
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            screens = tmp_path / "screens"
            logs = tmp_path / "logs"
            screens.mkdir()
            logs.mkdir()
            rows = tmp_path / "rows.tsv"

            # Make `screenshot` a no-op (Pillow-free path) and
            # `screenshot_is_blank` always False so we only test the
            # click-failure path.
            drive.screenshot = lambda _p: None  # type: ignore
            drive.screenshot_is_blank = lambda _p: False  # type: ignore

            # activate_window() also calls subprocess.run; neuter it so
            # it doesn't consume our FakeRun responses.
            drive.activate_window = lambda: None  # type: ignore

            # The driver bails with rc=2 if xdotool or ImageMagick
            # `import` are not on PATH; this host has neither, so fake
            # them as present.
            drive.shutil.which = lambda _name: "/usr/bin/xdotool"  # type: ignore

            # First call to click() raises TimeoutExpired; every later
            # call succeeds. There are 8 STEPS with at least one click
            # each (9 STEPS but the chat-hub step has no clicks), so we
            # need ~16 successful invocations to walk through.
            fake = FakeRun(
                # step 1 (welcome): mousemove -> TimeoutExpired, click never sent
                subprocess.TimeoutExpired(["xdotool", "mousemove", "951", "769"], 10.0),
                # step 2..8 each have 1 or 2 clicks (mousemove + click)
                _ok(["xdotool", "mousemove", "951", "769"]),
                _ok(["xdotool", "click", "1"]),
                _ok(["xdotool", "mousemove", "640", "280"]),
                _ok(["xdotool", "click", "1"]),
                _ok(["xdotool", "mousemove", "951", "769"]),
                _ok(["xdotool", "click", "1"]),
                _ok(["xdotool", "mousemove", "136", "254"]),
                _ok(["xdotool", "click", "1"]),
                _ok(["xdotool", "mousemove", "640", "375"]),
                _ok(["xdotool", "click", "1"]),
                _ok(["xdotool", "mousemove", "951", "769"]),
                _ok(["xdotool", "click", "1"]),
                _ok(["xdotool", "mousemove", "951", "769"]),
                _ok(["xdotool", "click", "1"]),
                _ok(["xdotool", "mousemove", "951", "769"]),
                _ok(["xdotool", "click", "1"]),
                # step 9 (chat-hub) has no clicks
            )
            subprocess.run = fake

            # Make poll_until_different return True after one iteration
            # so each succeeding step records as "ok" — we are only
            # interested in the click-failure isolation.
            drive.poll_until_different = lambda *_a, **_k: True  # type: ignore

            rc = drive.main([
                "--app-pid", "1",
                "--display", ":99",
                "--screens", str(screens),
                "--logs", str(logs),
                "--cap-ms", "600000",
            ])

            # The driver returns non-zero because step 1 was a click
            # failure (FAIL), but the rows.tsv was written and contains
            # an entry for every step, including the post-failure ones.
            self.assertEqual(rc, 1,
                             "driver should return non-zero when a step "
                             "recorded FAIL")
            self.assertTrue(rows.exists(),
                            "rows.tsv must be written even when a click "
                            "fails on step 1")
            lines = rows.read_text(encoding="utf-8").splitlines()
            step_lines = [ln for ln in lines if ln.startswith("step")]
            self.assertEqual(len(step_lines), len(drive.STEPS),
                             f"every step must run; got {len(step_lines)} "
                             f"of {len(drive.STEPS)} step rows")
            # Step 1 is the one that failed.
            self.assertIn("click-error", step_lines[0],
                          f"step 1 row must record the click-error: "
                          f"{step_lines[0]}")
            self.assertIn("FAIL", step_lines[0].split("\t")[2])
            # A later step (step 6) must be ok — the driver walked past
            # the failure.
            self.assertIn("ok", step_lines[5].split("\t")[2],
                          f"step 6 row must be ok (the driver walked past "
                          f"the step-1 click failure): {step_lines[5]}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
