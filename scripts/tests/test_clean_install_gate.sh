#!/usr/bin/env bash
# Regression tests for the #1638 clean-install gate: the published-artifact
# checksum verification, the missing-asset failure, and the documented entry
# point's usage/exit codes. No network, no release, no display.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WRAP="$ROOT/scripts/release/clean_install_test.sh"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail=0
expect_exit() {
  local name="$1" want="$2" got="$3"
  if [[ "$want" != "$got" ]]; then
    echo "FAIL [$name]: expected exit $want, got $got"
    fail=1
  else
    echo "ok [$name]: exit=$got"
  fi
}

# --- entry point: usage and argument validation (before any network) --------
"$WRAP" >"$TMP/noargs.out" 2>&1
expect_exit "no args exits 2" 2 "$?"

"$WRAP" deadbeef macos >"$TMP/bad-os.out" 2>&1
expect_exit "unknown os exits 2" 2 "$?"

"$WRAP" deadbeef linux --bogus >"$TMP/bad-flag.out" 2>&1
expect_exit "unknown option exits 2" 2 "$?"

"$WRAP" deadbeef linux --validate-tag-commit --bogus >"$TMP/bad-tag-option.out" 2>&1
expect_exit "tag commit validation option is parsed" 2 "$?"

if ! grep -q "Usage: clean_install_test.sh" "$TMP/noargs.out"; then
  echo "FAIL [usage text printed]: no usage line on stdout/stderr"
  fail=1
else
  echo "ok [usage text printed]"
fi

# --- real functions: checksum verification and the missing-asset failure ---
ROOT="$ROOT" WRAP="$WRAP" TMP="$TMP" python3 - <<'PY' || fail=1
import hashlib
import contextlib
import importlib.util
import io
import os
import pathlib
import subprocess
import sys

root = pathlib.Path(os.environ["ROOT"])
tmp = pathlib.Path(os.environ["TMP"])
spec = importlib.util.spec_from_file_location(
    "clean_install_test", root / "scripts/release/clean_install_test.py"
)
cit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cit)

# The defaults must resolve to this checkout, not to a parent directory.
if cit.REPO_ROOT != root:
    print(f"FAIL [default repo root]: {cit.REPO_ROOT} != {root}")
    sys.exit(1)
if cit.DRIVER != root / "scripts/release/ci/clean_install_driver.py":
    print(f"FAIL [default driver]: {cit.DRIVER}")
    sys.exit(1)
if cit.FAKE != root / "scripts/release/ci/fake_hermes.py":
    print(f"FAIL [default fake hermes]: {cit.FAKE}")
    sys.exit(1)
for path in (cit.REPO_ROOT, cit.DRIVER, cit.FAKE):
    if not path.exists():
        print(f"FAIL [default path exists]: {path}")
        sys.exit(1)
print("ok [defaults resolve to this checkout]")


def expect(label, fn, needle):
    try:
        fn()
    except Exception as exc:  # noqa: BLE001 - the assertion is the point
        if needle.lower() in str(exc).lower():
            print(f"ok [{label}]: {type(exc).__name__}: {exc}")
            return
        print(f"FAIL [{label}]: wrong error: {exc}")
        sys.exit(1)
    print(f"FAIL [{label}]: no error raised")
    sys.exit(1)


# A checksum sidecar that does not match the downloaded bytes must refuse.
asset = tmp / "Pistisai-Linux-x64.deb"
asset.write_bytes(b"not really a deb")
bad = tmp / "Pistisai-Linux-x64.deb.sha256"
bad.write_text("0" * 64 + "  Pistisai-Linux-x64.deb\n")
expect(
    "checksum mismatch refuses",
    lambda: cit.verify_checksums([asset]),
    "checksum mismatch",
)

# The correct sidecar passes and records the hash it was checked against.
good = tmp / "Pistisai-Linux-x64.AppImage"
good.write_bytes(b"payload")
(good.with_suffix(".AppImage.sha256")).write_text(
    hashlib.sha256(b"payload").hexdigest() + "  Pistisai-Linux-x64.AppImage\n"
)
records = cit.verify_checksums([good])
if len(records) != 1 or records[0]["verified_against"] != "Pistisai-Linux-x64.AppImage.sha256":
    print(f"FAIL [checksum match recorded]: {records}")
    sys.exit(1)
