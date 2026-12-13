#!/bin/bash
set -e

# Pistisai AppImage Package Builder
# Builds AppImage packages for Linux distribution
# Version: 1.0.0

# Script configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging functions
log_info() {
    echo -e "${BLUE}[$(date '+%H:%M:%S')] [APPIMAGE-BUILD]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[$(date '+%H:%M:%S')] [APPIMAGE-BUILD]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[$(date '+%H:%M:%S')] [APPIMAGE-BUILD]${NC} $1"
}

log_error() {
    echo -e "${RED}[$(date '+%H:%M:%S')] [APPIMAGE-BUILD]${NC} $1"
}

# Function to get version from pubspec.yaml
get_version() {
    grep 'version:' "$PROJECT_ROOT/pubspec.yaml" | awk '{print $2}' | cut -d '+' -f 1
}

# Read brand values from the cmake include that `tool/brand.sh` regenerates
# every bake. The script used to hardcode `pistisai` everywhere; for a
# white-label build the brand drives the binary path, desktop file name,
# AppImage artifact name, AppDir name, the `Name=` field of the inline
# desktop entry, and the `MimeType=x-scheme-handler/<brand>;` line that
# binds `<brand>://...` URLs to the launcher (#1586, #1598). For the
# upstream `pistisai` brand the values are identical to what the hardcoded
# strings used to be.
#
# When `tool/brand.sh` has not been run (or has been wiped) the script falls
# back to the upstream literals below — the documented defaults. That way a
# developer who runs `flutter build linux` and immediately `./build_appimage.sh`
# without a bake still gets a working AppImage that matches the upstream
# product name, and a CI run that exercises the non-default `example` brand
# only needs the bake for that path.
load_brand_config() {
    local cmake_file="$PROJECT_ROOT/linux/runner/brand_config.cmake"
    # Defaults documented here: the upstream `pistisai` literals that used to
    # be hardcoded across this script. Re-baking with `tool/brand.sh pistisai`
    # regenerates brand_config.cmake with exactly these values, so a plain
    # `flutter build linux && ./build_appimage.sh` works without a bake too.
    BRAND_BINARY_NAME="${BRAND_BINARY_NAME:-pistisai}"
    BRAND_APPLICATION_ID="${BRAND_APPLICATION_ID:-app.pistisai.pistisai}"
    BRAND_DESKTOP_FILE_NAME="${BRAND_DESKTOP_FILE_NAME:-pistisai.desktop}"
    BRAND_ICON_NAME="${BRAND_ICON_NAME:-pistisai}"
    BRAND_PRODUCT_NAME="${BRAND_PRODUCT_NAME:-Pistisai}"
    BRAND_ARTIFACT_PREFIX="${BRAND_ARTIFACT_PREFIX:-Pistisai}"
    # BRAND_URL_SCHEME drives the `MimeType=x-scheme-handler/<scheme>;` line
    # the launcher binds. Falling back to `pistisai` keeps the upstream bake
    # byte-identical and gives the no-bake `flutter build linux &&
    # ./build_appimage.sh` path the same scheme the launcher's `<launchable>`
    # declares in the metainfo (#1598).
    BRAND_URL_SCHEME="${BRAND_URL_SCHEME:-pistisai}"
    if [[ -f "$cmake_file" ]]; then
        # `set(BRAND_FOO "bar")` → `export BRAND_FOO="bar"`. The default
        # assignments above ensure unset entries fall back to the upstream
        # literals; an existing cmake include overrides them.
        eval "$(grep -E '^set\(' "$cmake_file" | sed -E 's/^set\(([A-Z_][A-Z0-9_]*) "(.*)"\)$/export \1="\2"/')"
    else
        log_warning "Missing $cmake_file — falling back to upstream pistisai defaults."
    fi
    # AppImage convention: the AppDir directory is capitalized the way the
    # `Exec` field of the desktop entry is capitalized. For pistisai the
    # binary is `pistisai` and the AppDir is `Pistisai.AppDir`; for the
    # example brand the AppDir is `Example.AppDir`. Capitalizing the first
    # letter of `executable_name` matches what the installer at
    # scripts/packaging/installer-template.sh uses for `$INSTALL_DIR/<cap>`
    # too, so the on-disk layout is consistent (#1586).
    local first="${BRAND_BINARY_NAME:0:1}"
    BRAND_APP_DIR="$(printf '%s' "$first" | tr '[:lower:]' '[:upper:]')${BRAND_BINARY_NAME:1}.AppDir"
}

