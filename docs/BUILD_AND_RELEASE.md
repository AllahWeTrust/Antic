# ANTIC — Unified Cross-Platform Build & Release Architecture

ANTIC uses a **provider-independent build and release engine** centered on [`build.config.json`](../build.config.json) and reusable scripts under [`scripts/`](../scripts/). Hosting providers (Vercel, Netlify, Cloudflare Pages, GitHub Pages, Docker, bare-metal Linux) are thin adapters that invoke the exact same central build engine without duplicating Flutter SDK or compilation logic.

---

## 1. Architecture Overview

```text
build.config.json                 # Single source of truth: SDK versions, targets, profiles, safe env whitelist
scripts/
  install-dependencies.sh         # SDK detection/bootstrap, version check, pub get, build_runner
  build.sh                        # Central build engine (web, windows, macos, linux, android, ios)
  build.ps1                       # Native Windows PowerShell wrapper using build.config.json
  release.sh                      # Versioned release packager -> dist/releases/v<version>/ + SHA256SUMS.txt
  install-server.sh               # Generic bare-metal Linux systemd installer (uses build.sh)
deploy/
  vercel/build.sh                 # Vercel adapter (invoked by vercel.json)
  netlify/build.sh                # Netlify adapter (invoked by netlify.toml)
  cloudflare/build.sh             # Cloudflare Pages adapter (+ _redirects SPA fallback)
  github-pages/build.sh           # GitHub Pages adapter (+ base-href, 404.html, .nojekyll)
vercel.json                       # Lightweight Vercel config -> dist/web
netlify.toml                      # Lightweight Netlify config -> dist/web
Dockerfile                        # Multi-stage Docker image (uses build.sh + dart compile exe)
```

---

## 2. Central Build Commands

### Linux / macOS / CI (`bash`)
```bash
# Production Web build -> dist/web/
bash scripts/build.sh --target web --profile production

# Debug / Release / Production desktop or mobile builds
bash scripts/build.sh --target linux --profile production
bash scripts/build.sh --target macos --profile production
bash scripts/build.sh --target android --profile release
bash scripts/build.sh --target ios --profile release

# Versioned release archives + SHA-256 checksums -> dist/releases/v<version>/
bash scripts/release.sh --targets web,linux --profile production
```

### Windows (`PowerShell`)
```powershell
powershell -ExecutionPolicy Bypass -File scripts\build.ps1 -Target web -Profile production
powershell -ExecutionPolicy Bypass -File scripts\build.ps1 -Target windows -Profile production
powershell -ExecutionPolicy Bypass -File scripts\build.ps1 -Target android -Profile release
```

---

## 3. Build Profiles & Environment Variables

| Profile | Flutter Mode | Default `ANTIC_ENV` | Extra Flags |
|---|---|---|---|
| `debug` | `--debug` | `development` | *(none)* |
| `release` | `--release` | `staging` | *(none)* |
| `production` | `--release` | `production` | `--tree-shake-icons` |

**Security rule:** Only public, non-secret variables (`ANTIC_ENV`, `ANTIC_API_BASE_URL`, `ANTIC_BASE_HREF`) are passed to frontend `--dart-define` flags. Server secrets (`ANTIC_ADMIN_PASSWORD`, `ANTIC_ACCESS_TOKEN`, provider API keys) must **never** be embedded in frontend artifacts.

**Mandatory First-Deploy Server Credentials:** Headless/Docker/Dokploy/VPS deployments (`bin/antic_server.dart`, `docker-compose.yml`, `scripts/install-server.sh`) **require** `ANTIC_ADMIN_EMAIL` and `ANTIC_ADMIN_PASSWORD` (minimum 8 characters) to be configured in the server environment before first boot. Without them, `antic-server` exits with code `2` and refuses to bind port `8420` so no unauthenticated setup page can ever be exposed on the internet.

---

## 4. Provider Deployment Adapters

| Provider | Build Command | Output Dir | Notes |
|---|---|---|---|
| **Vercel** | `bash deploy/vercel/build.sh` *(via `vercel.json`)* | `dist/web` | SPA rewrites + immutable asset cache headers |
| **Netlify** | `bash deploy/netlify/build.sh` *(via `netlify.toml`)* | `dist/web` | `/* -> /index.html 200` redirect |
| **Cloudflare Pages** | `bash deploy/cloudflare/build.sh` | `dist/web` | Generates `_redirects` for SPA routing |
| **GitHub Pages** | `GITHUB_PAGES_BASE_HREF=/Antic/ bash deploy/github-pages/build.sh` | `dist/web` | Sets `--base-href`, copies `404.html`, writes `.nojekyll` |
| **Docker / Dokploy** | `docker compose up -d --build` | `/app/web` + `/app/antic-server` | Multi-stage `Dockerfile` calls `scripts/build.sh` |
| **Self-Hosted Linux** | `./scripts/install-server.sh` | `/var/lib/antic/web` | Calls `scripts/build.sh` + installs `systemd` unit |

---

## 5. Artifact Layout (`dist/` — Git-ignored)

```text
dist/
  web/                # index.html, flutter_bootstrap.js, main.dart.js, build-manifest.json
  windows/            # antic.exe, flutter_windows.dll, data/, build-manifest.json
  macos/              # antic.app, build-manifest.json
  linux/              # antic, lib/, data/, build-manifest.json
  android/            # app-release.apk, build-manifest.json
  ios/                # Runner.app, build-manifest.json
  releases/
    v0.1.0/
      antic-v0.1.0-web.tar.gz
      SHA256SUMS.txt
```
