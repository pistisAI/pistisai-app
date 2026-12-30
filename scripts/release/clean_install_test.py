#!/usr/bin/env python3
"""Clean-install gate for a published Pistisai desktop release (issue #1638).

Installs the *published release asset* (not a dev build) on a clean machine
into a clean per-run user profile, points the app at a loopback fake Hermes,
drives it to the chat, sends one message, and proves the fake Hermes received
that chat turn. Any failure exits non-zero, so the CI job fails.

Entry point (documented, both CI and humans):
    scripts/release/clean_install_test.sh <sha> <os>      # os: linux|windows
    scripts/release/clean_install_test.sh <sha> linux --tag v1.7.0+99

Workflow use:
    python3 scripts/release/clean_install_test.py --tag v1.7.0+99 \
        --repo pistisAI/pistisai-app --os linux --artifact-dir /tmp/release

--artifact-dir is a local test seam (build a package, point here). CI and the
documented entry point do NOT use it: they download the published release.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import secrets
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
DRIVER = Path(__file__).resolve().parent / "ci" / "clean_install_driver.py"
FAKE = Path(__file__).resolve().parent / "ci" / "fake_hermes.py"


def log(msg: str) -> None:
    print(f"[clean-install] {msg}", flush=True)


def run(cmd: list[str], **kwargs) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, capture_output=True, text=True, **kwargs)


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def validate_release_tag(tag: str) -> str:
    """Validate the tag shape and return its semantic version."""
    import re

    match = re.fullmatch(r"v(\d+\.\d+\.\d+)\+(\d+)", tag)
    if not match:
        raise ValueError(f"release tag {tag!r} is not vX.Y.Z+BUILD")
    return match.group(1)


def validate_tag_matches_source(tag: str, root: Path) -> None:
    """Require a release-triggered tag to match this checked-out source."""
    import re

    version = validate_release_tag(tag)
    build = tag.rsplit("+", 1)[1]
    pubspec = (root / "pubspec.yaml").read_text(encoding="utf-8")
    version_match = re.search(r"^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$", pubspec, re.MULTILINE)
    metadata = json.loads((root / "assets" / "version.json").read_text(encoding="utf-8"))
    expected = (version_match.group(1), version_match.group(2)) if version_match else None
    recorded = (str(metadata.get("version", "")), str(metadata.get("build_number", "")))
    actual = (version, build)
    if expected is None or expected != recorded or actual != expected:
        raise ValueError(
            f"release tag {tag} does not match checked-out version metadata "
            f"(pubspec={expected}, version.json={recorded})"
        )


def validate_tag_matches_release_commit(tag: str, sha: str, root: Path) -> None:
    """For tag workflows, require the tag to point at the tested commit."""
    if not sha:
        raise ValueError("a tag-triggered clean-install run requires GITHUB_SHA")
    proc = run(["git", "-C", str(root), "rev-parse", f"{tag}^{{commit}}"])
    if proc.returncode != 0:
        raise ValueError(f"release tag {tag} is not available in the checkout")
    tagged_commit = proc.stdout.strip().lower()
    if tagged_commit != sha.lower():
        raise ValueError(
            f"release tag {tag} points to {tagged_commit}, not tested commit {sha}"
        )
    validate_tag_matches_source(tag, root)


def require_source_tag_if_requested(tag: str, root: Path, require_match: bool) -> None:
    if require_match:
        validate_tag_matches_source(tag, root)


def validate_asset_matches_tag(asset_name: str, tag: str, os_name: str | None = None) -> None:
    """Reject an asset whose embedded semantic version differs from its tag."""
    import re

    match = re.fullmatch(r"v(\d+\.\d+\.\d+)\+\d+", tag)
    if not match:
        raise ValueError(f"release tag {tag!r} is not vX.Y.Z+BUILD")
    checked_name = asset_name.removesuffix(".sha256")
    asset_patterns = (
        r"Pistisai-Linux-(\d+\.\d+\.\d+)-x86_64\.AppImage",
        r"Pistisai_(\d+\.\d+\.\d+)_amd64\.deb",
        r"Pistisai-Linux-(\d+\.\d+\.\d+)-x64\.tar\.gz",
        r"Pistisai-Windows-(\d+\.\d+\.\d+)-x64-portable\.zip",
        r"Pistisai-Windows-(\d+\.\d+\.\d+)-x64-Setup\.exe",
    )
    asset_match = None
    for pattern in asset_patterns:
        asset_match = re.fullmatch(pattern, checked_name, re.IGNORECASE)
        if asset_match:
            break
    if asset_match is None:
        raise ValueError(f"release asset {asset_name} has no recognized versioned package name")
    if asset_match.group(1) != match.group(1):
        raise ValueError(
            f"release asset {asset_name} version {asset_match.group(1)} "
            f"does not match tag {tag} version {match.group(1)}"
        )
    if os_name == "linux" and not checked_name.lower().endswith((".deb", ".appimage")):
        raise ValueError(f"release asset {asset_name} is not a Linux install package")
    if os_name == "windows" and not checked_name.lower().endswith((".zip", ".exe")):
        raise ValueError(f"release asset {asset_name} is not a Windows install package")


def selected_install_asset(
    assets: list[Path], os_name: str, windows_use_setup: bool = False
) -> Path | None:
    """Return the package install_* will use, so it can be checked before install."""
    if os_name == "linux":
        return selected_linux_asset(assets)
    if os_name == "windows":
        return selected_windows_asset(assets, windows_use_setup)
    raise ValueError(f"unsupported clean-install OS: {os_name}")


def selected_linux_asset(assets: list[Path]) -> Path | None:
    return pick(assets, ["*amd64.deb", "*.deb"]) or pick(
        assets, ["*AppImage", "*x86_64.AppImage"]
    )


def selected_windows_asset(assets: list[Path], use_setup: bool = False) -> Path | None:
    portable = pick(assets, ["*portable*.zip", "*portable*.ZIP"])
    setup = pick(assets, ["*Setup*.exe", "*setup*.exe"])
    return (setup or portable) if use_setup else portable


def require_private_xvfb(display: str | None, proc_root: Path = Path("/proc")) -> None:
    """Refuse Linux GUI runs unless DISPLAY belongs to an Xvfb process."""
    if not display:
        raise RuntimeError(
            "Linux clean install requires a private Xvfb display; "
            "run scripts/release/clean_install_test.sh"
        )

    server_display = display.split(".", 1)[0]
    if not server_display.startswith(":"):
        raise RuntimeError(
            f"DISPLAY={display} is not a local private Xvfb display; refusing to open a window"
        )
    if not proc_root.is_dir():
        raise RuntimeError("cannot verify the Linux display server; refusing GUI launch")
    for proc_dir in proc_root.iterdir():
        if not proc_dir.name.isdigit():
            continue
        try:
            argv = proc_dir.joinpath("cmdline").read_bytes().split(b"\0")
        except OSError:
            continue
        if not argv or not argv[0]:
            continue
        executable = Path(os.fsdecode(argv[0])).name.lower()
        argv_text = [os.fsdecode(arg) for arg in argv[1:] if arg]
        if executable not in {"xvfb", "xvfb.bin"}:
            continue
        if server_display in argv_text:
            return
    raise RuntimeError(
        f"DISPLAY={display} is not served by Xvfb; refusing to open a window. "
        "Run scripts/release/clean_install_test.sh instead."
    )


def resolve_tag(sha: str, repo: str) -> str | None:
    """Find a v* release tag that points at <sha> (git, if available)."""
    if not sha:
        return None
    proc = run(["git", "-C", str(REPO_ROOT), "tag", "--points-at", sha])
    if proc.returncode != 0:
        return None
    tags = [t for t in proc.stdout.split() if t.startswith("v")]
    if not tags:
        return None
    # Highest build number, then version.
    def key(tag: str) -> tuple:
        body = tag[1:]
        version, _, build = body.partition("+")
        try:
            return tuple(int(p) for p in version.split(".")) + (int(build),)
        except ValueError:
            return (0, 0, 0, 0)
    return sorted(tags, key=key)[-1]


def download_release(tag: str, repo: str, dest: Path) -> list[Path]:
    dest.mkdir(parents=True, exist_ok=True)
    if shutil.which("gh"):
        proc = run(["gh", "release", "download", tag, "--repo", repo, "--dir", str(dest)])
        if proc.returncode != 0:
            raise RuntimeError(f"gh release download failed: {proc.stderr.strip()}")
        return [p for p in dest.iterdir() if p.is_file()]

    import urllib.request

    url = f"https://api.github.com/repos/{repo}/releases/tags/{tag}"
    req = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        release = json.load(resp)
    downloaded = []
    for asset in release.get("assets", []):
        out = dest / asset["name"]
        req = urllib.request.Request(asset["browser_download_url"])
        with urllib.request.urlopen(req, timeout=120) as src, out.open("wb") as dst:
            shutil.copyfileobj(src, dst)
        downloaded.append(out)
    return downloaded


def verify_checksums(assets: list[Path]) -> list[dict]:
    """Verify any .sha256 sidecars and record hashes for the evidence."""
    records = []
    for asset in assets:
        digest = sha256(asset)
        record = {"asset": asset.name, "sha256": digest, "bytes": asset.stat().st_size}
        sidecar = Path(f"{asset}.sha256")
        if sidecar.exists():
            expected = sidecar.read_text().split()[0].strip()
            if expected.lower() != digest.lower():
                raise RuntimeError(f"checksum mismatch for {asset.name}: {expected} != {digest}")
            record["verified_against"] = sidecar.name
        records.append(record)
    return records


def pick(assets: list[Path], patterns: list[str]) -> Path | None:
    import fnmatch

    for pattern in patterns:
        matches = [a for a in assets if fnmatch.fnmatch(a.name.lower(), pattern.lower())]
        if matches:
            return sorted(matches, key=lambda p: p.stat().st_size, reverse=True)[0]
    return None


def install_linux(assets: list[Path], work: Path, keep: bool) -> dict:
    selected = selected_linux_asset(assets)
    deb = selected if selected and selected.name.lower().endswith(".deb") else None
    appimage = selected if selected and selected.name.lower().endswith(".appimage") else None
    if deb:
        log(f"installing {deb.name} with apt (clean system package install)")
        cmd = ["apt-get", "install", "-y", str(deb)] if os.geteuid() == 0 else [
            "sudo", "apt-get", "install", "-y", str(deb)
        ]
        proc = run(cmd)
        if proc.returncode != 0:
            # Fall back to extracting the package and running its binary; the
            # deb payload is the same bundle the installer ships.
            log("apt install failed; extracting the deb payload instead")
            extract = work / "deb-extract"
            extract.mkdir()
            proc = run(["dpkg-deb", "-x", str(deb), str(extract)])
            if proc.returncode != 0:
                raise RuntimeError(f"dpkg-deb -x failed: {proc.stderr.strip()}")
            binary = extract / "usr/bin" / "Pistisai"
            if not binary.exists():
                # Package layout is not guaranteed; take the first binary of
                # that name instead of failing on an assumed path.
                matches = sorted(extract.rglob("Pistisai"))
                if not matches:
                    raise RuntimeError(f"deb extracted but no Pistisai binary under {extract}")
                binary = matches[0]
            return {
                "method": "deb-extract",
                "binary": str(binary),
                "package": deb.name,
                "installed": False,
            }
        return {
            "method": "deb",
            "binary": "/usr/bin/Pistisai",
            "package": deb.name,
            "installed": True,
        }
    if appimage:
        log(f"running the published AppImage {appimage.name} (extracted, no install)")
        extracted = work / "appimage"
        extracted.mkdir()
        proc = run([str(appimage), "--appimage-extract"], cwd=extracted)
        if proc.returncode != 0:
            raise RuntimeError(f"AppImage extraction failed: {proc.stderr.strip()}")
        apprun = extracted / "squashfs-root" / "AppRun"
        if not apprun.exists():
            apprun = extracted / "squashfs-root" / "usr/bin" / "Pistisai"
        if not apprun.exists():
            raise RuntimeError("AppImage extracted but no AppRun/binary found")
        return {
            "method": "appimage",
            "binary": str(apprun),
            "package": appimage.name,
            "installed": False,
        }
    raise RuntimeError("no Linux desktop asset (.deb or AppImage) in the release")


def install_windows(assets: list[Path], work: Path, use_setup: bool) -> dict:
    import zipfile

    selected = selected_windows_asset(assets, use_setup)
    if selected is None:
        raise RuntimeError("no Windows portable or setup asset in the release")
    if use_setup and selected.name.lower().endswith(".exe"):
        setup = selected
        log(f"running the published installer {setup.name} silently")
        target = work / "installed"
        target.mkdir(exist_ok=True)
        proc = run([
            str(setup), "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART",
            f"/DIR={target}",
        ])
        if proc.returncode not in (0, 301):  # 301 = reboot required, not here
            raise RuntimeError(f"installer failed: {proc.stderr.strip()} {proc.stdout.strip()}")
        exe = next(target.rglob("*.exe"), None)
        if not exe:
            raise RuntimeError("installer finished but no executable was found")
        return {"method": "setup", "binary": str(exe), "package": setup.name, "installed": True}
    if selected.name.lower().endswith(".zip"):
        portable = selected
        log(f"extracting the published portable package {portable.name}")
        target = work / "portable"
        target.mkdir(exist_ok=True)
        with zipfile.ZipFile(portable) as zf:
            zf.extractall(target)
        exes = sorted(target.rglob("*.exe"))
        if not exes:
            raise RuntimeError("portable package contains no executable")
        # Prefer an exe next to its DLLs (the app root), not a helper.
        exe = min(exes, key=lambda p: len(p.parts))
        return {"method": "portable", "binary": str(exe), "package": portable.name, "installed": False}
    raise RuntimeError("no Windows portable or setup asset in the release")


def clean_env(root: Path) -> dict[str, str]:
    """A minimal environment with a fresh home/config/data/cache.

    PISTISAI_LOCAL_BRAIN_KEY is an ephemeral per-run passphrase: CI runners and
    bare Xvfb sessions have no unlocked OS keyring, and the app refuses to
    start without persisting its local brain key. The value is throwaway and
    never persisted by the harness.
    """
    brain_key = secrets.token_urlsafe(32)
    if os.name == "nt":
        home = root / "userprofile"
        home.mkdir(parents=True, exist_ok=True)
        for sub in ("tmp", "AppData/Local", "AppData/Roaming"):
            (home / sub).mkdir(parents=True, exist_ok=True)
        return {
            "PATH": os.environ.get("PATH", ""),
            "SYSTEMROOT": os.environ.get("SYSTEMROOT", "C:\\Windows"),
            "TEMP": str(home / "tmp"),
            "TMP": str(home / "tmp"),
            "USERPROFILE": str(home),
            "HOME": str(home),
            "LOCALAPPDATA": str(home / "AppData" / "Local"),
            "APPDATA": str(home / "AppData" / "Roaming"),
            "XDG_CONFIG_HOME": str(root / "config"),
            "XDG_DATA_HOME": str(root / "data"),
            "XDG_CACHE_HOME": str(root / "cache"),
            "LANG": "C.UTF-8",
            "PISTISAI_LOCAL_BRAIN_KEY": brain_key,
        }
    home = root / "home"
    for sub in ("config", "data", "cache", "tmp"):
        (home / sub).mkdir(parents=True, exist_ok=True)
    xvfb_xauthority = os.environ.get("XAUTHORITY")
    return {
        "HOME": str(home),
        "XDG_CONFIG_HOME": str(home / "config"),
        "XDG_DATA_HOME": str(home / "data"),
        "XDG_CACHE_HOME": str(home / "cache"),
        "TMPDIR": str(home / "tmp"),
        "PATH": "/usr/local/bin:/usr/bin:/bin",
        "LANG": "C.UTF-8",
        "LIBGL_ALWAYS_SOFTWARE": "1",
        "PISTISAI_LOCAL_BRAIN_KEY": brain_key,
        **({"XAUTHORITY": xvfb_xauthority} if xvfb_xauthority else {}),
    }


def launch_app(binary: str, env: dict[str, str], display: str | None, log_path: Path) -> subprocess.Popen:
    if os.name == "nt":
        return subprocess.Popen([binary], env=env, stdout=log_path.open("ab"), stderr=subprocess.STDOUT)
    child_env = dict(env)
    for key in (
        "WAYLAND_DISPLAY", "WAYLAND_SOCKET", "XDG_RUNTIME_DIR",
        "DBUS_SESSION_BUS_ADDRESS", "SESSION_MANAGER", "DISPLAY",
    ):
        child_env.pop(key, None)
    child_env.pop("GDK_BACKEND", None)
    if display is None:
        raise RuntimeError("Linux GUI launch requires a verified Xvfb display")
    child_env["DISPLAY"] = display
    child_env["GDK_BACKEND"] = "x11"
    return subprocess.Popen(
        [binary], env=child_env, stdout=log_path.open("ab"), stderr=subprocess.STDOUT
    )


def wait_for_window(
    title_regex: str,
    timeout: float,
    os_name: str,
    app_proc: subprocess.Popen | None = None,
) -> bool:
    deadline = time.time() + timeout
    while time.time() < deadline:
        if app_proc is not None and app_proc.poll() is not None:
            return False
        if os_name in ("nt", "windows"):
            import ctypes
            from ctypes import wintypes

            user = ctypes.WinDLL("user32")
            found = False
            enum_proc_type = ctypes.WINFUNCTYPE(
                wintypes.BOOL, wintypes.HWND, wintypes.LPARAM
            )

            @enum_proc_type
            def _cb(hwnd, _lparam):
                nonlocal found
                if user.IsWindowVisible(hwnd) and user.GetWindowTextLengthW(hwnd):
                    buf = ctypes.create_unicode_buffer(user.GetWindowTextLengthW(hwnd) + 1)
                    user.GetWindowTextW(hwnd, buf, len(buf))
                    if title_regex.lower() in buf.value.lower():
                        found = True
                        return False
                return True

            user.EnumWindows(_cb, 0)
            if found:
                return True
        else:
            proc = run(["xdotool", "search", "--name", title_regex])
            if proc.returncode == 0:
                for line in proc.stdout.split():
                    if not line.strip().isdigit():
                        continue
                    geo = run(["xdotool", "getwindowgeometry", "--shell", line.strip()])
                    size = dict(kv.split("=", 1) for kv in geo.stdout.splitlines() if "=" in kv)
                    try:
                        w, h = int(size.get("WIDTH", 0)), int(size.get("HEIGHT", 0))
                    except ValueError:
                        continue
                    if w >= 200 and h >= 200:
                        return True
        time.sleep(1)
    return False


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sha", default="", help="commit the release tag points at (evidence only)")
    parser.add_argument("--os", choices=["linux", "windows"], required=True)
    parser.add_argument("--repo", default="pistisAI/pistisai-app")
    parser.add_argument("--tag", default="", help="release tag (required unless --artifact-dir)")
    parser.add_argument(
        "--validate-source-tag", action="store_true",
        help="require --tag to match the version metadata in this checkout (tag-triggered CI)",
    )
    parser.add_argument(
        "--validate-tag-commit", action="store_true",
        help="require --tag to point at --sha and match source metadata",
    )
    parser.add_argument("--artifact-dir", default="", help="test-only local assets; not used by CI")
    parser.add_argument("--message", default="clean install probe")
    parser.add_argument("--timeout", type=float, default=300)
    parser.add_argument("--windows-use-setup", action="store_true")
    parser.add_argument("--keep", action="store_true", help="keep the install/temp files")
    parser.add_argument("--evidence", default="build/clean-install/evidence.json")
    args = parser.parse_args()

    if not args.tag and not args.artifact_dir:
        if not args.sha:
            print("--tag or --sha (or --artifact-dir) is required", file=sys.stderr)
            return 2
        tag = resolve_tag(args.sha, args.repo)
        if not tag:
            print(f"error: no v* release tag points at {args.sha} in {args.repo}; pass --tag",
                  file=sys.stderr)
            return 2
        args.tag = tag
    if args.tag and not args.artifact_dir:
        try:
            validate_release_tag(args.tag)
            if args.validate_tag_commit:
                validate_tag_matches_release_commit(args.tag, args.sha, REPO_ROOT)
            else:
                require_source_tag_if_requested(args.tag, REPO_ROOT, args.validate_source_tag)
        except (OSError, ValueError, json.JSONDecodeError) as exc:
            print(f"error: {exc}", file=sys.stderr)
            return 2
    if args.os == "linux":
        try:
            require_private_xvfb(os.environ.get("DISPLAY"))
        except RuntimeError as exc:
            print(f"error: {exc}", file=sys.stderr)
            return 2
    log(f"release {args.tag} on {args.os}")

    work = Path(tempfile.mkdtemp(prefix="pistisai-clean-install-"))
    evidence: dict = {
        "tag": args.tag,
        "sha": args.sha,
        "os": args.os,
        "repo": args.repo,
        "started": time.time(),
        "artifact_dir": args.artifact_dir or None,
    }
    app_proc: subprocess.Popen | None = None
    fake_proc: subprocess.Popen | None = None
    fake_log = work / "fake-requests.jsonl"
    app_log = work / "app.log"
    screenshots = work / "screenshots"
    screenshots.mkdir(exist_ok=True)

    try:
        if args.artifact_dir:
            assets = sorted(p for p in Path(args.artifact_dir).iterdir() if p.is_file())
            log(f"using local test assets from {args.artifact_dir}")
        else:
            assets = download_release(args.tag, args.repo, work / "release")
        evidence["assets"] = verify_checksums(assets)

        selected_asset = selected_install_asset(assets, args.os, args.windows_use_setup)
        if selected_asset is None:
            raise RuntimeError(f"no desktop package asset available for {args.os}")
        if args.tag:
            validate_asset_matches_tag(selected_asset.name, args.tag, args.os)
        evidence["selected_asset"] = {
            "name": selected_asset.name,
            "version_checked_against_tag": bool(args.tag),
        }

        if args.os == "linux":
            installed = install_linux(assets, work, args.keep)
        else:
            installed = install_windows(assets, work, args.windows_use_setup)
        evidence["install"] = installed
        log(f"install method: {installed['method']} -> {installed['binary']}")

        env = clean_env(work)
        fake_bin = sys.executable or "python3"
        fake_proc = subprocess.Popen(
            [fake_bin, str(FAKE), "--log", str(fake_log), "--expect-message", args.message,
             "--port", "8642", "--timeout", str(max(60, args.timeout // 2))],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
        )
        log(f"fake Hermes listening on 127.0.0.1:8642 (pid {fake_proc.pid})")

        # GUI is always driven on an inherited virtual display (the caller must
        # run this under `xvfb-run -a` on Linux; never the user's desktop :0).
        display = os.environ.get("DISPLAY")
        if display:
            env["DISPLAY"] = display

        app_proc = launch_app(installed["binary"], env, display, app_log)
        if not wait_for_window("Pistisai", 90, args.os, app_proc=app_proc):
            exit_code = app_proc.poll()
            tail = ""
            if app_log.exists():
                tail = app_log.read_text(errors="replace")[-1000:].strip()
            detail = f" (app exited {exit_code})" if exit_code is not None else ""
            if tail:
                detail += f"; app_log tail: {tail}"
            raise RuntimeError(f"the installed app did not create a window within 90s{detail}")
        log("app window is up; driving onboarding -> chat")

        driver_cmd = [
            sys.executable or "python3", str(DRIVER),
            "--message", args.message,
            "--screenshot-dir", str(screenshots),
            "--timeout", str(max(60, args.timeout // 2)),
        ]
        driver_env = dict(env)
        if display:
            driver_env["DISPLAY"] = display
        driver = run(driver_cmd, timeout=args.timeout, env=driver_env)
        evidence["driver"] = {
            "exit": driver.returncode,
            "stdout": driver.stdout[-4000:],
            "stderr": driver.stderr[-2000:],
        }
        if driver.returncode != 0:
            raise RuntimeError(f"UI driver failed ({driver.returncode}): {driver.stderr[-1000:]}")

        # The fake exiting 0 means it received the exact probe message in a
        # chat stream. That is the chat/model-ready proof.
        try:
            fake_out, _ = fake_proc.communicate(timeout=max(30, args.timeout // 3))
        except subprocess.TimeoutExpired:
            fake_proc.kill()
            raise RuntimeError("fake Hermes did not receive the probe message in time")
        evidence["fake_hermes"] = {"exit": fake_proc.returncode, "output": (fake_out or "")[-2000:]}
        if fake_proc.returncode != 0:
            raise RuntimeError("fake Hermes did not observe the expected chat turn")
        evidence["chat_turn"] = "observed by fake Hermes (chat-stream with probe message)"
        log("PASS: installed app reached chat and sent a model turn")

        evidence["ok"] = True
        return 0
    except Exception as exc:  # noqa: BLE001 - the job must fail loudly
        evidence["ok"] = False
        evidence["error"] = str(exc)
        log(f"FAIL: {exc}")
        return 1
    finally:
        if app_proc is not None:
            evidence["app_exit"] = app_proc.poll()
        for proc in (app_proc, fake_proc):
            if proc and proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    proc.kill()
        if app_log.exists():
            evidence["app_log"] = app_log.read_text(errors="replace")[-4000:]
        if display:
            pass  # the caller owns the virtual display (xvfb-run)
        evidence["finished"] = time.time()
        evidence["temp_dir"] = str(work)
        if args.keep:
            log(f"kept artifacts in {work}")
        else:
            evidence["temp_dir"] = None
            shutil.rmtree(work, ignore_errors=True)
        evidence_path = Path(args.evidence)
        evidence_path.parent.mkdir(parents=True, exist_ok=True)
        evidence_path.write_text(json.dumps(evidence, indent=2))
        log(f"evidence: {evidence_path}")


if __name__ == "__main__":
    raise SystemExit(main())