print("ok [checksum match recorded]: verified_against set")

# No Linux asset in the release must fail before any install attempt.
work = tmp / "work"
work.mkdir()
expect(
    "no Linux asset fails",
    lambda: cit.install_linux([], work, False),
    "no Linux desktop asset",
)

# A clean-install run must be tied to the version files in the checked-out
# source on a tag trigger, and the release tag must point at the tested commit.
version_root = tmp / "version-check"
(version_root / "assets").mkdir(parents=True)
(version_root / "pubspec.yaml").write_text("version: 1.2.3+4\n")
(version_root / "assets/version.json").write_text(
    '{"version":"1.2.3","build_number":"4"}\n'
)
if cit.validate_release_tag("v1.2.3+4") != "1.2.3":
    print("FAIL [release tag version parsed]: wrong version returned")
    sys.exit(1)
expect(
    "malformed release tag refuses",
    lambda: cit.validate_release_tag("v1.2.3"),
    "not vX.Y.Z+BUILD",
)
expect(
    "stale source tag refuses",
    lambda: cit.validate_tag_matches_source("v1.2.2+3", version_root),
    "does not match",
)
cit.validate_tag_matches_source("v1.2.3+4", version_root)
print("ok [matching release tag accepted]: v1.2.3+4")
expect(
    "tag commit check requires sha",
    lambda: cit.validate_tag_matches_release_commit("v1.2.3+4", "", root),
    "requires GITHUB_SHA",
)
subprocess.run(["git", "init", str(version_root)], check=True, capture_output=True)
subprocess.run(["git", "-C", str(version_root), "config", "user.name", "Clean Install Test"], check=True)
subprocess.run(["git", "-C", str(version_root), "config", "user.email", "test@example.com"], check=True)
subprocess.run(["git", "-C", str(version_root), "add", "pubspec.yaml", "assets/version.json"], check=True)
subprocess.run(["git", "-C", str(version_root), "commit", "-m", "test fixture"], check=True, capture_output=True)
subprocess.run(["git", "-C", str(version_root), "tag", "v1.2.3+4"], check=True)
fixture_sha = subprocess.run(
    ["git", "-C", str(version_root), "rev-parse", "HEAD"],
    check=True,
    capture_output=True,
    text=True,
).stdout.strip()
expect(
    "tag commit mismatch refuses",
    lambda: cit.validate_tag_matches_release_commit("v1.2.3+4", "0" * 40, version_root),
    "not tested commit",
)
cit.validate_tag_matches_release_commit("v1.2.3+4", fixture_sha, version_root)
print("ok [tag commit and source metadata match]")
old_root = cit.REPO_ROOT
old_argv = sys.argv[:]
cit.REPO_ROOT = version_root
sys.argv = [str(root / "scripts/release/clean_install_test.py"), "--os", "linux",
            "--tag", "v1.2.2+3", "--validate-source-tag"]
stderr = io.StringIO()
try:
    with contextlib.redirect_stderr(stderr):
        cli_exit = cit.main()
finally:
    cit.REPO_ROOT = old_root
    sys.argv = old_argv
if cli_exit != 2 or "does not match checked-out version metadata" not in stderr.getvalue():
    print(f"FAIL [CLI rejects stale source tag before network/display]: exit={cli_exit} {stderr.getvalue()}")
    sys.exit(1)
