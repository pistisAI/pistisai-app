#!/usr/bin/env bash
# Idempotent, non-interactive cloud development environment setup for Pistisai.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

# Ensure non-interactive bash shells (via BASH_ENV) apply ~/.bashrc PATH updates.
if [ -f "$HOME/.bashrc" ]; then
  sed -i '/case \$- in/,/esac/d' "$HOME/.bashrc" 2>/dev/null || true
fi

# 1. Node.js version pinned in .nvmrc
TARGET_NODE=""
if [ -f "$REPO_ROOT/.nvmrc" ]; then
  TARGET_NODE="$(tr -d '[:space:]' < "$REPO_ROOT/.nvmrc")"
  if [ -n "$TARGET_NODE" ]; then
    NVM_ROOT="${NVM_DIR:-}"
    if [ -z "$NVM_ROOT" ]; then
      if [ -s "/opt/nvm/nvm.sh" ]; then
        NVM_ROOT="/opt/nvm"
      elif [ -s "$HOME/.nvm/nvm.sh" ]; then
        NVM_ROOT="$HOME/.nvm"
      fi
    fi

    if [ -n "$NVM_ROOT" ] && [ -s "$NVM_ROOT/nvm.sh" ]; then
      export NVM_DIR="$NVM_ROOT"
      set +u
      # shellcheck source=/dev/null
      source "$NVM_DIR/nvm.sh" --no-use
      if ! nvm which "$TARGET_NODE" >/dev/null 2>&1; then
        nvm install "$TARGET_NODE"
      fi
      nvm alias default "$TARGET_NODE" >/dev/null
      nvm use "$TARGET_NODE" >/dev/null
      NODE_BIN_DIR="$(dirname "$(nvm which "$TARGET_NODE")")"
      NODE_PREFIX="$(dirname "$NODE_BIN_DIR")"
      set -u

      if [ -w "$NVM_DIR" ] && { [ ! -e "$NVM_DIR/current" ] || [ -L "$NVM_DIR/current" ]; }; then
        ln -sfn "$NODE_PREFIX" "$NVM_DIR/current"
        PATH_LINE="export PATH=\"$NVM_DIR/current/bin:\$PATH\""
        export PATH="$NVM_DIR/current/bin:$PATH"
      else
        PATH_LINE="export PATH=\"$NODE_BIN_DIR:\$PATH\""
        export PATH="$NODE_BIN_DIR:$PATH"
      fi

      if [ -f "$HOME/.bashrc" ]; then
        grep -qxF "$PATH_LINE" "$HOME/.bashrc" || printf '%s\n' "$PATH_LINE" >> "$HOME/.bashrc"
      fi
    fi

    if ! command -v node >/dev/null 2>&1; then
      echo "ERROR: node is not installed (expected version matching .nvmrc: $TARGET_NODE)." >&2
      exit 1
    fi
    ACTIVE_NODE="$(node -p 'process.versions.node')"
    ACTIVE_NODE_MAJOR="${ACTIVE_NODE%%.*}"
    EXPECTED_NODE="${TARGET_NODE#v}"
    EXPECTED_NODE_MAJOR="${EXPECTED_NODE%%.*}"
    if [ "$EXPECTED_NODE" = "$EXPECTED_NODE_MAJOR" ]; then
      if [ "$ACTIVE_NODE_MAJOR" != "$EXPECTED_NODE_MAJOR" ]; then
        echo "ERROR: node major version $ACTIVE_NODE_MAJOR ($ACTIVE_NODE) does not match .nvmrc ($TARGET_NODE)." >&2
        exit 1
      fi
    elif [ "$ACTIVE_NODE" != "$EXPECTED_NODE" ] && [[ "$ACTIVE_NODE" != "${EXPECTED_NODE}."* ]]; then
      echo "ERROR: node version $ACTIVE_NODE does not match .nvmrc ($TARGET_NODE)." >&2
      exit 1
    fi
  fi
fi

