#!/usr/bin/env bash
# Brand naming check for a built Linux bundle + AppImage.
#
#   ./scripts/ci/brand_naming_check.sh <bundle_dir> <dist_dir>
#
# Exits non-zero unless every observable artifact carries the brand's binary
# name, icon basename, desktop filename, product name, and artifact prefix —
# not the upstream `pistisai` literals. This is the assertion the CI leg in
# .github/workflows/build-desktop.yml runs after a brand bake + Linux build
# + AppImage, so a regression in `tool/brand_emit.dart`,
# `linux/CMakeLists.txt`, or `scripts/packaging/build_appimage.sh` that
# drops the brand values surfaces here before the release ships (#1586).
#
# Arguments:
#   <bundle_dir>   Path to the Flutter Linux bundle directory
#                  (the directory that contains the executable, data/, lib/).
#                  Defaults to `build/linux/x64/release/bundle`.
#   <dist_dir>     Path to the AppImage output directory.
#                  Defaults to `dist/linux`. When the directory does not
#                  exist (no AppImage was built yet), the AppImage-related
#                  checks are skipped — useful for local sanity runs that
#                  only want to verify the bundle.

set -euo pipefail

# Defaults documented here mirror the upstream literals in
# `scripts/packaging/build_appimage.sh` so a developer who runs the check
# before running `bash tool/brand.sh` still gets a meaningful pass for the
# upstream product. The CI leg always runs the bake first, so the
# cmake include in the tree drives these checks.
BRAND_BINARY_NAME="${BRAND_BINARY_NAME:-pistisai}"
BRAND_DESKTOP_FILE_NAME="${BRAND_DESKTOP_FILE_NAME:-pistisai.desktop}"
BRAND_ICON_NAME="${BRAND_ICON_NAME:-pistisai}"
BRAND_PRODUCT_NAME="${BRAND_PRODUCT_NAME:-Pistisai}"
BRAND_ARTIFACT_PREFIX="${BRAND_ARTIFACT_PREFIX:-Pistisai}"
BRAND_URL_SCHEME="${BRAND_URL_SCHEME:-pistisai}"

# If the bake generated brand_config.cmake, prefer those values so the
# check reflects the actual bake even when the env vars were not exported.
# Parsing here is intentionally simple — the cmake include only carries
# `set(BRAND_FOO "bar")` lines, so a per-variable `sed` extracts the
# value without the brittleness of in-line `${var#pattern}` parsing.
CMAKE_FILE="linux/runner/brand_config.cmake"
if [[ -f "$CMAKE_FILE" ]]; then
  _cmake_value() {
    # Echo the value of `set(BRAND_<UPPER> "...")` from the cmake include.
    # Returns empty if the variable is absent so the default above stays.
    local key="$1"
    sed -nE "s/^set\\(${key} \"(.*)\"\\)\$/\\1/p" "$CMAKE_FILE" | head -n1
  }
  v="$(_cmake_value BRAND_BINARY_NAME)";        [[ -n "$v" ]] && BRAND_BINARY_NAME="$v"
  v="$(_cmake_value BRAND_DESKTOP_FILE_NAME)";  [[ -n "$v" ]] && BRAND_DESKTOP_FILE_NAME="$v"
  v="$(_cmake_value BRAND_ICON_NAME)";          [[ -n "$v" ]] && BRAND_ICON_NAME="$v"
  v="$(_cmake_value BRAND_PRODUCT_NAME)";       [[ -n "$v" ]] && BRAND_PRODUCT_NAME="$v"
  v="$(_cmake_value BRAND_ARTIFACT_PREFIX)";    [[ -n "$v" ]] && BRAND_ARTIFACT_PREFIX="$v"
  v="$(_cmake_value BRAND_URL_SCHEME)";         [[ -n "$v" ]] && BRAND_URL_SCHEME="$v"
  unset -f _cmake_value
fi

# The bundle directory itself is `build/linux/x64/release/bundle/`; only the
# executable inside it is brand-named. The default fallback (no args)
# targets the Flutter Linux build output directly.
BUNDLE_DIR="${1:-build/linux/x64/release/bundle}"
DIST_DIR="${2:-dist/linux}"

failures=0
fail() {
  echo "::error::brand_naming_check: $1" >&2
  failures=$((failures + 1))
}

# 1. Bundle's executable must be named from the brand.
if [[ ! -d "$BUNDLE_DIR" ]]; then
  fail "bundle directory not found: $BUNDLE_DIR"