print("ok [CLI rejects stale source tag before network/display]")
expect(
    "stale artifact refuses",
    lambda: cit.validate_asset_matches_tag(
        "Pistisai-Linux-1.2.2-x86_64.AppImage", "v1.2.3+4"
    ),
    "does not match",
)
cit.validate_asset_matches_tag(
    "Pistisai-Linux-1.2.3-x86_64.AppImage", "v1.2.3+4"
)
cit.validate_asset_matches_tag("pistisai_1.2.3_amd64.deb", "v1.2.3+4")
cit.validate_asset_matches_tag("Pistisai-Windows-1.2.3-x64-portable.zip", "v1.2.3+4")
cit.validate_asset_matches_tag("Pistisai-Windows-1.2.3-x64-Setup.exe", "v1.2.3+4")
cit.validate_asset_matches_tag("Pistisai-Linux-1.2.3-x64.tar.gz", "v1.2.3+4")
cit.validate_asset_matches_tag("Pistisai-Linux-1.2.3-x86_64.AppImage.sha256", "v1.2.3+4")
print("ok [matching release assets accepted]: v1.2.3")
expect(
    "unversioned release asset refuses",
    lambda: cit.validate_asset_matches_tag("latest-linux.AppImage", "v1.2.3+4"),
    "no recognized versioned package name",
)

# Check that the selected package, not just an arbitrary asset name, is tied
# to the requested release tag before installation starts.
asset_dir = tmp / "versioned-assets"
asset_dir.mkdir()
for name, data in [
    ("pistisai_1.2.3_amd64.deb", b"deb"),
    ("Pistisai-Linux-1.2.2-x86_64.AppImage", b"appimage"),
    ("Pistisai-Windows-1.2.3-x64-portable.zip", b"zip"),
    ("Pistisai-Windows-1.2.3-x64-Setup.exe", b"installer"),
]:
    (asset_dir / name).write_bytes(data)
assets = sorted(asset_dir.iterdir())
selected = cit.selected_install_asset(assets, "linux")
cit.validate_asset_matches_tag(selected.name, "v1.2.3+4", "linux")
if selected.name != "pistisai_1.2.3_amd64.deb":
    print(f"FAIL [Linux selected asset]: {selected.name}")
    sys.exit(1)
print("ok [Linux selected asset version checked before install]: " + selected.name)
selected = cit.selected_install_asset(assets, "windows")
cit.validate_asset_matches_tag(selected.name, "v1.2.3+4", "windows")
if selected.name != "Pistisai-Windows-1.2.3-x64-portable.zip":
    print(f"FAIL [Windows selected asset]: {selected.name}")
    sys.exit(1)
print("ok [Windows selected asset version checked before install]: " + selected.name)

# The selected asset must match the package that each installer actually uses.
if cit.selected_linux_asset(assets) != cit.pick(assets, ["*amd64.deb", "*.deb"]):
    print("FAIL [Linux installer and version check select the same package]")
    sys.exit(1)
if cit.selected_windows_asset(assets) != cit.pick(assets, ["*portable*.zip", "*portable*.ZIP"]):
    print("FAIL [Windows installer and version check select the same package]")
    sys.exit(1)
print("ok [installers and version checks share asset selection]")

# Verify the guard against a controlled /proc fixture.
proc_root = tmp / "proc-fixture"
proc_root.mkdir()
xvfb_proc = proc_root / "321"
xvfb_proc.mkdir()
(xvfb_proc / "cmdline").write_bytes(b"/usr/bin/Xvfb\0:99\0-screen\0")
cit.require_private_xvfb(":99", proc_root)
print("ok [private Xvfb accepted]: :99")
expect(
    "live desktop display refuses",
    lambda: cit.require_private_xvfb(":0", proc_root),
    "not served by Xvfb",
)
expect(
    "remote display refuses",
    lambda: cit.require_private_xvfb("host.example:99", proc_root),
    "not a local private Xvfb",
)