# 2. Flutter SDK version pinned in pubspec.yaml
TARGET_FLUTTER="$(awk '
  /^environment:/ { in_env=1; next }
  in_env && /^[^[:space:]#]/ { in_env=0 }
  in_env && /^[[:space:]]+flutter:[[:space:]]*/ {
    sub(/^[[:space:]]+flutter:[[:space:]]*/, "")
    sub(/[[:space:]]*#.*/, "")
    gsub(/["'\''\r[:space:]]/, "")
    print
    exit
  }
' "$REPO_ROOT/pubspec.yaml")"

FLUTTER_ROOT="${FLUTTER_HOME:-}"
if [ -z "$FLUTTER_ROOT" ] && command -v flutter >/dev/null 2>&1; then
  FLUTTER_BIN="$(readlink -f "$(command -v flutter)")"
  FLUTTER_ROOT="$(cd "$(dirname "$FLUTTER_BIN")/.." && pwd)"
fi

if [ -n "$FLUTTER_ROOT" ] && [ -x "$FLUTTER_ROOT/bin/flutter" ]; then
  case ":$PATH:" in
    *":$FLUTTER_ROOT/bin:"*) ;;
    *)
      export PATH="$FLUTTER_ROOT/bin:$PATH"
      FLUTTER_PATH_LINE="export PATH=\"$FLUTTER_ROOT/bin:\$PATH\""
      if [ -f "$HOME/.bashrc" ]; then
        grep -qxF "$FLUTTER_PATH_LINE" "$HOME/.bashrc" || printf '%s\n' "$FLUTTER_PATH_LINE" >> "$HOME/.bashrc"
      fi
      ;;
  esac
fi

if [ -n "$TARGET_FLUTTER" ] && [ -n "$FLUTTER_ROOT" ] && [ -d "$FLUTTER_ROOT/.git" ]; then
  CURRENT_FLUTTER_TAG="$(git -C "$FLUTTER_ROOT" describe --tags --exact-match 2>/dev/null || true)"
  if [ "$CURRENT_FLUTTER_TAG" != "$TARGET_FLUTTER" ]; then
    if [ -w "$FLUTTER_ROOT" ]; then
      if ! git -C "$FLUTTER_ROOT" rev-parse -q --verify "refs/tags/$TARGET_FLUTTER" >/dev/null 2>&1; then
        git -C "$FLUTTER_ROOT" fetch --tags --quiet origin
      fi
      git -C "$FLUTTER_ROOT" checkout --quiet "$TARGET_FLUTTER"
    else
      echo "WARNING: Flutter SDK at $FLUTTER_ROOT is not writable; cannot switch from '${CURRENT_FLUTTER_TAG:-unknown}' to '$TARGET_FLUTTER'." >&2
    fi
  fi
fi

if command -v flutter >/dev/null 2>&1; then
  flutter --version >/dev/null
else
  echo "WARNING: flutter is not installed; skipping Flutter setup steps." >&2
fi

# 3. Linux native & desktop build dependencies needed by Dart/Flutter build hooks and linux builds/E2E
if command -v apt-get >/dev/null 2>&1 && command -v dpkg-query >/dev/null 2>&1; then
  NATIVE_PKGS=(
    clang
    cmake
    ninja-build
    pkg-config
    libgtk-3-dev
    libx11-dev
    libxi-dev
    liblzma-dev
    libstdc++-12-dev
    libsecret-1-dev
    libjsoncpp-dev
    libnotify-dev
    libcurl4-openssl-dev
    libayatana-appindicator3-dev
    libgstreamer1.0-dev
    libgstreamer-plugins-base1.0-dev
    gstreamer1.0-plugins-base
    gstreamer1.0-plugins-good
    gstreamer1.0-libav
    libsqlite3-dev
    xvfb
  )
  MISSING_PKGS=()
  for pkg in "${NATIVE_PKGS[@]}"; do
    if ! dpkg-query -W -f='${Status}\n' "$pkg" 2>/dev/null | grep -qx 'install ok installed'; then
      MISSING_PKGS+=("$pkg")
    fi
  done

  if [ "${#MISSING_PKGS[@]}" -gt 0 ]; then
    APT_OPTS=(-o Acquire::Retries=3 -o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30)
    if [ "$(id -u)" -eq 0 ]; then
      DEBIAN_FRONTEND=noninteractive apt-get update -qq "${APT_OPTS[@]}"
      DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends "${APT_OPTS[@]}" "${MISSING_PKGS[@]}"
    elif command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
      sudo -n env DEBIAN_FRONTEND=noninteractive apt-get update -qq "${APT_OPTS[@]}"
      sudo -n env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends "${APT_OPTS[@]}" "${MISSING_PKGS[@]}"
    else
      echo "WARNING: Missing Linux packages and cannot run apt-get non-interactively: ${MISSING_PKGS[*]}" >&2
    fi
  fi
fi

# 4. Flutter dependencies and default brand bake
if command -v flutter >/dev/null 2>&1; then
  flutter pub get
  bash "$REPO_ROOT/tool/brand.sh" pistisai
fi

# 5. Node dependencies across root and services, plus TypeScript SDK build
if [ -f "$REPO_ROOT/package.json" ]; then
  # Root package-lock.json is intentionally gitignored; keep root tooling lockfile-free.
  (cd "$REPO_ROOT" && npm install --no-audit --no-fund --no-package-lock)
fi

for dir in services/api-backend services/streaming-proxy services/sdk services/tailscale-relay; do
  if [ -f "$REPO_ROOT/$dir/package.json" ]; then
    if git -C "$REPO_ROOT" ls-files --error-unmatch "$dir/package-lock.json" >/dev/null 2>&1; then
      (cd "$REPO_ROOT/$dir" && npm ci --no-audit --no-fund)
    else
      (cd "$REPO_ROOT/$dir" && npm install --no-audit --no-fund)
    fi
  fi
done

if [ -f "$REPO_ROOT/services/sdk/package.json" ]; then
  (cd "$REPO_ROOT/services/sdk" && npm run build)
fi