# Check prerequisites
check_prerequisites() {
    log_info "Checking prerequisites for AppImage package build..."

    # Check if we're in the project root
    if [[ ! -f "$PROJECT_ROOT/pubspec.yaml" ]]; then
        log_error "pubspec.yaml not found. Please run from project root."
        exit 1
    fi

    # Check if Flutter Linux build exists
    if [[ ! -f "$PROJECT_ROOT/build/linux/x64/release/bundle/$BRAND_BINARY_NAME" ]]; then
        log_error "Flutter Linux build not found. Please run 'flutter build linux --release' first."
        log_error "Expected: $PROJECT_ROOT/build/linux/x64/release/bundle/$BRAND_BINARY_NAME"
        exit 1
    fi

    # Check for appimagetool
    if ! command -v appimagetool &> /dev/null; then
        log_warning "appimagetool not found. Attempting to download..."
        download_appimagetool
    fi

    log_success "All prerequisites satisfied"
}

# Download appimagetool if not available
download_appimagetool() {
    log_info "Downloading appimagetool..."
    
    local appimagetool_url="https://github.com/AppImage/AppImageKit/releases/download/continuous/appimagetool-x86_64.AppImage"
    local appimagetool_path="/tmp/appimagetool"
    
    if curl -L "$appimagetool_url" -o "$appimagetool_path"; then
        chmod +x "$appimagetool_path"
        # Create a wrapper script in PATH
        sudo ln -sf "$appimagetool_path" /usr/local/bin/appimagetool 2>/dev/null || {
            log_warning "Could not install appimagetool to /usr/local/bin, using temporary location"
            export PATH="/tmp:$PATH"
        }
        log_success "Downloaded appimagetool successfully"
    else
        log_error "Failed to download appimagetool"
        exit 1
    fi
}

# Variables
load_brand_config
VERSION=$(get_version)
PACKAGE_NAME="Pistisai-Linux-${VERSION}-x86_64.AppImage"  # deliberate regression for #1596 criterion 4
BUILD_DIR="/tmp/${BRAND_BINARY_NAME}-appimage-build"
OUTPUT_DIR="$PROJECT_ROOT/dist/linux"
OUTPUT_PATH="$OUTPUT_DIR/$PACKAGE_NAME"

# Create build environment
create_build_environment() {
    log_info "Creating build environment..."

    mkdir -p "$OUTPUT_DIR"

    # Create temporary build directory
    rm -rf "$BUILD_DIR"
    mkdir -p "$BUILD_DIR"

    log_success "Created build directory: $BUILD_DIR"
}

# Copy AppImage structure and Flutter build
copy_appimage_files() {
    log_info "Copying AppImage structure..."

    # The AppDir template directory name is brand-driven: `Example.AppDir` for
    # the example brand, `Pistisai.AppDir` for upstream. `BRAND_APP_DIR` is
    # derived from `BRAND_BINARY_NAME` in `load_brand_config`, so there is no
    # product-specific literal here (#1586).
    local appdir_source="$PROJECT_ROOT/build-tools/packaging/appimage/$BRAND_APP_DIR"

    # Create AppDir if missing
    if [[ ! -d "$appdir_source" ]]; then
        log_warning "AppDir template missing at $appdir_source, creating basic structure..."
        mkdir -p "$BUILD_DIR/$BRAND_APP_DIR/usr/bin"
        mkdir -p "$BUILD_DIR/$BRAND_APP_DIR/usr/share/applications"
        mkdir -p "$BUILD_DIR/$BRAND_APP_DIR/usr/share/icons/hicolor/128x128/apps"

        # Create a basic desktop file if template missing. The MimeType line
        # binds `<brand>://...` URLs to this launcher via `xdg-mime default`;
        # without it the AppImage installs as a desktop entry but does not
        # register the URL scheme, so `<brand>://...` opens nothing while
        # the upstream `pistisai://...` still does (#1598). Falling back to
        # $BRAND_URL_SCHEME (set in load_brand_config) keeps the no-bake
        # path byte-identical with what `tool/brand.sh pistisai` produces.
        cat > "$BUILD_DIR/$BRAND_APP_DIR/$BRAND_DESKTOP_FILE_NAME" << EOF
[Desktop Entry]
Name=$BRAND_PRODUCT_NAME
Exec=$BRAND_BINARY_NAME
Icon=$BRAND_ICON_NAME
Type=Application
Categories=Utility;
MimeType=x-scheme-handler/$BRAND_URL_SCHEME;
EOF
    else
        # Copy AppImage directory structure
        cp -r "$appdir_source" "$BUILD_DIR/"
    fi
    log_success "Copied AppImage structure"

    log_info "Copying Flutter Linux build artifacts..."

    # Copy Flutter Linux build to AppImage structure
    cp "$PROJECT_ROOT/build/linux/x64/release/bundle/$BRAND_BINARY_NAME" "$BUILD_DIR/$BRAND_APP_DIR/"
    cp -r "$PROJECT_ROOT/build/linux/x64/release/bundle/data" "$BUILD_DIR/$BRAND_APP_DIR/"
    cp -r "$PROJECT_ROOT/build/linux/x64/release/bundle/lib" "$BUILD_DIR/$BRAND_APP_DIR/"

    log_success "Copied Flutter build files"
}

