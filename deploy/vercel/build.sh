#!/usr/bin/env bash
set -euo pipefail

# ANTIC Deployment Adapter: Vercel
# Delegates SDK installation and compilation to the central build engine.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

# Cache Flutter inside Vercel's persistent build cache when available
export ANTIC_FLUTTER_CACHE_DIR="${ANTIC_FLUTTER_CACHE_DIR:-/vercel/.cache/antic-flutter}"
export ANTIC_ENV="${ANTIC_ENV:-production}"

bash "$ROOT_DIR/scripts/build.sh" \
  --target web \
  --profile production \
  --base-href / \
  --out "$ROOT_DIR/dist/web"
