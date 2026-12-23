<p align="center">
  <img src="assets/brand/antic_logo.png" alt="ANTIC Logo" width="128" />
</p>

<h1 align="center">ANTIC</h1>

<p align="center">
  <strong>Source-Available Local-First AI Development Environment</strong><br/>
  Build and manage agentic systems. Run, connect, and orchestrate local & cloud AI models from Desktop or Web.
</p>

---

## How ANTIC Works: Local vs. Web

ANTIC separates the **interface** from the **compute runtime**, so you can work locally on your machine or control the exact same workspaces from any browser:

- **Desktop (Local Host):** Runs natively on Windows (macOS/Linux in progress) with a local SQLite database, local LLM/image runtimes (Ollama, Managed PyTorch/Diffusers, ComfyUI), OS Speech, and workspace file/terminal tools. Multiple workspaces on the same machine share downloaded model weights automatically.
- **Web (Remote Panel & Static Client):** Open ANTIC in any browser — either served directly from your Desktop/VPS `antic-server` or hosted on a static CDN (Vercel, Netlify, Cloudflare Pages).
  - **Real-Time Sync:** Workspaces, agents, settings, triggers, and live streaming responses stay in sync bidirectionally over HTTPS + WebSocket.
  - **Host-Side Compute:** When you prompt a local model or generate images from Web, requests are routed through the connected workspace's authenticated `/api/v1/proxy/*` endpoints so **all compute runs on the host machine/server**, not in the browser.

---

## Features & Roadmap

| Area | Status |
|---|---|
| **Workspaces** (local & self-hosted, shared host model library, real-time WS sync) | Available |
| **Agent Studio** (Radial/Tree/Graph hierarchy, Soul, Brain, Memory, Knowledge, Skills, Tools, MCP, Triggers, Permissions, Chat) | Available |
| **Model Hub & Universal API Connector** (Ollama, Hugging Face, GitHub, URL, local import, OpenAI/Anthropic/Gemini/custom APIs) | Available |
| **Model Playground** (Raw & Agentic modes, vision/file attachments, in-chat image generation, background runs) | Available |
| **Managed Local Runtime** (hardware detection & isolated PyTorch/Diffusers runtime on Windows) | Available |
| **Voice & Speech** (offline OS & cloud TTS/STT, live dictation, auto language detection) | Available |
| **Native Managed Video Generation** | In Progress |
| **Full Cross-Platform Parity** (Windows & Web verified; macOS, Linux, iOS, Android in progress) | In Progress |
| **Model Lab** (datasets, LoRA/QLoRA/SFT fine-tuning, evaluation, quantization) | Planned |
| **Autonomous Multi-Agent Delegation** | Planned |

---

## Quick Start (Local Development)

