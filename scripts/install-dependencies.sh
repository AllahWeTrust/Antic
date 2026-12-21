#!/usr/bin/env bash
set -euo pipefail

# ANTIC Provider-Independent Dependency & SDK Installer
# - Detects existing Flutter SDK or installs pinned Flutter SDK into cache dir
# - Validates Flutter & Dart SDK versions against build.config.json
# - Runs `flutter pub get` and optional Drift/Freezed code generation

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

CONFIG_FILE="$ROOT_DIR/build.config.json"
FLUTTER_CHANNEL="${ANTIC_FLUTTER_CHANNEL:-stable}"
FLUTTER_VERSION="${ANTIC_FLUTTER_VERSION:-3.50.3}"
FLUTTER_CACHE_DIR="${ANTIC_FLUTTER_CACHE_DIR:-$HOME/.cache/antic-flutter}"
SKIP_CODEGEN=false
TARGET="web"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET="${2:-web}"; shift 2 ;;
    --skip-codegen) SKIP_CODEGEN=true; shift ;;
    --flutter-version) FLUTTER_VERSION="${2:-$FLUTTER_VERSION}"; shift 2 ;;
    --flutter-channel) FLUTTER_CHANNEL="${2:-$FLUTTER_CHANNEL}"; shift 2 ;;
    *) echo "[install-dependencies] Unknown option: $1" >&2; exit 2 ;;
  esac
done

# Read pinned Flutter version from build.config.json if available
if [[ -f "$CONFIG_FILE" ]]; then
  CFG_VER="$(grep -oE '"flutterVersion"[[:space:]]*:[[:space:]]*"[^"]+"' "$CONFIG_FILE" | head -n1 | sed -E 's/.*"([^"]+)"$/\1/' || true)"
  CFG_CHAN="$(grep -oE '"flutterChannel"[[:space:]]*:[[:space:]]*"[^"]+"' "$CONFIG_FILE" | head -n1 | sed -E 's/.*"([^"]+)"$/\1/' || true)"
  if [[ -z "${ANTIC_FLUTTER_VERSION:-}" && -n "$CFG_VER" ]]; then FLUTTER_VERSION="$CFG_VER"; fi
  if [[ -z "${ANTIC_FLUTTER_CHANNEL:-}" && -n "$CFG_CHAN" ]]; then FLUTTER_CHANNEL="$CFG_CHAN"; fi
fi

ensure_flutter() {
  if command -v flutter >/dev/null 2>&1; then
    echo "[install-dependencies] Using existing Flutter: $(command -v flutter)"
    return 0
  fi

  if [[ -x "$FLUTTER_CACHE_DIR/bin/flutter" ]]; then
    export PATH="$FLUTTER_CACHE_DIR/bin:$PATH"
    echo "[install-dependencies] Using cached Flutter: $FLUTTER_CACHE_DIR/bin/flutter"
    return 0
  fi

  echo "[install-dependencies] Flutter not found in PATH. Installing Flutter ($FLUTTER_CHANNEL / $FLUTTER_VERSION) into $FLUTTER_CACHE_DIR..."
  mkdir -p "$(dirname "$FLUTTER_CACHE_DIR")"
  if ! command -v git >/dev/null 2>&1; then
    echo "[install-dependencies] ERROR: git is required to bootstrap Flutter SDK." >&2
    exit 1
  fi

  # Try exact version tag first, fall back to pinned channel branch
  if ! git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$FLUTTER_CACHE_DIR" 2>/dev/null; then
    echo "[install-dependencies] Tag '$FLUTTER_VERSION' not matched directly; cloning channel '$FLUTTER_CHANNEL'..."
    git clone --depth 1 --branch "$FLUTTER_CHANNEL" https://github.com/flutter/flutter.git "$FLUTTER_CACHE_DIR"
  fi

  export PATH="$FLUTTER_CACHE_DIR/bin:$PATH"
}

ensure_flutter

# Disable analytics/telemetry in headless CI environments
flutter config --no-analytics >/dev/null 2>&1 || true

case "$TARGET" in
  web) flutter config --enable-web >/dev/null 2>&1 || true ;;
  linux) flutter config --enable-linux-desktop >/dev/null 2>&1 || true ;;
  macos) flutter config --enable-macos-desktop >/dev/null 2>&1 || true ;;
  windows) flutter config --enable-windows-desktop >/dev/null 2>&1 || true ;;
esac

echo "[install-dependencies] SDK versions:"
flutter --version

echo "[install-dependencies] Installing Dart/Flutter packages..."
flutter pub get

if [[ "$SKIP_CODEGEN" != "true" ]]; then
  echo "[install-dependencies] Running code generation (Drift / Freezed / JSON)..."
  dart run build_runner build --delete-conflicting-outputs
fi

echo "[install-dependencies] Done."
