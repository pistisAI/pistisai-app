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
     step but does NOT abort — subsequent steps still execute;
  6. OCR step-header normalization, Tesseract TSV target lookup, and the
     11-step loop (capture-before-advance, scroll-and-apply on step 8).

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


class FakeWizard:
    """Simulated wizard + screen for the main loop (no X server needed).

    Tracks the visible step and what clicks/scrolls did, and exposes OCR
    words for the current screen. `events` is an ordered log of
    ("shot", step), ("click", x, y, step) and ("scroll", step).
    """

    def __init__(self, fail_first_click=False):
        self.step = 1
        self.total = 8
        self.chat = False
        self.scrolled = False
        self.applied = False
        self.events = []
        self.clicks = []
        self.fail_first_click = fail_first_click
        self._n_clicks = 0

    def words(self):
        B = drive.Box
        if self.chat:
            return [("Chat", B(20, 20, 60, 20)), ("Hub", B(90, 20, 40, 20))]
        w = [("Step%dof%d" % (self.step, self.total), B(20, 20, 100, 20))]
        if self.step == 3:
            w += [("This", B(560, 300, 40, 20)), ("device", B(610, 300, 60, 20)),
                  ("Tailscale", B(560, 440, 80, 20)), ("device", B(650, 440, 60, 20))]
        if self.step == 4:
            w += [("Install", B(140, 250, 60, 20)), ("Hermes", B(205, 250, 60, 20))]
        if self.step == 8:
            if self.scrolled and not self.applied:
                w += [
                    ("Apply", B(560, 600, 50, 20)),
                    ("these", B(615, 600, 45, 20)),
                    ("settings", B(665, 600, 60, 20)),
                ]
            if self.applied:
                w += [("Applied", B(600, 600, 60, 20))]
        w += [("Next", B(930, 755, 50, 28))]
        return w

    def click(self, x, y, **_kw):
        self.events.append(("click", x, y, self.step))
        self.clicks.append((x, y, self.step))
        self._n_clicks += 1
        if self.step == 3 and 540 <= x <= 700 and y < 430:
            self.total = 10
        elif self.step == 3 and y >= 430 and 540 <= x <= 760:
            self.total = 9  # the Tailscale card: the regression we guard
        elif self.step == 8 and 590 <= x <= 660 and 590 <= y <= 620:
            self.applied = True
        elif x >= 900 and y >= 740:
            if self.step == 8 and not self.applied:
                return None  # Next is blocked until Apply
            if self.step == 10:
                self.chat = True
            else:
                self.step += 1
        if self.fail_first_click and self._n_clicks == 1:
            return "timeout on xdotool"
        return None

    def scroll(self, **_kw):
        self.events.append(("scroll", self.step))
        self.scrolled = True
        return None

    def shot(self, path):
        self.events.append(("shot", self.step))
        Path(path).write_bytes(b"x" * 8192)

    def hash(self, _path):
        return "chat" if self.chat else f"s{self.step}-{self.total}-{self.applied}-{self.scrolled}"


class Clock:
    def __init__(self):
        self.t = 0.0

    def now(self):
        return self.t

    def sleep(self, s):
        self.t += s


class OcrNormalizationTest(unittest.TestCase):
    def test_header_variants(self):
        cases = {
            "Step 1 of 8": (1, 8),
            "Step1of8": (1, 8),
            "Step lof 8": (1, 8),
            "Step Iof 8": (1, 8),
            "Step30f 10": (3, 10),
            "Stepaor9": (4, 9),
            "Step 10 of 10": (10, 10),
            "Welcome to Pistisai Step 4 of 10 Install": (4, 10),
        }
        for text, want in cases.items():
            self.assertEqual(drive.parse_step_header(text), want, text)

    def test_no_header(self):
        self.assertIsNone(drive.parse_step_header("Chat Hub  New conversation"))
        self.assertIsNone(drive.parse_step_header(""))


class TsvLookupTest(unittest.TestCase):
    TSV = "\n".join([
        "level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft\ttop\twidth\theight\tconf\ttext",
        "5\t1\t1\t1\t1\t1\t1120\t1500\t100\t40\t90\tNext",
        "5\t1\t1\t1\t2\t1\t1200\t600\t80\t40\t90\tThis",
        "5\t1\t1\t1\t2\t2\t1290\t600\t120\t40\t90\tdevice",
        "5\t1\t1\t1\t3\t1\t0\t0\t10\t10\t90\t ",
        "5\t1\t1\t1\t4\t1\t5\t5\t0\t10\t90\tjunk",
    ])

    def test_parse_and_find(self):
        words = drive.parse_tsv(self.TSV, scale=2)
        self.assertEqual([w for w, _ in words], ["Next", "This", "device"])
        ocr = drive.Ocr(words)
        nxt = ocr.find(r"^Next$")[0]
        self.assertEqual((nxt.x, nxt.y, nxt.w, nxt.h), (560, 750, 50, 20))
        dev = ocr.find(r"This\s+device")[0]
        self.assertTrue(dev.x == 600 and dev.x + dev.w == 705)
        self.assertEqual(ocr.find(r"Nonexistent"), [])


