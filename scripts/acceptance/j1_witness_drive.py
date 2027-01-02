#!/usr/bin/env python3
"""Drive the Pistisai setup wizard headlessly for the J1 witness (#1332).

Called from scripts/acceptance/j1_witness.sh. The driver walks the current
Hub + Local wizard (10 steps) plus the Chat Hub (11 screenshots):

   1 Welcome            2 What is this computer?   3 Where is Hermes running?
   4 Install Hermes     5 Connect to Hermes        6 Connection test
   7 Pistisai package   8 Access profile (Apply)   9 Hub credentials
  10 Completion        11 Chat Hub

Rules the driver follows (each one is a root cause of the CI failure in
run 52871777199):

  * It never clicks before the screen it expects has rendered. Every step
    first waits (tesseract OCR of the "Step N of M" header) for its own
    screen, so a slow first paint cannot shift the whole sequence.
  * It captures the step's screenshot BEFORE clicking to advance.
  * Step 3 must show "Step 3 of 10" after choosing "This device" (proof
    that the local-hub path is selected) before it is captured.
  * Button positions come from OCR boxes (tesseract TSV); the fixed
    1280x800 coordinates are only a fallback.

A step is PASS when its screen was reached, its long-running work (install,
connection test, package install) finished without an error on screen, the
screenshot is not blank, and the advance click did not fail. A failed step
is recorded honestly as FAIL and the driver still tries to advance so the
remaining screens are captured.

Without tesseract on PATH the driver degrades to fixed waits (unit tests
and developer boxes); the CI workflow installs tesseract and the
orchestrator requires it.
"""
from __future__ import annotations

import argparse
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from dataclasses import dataclass, replace
from pathlib import Path
from typing import Callable, Optional, Tuple


NEXT_X, NEXT_Y = 951, 769
THIS_DEVICE_FALLBACK = (640, 320)
INSTALL_FALLBACK = (127, 253)
TEST_CONNECTION_FALLBACK = (639, 461)
SCROLL_POINT = (640, 420)
# "Tailscale device or VPS" sits at y >= 430; never click there on step 3.
STEP3_MAX_Y = 430

OCR_ENABLED = True


@dataclass
class Step:
    n: int
    label: str
    expect_total: Optional[int] = 10  # None: any total (steps 1-2 show "of 8")
    advance: bool = True


STEPS: list[Step] = [
    Step(1, "welcome", expect_total=None),
    Step(2, "what-is-this-computer", expect_total=None),
    Step(3, "this-device"),
    Step(4, "install-hermes"),
    Step(5, "connect"),
    Step(6, "connection-test"),
    Step(7, "pistisai-package"),
    Step(8, "access-profile"),
    Step(9, "hub-credentials"),
    Step(10, "completion"),
    Step(11, "chat-hub", expect_total=None, advance=False),
]


# ---- clock (patched in unit tests) -------------------------------------------

def _now() -> float:
    return time.monotonic()


def _sleep(seconds: float) -> None:
    time.sleep(seconds)


def log(msg: str) -> None:
    sys.stderr.write(f"[witness] {msg}\n")
    sys.stderr.flush()


# ---- OCR ---------------------------------------------------------------------

@dataclass
class Box:
    x: int
    y: int
    w: int
    h: int

    @property
    def cx(self) -> int:
        return self.x + self.w // 2

    @property
    def cy(self) -> int:
        return self.y + self.h // 2


Word = Tuple[str, Box]

_DIGIT_FIX = {"l": "1", "I": "1", "|": "1", "a": "4", "A": "4", "S": "5", "B": "8"}
_STEP_RX = re.compile(
    r"(?i:St[eo]p)\s*([0-9lI|aASB]{1,2})\s*(?i:of|0f|or|0r)\s*([0-9lI]{1,2})"
)


