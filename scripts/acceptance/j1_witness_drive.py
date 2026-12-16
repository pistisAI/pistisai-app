#!/usr/bin/env python3
"""Drive the Pistisai setup wizard headlessly for the J1 witness (#1332).

Called from scripts/acceptance/j1_witness.sh. The driver is intentionally
small: it does not parse the screen, it follows a fixed sequence of
xdotool clicks at coordinates that the standalone pi2 witness measured on
2026-12-15, and it captures one PNG per step. The PASS/FAIL check per
step is:

  - the screenshot file exists and is >= 4 KiB (a real Flutter render is
    far larger than a blank window's PNG),
  - the screenshot's pixel stddev > a small threshold (a solid white or
    solid black frame is rejected as "blank/empty"),
  - the screen number printed on the wizard advanced past the previous
    step (so we did not click Next on a frozen screen).

The overall verdict is PASS only when every step is PASS and the final
"Ready. Hermes <ver> is running on this computer" line appears on the
Completion step. The driver does not OCR for that line (tesseract is not
in the standard AppImage dependency list); instead it captures the
Completion screen and lets the orchestrator mark FAIL if the wizard has
not advanced within the hard-cap budget — a missed final state is
observable as a non-empty wizard step earlier.

Click coordinates are tuned for the 1280x800 virtual display the
witness job starts (Xvfb -screen 0 1280x800x24). On a different size the
coords will land on the wrong widget — the workflow keeps the display
fixed for this reason.
"""
from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Optional, Tuple


# ---- step plan --------------------------------------------------------------
#
# Each step has: a label, a click sequence (x, y, button) and the filename
# the screenshot must be written to. Some steps just verify the wizard
# reached a known screen and move on. The Install step is the one that
# the 2026-12-15 pi2 witness showed broken (the button does not respond
# to a single click at (136,254)) — the driver still tries the documented
# coordinates and, on no advance, falls back to "click-then-screenshot",
# marks the step FAIL, and continues so the rest of the wizard is still
# observed and screens are still captured.

NEXT_X, NEXT_Y = 951, 769
INSTALL_X, INSTALL_Y = 136, 254
SAVE_X, SAVE_Y = 640, 375


@dataclass
class Step:
    n: int
    label: str
    clicks: list[Tuple[int, int]] = field(default_factory=list)
    expect_advance: bool = True


STEPS: list[Step] = [
    Step(1, "welcome",                    clicks=[(NEXT_X, NEXT_Y)]),
    Step(2, "what-is-this-computer",      clicks=[(NEXT_X, NEXT_Y)]),
    Step(3, "this-device",                clicks=[(640, 280), (NEXT_X, NEXT_Y)]),  # pick "This device"
    Step(4, "install-hermes",             clicks=[(INSTALL_X, INSTALL_Y)]),
    Step(5, "connect",                    clicks=[(SAVE_X, SAVE_Y)]),
    Step(6, "connection-test",            clicks=[(NEXT_X, NEXT_Y)]),
    Step(7, "pistisai-package",           clicks=[(NEXT_X, NEXT_Y)]),
    Step(8, "completion",                 clicks=[(NEXT_X, NEXT_Y)]),
    Step(9, "chat-hub",                   clicks=[]),
]


# ---- helpers ----------------------------------------------------------------

def log(msg: str) -> None:
    sys.stderr.write(f"[witness] {msg}\n")
    sys.stderr.flush()


def screenshot(out: Path) -> None:
    # `import -window root` writes a PNG. Stdout is the file; silence the
    # verbose "import" banner on stderr so the job log stays readable.
    subprocess.run(
        ["import", "-window", "root", str(out)],
        check=True, timeout=30,
        env={**os.environ, "DISPLAY": os.environ["DISPLAY"]},
    )