class WizardLoopTest(unittest.TestCase):
    def setUp(self):
        os.environ["DISPLAY"] = ":99"
        self._saved = {k: getattr(drive, k) for k in (
            "screenshot", "screenshot_is_blank", "activate_window", "click",
            "scroll_down", "ocr_words", "frame_hash", "_now", "_sleep", "OCR_ENABLED")}
        self._which = drive.shutil.which

    def tearDown(self):
        for k, v in self._saved.items():
            setattr(drive, k, v)
        drive.shutil.which = self._which

    def _install(self, wiz):
        clock = Clock()
        drive.screenshot = wiz.shot
        drive.screenshot_is_blank = lambda _p: False
        drive.activate_window = lambda: None
        drive.click = wiz.click
        drive.scroll_down = wiz.scroll
        drive.ocr_words = lambda _p: wiz.words()
        drive.frame_hash = wiz.hash
        drive._now = clock.now
        drive._sleep = clock.sleep
        drive.shutil.which = lambda _n: "/usr/bin/fake"

    def _run(self, wiz):
        import tempfile
        self._install(wiz)
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        rc = drive.main(["--app-pid", "1", "--display", ":99",
                         "--screens", str(root / "screens"),
                         "--logs", str(root / "logs"),
                         "--cap-ms", "1500000"])
        rows = (root / "rows.tsv").read_text(encoding="utf-8").splitlines()
        return rc, rows

    def test_eleven_steps_capture_before_advance(self):
        wiz = FakeWizard()
        rc, rows = self._run(wiz)
        step_rows = [r for r in rows if r.startswith("step")]
        self.assertEqual(len(drive.STEPS), 11)
        self.assertEqual(len(step_rows), 11)
        self.assertEqual(rc, 0, "\n".join(rows))
        self.assertTrue(all(r.split("\t")[2] == "ok" for r in step_rows), rows)
        self.assertTrue(wiz.chat)
        # Capture-before-advance: the last screenshot taken on step N
        # precedes the first advancing click on step N.
        for n in range(1, 11):
            shots = [i for i, e in enumerate(wiz.events) if e[0] == "shot" and e[1] == n]
            adv = [i for i, e in enumerate(wiz.events)
                   if e[0] == "click" and e[3] == n and e[1] >= 900 and e[2] >= 740]
            self.assertTrue(shots and adv, f"step {n}")
            self.assertLess(max(s for s in shots if s < adv[0]), adv[0])
        # Step 3 picked "This device" (never the y>=430 Tailscale card)
        # before advancing, and the local-hub total (10) was reached.
        step3 = [c for c in wiz.clicks if c[2] == 3]
        self.assertTrue(all(y < 430 for _x, y, _s in step3[:-1]), step3)
        # Step 8: scrolled, then Apply, then Next.
        s8 = [e for e in wiz.events if (e[0] == "scroll" and e[1] == 8) or
              (e[0] == "click" and e[3] == 8)]
        self.assertEqual(s8[0][0], "scroll")
        self.assertEqual((s8[-2][1], s8[-2][2]), (642, 610))
        self.assertTrue(wiz.applied)

    def test_click_failure_does_not_abort_remaining_steps(self):
        wiz = FakeWizard(fail_first_click=True)
        rc, rows = self._run(wiz)
        step_rows = [r for r in rows if r.startswith("step")]
        self.assertEqual(rc, 1)
        self.assertEqual(len(step_rows), len(drive.STEPS))
        self.assertIn("click-error", step_rows[0])
        self.assertEqual(step_rows[0].split("\t")[2], "FAIL")
        self.assertEqual(step_rows[5].split("\t")[2], "ok", step_rows[5])

    def test_missing_screen_is_fail_not_abort(self):
        wiz = FakeWizard()
        # A wizard stuck on step 1 (Next does nothing): every later step
        # records FAIL but all 11 rows are still written.
        wiz.click = lambda x, y, **k: None
        rc, rows = self._run(wiz)
        step_rows = [r for r in rows if r.startswith("step")]
        self.assertEqual(rc, 1)
        self.assertEqual(len(step_rows), 11)
        self.assertIn("screen-not-reached", step_rows[1])