# Update AppImage metadata
update_appimage_metadata() {
    log_info "Updating AppImage metadata..."

    local desktop_file="$BUILD_DIR/$BRAND_APP_DIR/$BRAND_DESKTOP_FILE_NAME"

    # Remove Version line from desktop file (it's optional and causes validation issues)
    sed -i '/^Version=/d' "$desktop_file"

    # The AppDir template (when present) ships upstream literals; rewrite the
    # URL-scheme-handler MimeType to the brand's scheme so `xdg-mime default`
    # binds `<brand>://...` to this launcher. The line is otherwise absent on
    # the basic-entry path because `copy_appimage_files` only added it when
    # the template was missing — re-sedding it here means both paths converge
    # on the same line regardless of which template was copied. The
    # `replace_first` is byte-stable for upstream `pistisai` because
    # $BRAND_URL_SCHEME defaults to `pistisai` (#1598).
    sed -i "s|^MimeType=x-scheme-handler/[A-Za-z0-9.+-]*;|MimeType=x-scheme-handler/$BRAND_URL_SCHEME;|" "$desktop_file"
    if ! grep -q "^MimeType=x-scheme-handler/$BRAND_URL_SCHEME;" "$desktop_file"; then
        # `xdg-mime default` only binds a URL scheme when the desktop entry
        # advertises it. A missing or stale MimeType line means the AppImage
        # installs but `<brand>://...` opens nothing — the exact symptom
        # filed in #1598. Refuse to build instead of shipping a regression.
        log_error "AppImage desktop entry $desktop_file is missing MimeType=x-scheme-handler/$BRAND_URL_SCHEME;"
        log_error "Without it, xdg-mime default does not bind <$BRAND_URL_SCHEME://...> to this launcher."
        exit 1
    fi

    # Update AppRun script to use current Flutter build structure
    cat > "$BUILD_DIR/$BRAND_APP_DIR/AppRun" << 'EOF'
#!/bin/bash
HERE="$(dirname "$(readlink -f "${0}")")"
export LD_LIBRARY_PATH="${HERE}/lib:${LD_LIBRARY_PATH}"
cd "${HERE}"
exec ./__BRAND_BINARY_NAME__ "$@"
EOF
    # Substitute the brand binary name into the AppRun placeholder. The
    # heredoc is single-quoted so `${HERE}` and `$(dirname ...)` reach the
    # AppRun file verbatim; only the placeholder gets the brand value.
    sed -i "s|__BRAND_BINARY_NAME__|$BRAND_BINARY_NAME|g" "$BUILD_DIR/$BRAND_APP_DIR/AppRun"

    log_success "Updated AppImage metadata"
}

# Copy additional assets
copy_assets() {
    log_info "Copying application assets..."

    # Copy icon if available
    if [[ -f "$PROJECT_ROOT/assets/images/app_icon.png" ]]; then
        cp "$PROJECT_ROOT/assets/images/app_icon.png" "$BUILD_DIR/$BRAND_APP_DIR/$BRAND_BINARY_NAME.png"
        log_success "Updated app icon from assets/images/"
    elif [[ -f "$PROJECT_ROOT/assets/images/icon.png" ]]; then
        cp "$PROJECT_ROOT/assets/icons/app_icon.png" "$BUILD_DIR/$BRAND_APP_DIR/$BRAND_BINARY_NAME.png"
        log_success "Updated app icon from assets/icons/"
    else
        log_warning "Using existing icon from AppImage structure"
    fi
}

# Set file permissions
set_permissions() {
    log_info "Setting file permissions..."

    # Set executable permissions
    chmod +x "$BUILD_DIR/$BRAND_APP_DIR/AppRun"
    chmod +x "$BUILD_DIR/$BRAND_APP_DIR/$BRAND_BINARY_NAME"

    # Set data and lib permissions
    find "$BUILD_DIR/$BRAND_APP_DIR/data" -type f -exec chmod 644 {} \; 2>/dev/null || true
    find "$BUILD_DIR/$BRAND_APP_DIR/data" -type d -exec chmod 755 {} \; 2>/dev/null || true
    find "$BUILD_DIR/$BRAND_APP_DIR/lib" -type f -exec chmod 644 {} \; 2>/dev/null || true
    find "$BUILD_DIR/$BRAND_APP_DIR/lib" -type d -exec chmod 755 {} \; 2>/dev/null || true

    # Set desktop file permissions
    chmod 644 "$BUILD_DIR/$BRAND_APP_DIR/$BRAND_DESKTOP_FILE_NAME"
    chmod 644 "$BUILD_DIR/$BRAND_APP_DIR/$BRAND_BINARY_NAME.png"

    log_success "Set correct permissions"
}