# Linux GUI launches must receive an isolated X11 environment, even when the
# invoking agent inherited a live Wayland desktop session.
# `xvfb-run` supplies its own XAUTHORITY file; preserve that cookie rather than
# leaking the host authority or dropping the virtual display's cookie.
probe = tmp / "capture-app-env.sh"
probe.write_text(
    "#!/bin/sh\n"
    "printf '%s\\n' \"DISPLAY=$DISPLAY\" "
    "\"WAYLAND_DISPLAY=${WAYLAND_DISPLAY-}\" \"WAYLAND_SOCKET=${WAYLAND_SOCKET-}\" "
    "\"XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR-}\" "
    "\"DBUS_SESSION_BUS_ADDRESS=${DBUS_SESSION_BUS_ADDRESS-}\" "
    "\"XAUTHORITY=${XAUTHORITY-}\" "
    "\"GDK_BACKEND=${GDK_BACKEND-}\"\n"
)
probe.chmod(0o755)
launch_log = tmp / "app-env.log"
ambient = {
    "WAYLAND_DISPLAY": os.environ.get("WAYLAND_DISPLAY"),
    "WAYLAND_SOCKET": os.environ.get("WAYLAND_SOCKET"),
    "XDG_RUNTIME_DIR": os.environ.get("XDG_RUNTIME_DIR"),
    "DBUS_SESSION_BUS_ADDRESS": os.environ.get("DBUS_SESSION_BUS_ADDRESS"),
    "GDK_BACKEND": os.environ.get("GDK_BACKEND"),
}
try:
    os.environ.update({
        "WAYLAND_DISPLAY": "wayland-live-session",
        "WAYLAND_SOCKET": "live-wayland-socket",
        "XDG_RUNTIME_DIR": "/run/user/live-session",
        "DBUS_SESSION_BUS_ADDRESS": "unix:path=/run/user/live-session/bus",
        "GDK_BACKEND": "wayland",
        "XAUTHORITY": "/tmp/host-xauthority",
    })
    child_env = cit.clean_env(tmp / "isolated-child")
    child_env["XAUTHORITY"] = "/tmp/xvfb-run-xauthority"
    child_env.update({
        "DISPLAY": ":0",
        "WAYLAND_DISPLAY": "wayland-live-session",
        "WAYLAND_SOCKET": "live-wayland-socket",
        "XDG_RUNTIME_DIR": "/run/user/live-session",
        "DBUS_SESSION_BUS_ADDRESS": "unix:path=/run/user/live-session/bus",
        "SESSION_MANAGER": "local/live-session",
        "XAUTHORITY": "/tmp/xvfb-run-xauthority",
        "GDK_BACKEND": "wayland",
    })
    child = cit.launch_app(str(probe), child_env, ":99", launch_log)
    child.wait(timeout=10)
finally:
    for key, value in ambient.items():
        if value is None:
            os.environ.pop(key, None)
        else:
            os.environ[key] = value
observed = dict(line.split("=", 1) for line in launch_log.read_text().splitlines())
expected = {
    "DISPLAY": ":99",
    "WAYLAND_DISPLAY": "",
    "WAYLAND_SOCKET": "",
    "XDG_RUNTIME_DIR": "",
    "DBUS_SESSION_BUS_ADDRESS": "",
    "XAUTHORITY": "/tmp/xvfb-run-xauthority",
    "GDK_BACKEND": "x11",
}
if observed != expected:
    print(f"FAIL [isolated GUI environment]: expected {expected}, got {observed}")
    sys.exit(1)
print("ok [isolated GUI environment]: Wayland/desktop bus not inherited; X11 forced")

# The clean-install entry point must create its own isolated display even
# when the caller already has DISPLAY=:0 and a live Wayland session.
# It must reject a stale artifact version before attempting to install or run it.
stub_bin = tmp / "bin"
stub_bin.mkdir()
stub_xvfb = stub_bin / "xvfb-run"
stub_xvfb.write_text(
    "#!/usr/bin/env bash\n"
    "XAUTHORITY=\"$STUB_XAUTHORITY\"; export XAUTHORITY\n"
    "printf '%s\\n' \"DISPLAY=${DISPLAY-}\" \"WAYLAND_DISPLAY=${WAYLAND_DISPLAY-}\" "
    "\"WAYLAND_SOCKET=${WAYLAND_SOCKET-}\" \"XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR-}\" "
    "\"DBUS_SESSION_BUS_ADDRESS=${DBUS_SESSION_BUS_ADDRESS-}\" "
    "\"SESSION_MANAGER=${SESSION_MANAGER-}\" "
    "\"XAUTHORITY=${XAUTHORITY-}\" \"GDK_BACKEND=${GDK_BACKEND-}\" "
    "\"STUB_XAUTHORITY=${STUB_XAUTHORITY-}\" > \"$XVFB_ENV_CAPTURE\"\n"
    "while [[ $# -gt 0 ]]; do\n"
    "  case \"$1\" in\n"
    "    -a) shift ;;\n"
    "    -s) shift 2 ;;\n"
    "    *) break ;;\n"
    "  esac\n"
    "done\n"
    "DISPLAY=:99; export DISPLAY\n"
    "exec \"$@\"\n"
)
stub_xvfb.chmod(0o755)
stub_xdotool = stub_bin / "xdotool"
stub_xdotool.write_text("#!/usr/bin/env bash\nexit 0\n")
stub_xdotool.chmod(0o755)
stub_py = stub_bin / "python3"
stub_py.write_text(
    "#!/usr/bin/env bash\nprintf '%s\\n' \"$@\" > \"$STUB_ARGS\"\nexit 0\n"
)
stub_py.chmod(0o755)

