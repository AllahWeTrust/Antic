#!/usr/bin/env bash
set -euo pipefail

# ANTIC Unified Release Packager
# Builds one or more targets via scripts/build.sh, packages versioned artifacts
# into dist/releases/v<version>/, and writes SHA256SUMS.txt.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

TARGETS_CSV="web"
PROFILE="production"
BASE_HREF="/"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --targets) TARGETS_CSV="${2:-web}"; shift 2 ;;
    --profile) PROFILE="${2:-production}"; shift 2 ;;
    --base-href) BASE_HREF="${2:-/}"; shift 2 ;;
    *) echo "[release] Unknown option: $1" >&2; exit 2 ;;
  esac
done

APP_VERSION="$(grep -E '^version:' "$ROOT_DIR/pubspec.yaml" | head -n1 | awk '{print $2}' | tr -d '\r' | cut -d'+' -f1 || echo '0.1.0')"
RELEASE_DIR="$ROOT_DIR/dist/releases/v$APP_VERSION"
mkdir -p "$RELEASE_DIR"

IFS=',' read -ra TARGETS <<< "$TARGETS_CSV"
for t in "${TARGETS[@]}"; do
  t="$(echo "$t" | xargs)"
  [[ -z "$t" ]] && continue
  echo "[release] Building target: $t ($PROFILE)..."
  bash "$ROOT_DIR/scripts/build.sh" --target "$t" --profile "$PROFILE" --base-href "$BASE_HREF"

  ARCHIVE_NAME="antic-v${APP_VERSION}-${t}.tar.gz"
  tar -czf "$RELEASE_DIR/$ARCHIVE_NAME" -C "$ROOT_DIR/dist" "$t"
  echo "[release] Packaged: $RELEASE_DIR/$ARCHIVE_NAME"
done

# Generate SHA-256 checksums for all packaged artifacts
(
  cd "$RELEASE_DIR"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum antic-v*.tar.gz > SHA256SUMS.txt
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 antic-v*.tar.gz > SHA256SUMS.txt
  fi
)

echo "[release] Release v$APP_VERSION ready in $RELEASE_DIR"
