#!/usr/bin/env bash
set -euo pipefail

# ANTIC Unified Cross-Platform Build Engine (Provider-Independent)
# Supports targets: web, windows, macos, linux, android, ios
# Supports profiles: debug, release, production

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

TARGET="web"
PROFILE="production"
BASE_HREF="${ANTIC_BASE_HREF:-/}"
OUTPUT_OVERRIDE=""
SKIP_INSTALL=false
SKIP_CODEGEN=false
VALIDATE=true
FLUTTER_CACHE_DIR="${ANTIC_FLUTTER_CACHE_DIR:-$HOME/.cache/antic-flutter}"

usage() {
  cat <<EOF
Usage: scripts/build.sh [options]
  --target <web|windows|macos|linux|android|ios>   Build target (default: web)
  --profile <debug|release|production>             Build profile (default: production)
  --base-href <path>                               Web base-href (default: /)
  --out <dir>                                      Override output directory (default: dist/<target>)
  --skip-install                                   Skip SDK/pub/codegen step
  --skip-codegen                                   Skip build_runner step during install
  --no-validate                                    Skip post-build artifact validation
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET="${2:-}"; shift 2 ;;
    --profile) PROFILE="${2:-}"; shift 2 ;;
    --base-href) BASE_HREF="${2:-/}"; shift 2 ;;
    --out) OUTPUT_OVERRIDE="${2:-}"; shift 2 ;;
    --skip-install) SKIP_INSTALL=true; shift ;;
    --skip-codegen) SKIP_CODEGEN=true; shift ;;
    --no-validate) VALIDATE=false; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "[build] Unknown option: $1" >&2; usage; exit 2 ;;
  esac
done

# Validate target & profile
case "$TARGET" in
  web|windows|macos|linux|android|ios) ;;
  *) echo "[build] ERROR: Unsupported target '$TARGET'." >&2; exit 2 ;;
esac

case "$PROFILE" in
  debug)
    FLUTTER_MODE="debug"
    ANTIC_ENV_VALUE="${ANTIC_ENV:-development}"
    EXTRA_FLAGS=()
    ;;
  release)
    FLUTTER_MODE="release"
    ANTIC_ENV_VALUE="${ANTIC_ENV:-staging}"
    EXTRA_FLAGS=()
    ;;
  production)
    FLUTTER_MODE="release"
    ANTIC_ENV_VALUE="${ANTIC_ENV:-production}"
    EXTRA_FLAGS=(--tree-shake-icons)
    ;;
  *)
    echo "[build] ERROR: Unsupported profile '$PROFILE'. Use debug, release, or production." >&2
    exit 2
    ;;
esac

# Detect host OS and enforce platform build requirements
UNAME_S="$(uname -s 2>/dev/null || echo unknown)"
case "$UNAME_S" in
  Linux*) HOST_OS="linux" ;;
  Darwin*) HOST_OS="macos" ;;
  MINGW*|MSYS*|CYGWIN*) HOST_OS="windows" ;;
  *) HOST_OS="unknown" ;;
esac

if [[ "$TARGET" == "macos" || "$TARGET" == "ios" ]] && [[ "$HOST_OS" != "macos" ]]; then
  echo "[build] ERROR: Target '$TARGET' requires a macOS host (current host: $HOST_OS)." >&2
  exit 1
fi
if [[ "$TARGET" == "windows" && "$HOST_OS" != "windows" ]]; then
  echo "[build] ERROR: Target 'windows' requires a Windows host (current host: $HOST_OS)." >&2
  exit 1
fi
if [[ "$TARGET" == "linux" && "$HOST_OS" != "linux" ]]; then
  echo "[build] ERROR: Target 'linux' requires a Linux host (current host: $HOST_OS)." >&2
  exit 1
fi

# Ensure Flutter SDK & dependencies
if [[ -x "$FLUTTER_CACHE_DIR/bin/flutter" ]]; then
  export PATH="$FLUTTER_CACHE_DIR/bin:$PATH"
fi

if [[ "$SKIP_INSTALL" != "true" ]]; then
  INSTALL_ARGS=(--target "$TARGET")
  if [[ "$SKIP_CODEGEN" == "true" ]]; then
    INSTALL_ARGS+=(--skip-codegen)
  fi
  bash "$ROOT_DIR/scripts/install-dependencies.sh" "${INSTALL_ARGS[@]}"
  if [[ -x "$FLUTTER_CACHE_DIR/bin/flutter" ]]; then
    export PATH="$FLUTTER_CACHE_DIR/bin:$PATH"
  fi
fi

if ! command -v flutter >/dev/null 2>&1; then
  echo "[build] ERROR: Flutter SDK not found in PATH." >&2
  exit 1
fi