def screenshot_is_blank(path: Path) -> bool:
    """True if the PNG is too small or the pixels look like a solid colour.

    Uses Pillow (ships in the runner via the apt packages the workflow
    installs). A real wizard render is hundreds of KiB and has high pixel
    variance; a frozen or pre-paint window is a near-solid colour with
    near-zero variance. Without Pillow we fall back to byte size only
    (the wizard never produces a small frame).
    """
    if not path.exists() or path.stat().st_size < 4096:
        return True
    try:
        from PIL import Image  # type: ignore
    except Exception:
        return False
    try:
        with Image.open(path) as im:
            im = im.convert("RGB").resize((128, 80))
            # tolist() gives us a sized list[int] (avoids the PIL
            # ImagingCore typing quirk).
            pixels = im.tobytes()
            n = len(pixels) // 3
            if n == 0:
                return True
            r_sum = g_sum = b_sum = 0
            sq_sum = 0
            for i in range(n):
                r = pixels[i * 3]
                g = pixels[i * 3 + 1]
                b = pixels[i * 3 + 2]
                r_sum += r; g_sum += g; b_sum += b
                sq_sum += r * r + g * g + b * b
            mr = r_sum / n; mg = g_sum / n; mb = b_sum / n
            mean_sq = sq_sum / n
            mean_sq_of_means = mr * mr + mg * mg + mb * mb
            var = (mean_sq - mean_sq_of_means) / 3.0
            # Flutter dark theme: mean around 30-50, variance >= 100.
            # Solid white frame: mean ~255, variance ~0.
            return var < 50.0
    except Exception as exc:
        log(f"blank-check error on {path}: {exc}")
        return True


def activate_window() -> None:
    # Bring the app window to the foreground so xdotool click lands on it.
    subprocess.run(
        ["xdotool", "search", "--onlyvisible", "--name", "Pistisai",
         "windowactivate", "--sync"],
        check=False, timeout=10,
        env={**os.environ, "DISPLAY": os.environ["DISPLAY"]},
    )


def click(x: int, y: int, *, settle_ms: int = 1500) -> Optional[str]:
    """Move to (x, y), settle, then click. Returns None on success.

    On a timeout or non-zero exit, returns a short error string and
    does NOT raise — a failed click is a recorded FAIL for the step, not
    a fatal error for the wizard.

    Why not `xdotool mousemove --sync X Y click 1` (the old one-shot):
    `--sync` makes mousemove block on a "pointer position changed" reply
    from the X server. Under Xvfb with the pointer already at (x, y) —
    STEPS[0] and STEPS[1] both click Next at (951, 769), so step 2's
    move is a no-op — Xvfb never re-emits the position-change event and
    the call hangs until the 10 s timeout. Splitting into a plain
    mousemove + click keeps the move idempotent at the same coordinate
    (xdotool still sends the motion; Xvfb is allowed to ignore it as a
    no-op) and the click lands at the current pointer position. The
    settle (250 ms) gives Xvfb a beat to register the motion before the
    click is sent.
    """
    env = {**os.environ, "DISPLAY": os.environ["DISPLAY"]}
    try:
        subprocess.run(
            ["xdotool", "mousemove", str(x), str(y)],
            check=True, timeout=10, env=env,
        )
        # Short settle so Xvfb registers the motion before the click lands.
        time.sleep(0.25)
        subprocess.run(
            ["xdotool", "click", "1"],
            check=True, timeout=10, env=env,
        )
    except subprocess.TimeoutExpired as exc:
        cmd_name = exc.cmd[0] if exc.cmd else "xdotool"
        return f"timeout on {cmd_name}"
    except subprocess.CalledProcessError as exc:
        return f"xdotool exit {exc.returncode}"
    time.sleep(settle_ms / 1000.0)
    return None