**Prerequisites:** [Flutter SDK](https://docs.flutter.dev/get-started/install) 3.x (Dart `^3.14.3`), Visual Studio Desktop C++ workload on Windows, and optionally [Ollama](https://ollama.com/).

```bash
git clone https://github.com/AllahWeTrust/Antic.git
cd Antic
flutter pub get
dart run build_runner build
flutter run -d windows
```

### Build & Test

```bash
flutter analyze lib test
flutter test

# Unified build engine (targets: web, windows, macos, linux, android, ios)
bash scripts/build.sh --target web --profile production
```

On Windows PowerShell:
```powershell
powershell -ExecutionPolicy Bypass -File scripts\build.ps1 -Target web -Profile production
powershell -ExecutionPolicy Bypass -File scripts\build.ps1 -Target windows -Profile production
```

Outputs are written to `dist/<target>/`. Release archives with SHA-256 checksums can be built with `bash scripts/release.sh --targets web,linux --profile production`.

---

## Self-Hosting & Deployment

ANTIC includes a standalone, zero-dependency headless server ([`bin/antic_server.dart`](bin/antic_server.dart)) that serves the Web Panel on `/` and authenticated REST/WebSocket/proxy APIs (`/api/v1/*`) on port `8420`.

> **First-Deploy Security:** Headless deployments (`docker compose`, Dokploy, bare-metal) **require** `ANTIC_ADMIN_EMAIL` and `ANTIC_ADMIN_PASSWORD` (min 8 chars). `antic-server` refuses to start without them so first-run setup is never exposed on the public internet.

### 1. Desktop + Cloudflare Tunnel (Easiest for Personal PC)
1. Open ANTIC Desktop → **App Settings → Local Server & Remote Access**.
2. Start the Local Server (port `8420`) and connect a Cloudflare Named Tunnel (or Quick Tunnel).
3. Access your PC's workspaces and local GPU/Ollama from any browser at your tunnel URL.

### 2. Docker Compose / Dokploy (VPS)
```bash
git clone https://github.com/AllahWeTrust/Antic.git
cd Antic
cp .env.example .env
# Set ANTIC_ADMIN_EMAIL, ANTIC_ADMIN_PASSWORD (min 8 chars), and ANTIC_ACCESS_TOKEN
docker compose up -d --build
```
- Persistent storage mounts to `/data` (SQLite DB, models, media).
- For **Dokploy**: create a Compose service from this repo, mount `/data`, set the env vars below, bind your HTTPS domain to port `8420`, and deploy (healthcheck: `/api/v1/health`).
- To run Ollama in the same stack, uncomment the `ollama` service in [`docker-compose.yml`](docker-compose.yml) and set `OLLAMA_HOST=http://ollama:11434`.

### 3. Bare-Metal Linux (`systemd`)
```bash
ANTIC_ADMIN_EMAIL=you@example.com ANTIC_ADMIN_PASSWORD=your-strong-password ./scripts/install-server.sh
```
Reverse-proxy port `8420` with Caddy or Nginx for HTTPS.

### 4. Static Web Client (Vercel / Netlify / Cloudflare Pages / GitHub Pages)
Static hosting adapters in [`deploy/`](deploy/) build the Web UI into `dist/web`:
- **Vercel:** configured via [`vercel.json`](vercel.json) (`bash deploy/vercel/build.sh`)
- **Netlify:** configured via [`netlify.toml`](netlify.toml) (`bash deploy/netlify/build.sh`)
- **Cloudflare Pages:** `bash deploy/cloudflare/build.sh`
- **GitHub Pages:** `GITHUB_PAGES_BASE_HREF=/Antic/ bash deploy/github-pages/build.sh`

Static web clients connect to any ANTIC Desktop or self-hosted server via **Connect to Workspace** (Server URL + Access Token).

---

## Server Environment Variables

| Variable | Default | Description |
|---|---|---|
| `ANTIC_HOST` / `ANTIC_PORT` | `0.0.0.0` / `8420` | Bind address and HTTP port |
| `ANTIC_DATA_DIR` | `/data` | Persistent storage for SQLite DB, models, and media |
| `DATABASE_URL` | *(SQLite WAL)* | Optional `postgres://...`, `mysql://...`, or `mariadb://...` |
| `ANTIC_WEB_DIR` | `/app/web` | Compiled Flutter Web assets |
| `ANTIC_ADMIN_NAME` | `Admin` | Initial admin display name |
| `ANTIC_ADMIN_EMAIL` | **Required** | Initial admin email (mandatory on headless boot) |
| `ANTIC_ADMIN_PASSWORD` | **Required** | Initial admin password, min 8 chars (mandatory on headless boot) |
| `ANTIC_ACCESS_TOKEN` | *(recommended)* | Static Bearer / `X-Antic-Token` for Desktop/Web remote sync |
| `ANTIC_ALLOW_UNAUTHENTICATED` | `false` | Isolated private LAN/VPN only — never enable on public internet |
| `OLLAMA_HOST` | *(empty)* | Upstream Ollama URL proxied at `/api/v1/proxy/ollama` |
| `COMFYUI_HOST` | *(empty)* | Upstream ComfyUI URL proxied at `/api/v1/proxy/comfyui` |
| `ANTIC_DIFFUSERS_HOST` | *(empty)* | Upstream Managed Diffusers URL proxied at `/api/v1/proxy/diffusers` |

> **Frontend env rule:** Never embed server secrets (`ANTIC_ADMIN_PASSWORD`, `ANTIC_ACCESS_TOKEN`, API keys) into frontend `--dart-define` builds; only public flags (`ANTIC_ENV`, `ANTIC_API_BASE_URL`, `ANTIC_BASE_HREF`) belong in web builds.

---

## Contributing & License

Pull requests and issues are welcome at [github.com/AllahWeTrust/Antic](https://github.com/AllahWeTrust/Antic). Run `flutter analyze lib test` and `flutter test` before opening a PR.

- **Code:** Licensed under the [ANTIC Source-Available License](LICENSE) — free for personal and internal commercial use; redistribution, resale, and third-party hosted/SaaS offerings are not permitted without written permission.
- **Fonts:** The bundled Cinzel font is licensed under the SIL Open Font License 1.1 ([`assets/fonts/Cinzel-OFL.txt`](assets/fonts/Cinzel-OFL.txt)).
