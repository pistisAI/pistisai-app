#!/usr/bin/env python3
"""Drive the installed app to the chat and send one message to the fake Hermes.

The clean-install gate proves the installed app starts and reaches the
chat/model-ready state by sending a real chat turn to the loopback fake Hermes.
This driver only drives the UI; the orchestrator (clean_install_test.py) is the
authority on the fake side and fails unless the fake logs a chat stream
containing the probe message. A click that lands nowhere is therefore a
failure, not a silent pass.

Flow (both platforms):
  1. wait for the onboarding wizard's first step ("Step 1 of 8")
  2. press "Set up later" (the user reaches chat now; the app then uses the
     default Hermes URL 127.0.0.1:8642, where the fake listens)
  3. on the chat screen, click the message field, type the probe message and
     press Enter

Linux uses xdotool + ImageMagick + tesseract. Windows uses Win32 window
lookup/clicks plus a PowerShell PrintWindow screenshot and SendKeys, and needs
tesseract on PATH.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import time
from dataclasses import dataclass
from pathlib import Path


# ---------------------------------------------------------------------------
# OCR
# ---------------------------------------------------------------------------


def _run(cmd: list[str], timeout: float = 30) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)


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


class Ocr:
    """Wrapper around `tesseract ... tsv`, 2x upscaled for 12-14px UI text."""

    def __init__(self, image: Path) -> None:
        self.image = image
        self._words: list[tuple[str, Box]] | None = None
        self._scale: int = 1

    def _prepare(self) -> Path:
        big = self.image.with_name(self.image.stem + "@2x.png")
        if big.exists() and big.stat().st_mtime >= self.image.stat().st_mtime:
            self._scale = 2
            return big
        if shutil.which("convert"):
            proc = _run(["convert", str(self.image), "-resize", "200%", str(big)], timeout=60)
            if proc.returncode == 0 and big.exists():
                self._scale = 2
                return big
        self._scale = 1
        return self.image

    def load(self) -> list[tuple[str, Box]]:
        if self._words is not None:
            return self._words
        img = self._prepare()
        scale = self._scale
        proc = _run(["tesseract", str(img), "-", "--psm", "11", "tsv"], timeout=90)
        if proc.returncode != 0:
            raise RuntimeError(f"tesseract failed: {proc.stderr.strip()}")
        words: list[tuple[str, Box]] = []
        for line in proc.stdout.splitlines()[1:]:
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
            text = text.replace("0f", "of").replace("0F", "of")
            words.append((text, Box(left // scale, top // scale, width // scale, height // scale)))
        self._words = words
        return words

    def text(self) -> str:
        return " ".join(w for w, _ in self.load())

    def find(self, pattern: str, max_results: int = 3) -> list[Box]:
        rx = re.compile(pattern, re.IGNORECASE)
        words = self.load()
        boxes: list[Box] = []
        # Match multi-word phrases across consecutive words on the same line,
        # as well as single words.
        for i in range(len(words)):
            w0, b0 = words[i]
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

    def step(self) -> tuple[int, int] | None:
        m = re.search(r"Step\s*(\d+)\s*(?:of|0f)\s*(\d+)", self.text(), re.IGNORECASE)
        return (int(m.group(1)), int(m.group(2))) if m else None


# ---------------------------------------------------------------------------
# Linux UI (X11)
# ---------------------------------------------------------------------------


class LinuxUi:
    name = "linux"

    def __init__(self, title_regex: str) -> None:
        self.title_regex = title_regex
        self.window_id = ""

    def _x(self, *args: str) -> subprocess.CompletedProcess:
        return subprocess.run(["xdotool", *args], capture_output=True, text=True, timeout=20)

    def find_window(self) -> bool:
        # Not --onlyvisible: under a bare X server the window can be iconic
        # (minimized to tray) while still holding the wizard; map/focus it.
        proc = subprocess.run(
            ["xdotool", "search", "--name", self.title_regex],
            capture_output=True, text=True, timeout=20,
        )
        if proc.returncode != 0:
            return False
        best, best_area = "", -1
        for line in proc.stdout.split():
            if not line.strip().isdigit():
                continue
            geo = subprocess.run(
                ["xdotool", "getwindowgeometry", "--shell", line.strip()],
                capture_output=True, text=True, timeout=20,
            )
            size = dict(kv.split("=", 1) for kv in geo.stdout.splitlines() if "=" in kv)
            try:
                w, h = int(size.get("WIDTH", 0)), int(size.get("HEIGHT", 0))
            except ValueError:
                continue
            if w < 200 or h < 200:
                continue
            if w * h > best_area:
                best, best_area = line.strip(), w * h
        if not best:
            return False
        self.window_id = best
        subprocess.run(["xdotool", "windowmap", best], capture_output=True, timeout=20)
        subprocess.run(["xdotool", "windowfocus", best], capture_output=True, timeout=20)
        return True

    def size(self) -> tuple[int, int]:
        geo = subprocess.run(
            ["xdotool", "getwindowgeometry", "--shell", self.window_id],
            capture_output=True, text=True, timeout=20,
        )
        size = dict(kv.split("=", 1) for kv in geo.stdout.splitlines() if "=" in kv)
        return int(size.get("WIDTH", 0)), int(size.get("HEIGHT", 0))

    def set_size(self, w: int, h: int) -> None:
        subprocess.run(
            ["xdotool", "windowsize", self.window_id, str(w), str(h)],
            capture_output=True, timeout=20,
        )
        time.sleep(0.6)

    def click_box(self, box: Box) -> None:
        self._x("mousemove", "--window", self.window_id, str(box.cx), str(box.cy))
        self._x("click", "1")
        time.sleep(0.5)

    def click_xy(self, x: int, y: int) -> None:
        self._x("mousemove", "--window", self.window_id, str(x), str(y))
        self._x("click", "1")
        time.sleep(0.5)

    def type(self, text: str) -> None:
        subprocess.run(
            ["xdotool", "type", "--window", self.window_id, "--delay", "30", text],
            capture_output=True, timeout=30,
        )

    def key(self, name: str) -> None:
        subprocess.run(
            ["xdotool", "key", "--window", self.window_id, name],
            capture_output=True, timeout=20,
        )

    def screenshot(self, out: Path) -> bool:
        proc = subprocess.run(
            ["import", "-window", self.window_id, str(out)],
            capture_output=True, timeout=30,
        )
        if proc.returncode != 0 or not out.exists() or out.stat().st_size < 1000:
            subprocess.run(["import", "-window", "root", str(out)], capture_output=True, timeout=30)
        return out.exists() and out.stat().st_size >= 1000


# ---------------------------------------------------------------------------
# Windows UI (Win32 + PowerShell helpers)
# ---------------------------------------------------------------------------


class WindowsUi:
    """Win32 window lookup/clicks, PowerShell PrintWindow screenshot and
    SendKeys typing. The windows-latest job exercises this leg; the Linux
    workspace used to author it cannot run Windows."""

    name = "windows"

    def __init__(self, title_regex: str) -> None:
        import ctypes
        from ctypes import wintypes

        self.ctypes = ctypes
        self.wintypes = wintypes
        self.user = ctypes.WinDLL("user32", use_last_error=True)
        self.title_regex = title_regex
        self.hwnd: int | None = None

    def _enum(self) -> list[int]:
        found: list[int] = []
        user = self.user
        enum_proc_type = self.ctypes.WINFUNCTYPE(
            self.wintypes.BOOL, self.wintypes.HWND, self.wintypes.LPARAM
        )

        @enum_proc_type
        def _cb(hwnd, _lparam):
            if not user.IsWindowVisible(hwnd):
                return True
            length = user.GetWindowTextLengthW(hwnd)
            if length == 0:
                return True
            buf = self.ctypes.create_unicode_buffer(length + 1)
            user.GetWindowTextW(hwnd, buf, length + 1)
            if re.search(self.title_regex, buf.value, re.IGNORECASE):
                found.append(hwnd)
            return True

        user.EnumWindows(_cb, 0)
        return found

    def find_window(self) -> bool:
        best, best_area = None, -1
        for hwnd in self._enum():
            rect = self.wintypes.RECT()
            self.user.GetWindowRect(hwnd, self.ctypes.byref(rect))
            area = (rect.right - rect.left) * (rect.bottom - rect.top)
            if area > best_area:
                best, best_area = hwnd, area
        if best is None:
            return False
        self.hwnd = best
        self.user.SetForegroundWindow(best)
        time.sleep(0.5)
        return True

    def _window_rect(self) -> tuple[int, int, int, int]:
        rect = self.wintypes.RECT()
        self.user.GetWindowRect(self.hwnd, self.ctypes.byref(rect))
        return rect.left, rect.top, rect.right, rect.bottom

    def size(self) -> tuple[int, int]:
        left, top, right, bottom = self._window_rect()
        return right - left, bottom - top

    def set_size(self, w: int, h: int) -> None:
        self.user.ShowWindow(self.hwnd, 9)  # SW_RESTORE
        self.user.SetWindowPos(
            self.hwnd, None, 0, 0, w, h,
            0x0004,  # NOZORDER (allow moving to 0,0 so bottom footer is not clipped)
        )
        time.sleep(0.8)

    def _window_to_screen(self, x: int, y: int) -> tuple[int, int]:
        left, top, _, _ = self._window_rect()
        return left + x, top + y

    def _input_hwnd(self) -> int:
        # Flutter on Windows renders and receives pointer/keyboard messages on
        # its child FLUTTERVIEW window; fall back to the top-level HWND.
        child = self.user.FindWindowExW(self.hwnd, None, "FLUTTERVIEW", None)
        return child or self.hwnd

    def click_box(self, box: Box) -> None:
        self.click_xy(box.cx, box.cy)

    def click_xy(self, x: int, y: int) -> None:
        sx, sy = self._window_to_screen(x, y)
        target = self._input_hwnd()
        pt = self.wintypes.POINT(sx, sy)
        self.user.ScreenToClient(target, self.ctypes.byref(pt))
        lparam = (pt.y << 16) | (pt.x & 0xFFFF)
        self.user.SetForegroundWindow(self.hwnd)
        self.user.PostMessageW(target, 0x0200, 0, lparam)       # WM_MOUSEMOVE
        time.sleep(0.05)
        self.user.PostMessageW(target, 0x0201, 0x0001, lparam)  # WM_LBUTTONDOWN
        time.sleep(0.08)
        self.user.PostMessageW(target, 0x0202, 0, lparam)       # WM_LBUTTONUP
        time.sleep(0.5)

    def _ps(self, script: str) -> None:
        try:
            subprocess.run(
                ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", script],
                capture_output=True, timeout=30,
            )
        except subprocess.TimeoutExpired:
            pass

    def type(self, text: str) -> None:
        target = self._input_hwnd()
        self.user.SetForegroundWindow(self.hwnd)
        for ch in text:
            self.user.PostMessageW(target, 0x0102, ord(ch), 0)  # WM_CHAR
            time.sleep(0.02)
        time.sleep(0.4)

    def key(self, name: str) -> None:
        vk = {"Return": 0x0D, "Enter": 0x0D, "Tab": 0x09, "Escape": 0x1B}.get(name)
        if vk is None:
            return
        scan = {0x0D: 0x1C, 0x09: 0x0F, 0x1B: 0x01}.get(vk, 0)
        lparam_down = 1 | (scan << 16)
        lparam_up = 1 | (scan << 16) | (1 << 30) | (1 << 31)
        target = self._input_hwnd()
        self.user.SetForegroundWindow(self.hwnd)
        self.user.PostMessageW(target, 0x0100, vk, lparam_down)  # WM_KEYDOWN
        if vk == 0x0D:
            self.user.PostMessageW(target, 0x0102, vk, lparam_down)  # WM_CHAR
        time.sleep(0.05)
        self.user.PostMessageW(target, 0x0101, vk, lparam_up)    # WM_KEYUP
        time.sleep(0.3)

    def screenshot(self, out: Path) -> bool:
        import struct
        import zlib

        w, h = self.size()
        if w <= 0 or h <= 0:
            return False
        gdi = self.ctypes.WinDLL("gdi32", use_last_error=True)
        hdc = self.user.GetWindowDC(self.hwnd)
        if not hdc:
            return False
        mem_dc = gdi.CreateCompatibleDC(hdc)
        bmp = gdi.CreateCompatibleBitmap(hdc, w, h)
        old = gdi.SelectObject(mem_dc, bmp)
        try:
            # SRCCOPY (0x00CC0020) | CAPTUREBLT (0x40000000)
            ok = gdi.BitBlt(mem_dc, 0, 0, w, h, hdc, 0, 0, 0x40CC0020)
            if not ok:
                return False

            class BITMAPINFOHEADER(self.ctypes.Structure):
                _fields_ = [
                    ("biSize", self.wintypes.DWORD),
                    ("biWidth", self.wintypes.LONG),
                    ("biHeight", self.wintypes.LONG),
                    ("biPlanes", self.wintypes.WORD),
                    ("biBitCount", self.wintypes.WORD),
                    ("biCompression", self.wintypes.DWORD),
                    ("biSizeImage", self.wintypes.DWORD),
                    ("biXPelsPerMeter", self.wintypes.LONG),
                    ("biYPelsPerMeter", self.wintypes.LONG),
                    ("biClrUsed", self.wintypes.DWORD),
                    ("biClrImportant", self.wintypes.DWORD),
                ]

            bmi = BITMAPINFOHEADER()
            bmi.biSize = self.ctypes.sizeof(BITMAPINFOHEADER)
            bmi.biWidth = w
            bmi.biHeight = -h  # top-down
            bmi.biPlanes = 1
            bmi.biBitCount = 32
            bmi.biCompression = 0  # BI_RGB
            buf = (self.ctypes.c_ubyte * (w * h * 4))()
            rows = gdi.GetDIBits(mem_dc, bmp, 0, h, buf, self.ctypes.byref(bmi), 0)
            if rows == 0:
                return False
            raw_bgra = bytes(buf)
        finally:
            gdi.SelectObject(mem_dc, old)
            gdi.DeleteObject(bmp)
            gdi.DeleteDC(mem_dc)
            self.user.ReleaseDC(self.hwnd, hdc)

        # Convert BGRA -> RGB scanlines with PNG filter byte 0 per row
        stride = w * 4
        scanlines = bytearray()
        for y in range(h):
            row = raw_bgra[y * stride:(y + 1) * stride]
            scanlines.append(0)
            rgb = bytearray(w * 3)
            rgb[0::3] = row[2::4]
            rgb[1::3] = row[1::4]
            rgb[2::3] = row[0::4]
            scanlines.extend(rgb)

        def chunk(tag: bytes, data: bytes) -> bytes:
            return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

        ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
        png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(scanlines), 1)) + chunk(b"IEND", b"")
        out.write_bytes(png)
        return out.exists() and out.stat().st_size > 1000


# ---------------------------------------------------------------------------
# Driver
# ---------------------------------------------------------------------------


def drive(ui, message: str, shot_dir: Path, timeout: float) -> int:
    deadline = time.time() + timeout
    setup_attempts = 0
    sized = False
    typed = False
    last_step: tuple[int, int] | None = None
    last_text = ""

    while time.time() < deadline:
        if not ui.find_window():
            time.sleep(1)
            continue
        if not sized:
            cur_w, cur_h = ui.size()
            if abs(cur_w - 1280) > 40 or abs(cur_h - 800) > 60:
                ui.set_size(1280, 800)
            print(f"driver: window size={ui.size()}")
            sized = True

        shot = shot_dir / f"screen_{int(time.time())}.png"
        if not ui.screenshot(shot):
            time.sleep(1)
            continue
        try:
            ocr = Ocr(shot)
            step = ocr.step()
            last_text = ocr.text()
        except RuntimeError as exc:
            print(f"driver: OCR unavailable: {exc}", file=sys.stderr)
            return 2

        if step is None:
            is_chat = bool(
                re.search(
                    r"Message\s*Agent|New\s*Chat|Send\s*a\s*message|No\s*Agent|Connected|Welcome\s*to\s*Pistisai|ready\s*to\s*help|Avatar.*Tools",
                    last_text,
                    re.IGNORECASE,
                )
            )
            if not is_chat:
                time.sleep(0.5)
                continue
            print("driver: chat screen reached")
            if not typed:
                boxes = ocr.find(r"Message Agent|Message\s*Agent|Send a message", max_results=2)
                if boxes:
                    ui.click_box(boxes[0])
                else:
                    ui.click_xy(ui.size()[0] // 2, int(ui.size()[1] * 0.94))
                time.sleep(0.5)
                ui.type(message)
                ui.key("Return")
                typed = True
                print(f"driver: sent {message!r}")
            else:
                return 0
            continue

        if step[0] == 1:
            boxes = ocr.find(r"Set up later", max_results=1)
            if boxes:
                ui.click_box(boxes[0])
                print(f"driver: pressed Set up later at {boxes[0]}")
            else:
                # Cycle candidate coordinates in the bottom-left "Set up later"
                # button area in case faint ghost text is missed by OCR.
                w, h = ui.size()
                fracs = (0.952, 0.940, 0.962, 0.925)
                fy = fracs[setup_attempts % len(fracs)]
                fx = int(w * 0.078)
                cy = int(h * fy)
                ui.click_xy(fx, cy)
                print(f"driver: pressed Set up later (fallback {setup_attempts + 1} at {fx},{cy})")
            setup_attempts += 1
            last_step = step
            time.sleep(1.5)
            continue

        if step != last_step:
            last_step = step
            print(f"driver: step {step[0]}/{step[1]}")

        boxes = ocr.find(r"^Next$", max_results=1) or ocr.find(r"Next", max_results=1)
        if boxes:
            ui.click_box(boxes[0])
        else:
            ui.click_xy(int(ui.size()[0] * 0.88), int(ui.size()[1] * 0.95))
        time.sleep(1.0)

    print(f"driver: timed out waiting for the chat (last OCR: {last_text[:400]!r})", file=sys.stderr)
    return 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--message", required=True)
    parser.add_argument("--window-title", default="Pistisai")
    parser.add_argument("--timeout", type=float, default=180)
    parser.add_argument("--screenshot-dir", default="build/clean-install")
    args = parser.parse_args()

    shot_dir = Path(args.screenshot_dir)
    shot_dir.mkdir(parents=True, exist_ok=True)

    if os.name == "nt":
        if not shutil.which("tesseract"):
            print("driver: Windows needs tesseract on PATH", file=sys.stderr)
            return 2
        ui = WindowsUi(args.window_title)
    else:
        missing = [tool for tool in ("xdotool", "import", "tesseract") if not shutil.which(tool)]
        if missing:
            print(f"driver: missing tools: {', '.join(missing)}", file=sys.stderr)
            return 2
        ui = LinuxUi(args.window_title)

    return drive(ui, args.message, shot_dir, args.timeout)


if __name__ == "__main__":
    raise SystemExit(main())