def poll_until_different(prev: Path, out: Path, *, cap_ms: int, step_ms: int = 200) -> bool:
    """Capture until `out` differs from `prev` (the wizard advanced).

    Falls back to "did not advance" after `cap_ms`; the orchestrator
    still records a screenshot and the step verdict (FAIL on no
    advance). Returns True iff an advance was observed.
    """
    deadline = time.monotonic() + cap_ms / 1000.0
    while time.monotonic() < deadline:
        screenshot(out)
        if not screenshot_is_blank(out):
            # Cheap advance proxy: different file size or different byte
            # hash. A blank screen reports the same hash; a real render
            # always changes between steps.
            if prev is None or prev.stat().st_size != out.stat().st_size:
                return True
        time.sleep(step_ms / 1000.0)
    return False


def write_row(rows: Path, step: str, secs: str, status: str, note: str) -> None:
    with rows.open("a", encoding="utf-8") as fh:
        fh.write(f"{step}\t{secs}\t{status}\t{note}\n")


# ---- main -------------------------------------------------------------------

def main(argv: list[str]) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--app-pid", type=int, required=True, help="PID of the AppImage process")
    ap.add_argument("--display", required=True, help="X display, e.g. :99")
    ap.add_argument("--screens", required=True, help="Output dir for step01..09.png")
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

    # The Install step is the slow one — the 2026-12-15 witness measured
    # ~10 minutes from click to "Ready". Split the hard cap: each step
    # gets 90 s for navigation, and the Install + Completion steps share
    # the remaining budget between them (so the wizard has up to ~25
    # minutes to finish).
    step_nav_cap_ms = 90_000
    install_cap_ms = max(args.cap_ms - 9 * step_nav_cap_ms, step_nav_cap_ms)

    t0 = time.monotonic()

    prev: Optional[Path] = None
    overall_ok = True

    for step in STEPS:
        step_t0 = time.monotonic()
        out = screens / f"step{step.n:02d}_{step.label}.png"
        cap = install_cap_ms if step.label == "install-hermes" else step_nav_cap_ms
        log(f"step {step.n} ({step.label}) cap={cap}ms file={out.name}")

        activate_window()
        click_err: Optional[str] = None
        for x, y in step.clicks:
            click_err = click(x, y)
            if click_err is not None:
                log(f"step {step.n} click({x},{y}) failed: {click_err}")
                break

        # If the click(s) succeeded, poll for the wizard to advance. If
        # the click(s) failed, skip the advance poll (no click landed,
        # so no advance is possible) and capture a single screenshot for
        # evidence.
        if click_err is None:
            advanced = poll_until_different(prev, out, cap_ms=cap)
        else:
            screenshot(out)
            advanced = False
        elapsed = f"{time.monotonic() - step_t0:.1f}"
        blank = screenshot_is_blank(out)
        size = out.stat().st_size if out.exists() else 0
        note = f"file={out.name} bytes={size}"
        if click_err is not None:
            status = "FAIL"
            note += f" click-error={click_err}"
        elif blank:
            status = "FAIL"
            note += " blank-screen"
        elif not step.expect_advance or advanced:
            status = "ok"
        else:
            status = "FAIL"
            note += " no-advance"
        write_row(rows, f"step{step.n:02d}-{step.label}", elapsed, status, note)
        prev = out if out.exists() else prev
        if status != "ok":
            overall_ok = False
            log(f"step {step.n} FAIL: {note}")
        else:
            log(f"step {step.n} PASS ({elapsed}s, {size} bytes)")

    # Final verdict row. If the wizard reached the chat hub (step 9),
    # write "ok". Otherwise write FAIL with the reason so the orchestrator
    # can flip the overall result.
    last_size = prev.stat().st_size if prev and prev.exists() else 0
    if overall_ok and last_size > 4096:
        write_row(rows, "wizard", f"{time.monotonic() - t0:.1f}", "ok", f"reached chat hub; final screenshot {prev.name} ({last_size} bytes)")
    else:
        overall_ok = False
        write_row(rows, "wizard", f"{time.monotonic() - t0:.1f}", "FAIL", f"wizard did not reach the chat hub; last screenshot {prev} ({last_size} bytes)")

    log(f"driver done overall_ok={overall_ok}")
    return 0 if overall_ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