# Read version from pubspec.yaml
APP_VERSION="$(grep -E '^version:' "$ROOT_DIR/pubspec.yaml" | head -n1 | awk '{print $2}' | tr -d '\r' || echo '0.1.0')"
OUT_DIR="${OUTPUT_OVERRIDE:-$ROOT_DIR/dist/$TARGET}"

# Whitelisted public frontend defines ONLY (never bake server secrets into client binaries)
DART_DEFINES=(
  "--dart-define=ANTIC_ENV=$ANTIC_ENV_VALUE"
  "--dart-define=ANTIC_VERSION=$APP_VERSION"
)
if [[ -n "${ANTIC_API_BASE_URL:-}" ]]; then
  DART_DEFINES+=("--dart-define=ANTIC_API_BASE_URL=${ANTIC_API_BASE_URL}")
fi

echo "[build] ============================================================"
echo "[build] Target  : $TARGET"
echo "[build] Profile : $PROFILE (flutter --$FLUTTER_MODE)"
echo "[build] Version : $APP_VERSION"
echo "[build] Host OS : $HOST_OS"
echo "[build] Output  : $OUT_DIR"
echo "[build] ============================================================"

SRC_DIR=""
REQUIRED_FILE=""

case "$TARGET" in
  web)
    flutter build web "--$FLUTTER_MODE" --pwa-strategy=none --base-href "$BASE_HREF" "${EXTRA_FLAGS[@]}" "${DART_DEFINES[@]}"
    if [ -f "$ROOT_DIR/web/flutter_service_worker.js" ]; then
      cp -f "$ROOT_DIR/web/flutter_service_worker.js" "$ROOT_DIR/build/web/flutter_service_worker.js"
    fi
    SRC_DIR="$ROOT_DIR/build/web"
    REQUIRED_FILE="index.html"
    ;;
  windows)
    flutter build windows "--$FLUTTER_MODE" "${EXTRA_FLAGS[@]}" "${DART_DEFINES[@]}"
    MODE_CAP="$(tr '[:lower:]' '[:upper:]' <<< "${FLUTTER_MODE:0:1}")${FLUTTER_MODE:1}"
    SRC_DIR="$ROOT_DIR/build/windows/x64/runner/$MODE_CAP"
    REQUIRED_FILE="antic.exe"
    ;;
  macos)
    flutter build macos "--$FLUTTER_MODE" "${EXTRA_FLAGS[@]}" "${DART_DEFINES[@]}"
    MODE_CAP="$(tr '[:lower:]' '[:upper:]' <<< "${FLUTTER_MODE:0:1}")${FLUTTER_MODE:1}"
    SRC_DIR="$ROOT_DIR/build/macos/Build/Products/$MODE_CAP"
    REQUIRED_FILE="antic.app"
    ;;
  linux)
    flutter build linux "--$FLUTTER_MODE" "${EXTRA_FLAGS[@]}" "${DART_DEFINES[@]}"
    SRC_DIR="$ROOT_DIR/build/linux/x64/$FLUTTER_MODE/bundle"
    REQUIRED_FILE="antic"
    ;;
  android)
    flutter build apk "--$FLUTTER_MODE" "${EXTRA_FLAGS[@]}" "${DART_DEFINES[@]}"
    SRC_DIR="$ROOT_DIR/build/app/outputs/flutter-apk"
    REQUIRED_FILE="app-$FLUTTER_MODE.apk"
    ;;
  ios)
    flutter build ios "--$FLUTTER_MODE" --no-codesign "${EXTRA_FLAGS[@]}" "${DART_DEFINES[@]}"
    SRC_DIR="$ROOT_DIR/build/ios/iphoneos"
    REQUIRED_FILE="Runner.app"
    ;;
esac

if [[ ! -d "$SRC_DIR" ]]; then
  echo "[build] ERROR: Expected Flutter output directory not found: $SRC_DIR" >&2
  exit 1
fi

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"
cp -R "$SRC_DIR/." "$OUT_DIR/"

# Write build metadata manifest (no secrets)
cat > "$OUT_DIR/build-manifest.json" <<EOF
{
  "app": "antic",
  "version": "$APP_VERSION",
  "target": "$TARGET",
  "profile": "$PROFILE",
  "env": "$ANTIC_ENV_VALUE",
  "builtAtUtc": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
}
EOF

if [[ "$VALIDATE" == "true" ]]; then
  if [[ ! -e "$OUT_DIR/$REQUIRED_FILE" ]]; then
    echo "[build] ERROR: Validation failed — required artifact '$REQUIRED_FILE' missing in $OUT_DIR." >&2
    exit 1
  fi
  echo "[build] Validation passed: $OUT_DIR/$REQUIRED_FILE exists."
fi

echo "[build] Successfully built $TARGET ($PROFILE) -> $OUT_DIR"
