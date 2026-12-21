#!/usr/bin/env bash
set -euo pipefail

# ANTIC Deployment Adapter: GitHub Pages
# Usage: GITHUB_PAGES_BASE_HREF=/Antic/ bash deploy/github-pages/build.sh

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

BASE_HREF="${GITHUB_PAGES_BASE_HREF:-/Antic/}"
export ANTIC_ENV="${ANTIC_ENV:-production}"

bash "$ROOT_DIR/scripts/build.sh" \
  --target web \
  --profile production \
  --base-href "$BASE_HREF" \
  --out "$ROOT_DIR/dist/web"

# GitHub Pages SPA fallback & Jekyll bypass
cp "$ROOT_DIR/dist/web/index.html" "$ROOT_DIR/dist/web/404.html"
touch "$ROOT_DIR/dist/web/.nojekyll"