else
  if [[ ! -x "$BUNDLE_DIR/$BRAND_BINARY_NAME" ]]; then
    fail "expected bundle executable '$BRAND_BINARY_NAME' missing or not executable at $BUNDLE_DIR/$BRAND_BINARY_NAME"
  else
    echo "✓ bundle executable: $BUNDLE_DIR/$BRAND_BINARY_NAME"
  fi
fi

# 2. AppImage artifact exists and its filename contains the brand artifact
#    prefix. Skip silently when no AppImage was built — local sanity runs
#    do not always go through `build_appimage.sh`.
appimage_path=""
if [[ -d "$DIST_DIR" ]]; then
  # Pick the most recently modified AppImage in dist/. The newest file is
  # the artifact this build produced; older leftovers from a previous
  # brand would otherwise pass a stale check.
  appimage_path="$(find "$DIST_DIR" -maxdepth 1 -type f -name '*.AppImage' -printf '%T@ %p\n' 2>/dev/null | sort -rn | head -1 | awk '{print $2}')"
  if [[ -z "$appimage_path" ]]; then
    fail "no .AppImage file found in $DIST_DIR"
  elif [[ "$appimage_path" != *"$BRAND_ARTIFACT_PREFIX"* ]]; then
    fail "AppImage filename '$appimage_path' does not contain brand artifact prefix '$BRAND_ARTIFACT_PREFIX'"
  else
    echo "✓ AppImage filename carries artifact prefix: $(basename "$appimage_path")"
  fi
fi

# 3. Inside the AppImage squashfs, the desktop entry's Name=, Exec=, and
#    Icon= lines must carry the brand values. Extract to a temp dir, then
#    assert. `--appimage-extract` writes squashfs-root next to wherever
#    the AppImage lives, so we cd to the temp dir and pass the AppImage by
#    absolute path (a relative path would resolve under the temp dir).
if [[ -n "$appimage_path" && -x "$appimage_path" ]]; then
  extract_dir="$(mktemp -d)"
  abs_appimage="$(cd "$(dirname "$appimage_path")" && pwd)/$(basename "$appimage_path")"
  (
    cd "$extract_dir"
    APPIMAGE_EXTRACT_AND_RUN=1 "$abs_appimage" --appimage-extract >/dev/null 2>&1 || true
  )
  desktop_files=( "$extract_dir"/squashfs-root/*.desktop )
  if [[ ! -e "${desktop_files[0]:-}" ]]; then
    fail "no .desktop file extracted from $appimage_path"
  else
    desktop_path="${desktop_files[0]}"
    name_value="$(awk -F= '/^Name=/{print $2; exit}' "$desktop_path" || true)"
    exec_value="$(awk -F= '/^Exec=/{print $2; exit}' "$desktop_path" | awk '{print $1}' || true)"
    icon_value="$(awk -F= '/^Icon=/{print $2; exit}' "$desktop_path" || true)"
    # The MimeType line binds `<brand>://...` to this launcher. Without it
    # the AppImage installs as a desktop entry but xdg-mime does not
    # register the URL scheme, so `<brand>://...` opens nothing while the
    # upstream scheme still does — the exact regression filed in #1598.
    mime_value="$(awk -F= '/^MimeType=/{print $2; exit}' "$desktop_path" || true)"
    if [[ "$name_value" != "$BRAND_PRODUCT_NAME" ]]; then
      fail "desktop Name=$name_value does not match BRAND_PRODUCT_NAME=$BRAND_PRODUCT_NAME"
    else
      echo "✓ desktop Name=$name_value"
    fi
    if [[ "$exec_value" != "$BRAND_BINARY_NAME" ]]; then
      fail "desktop Exec=$exec_value does not match BRAND_BINARY_NAME=$BRAND_BINARY_NAME"
    else
      echo "✓ desktop Exec=$exec_value"
    fi
    if [[ "$icon_value" != "$BRAND_ICON_NAME" ]]; then
      fail "desktop Icon=$icon_value does not match BRAND_ICON_NAME=$BRAND_ICON_NAME"
    else
      echo "✓ desktop Icon=$icon_value"
    fi
    expected_mime="x-scheme-handler/$BRAND_URL_SCHEME;"
    if [[ "$mime_value" != "$expected_mime" ]]; then
      fail "desktop MimeType=$mime_value does not match MimeType=$expected_mime"
    else
      echo "✓ desktop MimeType=$mime_value"
    fi
  fi
  rm -rf "$extract_dir"
fi

if [[ "$failures" -ne 0 ]]; then
  echo "brand_naming_check: $failures failure(s)" >&2
  exit 1
fi
echo "brand_naming_check: every observable artifact carries the brand values."
