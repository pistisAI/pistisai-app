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

if ! grep -q "Usage: clean_install_test.sh" "$TMP/noargs.out"; then
  echo "FAIL [usage text printed]: no usage line on stdout/stderr"
  fail=1
else
  echo "ok [usage text printed]"
fi

# --- real functions: checksum verification and the missing-asset failure ---
ROOT="$ROOT" WRAP="$WRAP" TMP="$TMP" python3 - <<'PY' || fail=1
import hashlib
import importlib.util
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

# The documented entry point forwards the tag and reaches the python tool:
# a stub `python3` on PATH proves the argument shape without running a release.
stub_bin = tmp / "bin"
stub_bin.mkdir()
stub_py = stub_bin / "python3"
stub_py.write_text(
    "#!/usr/bin/env bash\nprintf '%s\\n' \"$@\" > \"$STUB_ARGS\"\nexit 0\n"
)
stub_py.chmod(0o755)
args_file = tmp / "args.env"
env = {**os.environ, "PATH": f"{stub_bin}:{os.environ['PATH']}", "STUB_ARGS": str(args_file),
       "CLEAN_INSTALL_EVIDENCE_DIR": str(tmp / "ev"), "DISPLAY": ":99"}
proc = subprocess.run(
    [str(os.environ["WRAP"]), "deadbeef", "linux", "--tag", "v1.7.0+99"],
    capture_output=True, text=True, env=env,
)
if proc.returncode != 0:
    print(f"FAIL [wrapper forwards tag]: exit={proc.returncode} {proc.stderr[-400:]}")
    sys.exit(1)
args = args_file.read_text()
if "--tag" not in args or "v1.7.0+99" not in args or "--os" not in args or "linux" not in args:
    print(f"FAIL [wrapper forwards tag]: args were:\n{args}")
    sys.exit(1)
print("ok [wrapper forwards tag/os]: " + " ".join(args.split()))
PY

if [[ "$fail" -ne 0 ]]; then
  echo "test_clean_install_gate: FAILED"
  exit 1
fi
echo "test_clean_install_gate: PASSED"