def parse_step_header(text: str) -> Optional[Tuple[int, int]]:
    """Parse "Step N of M" from noisy OCR text.

    Tolerates dropped spaces ("Step1of8"), l/I read for 1 ("Step lof 8"),
    "0f" for "of" ("Step30f 10") and "or" for "of" ("Stepaor9").
    """
    for m in _STEP_RX.finditer(text):
        try:
            n = int("".join(_DIGIT_FIX.get(c, c) for c in m.group(1)))
            total = int("".join(_DIGIT_FIX.get(c, c) for c in m.group(2)))
        except ValueError:
            continue
        if 1 <= n <= total <= 30:
            return n, total
    return None


def parse_tsv(tsv: str, scale: int = 1) -> list[Word]:
    """Turn `tesseract ... tsv` output into (text, Box) words (unscaled)."""
    words: list[Word] = []
    for line in tsv.splitlines()[1:]:
        cols = line.split("\t")
        if len(cols) < 12:
            continue
        text = cols[11].strip()
        if not text:
            continue
        try:
            left, top, width, height = (int(float(cols[i])) for i in (6, 7, 8, 9))
        except ValueError:
            continue
        if width <= 0 or height <= 0:
            continue
        words.append((text, Box(left // scale, top // scale, width // scale, height // scale)))
    return words


class Ocr:
    """Words of one frame plus lookup helpers."""

    def __init__(self, words: list[Word]) -> None:
        self.words = words

    def text(self) -> str:
        return " ".join(w for w, _ in self.words)

    def step(self) -> Optional[Tuple[int, int]]:
        return parse_step_header(self.text())

    def has(self, pattern: str) -> bool:
        return re.search(pattern, self.text(), re.IGNORECASE) is not None

    def find(self, pattern: str, max_results: int = 3) -> list[Box]:
        """Boxes of words (or short multi-word phrases) matching `pattern`."""
        rx = re.compile(pattern, re.IGNORECASE)
        words = self.words
        boxes: list[Box] = []
        for i, (w0, b0) in enumerate(words):
            if rx.search(w0):
                boxes.append(b0)
                if len(boxes) >= max_results:
                    return boxes
                continue
            phrase = w0
            x1, y1, x2, y2 = b0.x, b0.y, b0.x + b0.w, b0.y + b0.h
            for j in range(i + 1, min(i + 5, len(words))):
                wj, bj = words[j]
                if abs(bj.cy - b0.cy) > max(b0.h, bj.h, 24):
                    break
                phrase = f"{phrase} {wj}"
                x1, y1 = min(x1, bj.x), min(y1, bj.y)
                x2, y2 = max(x2, bj.x + bj.w), max(y2, bj.y + bj.h)
                if rx.search(phrase):
                    boxes.append(Box(x1, y1, x2 - x1, y2 - y1))
                    if len(boxes) >= max_results:
                        return boxes
                    break
        return boxes


def ocr_words(image: Path) -> list[Word]:
    """Run tesseract on a 2x upscaled copy of `image` (12-14px UI text)."""
    with tempfile.TemporaryDirectory() as tmp:
        src, scale = image, 1
        big = Path(tmp) / "frame@2x.png"
        if shutil.which("convert"):
            proc = subprocess.run(
                ["convert", str(image), "-resize", "200%", str(big)],
                capture_output=True, text=True, timeout=60,
            )
            if proc.returncode == 0 and big.exists():
                src, scale = big, 2
        proc = subprocess.run(
            ["tesseract", str(src), "-", "--psm", "11", "tsv"],
            capture_output=True, text=True, timeout=90,
        )
        if proc.returncode != 0:
            log(f"tesseract failed: {proc.stderr.strip()[:200]}")
            return []
        return parse_tsv(proc.stdout, scale)


# ---- screen capture -----------------------------------------------------------

def screenshot(out: Path) -> None:
    subprocess.run(
        ["import", "-window", "root", str(out)],
        check=True, timeout=30,
        env={**os.environ, "DISPLAY": os.environ["DISPLAY"]},
    )


def screenshot_is_blank(path: Path) -> bool:
    """True if the PNG is too small or the pixels look like a solid colour."""
    if not path.exists() or path.stat().st_size < 4096:
        return True
    try:
        from PIL import Image  # type: ignore
    except Exception:
        return False
    try:
        with Image.open(path) as im:
            pixels = im.convert("RGB").resize((128, 80)).tobytes()
            n = len(pixels) // 3
            if n == 0:
                return True
            r_sum = g_sum = b_sum = sq_sum = 0
            for i in range(n):
                r, g, b = pixels[i * 3], pixels[i * 3 + 1], pixels[i * 3 + 2]
                r_sum += r
                g_sum += g
                b_sum += b
                sq_sum += r * r + g * g + b * b
            mr, mg, mb = r_sum / n, g_sum / n, b_sum / n
            var = (sq_sum / n - (mr * mr + mg * mg + mb * mb)) / 3.0
            return var < 50.0
    except Exception as exc:
        log(f"blank-check error on {path}: {exc}")
        return True


def frame_hash(path: Path) -> str:
    """SHA-256 of the downsampled RGB pixels (raw bytes without Pillow)."""
    try:
        from PIL import Image  # type: ignore
        with Image.open(path) as im:
            data = im.convert("RGB").resize((160, 100)).tobytes()
    except Exception:
        try:
            data = path.read_bytes()
        except OSError:
            return ""
    return hashlib.sha256(data).hexdigest()


def find_accent_buttons(path: Path, *, min_y: int = 120, max_y: int = 720,
                        min_width: int = 80, min_height: int = 20) -> list[Box]:
    """Locate Pistisai's bright amber/yellow primary buttons in RGB pixels.

    Tesseract frequently skips white text on the yellow accent fill, so
    prepare_install / prepare_connection_test / prepare_access_profile use
    this detector alongside OCR. Returns [] when Pillow is unavailable or
    the image cannot be read.
    """
    try:
        from PIL import Image  # type: ignore
        with Image.open(path) as im:
            rgb = im.convert("RGB")
            w, h = rgb.size
            px = rgb.load()
    except Exception:
        return []
    y_lo = max(0, min_y)
    y_hi = min(h, max_y)
    rows: dict[int, tuple[int, int]] = {}
    for y in range(y_lo, y_hi):
        x0: Optional[int] = None
        x1 = 0
        count = 0
        for x in range(w):
            r, g, b = px[x, y]
            if r > 180 and g > 140 and b < 80:
                if x0 is None:
                    x0 = x
                x1 = x
                count += 1
        if count >= min_width and x0 is not None:
            rows[y] = (x0, x1)
    groups: list[list[int]] = []
    for y in sorted(rows):
        if not groups or y > groups[-1][-1] + 4:
            groups.append([y])
        else:
            groups[-1].append(y)
    boxes: list[Box] = []
    for g in groups:
        if len(g) >= min_height:
            gx0 = min(rows[y][0] for y in g)
            gx1 = max(rows[y][1] for y in g)
            boxes.append(Box(gx0, g[0], gx1 - gx0 + 1, g[-1] - g[0] + 1))
    return boxes


def activate_window() -> None:
    subprocess.run(
        ["xdotool", "search", "--onlyvisible", "--name", "Pistisai",
         "windowactivate", "--sync"],
        check=False, timeout=10,
        env={**os.environ, "DISPLAY": os.environ["DISPLAY"]},
    )


def click(x: int, y: int, *, settle_ms: int = 1500) -> Optional[str]:
    """Move to (x, y), settle, then click. Returns None on success.

    On a timeout or non-zero exit, returns a short error string and does
    NOT raise: a failed click is a recorded FAIL for the step, not a fatal
    error for the wizard.

    Never `mousemove --sync`: under Xvfb with the pointer already at (x, y)
    (consecutive Next clicks) the server never re-emits the position event
    and the call hangs until its timeout. A plain mousemove plus a separate
    click is idempotent at the same coordinate.
    """
    env = {**os.environ, "DISPLAY": os.environ["DISPLAY"]}
    try:
        subprocess.run(["xdotool", "mousemove", str(x), str(y)],
                       check=True, timeout=10, env=env)
        time.sleep(0.25)
        subprocess.run(["xdotool", "click", "1"],
                       check=True, timeout=10, env=env)
    except subprocess.TimeoutExpired as exc:
        cmd_name = exc.cmd[0] if exc.cmd else "xdotool"
        return f"timeout on {cmd_name}"
    except subprocess.CalledProcessError as exc:
        return f"xdotool exit {exc.returncode}"
    time.sleep(settle_ms / 1000.0)
    return None


def scroll_down(*, repeat: int = 6) -> Optional[str]:
    """Wheel-down over the content area (same error contract as click)."""
    env = {**os.environ, "DISPLAY": os.environ["DISPLAY"]}
    try:
        subprocess.run(["xdotool", "mousemove", str(SCROLL_POINT[0]), str(SCROLL_POINT[1])],
                       check=True, timeout=10, env=env)
        time.sleep(0.25)
        subprocess.run(["xdotool", "click", "--repeat", str(repeat), "--delay", "60", "5"],
                       check=True, timeout=20, env=env)
    except subprocess.TimeoutExpired as exc:
        return f"timeout on {exc.cmd[0] if exc.cmd else 'xdotool'}"
    except subprocess.CalledProcessError as exc:
        return f"xdotool exit {exc.returncode}"
    time.sleep(0.8)
    return None


# ---- observation / waiting -----------------------------------------------------

def observe(out: Path) -> Ocr:
    """Capture the screen into `out` and OCR that same frame."""
    screenshot(out)
    return Ocr(ocr_words(out) if OCR_ENABLED else [])


def poll(out: Path, pred: Callable[[Ocr], bool], *, cap_s: float,
         interval_s: float = 1.0) -> Tuple[Ocr, bool]:
    """Re-observe until `pred(ocr)` holds or the cap expires."""
    deadline = _now() + cap_s
    while True:
        ocr = observe(out)
        if pred(ocr):
            return ocr, True
        if _now() >= deadline:
            return ocr, False
        _sleep(interval_s)


def wait_for_step(out: Path, step: Step, *, cap_s: float,
                  ) -> Tuple[Ocr, Optional[str]]:
    """Wait until the wizard header shows this step. Returns (ocr, failure)."""
    want_total = step.expect_total

    def ok(o: Ocr) -> bool:
        hdr = o.step()
        return hdr is not None and hdr[0] == step.n and (want_total is None or hdr[1] == want_total)

    if not OCR_ENABLED:
        _sleep(5.0)
        return observe(out), None
    ocr, reached = poll(out, ok, cap_s=cap_s)
    if reached:
        return ocr, None
    want = f"Step {step.n} of {want_total if want_total else 'N'}"
    return ocr, f"screen-not-reached expected={want!r} saw={ocr.step()}"


def _button(ocr: Ocr, pattern: str, *, min_y: int = 0, max_y: int = 10_000,
            min_x: int = 0) -> Optional[Box]:
    for b in ocr.find(pattern, max_results=6):
        if min_y <= b.cy <= max_y and b.cx >= min_x:
            return b
    return None


def click_next(ocr: Ocr, pattern: str = r"^(Next|Continue|Complete|Finish)$") -> Optional[str]:
    """Click the bottom-bar primary button (OCR box, else fixed fallback)."""
    box = _button(ocr, pattern, min_y=650, min_x=700)
    x, y = (box.cx, box.cy) if box else (NEXT_X, NEXT_Y)
    return click(x, y)


# ---- per-step preparation -------------------------------------------------------
#
# Each prepare_* leaves the final frame of the step in `out` (captured and
# OCRed) and returns (ocr, failure_note_or_None). Nothing is clicked to
# advance here: the caller advances AFTER the frame is captured.

@dataclass
class Ctx:
    nav_cap_s: float
    install_cap_s: float
    prev_hash: str = ""
    click_errors: Optional[str] = None


def prepare_simple(ctx: Ctx, step: Step, out: Path) -> Tuple[Ocr, Optional[str]]:
    return wait_for_step(out, step, cap_s=ctx.nav_cap_s)


def prepare_this_device(ctx: Ctx, step: Step, out: Path) -> Tuple[Ocr, Optional[str]]:
    ocr, fail = wait_for_step(out, replace(step, expect_total=None), cap_s=ctx.nav_cap_s)
    if fail:
        return ocr, fail
    for attempt in range(3):
        box = _button(ocr, r"This\s+device", max_y=STEP3_MAX_Y - 1)
        x, y = (box.cx, box.cy) if box else THIS_DEVICE_FALLBACK
        err = click(x, y)
        if err:
            return ocr, f"click-error={err}"
        if not OCR_ENABLED:
            return observe(out), None
        ocr, reached = poll(out, lambda o: o.step() == (3, 10), cap_s=15)
        if reached:
            return ocr, None
        log(f"step 3: 'Step 3 of 10' not seen after click {attempt + 1}; saw {ocr.step()}")
    return ocr, f"local-hub-path-not-selected saw={ocr.step()}"


_FAILED_RX = r"\b(failed|failure|error|could not|unable|retry)\b"
# Note: never match bare "Installing" — Step 4's static prose says
# "Installing downloads Hermes from its GitHub release, and only after you click Install."
_INSTALL_ACTIVE_RX = r"\b(cancel|downloading|cloning|setting up|verifying|starting|installing\s+hermes)\b"


def _find_install_button(ocr: Ocr, out: Path) -> Optional[Box]:
    # Prefer the RGB accent-button detector (white-on-yellow text is often
    # invisible to Tesseract). Restrict to the body area below the prose.
    accent = find_accent_buttons(out, min_y=180, max_y=600)
    if accent:
        return accent[0]
    # Next prefer OCR that includes a version number ("Install Hermes 1.1.2").
    box = _button(ocr, r"Install\s+Hermes\s+\d", min_y=180, max_y=600)
    if box is not None:
        return box
    return None


def prepare_install(ctx: Ctx, step: Step, out: Path) -> Tuple[Ocr, Optional[str]]:
    ocr, fail = wait_for_step(out, step, cap_s=ctx.nav_cap_s)
    if fail:
        return ocr, fail
    if OCR_ENABLED:
        ocr, _ = poll(out, lambda o: not o.has(r"\bChecking\b"), cap_s=60)
        already_ready = ocr.has(r"up to date|already installed|is ready|ready to use")
        btn = None if already_ready else _find_install_button(ocr, out)
        if btn is None and not already_ready and ocr.has(r"not installed") and not ocr.has(_INSTALL_ACTIVE_RX):
            btn = Box(INSTALL_FALLBACK[0] - 1, INSTALL_FALLBACK[1] - 1, 2, 2)
        if btn is not None:
            started = False
            for attempt in range(3):
                err = click(btn.cx, btn.cy)
                if err:
                    return ocr, f"install-click-error={err}"
                _sleep(2.0)
                ocr = observe(out)
                if ocr.has(_INSTALL_ACTIVE_RX) or not find_accent_buttons(out, min_y=180, max_y=600):
                    started = True
                    break
                log(f"step 4: install button still present after click {attempt + 1} at ({btn.cx},{btn.cy})")
                refreshed = _find_install_button(ocr, out)
                if refreshed is not None:
                    btn = refreshed
            if not started:
                return ocr, "install-button-did-not-start"
            ocr, done = poll(
                out,
                lambda o: (
                    not o.has(_INSTALL_ACTIVE_RX)
                    and not o.has(r"\bChecking\b")
                ),
                cap_s=ctx.install_cap_s,
                interval_s=5.0,
            )
            if not done:
                return ocr, "install-timeout"
    else:
        _sleep(3.0)
        ocr = observe(out)
    if ocr.has(_FAILED_RX):
        return ocr, "install-reported-failure"
    return ocr, None


def prepare_connect(ctx: Ctx, step: Step, out: Path) -> Tuple[Ocr, Optional[str]]:
    ocr, fail = wait_for_step(out, step, cap_s=ctx.nav_cap_s)
    if fail:
        return ocr, fail
    _sleep(3.0)
    if OCR_ENABLED:
        ocr, _ = poll(out, lambda o: not o.has(r"Auto-?detecting|Detecting"), cap_s=30)
    else:
        ocr = observe(out)
    return ocr, None


def prepare_connection_test(ctx: Ctx, step: Step, out: Path) -> Tuple[Ocr, Optional[str]]:
    ocr, fail = wait_for_step(out, step, cap_s=ctx.nav_cap_s)
    if fail:
        return ocr, fail
    if OCR_ENABLED:
        # Step 6 opens on "Connection not tested yet" with a yellow
        # "Test connection" button; white-on-yellow text is often missed by OCR.
        needs_click = ocr.has(r"not tested|\bRetry\b")
        accent = find_accent_buttons(out, min_y=350, max_y=650)
        btn = accent[0] if accent else _button(ocr, r"Test\s+connection|Retry\s+Test", min_y=350, max_y=650)
        if btn is None and needs_click:
            btn = Box(TEST_CONNECTION_FALLBACK[0] - 1, TEST_CONNECTION_FALLBACK[1] - 1, 2, 2)
        if btn is not None:
            err = click(btn.cx, btn.cy)
            if err:
                return ocr, f"test-connection-click-error={err}"
            _sleep(2.0)
            ocr = observe(out)
        ocr, done = poll(out, lambda o: not o.has(r"\bTesting\b|\bConnecting\b"), cap_s=120, interval_s=2.0)
        if not done:
            return ocr, "connection-test-timeout"
        if ocr.has(_FAILED_RX):
            return ocr, "connection-test-failed"
    return ocr, None


def prepare_package(ctx: Ctx, step: Step, out: Path) -> Tuple[Ocr, Optional[str]]:
    ocr, fail = wait_for_step(out, step, cap_s=ctx.nav_cap_s)
    if fail:
        return ocr, fail
    if OCR_ENABLED:
        ocr, done = poll(out, lambda o: not o.has(r"\bInstalling\b|\bChecking\b|\bPreparing\b|\bUpdating\b"),
                         cap_s=ctx.install_cap_s, interval_s=5.0)
        if not done:
            return ocr, "package-install-timeout"
        if ocr.has(_FAILED_RX):
            return ocr, "package-install-reported-failure"
    return ocr, None


def prepare_access_profile(ctx: Ctx, step: Step, out: Path) -> Tuple[Ocr, Optional[str]]:
    ocr, fail = wait_for_step(out, step, cap_s=ctx.nav_cap_s)
    if fail:
        return ocr, fail
    if not OCR_ENABLED:
        return ocr, None
    apply_box: Optional[Box] = None
    for _ in range(12):
        # Never match prose "before you apply." in the top subtitle (y ~ 115).
        apply_box = _button(ocr, r"Apply\s+these\s+settings", min_y=200, max_y=740)
        if apply_box is not None:
            break
        accent = find_accent_buttons(out, min_y=200, max_y=740)
        if accent:
            apply_box = accent[-1]
            break
        err = scroll_down()
        if err:
            log(f"step 8 scroll failed: {err}")
        ocr = observe(out)
    if apply_box is None:
        return ocr, "apply-button-not-found"
    err = click(apply_box.cx, apply_box.cy)
    if err:
        return ocr, f"apply-click-error={err}"
    ocr, applied = poll(out, lambda o: o.has(r"\bapplied\b|\bsaved\b|\bsuccess"), cap_s=15)
    if not applied:
        log("step 8: no 'applied' confirmation text seen")
    return ocr, None


def prepare_chat_hub(ctx: Ctx, step: Step, out: Path) -> Tuple[Ocr, Optional[str]]:
    def gone(o: Ocr) -> bool:
        if o.step() is not None:
            return False
        if screenshot_is_blank(out):
            return False
        return frame_hash(out) != ctx.prev_hash

    if not OCR_ENABLED:
        _sleep(5.0)
        ocr = observe(out)
        return ocr, None if frame_hash(out) != ctx.prev_hash else "chat-hub-not-reached"
    ocr, reached = poll(out, gone, cap_s=ctx.nav_cap_s)
    return ocr, None if reached else f"chat-hub-not-reached saw={ocr.step()}"


PREPARE: dict[int, Callable[[Ctx, Step, Path], Tuple[Ocr, Optional[str]]]] = {
    1: prepare_simple,
    2: prepare_simple,
    3: prepare_this_device,
    4: prepare_install,
    5: prepare_connect,
    6: prepare_connection_test,
    7: prepare_package,
    8: prepare_access_profile,
    9: prepare_simple,
    10: prepare_simple,
    11: prepare_chat_hub,
}


def advance_click(step: Step, ocr: Ocr) -> Optional[str]:
    if step.n == 5:
        box = _button(ocr, r"Save\s+and\s+continue", min_y=650, min_x=500)
        if box is not None:
            return click(box.cx, box.cy)
    return click_next(ocr)


def write_row(rows: Path, step: str, secs: str, status: str, note: str) -> None:
    with rows.open("a", encoding="utf-8") as fh:
        fh.write(f"{step}\t{secs}\t{status}\t{note}\n")


# ---- main -------------------------------------------------------------------

def main(argv: list[str]) -> int:
    global OCR_ENABLED
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--app-pid", type=int, required=True, help="PID of the AppImage process")
    ap.add_argument("--display", required=True, help="X display, e.g. :99")
    ap.add_argument("--screens", required=True, help="Output dir for step01..11.png")
    ap.add_argument("--logs", required=True, help="Output dir for per-step logs")
    ap.add_argument("--cap-ms", type=int, default=1_500_000, help="Overall hard cap in ms")
    args = ap.parse_args(argv)

    os.environ["DISPLAY"] = args.display
    screens = Path(args.screens)
    logs = Path(args.logs)
    screens.mkdir(parents=True, exist_ok=True)
    logs.mkdir(parents=True, exist_ok=True)
    rows = logs.parent / "rows.tsv"
    rows.unlink(missing_ok=True)

    if shutil.which("xdotool") is None or shutil.which("import") is None:
        log("xdotool and ImageMagick (import) must be on PATH")
        return 2
    OCR_ENABLED = shutil.which("tesseract") is not None
    if not OCR_ENABLED:
        log("WARNING: tesseract not on PATH; degrading to fixed waits (no screen verification)")

    nav_cap_s = 90.0
    install_cap_s = max(args.cap_ms / 1000.0 - len(STEPS) * nav_cap_s, nav_cap_s)
    ctx = Ctx(nav_cap_s=nav_cap_s, install_cap_s=install_cap_s)

    t0 = _now()
    last: Optional[Path] = None
    overall_ok = True

    for step in STEPS:
        step_t0 = _now()
        out = screens / f"step{step.n:02d}_{step.label}.png"
        log(f"step {step.n} ({step.label}) file={out.name}")
        activate_window()

        failures: list[str] = []
        ocr, fail = PREPARE[step.n](ctx, step, out)
        if fail:
            failures.append(fail)
        if not out.exists():
            screenshot(out)

        blank = screenshot_is_blank(out)
        size = out.stat().st_size if out.exists() else 0
        cur_hash = frame_hash(out)
        note = f"file={out.name} bytes={size}"
        if blank:
            failures.append("blank-screen")

        # The frame is captured; only now click to advance.
        if step.advance:
            click_err = advance_click(step, ocr)
            if click_err is not None:
                failures.append(f"click-error={click_err}")
                log(f"step {step.n} advance click failed: {click_err}")

        ctx.prev_hash = cur_hash
        status = "FAIL" if failures else "ok"
        if failures:
            note += " " + " ".join(failures)
            overall_ok = False
        elapsed = f"{_now() - step_t0:.1f}"
        write_row(rows, f"step{step.n:02d}-{step.label}", elapsed, status, note)
        last = out if out.exists() else last
        log(f"step {step.n} {'PASS' if status == 'ok' else 'FAIL: ' + note} ({elapsed}s)")

    last_size = last.stat().st_size if last and last.exists() else 0
    if overall_ok and last_size > 4096:
        write_row(rows, "wizard", f"{_now() - t0:.1f}", "ok",
                  f"reached chat hub; final screenshot {last.name} ({last_size} bytes)")
    else:
        overall_ok = False
        write_row(rows, "wizard", f"{_now() - t0:.1f}", "FAIL",
                  f"wizard did not pass every step; last screenshot {last} ({last_size} bytes)")

    log(f"driver done overall_ok={overall_ok}")
    return 0 if overall_ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
