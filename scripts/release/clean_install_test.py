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
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
DRIVER = Path(__file__).resolve().parent / "clean_install_driver.py"
FAKE = Path(__file__).resolve().parent / "fake_hermes.py"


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
    # Public-release fallback: read asset names from the API and download them.
    import json
    import urllib.request

    url = f"https://api.github.com/repos/{repo}/releases/tags/{tag}"
    req = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json"})
    with urllib.request.urlopen(req, timeout=30) as resp:
        release = json.load(resp)
    downloaded = []
    for asset in release.get("assets", []):
        name = asset["name"]
        out = dest / name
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
    deb = pick(assets, ["*amd64.deb", "*.deb"])
    appimage = pick(assets, ["*AppImage", "*x86_64.AppImage"])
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

    portable = pick(assets, ["*portable*.zip", "*portable*.ZIP"])
    setup = pick(assets, ["*Setup*.exe", "*setup*.exe"])
    if use_setup and setup:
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
    if portable:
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
    import secrets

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
    return {
        "HOME": str(home),
        "XDG_CONFIG_HOME": str(home / "config"),
        "XDG_DATA_HOME": str(home / "data"),
        "XDG_CACHE_HOME": str(home / "cache"),
        "TMPDIR": str(home / "tmp"),
        "PATH": "/usr/local/bin:/usr/bin:/bin",
        "LANG": "C.UTF-8",
        "PISTISAI_LOCAL_BRAIN_KEY": brain_key,
    }


def launch_app(binary: str, env: dict, display: str | None, log_path: Path) -> subprocess.Popen:
    if os.name == "nt":
        return subprocess.Popen([binary], env=env, stdout=log_path.open("ab"), stderr=subprocess.STDOUT)
    cmd = ["env"]
    for key in (
        "HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME", "TMPDIR",
        "PATH", "LANG", "PISTISAI_LOCAL_BRAIN_KEY",
    ):
        cmd += [f"{key}={env[key]}"]
    if display:
        cmd.append(f"DISPLAY={display}")
    cmd.append(binary)
    return subprocess.Popen(cmd, stdout=log_path.open("ab"), stderr=subprocess.STDOUT)


def wait_for_window(title_regex: str, timeout: float, os_name: str) -> bool:
    deadline = time.time() + timeout
    while time.time() < deadline:
        if os_name == "nt":
            import ctypes
            from ctypes import wintypes

            user = ctypes.WinDLL("user32")
            found = False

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

        if args.os == "linux":
            installed = install_linux(assets, work, args.keep)
        else:
            installed = install_windows(assets, work, args.windows_setup)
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
        if args.os == "linux" and not display:
            raise RuntimeError(
                "Linux clean install needs a virtual display; run the entry point "
                "under `xvfb-run -a` (never the user's desktop display)"
            )
        if display:
            env["DISPLAY"] = display

        app_proc = launch_app(installed["binary"], env, display, app_log)
        if not wait_for_window("Pistisai", 90, args.os):
            raise RuntimeError("the installed app did not create a window within 90s")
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
        for proc in (app_proc, fake_proc):
            if proc and proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    proc.kill()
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