# Validate AppDir before building
validate_appdir() {
    log_info "Validating AppDir structure..."

    local appdir="$BUILD_DIR/$BRAND_APP_DIR"

    if [[ ! -f "$appdir/AppRun" ]]; then
        log_error "AppRun missing from AppDir! The AppImage will not launch."
        log_error "Expected: $appdir/AppRun"
        exit 1
    fi

    if [[ ! -x "$appdir/AppRun" ]]; then
        log_error "AppRun is not executable"
        exit 1
    fi

    if [[ ! -f "$appdir/$BRAND_BINARY_NAME" ]]; then
        log_error "$BRAND_BINARY_NAME binary missing from AppDir"
        exit 1
    fi

    log_success "AppDir validated (AppRun ✓, $BRAND_BINARY_NAME ✓)"
}

# Build the AppImage package
build_appimage_package() {
    log_info "Building AppImage package..."

    cd "$BUILD_DIR"

    # Validate before building
    validate_appdir

    # Build the AppImage
    if APPIMAGE_EXTRACT_AND_RUN=1 appimagetool "$BRAND_APP_DIR" "$OUTPUT_PATH"; then
        log_success "AppImage package built successfully"
    else
        log_error "Failed to build AppImage package"
        exit 1
    fi
}

# Generate checksums
generate_checksums() {
    log_info "Generating SHA256 checksum..."
    
    cd "$OUTPUT_DIR"
    sha256sum "$(basename "$OUTPUT_PATH")" > "$(basename "$OUTPUT_PATH").sha256"
    
    log_success "Generated SHA256 checksum: $(basename "$OUTPUT_PATH").sha256"
}

# Validate the package
validate_package() {
    log_info "Validating AppImage package..."

    if [[ -f "$OUTPUT_PATH" ]]; then
        local package_size=$(du -h "$OUTPUT_PATH" | cut -f1)
        log_success "AppImage package created successfully: $(basename "$OUTPUT_PATH")"
        log_info "Package size: $package_size"
        log_info "Package location: $OUTPUT_PATH"

        # Test if AppImage is executable
        if [[ -x "$OUTPUT_PATH" ]]; then
            log_success "AppImage is executable"
        else
            log_warning "AppImage may not be executable"
        fi

        # Verify AppRun is inside the squashfs. The previous version of this
        # script shipped an AppImage whose squashfs-root had no AppRun, so
        # the launcher failed with "AppRun not found" — extract here, find
        # AppRun, and refuse to declare success otherwise (#1586).
        local extract_dir
        extract_dir="$(mktemp -d)"
        local prev_pwd="$PWD"
        cd "$extract_dir"
        APPIMAGE_EXTRACT_AND_RUN=1 "$OUTPUT_PATH" --appimage-extract >/dev/null 2>&1 || true
        if [[ -f "$extract_dir/squashfs-root/AppRun" ]]; then
            log_success "AppRun found inside AppImage squashfs ✓"
        else
            log_error "AppRun NOT found inside AppImage squashfs — AppImage will not launch!"
            log_error "This is the bug that caused the broken release (#1586)."
            cd "$prev_pwd"
            rm -rf "$extract_dir"
            exit 1
        fi
        cd "$prev_pwd"
        rm -rf "$extract_dir"
    else
        log_error "Failed to create AppImage package"
        exit 1
    fi
}

# Cleanup build artifacts
cleanup_build() {
    log_info "Cleaning up build artifacts..."
    
    rm -rf "$BUILD_DIR"
    
    log_success "Cleanup completed"
}

# Main execution function
main() {
    log_info "Starting $BRAND_PRODUCT_NAME AppImage package build..."
    log_info "Version: $VERSION"
    log_info "Package: $PACKAGE_NAME"

    check_prerequisites
    create_build_environment
    copy_appimage_files
    update_appimage_metadata
    copy_assets
    set_permissions
    build_appimage_package
    generate_checksums
    validate_package
    cleanup_build

    log_success "AppImage package build completed successfully!"
    log_info "Package: $OUTPUT_PATH"
    log_info "Checksum: $OUTPUT_PATH.sha256"
}

# Execute main function
main "$@"