args_file = tmp / "args.env"
env = {**os.environ, "PATH": f"{stub_bin}:{os.environ['PATH']}", "STUB_ARGS": str(args_file),
       "CLEAN_INSTALL_EVIDENCE_DIR": str(tmp / "ev"), "DISPLAY": ":0",
       "WAYLAND_DISPLAY": "wayland-live-session", "WAYLAND_SOCKET": "live-wayland-socket",
       "XDG_RUNTIME_DIR": "/run/user/live-session",
       "DBUS_SESSION_BUS_ADDRESS": "unix:path=/run/user/live-session/bus",
       "SESSION_MANAGER": "local/live-session", "XAUTHORITY": "/tmp/live-xauthority",
       "GDK_BACKEND": "wayland", "XVFB_ENV_CAPTURE": str(tmp / "xvfb-env.log"),
       "STUB_XAUTHORITY": "/tmp/xvfb-run-xauthority"}
proc = subprocess.run(
    [str(os.environ["WRAP"]), "deadbeef", "linux", "--tag", "v1.7.0+99",
     "--validate-tag-commit"],
    capture_output=True, text=True, env=env,
)
if proc.returncode != 0:
    print(f"FAIL [wrapper forwards tag]: exit={proc.returncode} {proc.stderr[-400:]}")
    sys.exit(1)
args = args_file.read_text()
if ("--tag" not in args or "v1.7.0+99" not in args or "--os" not in args
        or "linux" not in args or "--validate-tag-commit" not in args):
    print(f"FAIL [wrapper forwards tag]: args were:\n{args}")
    sys.exit(1)
print("ok [wrapper forwards tag/os]: " + " ".join(args.split()))
xvfb_env = dict(line.split("=", 1) for line in (tmp / "xvfb-env.log").read_text().splitlines())
if xvfb_env.get("XAUTHORITY") != env["STUB_XAUTHORITY"]:
    print(f"FAIL [wrapper preserves Xvfb cookie]: {xvfb_env.get('XAUTHORITY')}")
    sys.exit(1)
del xvfb_env["XAUTHORITY"]
xvfb_env.pop("STUB_XAUTHORITY", None)
if any(value for value in xvfb_env.values()):
    print(f"FAIL [wrapper isolates before Xvfb]: host display/session vars leaked: {xvfb_env}")
    sys.exit(1)
print("ok [wrapper isolates before Xvfb]: live display/session variables removed")

# wait_for_window must recognize "windows" (not just "nt") and fail fast when
# the app exits before creating a window.
class _DeadProc:
    def poll(self):
        return 127

if cit.wait_for_window("Pistisai", 5.0, "linux", app_proc=_DeadProc()) is not False:
    print("FAIL [wait_for_window early exit]: expected False for exited process")
    sys.exit(1)
print("ok [wait_for_window fails fast on exited process]")

src = (root / "scripts/release/clean_install_test.py").read_text()
if 'if os_name in ("nt", "windows"):' not in src or "ctypes.WINFUNCTYPE" not in src:
    print("FAIL [wait_for_window windows dispatch]: expected windows/nt check with WINFUNCTYPE")
    sys.exit(1)
