#!/bin/bash

# Pistisai GitHub Release Creator
# Creates GitHub releases with binary artifacts for AUR distribution

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

# Upstream repository. A rebrand overrides PISTISAI_GITHUB_OWNER and
# PISTISAI_GITHUB_REPO, or sets BRAND so repository_label in
# brand/<id>/brand.yaml supplies owner/repo. See docs/WHITE_LABEL.md.
resolve_github_repo() {
    local owner="${PISTISAI_GITHUB_OWNER:-}"
    local name="${PISTISAI_GITHUB_REPO:-}"
    local brand_id="${BRAND:-pistisai}"
    local brand_file label

    if [[ ! "$brand_id" =~ ^[A-Za-z0-9_-]+$ ]]; then
        brand_id="pistisai"
    fi

    # Drop a value that is not a slug before the brand file is read.
    # A rejected owner must not stay "set" and leave only the brand's
    # repository name, which would pair pistisAI with that other repo.
    if [[ -n "$owner" && ! "$owner" =~ ^[A-Za-z0-9_.-]+$ ]]; then
        owner=""
    fi
    if [[ -n "$name" && ! "$name" =~ ^[A-Za-z0-9_.-]+$ ]]; then
        name=""
    fi

    brand_file="$PROJECT_ROOT/brand/${brand_id}/brand.yaml"
    if [[ ( -z "$owner" || -z "$name" ) && -f "$brand_file" ]]; then
        label=$(grep -E '^repository_label:' "$brand_file" | head -n 1 | sed -E 's/^repository_label:[[:space:]]*//; s/[[:space:]]*(#.*)?$//; s/^["'\'']//; s/["'\'']$//' || true)
        if [[ "$label" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
            if [[ -z "$owner" ]]; then
                owner="${label%%/*}"
            fi
            if [[ -z "$name" ]]; then
                name="${label#*/}"
            fi
        fi
    fi

    if [[ -z "$owner" ]]; then
        owner="pistisAI"
    fi
    if [[ -z "$name" ]]; then
        name="pistisai-app"
    fi

    REPO_OWNER="$owner"
    REPO_NAME="$name"
}

# Functions
print_status() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Get version from pubspec.yaml
get_version() {
    if [[ -f "$PROJECT_ROOT/pubspec.yaml" ]]; then
        grep "^version:" "$PROJECT_ROOT/pubspec.yaml" | cut -d' ' -f2 | cut -d'+' -f1
    else
        print_error "pubspec.yaml not found"
        exit 1
    fi
}

# Check if GitHub CLI is installed
check_gh_cli() {
    if ! command -v gh &> /dev/null; then
        print_error "GitHub CLI (gh) is not installed"
        print_error "Install with: sudo apt install gh"
        exit 1
    fi

    # Skip authentication check since SSH authentication is already working
    print_status "Using existing SSH authentication for GitHub operations"
}

# Build Windows packages
build_windows_packages() {
    local version="$1"
    print_status "Building Windows packages..."
    powershell.exe -ExecutionPolicy Bypass -File "$PROJECT_ROOT/scripts/powershell/Build-GitHubReleaseAssets.ps1" -InstallInnoSetup
    if [[ $? -ne 0 ]]; then
        print_error "Failed to build Windows packages."
        exit 1
    fi
    print_success "Windows packages built successfully."
}

# Build Linux packages in WSL
# Check if release already exists

# Check if release already exists
check_existing_release() {
    local version="$1"
    local tag="v$version"
    local force_recreate="${2:-false}"

    if gh release view "$tag" --repo "$REPO_OWNER/$REPO_NAME" &> /dev/null; then
        if [[ "$force_recreate" == "true" ]]; then
            print_warning "Release $tag already exists - recreating due to force flag"
            print_status "Deleting existing release $tag..."
            gh release delete "$tag" --repo "$REPO_OWNER/$REPO_NAME" --yes
            git tag -d "$tag" 2>/dev/null || true
            git push origin --delete "$tag" 2>/dev/null || true
        else
            print_error "Release $tag already exists"
            print_error "Use --force to recreate the release"
            exit 1
        fi
    fi
}

# Verify packages from Phase 3 builds
verify_packages() {
    local version="$1"
    local missing_packages=()

    print_status "Verifying Phase 3 build packages for version $version..."

    # Check Windows packages
    if [[ ! -f "$PROJECT_ROOT/dist/windows/pistisai-$version-portable.zip" ]]; then
        missing_packages+=("Windows portable ZIP")
    fi

    if [[ ! -f "$PROJECT_ROOT/dist/windows/Pistisai-Windows-$version-Setup.exe" ]]; then
        missing_packages+=("Windows installer")
    fi

    # Check Linux packages
    if [[ ! -f "$PROJECT_ROOT/dist/linux/pistisai-$version-amd64.deb" ]]; then
        missing_packages+=("Linux .deb package")
    fi

    if [[ ! -f "$PROJECT_ROOT/dist/linux/Pistisai-Linux-$version-x86_64.AppImage" ]]; then
        missing_packages+=("Linux AppImage")
    fi

    if [[ ${#missing_packages[@]} -gt 0 ]]; then
        print_error "Missing packages from Phase 3 builds:"
        for package in "${missing_packages[@]}"; do
            print_error "  - $package"
        done
        print_error "Please run Phase 3 (Multi-Platform Build) first"
        exit 1
    fi

    print_success "All Phase 3 packages verified and ready for release"
}

# Generate release notes
generate_release_notes() {
    local version="$1"
    local notes_file="/tmp/release_notes_$version.md"
    
    cat > "$notes_file" << EOF
# Pistisai v$version

## 🚀 New Features & Improvements

### Enhanced Architecture
- **Unified Flutter application** with integrated system tray functionality
- **Improved deployment workflow** with GitHub releases as primary distribution
- **Streamlined AUR package** with automated GitHub release downloads
- **Enhanced build pipeline** with automated version management

### System Integration
- **Python-based system tray daemon** for improved Linux compatibility
- **TCP socket IPC** communication between components
- **Authentication-aware menus** with dynamic state updates
- **Cross-platform compatibility** improvements

### Security & Performance
- **Non-root container architecture** with proper privilege dropping
- **Enhanced authentication flow** with JWT PKCE support
- **Improved error handling** and logging
- **Memory optimization** and resource management

### User Interface
- **Material Design 3 compliance** with comprehensive dark theme
- **Production-quality interface** matching homepage design
- **ChatGPT-like chat interface** for improved user experience
- **Responsive design** with mobile-first breakpoints

## 📦 Installation

### Linux (AUR Package)
\`\`\`bash
# Install from AUR (recommended)
yay -S Pistisai

# Or build manually
git clone https://aur.archlinux.org/Pistisai.git
cd Pistisai
makepkg -si
\`\`\`

### Manual Installation
1. Download the binary package: \`Pistisai-$version-x86_64.tar.gz\`
2. Verify integrity: \`sha256sum -c Pistisai-$version-x86_64.tar.gz.sha256\`
3. Extract and install according to included instructions

### System Requirements
- **Linux**: Ubuntu 20.04+, Debian 11+, Arch Linux, or compatible
- **Memory**: 4GB RAM minimum, 8GB recommended
- **Storage**: 2GB available space
- **Network**: Internet connection for cloud features

## 🔗 Links

- **Homepage**: https://pistisai.app
- **Web App**: https://app.pistisai.app
- **Documentation**: https://github.com/$REPO_OWNER/$REPO_NAME/wiki
- **Issues**: https://github.com/$REPO_OWNER/$REPO_NAME/issues

## 🙏 Acknowledgments

Thanks to the community for feedback and contributions that made this release possible.

---

**Full Changelog**: https://github.com/$REPO_OWNER/$REPO_NAME/compare/v3.0.3...v$version
EOF

    echo "$notes_file"
}

# Resolve the commit SHA of the tag-to-be (or tag-already) before we create
# anything. The release may not be tagged (or, equivalently, the GitHub
# release may not be published) until the four Tier B workflows are green
# on that commit — see docs/development/release/RELEASE_WORKFLOW.md and
# scripts/release/verify_tier_b.sh. The verification polls for up to 60 min;
# a tag push fires the Tier B workflows on the same commit, so a freshly
# pushed tag usually reports within one poll cycle.
verify_tier_b() {
    local sha="$1"
    local verifier="$SCRIPT_DIR/verify_tier_b.sh"
    if [[ ! -x "$verifier" ]]; then
        print_error "Tier B verifier not found or not executable: $verifier"
        exit 1
    fi
    print_status "Verifying Tier B release gate on $sha ..."
    if "$verifier" "$sha"; then
        print_success "Tier B release gate is green on $sha"
    else
        print_error "Tier B release gate is NOT green on $sha; refusing to release."
        print_error "Re-run scripts/release/verify_tier_b.sh $sha for detail."
        exit 1
    fi
}

# Get the commit a tag points at. If the tag already exists remotely we use
# the upstream SHA; if it does not yet exist we resolve HEAD (this script
# pushes the tag right after this call, so HEAD becomes the tag's commit).
# `--verify-tag` only ever follows real git refs — never an attacker-supplied
# tag name — and the SHA is later passed back to the verifier, which only
# accepts a 7-40 char hex string.
resolve_tag_commit() {
    local tag="$1"
    local remote_sha=""
    if remote_sha=$(git ls-remote --tags origin "refs/tags/$tag" 2>/dev/null \
                      | awk '{print $1}' | head -n 1) \
       && [[ -n "$remote_sha" ]]; then
        printf '%s' "$remote_sha"
        return 0
    fi
    git rev-parse HEAD
}

# Create GitHub release
create_release() {
    local version="$1"
    local tag="v$version"
    local notes_file=$(generate_release_notes "$version")

    print_status "Creating GitHub release $tag..."

    # Create and push tag (handle existing tags)
    print_status "Creating and pushing tag $tag..."
    if git tag -l | grep -q "^$tag$"; then
        print_warning "Tag $tag already exists locally"
        if [[ "$FORCE_RECREATE" == "true" ]]; then
            print_status "Deleting existing local tag due to force flag"
            git tag -d "$tag"
            git tag -a "$tag" -m "Pistisai v$version"
        fi
    else
        git tag -a "$tag" -m "Pistisai v$version"
    fi

    # Push tag (force push if recreating). The tag push is what fires the
    # four Tier B workflows on this commit, so the Tier B verification has
    # to come after this — a check before the push would look at runs that
    # cannot exist yet (Tier B is not a `pull_request` trigger; only
    # `schedule`, `workflow_dispatch`, or this `push: tags: v*`).
    if [[ "$FORCE_RECREATE" == "true" ]]; then
        git push origin "$tag" --force
    else
        git push origin "$tag"
    fi

    # Tier B release gate: the release may not be tagged (or, equivalently,
    # the GitHub release may not be published) until the four Tier B
    # workflows are green on the tag's commit — including the Q95 full
    # Flutter suite (#1639). We just pushed the tag, so the runs exist (or
    # will exist shortly); the verifier polls for them.
    # Skip only with --skip-tier-b (the operator's explicit acknowledgement
    # that they are cutting a release without the full Tier B signal —
    # never the default).
    if [[ "${SKIP_TIER_B:-false}" != "true" ]]; then
        local tag_commit
        tag_commit=$(resolve_tag_commit "$tag")
        [[ -n "$tag_commit" ]] || { print_error "Could not resolve a commit for $tag"; exit 1; }
        verify_tier_b "$tag_commit"
    else
        print_warning "--skip-tier-b set; NOT verifying Tier B release gate on $tag"
    fi

    # Collect all release assets from Phase 3 builds
    local assets=()

    # Windows packages
    if [[ -f "$PROJECT_ROOT/dist/windows/pistisai-$version-portable.zip" ]]; then
        assets+=("$PROJECT_ROOT/dist/windows/pistisai-$version-portable.zip")
        assets+=("$PROJECT_ROOT/dist/windows/pistisai-$version-portable.zip.sha256")
    fi

    if [[ -f "$PROJECT_ROOT/dist/windows/Pistisai-Windows-$version-Setup.exe" ]]; then
        assets+=("$PROJECT_ROOT/dist/windows/Pistisai-Windows-$version-Setup.exe")
        assets+=("$PROJECT_ROOT/dist/windows/Pistisai-Windows-$version-Setup.exe.sha256")
    fi

    # Linux packages
    if [[ -f "$PROJECT_ROOT/dist/linux/pistisai_${version}_amd64.deb" ]]; then
        assets+=("$PROJECT_ROOT/dist/linux/pistisai_${version}_amd64.deb")
        assets+=("$PROJECT_ROOT/dist/linux/pistisai_${version}_amd64.deb.sha256")
    fi

    if [[ -f "$PROJECT_ROOT/dist/linux/Pistisai-Linux-$version-x86_64.AppImage" ]]; then
        assets+=("$PROJECT_ROOT/dist/linux/Pistisai-Linux-$version-x86_64.AppImage")
        assets+=("$PROJECT_ROOT/dist/linux/Pistisai-Linux-$version-x86_64.AppImage.sha256")
    fi

    # Create release with multi-platform assets
    print_status "Creating GitHub release with multi-platform assets..."
    gh release create "$tag" \
        --repo "$REPO_OWNER/$REPO_NAME" \
        --title "Pistisai v$version" \
        --notes-file "$notes_file" \
        "${assets[@]}"

    print_success "GitHub release created successfully!"
    print_success "Release URL: https://github.com/$REPO_OWNER/$REPO_NAME/releases/tag/$tag"
    print_status "Uploaded ${#assets[@]} assets to the release"

    # Clean up
    rm -f "$notes_file"
}

# Parse command line arguments
parse_arguments() {
    FORCE_RECREATE="false"
    PRINT_TARGET="false"
    SKIP_TIER_B="false"

    while [[ $# -gt 0 ]]; do
        case $1 in
            --force)
                FORCE_RECREATE="true"
                shift
                ;;
            --skip-tier-b)
                # Explicit operator override: do NOT wait for Tier B green on
                # the tag's commit before publishing the release. The release
                # process defaults to requiring the gate; pass this only when
                # you understand you are cutting a release without the full
                # Tier B signal.
                SKIP_TIER_B="true"
                shift
                ;;
            --print-target)
                PRINT_TARGET="true"
                shift
                ;;
            --help|-h)
                echo "Pistisai GitHub Release Creator"
                echo "Usage: $0 [OPTIONS]"
                echo ""
                echo "Options:"
                echo "  --force          Recreate release if it already exists"
                echo "  --skip-tier-b    Skip the Tier B release-gate verification"
                echo "                  (do not use unless you know the gate is not green)"
                echo "  --print-target   Print owner/repo and exit"
                echo "  --help, -h       Show this help message"
                echo ""
                echo "Environment:"
                echo "  PISTISAI_GITHUB_OWNER   GitHub owner (overrides brand.yaml)"
                echo "  PISTISAI_GITHUB_REPO    GitHub repository (overrides brand.yaml)"
                echo "  BRAND                   Brand id for brand/<id>/brand.yaml (default: pistisai)"
                echo ""
                echo "Default repository: pistisAI/pistisai-app"
                exit 0
                ;;
            *)
                print_error "Unknown option: $1"
                exit 1
                ;;
        esac
    done
}

# Main function
main() {
    # Parse arguments
    parse_arguments "$@"

    resolve_github_repo
    if [[ "$PRINT_TARGET" == "true" ]]; then
        printf '%s/%s\n' "$REPO_OWNER" "$REPO_NAME"
        exit 0
    fi

    print_status "Pistisai GitHub Release Creator"
    print_status "Target repository: $REPO_OWNER/$REPO_NAME"
    print_status "======================================"

    # Change to project root
    cd "$PROJECT_ROOT"

    # Check prerequisites
    check_gh_cli

    # Get version
    local version=$(get_version)
    print_status "Current version: $version"

    # Check for existing release
    check_existing_release "$version" "$FORCE_RECREATE"

    # Verify packages from Phase 3 builds
    verify_packages "$version"

    # Create GitHub release
    create_release "$version"

    print_success "GitHub release creation completed!"
    print_status "Next steps:"
    print_status "1. Proceed to Phase 5: VPS Deployment"
    print_status "2. Verify release functionality"
    print_status "3. Update documentation if needed"
}

# Execute main function when run, not when sourced.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
