#!/usr/bin/env bash
set -euo pipefail

# ANTIC Deployment Adapter: Cloudflare Pages
# Build command: bash deploy/cloudflare/build.sh
# Build output directory: dist/web

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

export ANTIC_FLUTTER_CACHE_DIR="${ANTIC_FLUTTER_CACHE_DIR:-$HOME/.cache/antic-flutter}"
export ANTIC_ENV="${ANTIC_ENV:-production}"

bash "$ROOT_DIR/scripts/build.sh" \
  --target web \
  --profile production \
  --base-href / \
  --out "$ROOT_DIR/dist/web"

# Cloudflare Pages SPA fallback
echo "/* /index.html 200" > "$ROOT_DIR/dist/web/_redirects"