print("ok [wait_for_window supports windows with WINFUNCTYPE]")
PY

# --- the workflow provisions every tool the driver requires ----------------
# The driver exits 2 without xdotool/import/tesseract on Linux and tesseract
# on Windows. A workflow that installs the app but omits those tools would
# gate a release that can never pass, so pin the provisioning here.
WORKFLOW="$ROOT/.github/workflows/clean-install.yml"

# Print the run block of a named step inside a named job. The workflow uses
# `run: |` block scalars; comments are stripped before matching so a commented
# out package cannot satisfy the check.
job_step_run() {
  awk -v job="$1" -v want="$2" '
    $0 ~ "^  " job ":" { injob = 1; next }
    injob && /^  [A-Za-z0-9_-]+:/ { injob = 0 }
    injob && /^[[:space:]]*- name:/ {
      is = ($0 ~ ("- name:[[:space:]]*" want "[[:space:]]*$"))
      inrun = 0
      next
    }
    injob && is && /^[[:space:]]*run:[[:space:]]*\|/ { inrun = 1; next }
    injob && is && inrun { print }
  ' "$WORKFLOW"
}

strip_comments() { sed -E 's/[[:space:]]#.*$//'; }

linux_run="$(job_step_run linux "Provision toolchain")"
windows_run="$(job_step_run windows "Provision toolchain")"
if [[ -z "$linux_run" || -z "$windows_run" ]]; then
  echo "FAIL [workflow provision step per job]: missing or empty"
  fail=1
else
  echo "ok [workflow provision step per job]"
fi

linux_check="$(printf '%s\n' "$linux_run" | strip_comments)"
for pkg in xvfb xdotool tesseract-ocr imagemagick; do
  if grep -qE "(^|[[:space:]])${pkg}([[:space:]]|$)" <<<"$linux_check"; then
    echo "ok [linux provision installs $pkg]"
  else
    echo "FAIL [linux provision installs $pkg]"
    fail=1
  fi
done

windows_check="$(printf '%s\n' "$windows_run" | strip_comments)"
if grep -qiE "choco install tesseract" <<<"$windows_check" \
   && grep -q "GITHUB_PATH" <<<"$windows_check" \
   && grep -q "tesseract --version" <<<"$windows_check"; then
  echo "ok [windows provision installs tesseract and verifies it on PATH]"
else
  echo "FAIL [windows provision installs tesseract and verifies it on PATH]"
  fail=1
fi

linux_clean="$(job_step_run linux "Clean install from the published artifact")"
windows_clean="$(job_step_run windows "Clean install from the published artifact")"
if ! grep -q -- "--validate-tag-commit" <<<"$linux_clean" || ! grep -q -- "--validate-tag-commit" <<<"$windows_clean"; then
  echo "FAIL [release-tag runs validate tag commit in both OS legs]"
  fail=1
else
  echo "ok [release-tag runs validate tag commit in both OS legs]"
fi
if ! grep -qE "^[[:space:]]*shell:[[:space:]]*bash[[:space:]]*$" "$WORKFLOW"; then
  echo "FAIL [Windows Bash workflow step declares Bash shell]"
  fail=1
else
  echo "ok [Windows Bash workflow step declares Bash shell]"
fi

# AC4: neither a continue-on-error nor a path filter may leave the leg
# unsatisfied or skipped. Comments are stripped so the header note that says
# "no continue-on-error" does not count as a key.
workflow_no_comments="$(strip_comments < "$WORKFLOW")"
if grep -qE "^[[:space:]]*continue-on-error:" <<<"$workflow_no_comments"; then
  echo "FAIL [no continue-on-error]"
  fail=1
else
  echo "ok [no continue-on-error]"
fi
if grep -qE "^[[:space:]]*paths:" <<<"$workflow_no_comments"; then
  echo "FAIL [no path filter]"
  fail=1
else
  echo "ok [no path filter]"
fi

if [[ "$fail" -ne 0 ]]; then
  echo "test_clean_install_gate: FAILED"
  exit 1
fi
echo "test_clean_install_gate: PASSED"