class AccentButtonAndStepsTest(unittest.TestCase):
    def setUp(self):
        self._saved = {k: getattr(drive, k) for k in (
            "screenshot", "click", "ocr_words", "find_accent_buttons",
            "_now", "_sleep", "OCR_ENABLED")}

    def tearDown(self):
        for k, v in self._saved.items():
            setattr(drive, k, v)

    def test_find_accent_buttons_rgb(self):
        import tempfile
        try:
            from PIL import Image, ImageDraw
        except ImportError:
            self.skipTest("Pillow not installed")
        with tempfile.TemporaryDirectory() as td:
            p = Path(td) / "btn.png"
            im = Image.new("RGB", (1280, 800), (20, 20, 20))
            d = ImageDraw.Draw(im)
            d.rectangle([32, 238, 223, 269], fill=(245, 195, 20))
            d.rectangle([313, 752, 1255, 783], fill=(245, 195, 20))  # footer, outside max_y
            im.save(p)
            boxes = drive.find_accent_buttons(p, min_y=180, max_y=600)
            self.assertEqual(len(boxes), 1)
            self.assertAlmostEqual(boxes[0].cx, 128, delta=2)
            self.assertAlmostEqual(boxes[0].cy, 254, delta=2)

    def test_prepare_install_ignores_prose_installing_and_clicks_accent(self):
        clock = Clock()
        state = {"phase": "idle", "clicks": []}

        def words():
            if state["phase"] == "idle":
                return [
                    ("Step", drive.Box(600, 30, 30, 14)),
                    ("4", drive.Box(635, 30, 10, 14)),
                    ("of", drive.Box(650, 30, 15, 14)),
                    ("10", drive.Box(670, 30, 15, 14)),
                    ("Installing", drive.Box(1036, 132, 65, 15)),
                    ("downloads", drive.Box(1105, 132, 60, 15)),
                    ("not", drive.Box(100, 204, 20, 12)),
                    ("installed", drive.Box(125, 204, 50, 12)),
                ]
            if state["phase"] == "running":
                return [
                    ("Step", drive.Box(600, 30, 30, 14)),
                    ("4", drive.Box(635, 30, 10, 14)),
                    ("of", drive.Box(650, 30, 15, 14)),
                    ("10", drive.Box(670, 30, 15, 14)),
                    ("Cancel", drive.Box(100, 240, 40, 16)),
                ]
            return [
                ("Step", drive.Box(600, 30, 30, 14)),
                ("4", drive.Box(635, 30, 10, 14)),
                ("of", drive.Box(650, 30, 15, 14)),
                ("10", drive.Box(670, 30, 15, 14)),
                ("Hermes", drive.Box(100, 204, 40, 12)),
                ("is", drive.Box(145, 204, 10, 12)),
                ("ready", drive.Box(160, 204, 30, 12)),
            ]

        def fake_click(x, y, **_k):
            state["clicks"].append((x, y))
            state["phase"] = "running"
            return None

        def fake_shot(path):
            Path(path).write_bytes(b"x")
            if state["phase"] == "running" and clock.t >= 5.0:
                state["phase"] = "done"

        drive.screenshot = fake_shot
        drive.click = fake_click
        drive.ocr_words = lambda _p: words()
        drive.find_accent_buttons = lambda _p, **_k: (
            [drive.Box(32, 238, 192, 32)] if state["phase"] == "idle" else []
        )
        drive._now = clock.now
        drive._sleep = clock.sleep
        drive.OCR_ENABLED = True

        ctx = drive.Ctx(nav_cap_s=30, install_cap_s=60)
        _ocr, fail = drive.prepare_install(ctx, drive.STEPS[3], Path("/tmp/s4.png"))
        self.assertIsNone(fail)
        self.assertEqual(state["clicks"], [(128, 254)])
        self.assertEqual(state["phase"], "done")

    def test_prepare_connection_test_clicks_accent_and_reports_failure(self):
        clock = Clock()
        state = {"tested": False, "clicks": []}

        def words():
            if not state["tested"]:
                return [
                    ("Step", drive.Box(600, 30, 30, 14)),
                    ("6", drive.Box(635, 30, 10, 14)),
                    ("of", drive.Box(650, 30, 15, 14)),
                    ("10", drive.Box(670, 30, 15, 14)),
                    ("Connection", drive.Box(530, 410, 80, 14)),
                    ("not", drive.Box(615, 410, 20, 14)),
                    ("tested", drive.Box(640, 410, 40, 14)),
                ]
            return [
                ("Step", drive.Box(600, 30, 30, 14)),
                ("6", drive.Box(635, 30, 10, 14)),
                ("of", drive.Box(650, 30, 15, 14)),
                ("10", drive.Box(670, 30, 15, 14)),
                ("Connection", drive.Box(530, 410, 80, 14)),
                ("Failed", drive.Box(615, 410, 40, 14)),
            ]

        def fake_click(x, y, **_k):
            state["clicks"].append((x, y))
            state["tested"] = True
            return None

        drive.screenshot = lambda p: Path(p).write_bytes(b"x")
        drive.click = fake_click
        drive.ocr_words = lambda _p: words()
        drive.find_accent_buttons = lambda _p, **_k: [drive.Box(532, 444, 216, 35)]
        drive._now = clock.now
        drive._sleep = clock.sleep
        drive.OCR_ENABLED = True

        ctx = drive.Ctx(nav_cap_s=30, install_cap_s=60)
        _ocr, fail = drive.prepare_connection_test(ctx, drive.STEPS[5], Path("/tmp/s6.png"))
        self.assertEqual(state["clicks"], [(640, 461)])
        self.assertEqual(fail, "connection-test-failed")


if __name__ == "__main__":
    unittest.main(verbosity=2)
