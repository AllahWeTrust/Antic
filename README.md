<p align="center">
  <img src="assets/brand/antic_logo.png" alt="ANTIC Logo" width="136" />
</p>

<h1 align="center">ANTIC — Open-Source AI Development Environment</h1>

<p align="center">
  Build and manage agentic systems. Integrate, create, fine-tune, and train AI models.
</p>

---

## Why ANTIC?

Building with AI today is fragmented. You bounce between one app to run local LLMs, a browser to hunt down models on Hugging Face, a separate web UI to generate images, a terminal to wire up MCP servers and tools, and scattered config files to keep track of API keys, prompts, and agent memory.

**ANTIC replaces that entire patchwork with one open-source environment you actually own.**

Run it locally on your own machine or connect it to your own server—no vendor lock-in, no mandatory cloud subscriptions, and no fighting Python environments just to test a model.

---

## What ANTIC Solves

### One Home for Every AI Model
Stop maintaining separate launchers for text, vision, image, and speech models. Discover, inspect, and pull models from Ollama, Hugging Face, GitHub, direct URLs, or local files—or connect any cloud or custom API (OpenAI, Anthropic, Gemini, OpenRouter, LM Studio, and more)—and manage them all in one place. Multiple workspaces on the same machine share downloaded weights automatically so you never waste disk space duplicating gigabytes of models.

### Zero-Setup Local Execution
Running local image and multimodal models shouldn't require manually installing Python, debugging CUDA versions, or configuring external servers. ANTIC detects your hardware, provisions an isolated local inference runtime automatically under the hood, and keeps runtimes out of your way so you focus on your models—not your dependencies.

### Design Real Agentic Systems
Go beyond single prompt boxes. Structure AI agents visually, give each agent its own identity, memory, knowledge base, skills, MCP integrations, and strict permission boundaries, and test them directly inside your workspace.

### Raw Experimentation & Hands-On Execution—In One Playground
Switch seamlessly between **Raw Model Mode** (direct, unopinionated testing with any text, vision, or image-generation model) and **Agentic Mode** (where models can read workspace files, run permitted commands, and recall past conversations). Generate images right inside chat with controls that adapt automatically to each model, and keep multiple models working in the background without losing your place.

### Voice & Speech Without Lock-In
Use offline, on-device speech or connect your preferred cloud TTS/STT providers per workspace—with live dictation and automatic language detection built in.

### Built to Grow Into a Full Model Lab
ANTIC is designed to take you from running models to building them. The next major phase brings **Model Lab** directly into the same workspace—dataset management, fine-tuning (LoRA/QLoRA/SFT), training, evaluation, and quantization—so your entire AI lifecycle lives under one roof.

---

## What's Ready Today vs. Coming Next

| Area | Status |
|---|---|
| **Workspaces** (local & self-hosted, shared host model library) | Available |
| **Agent Studio** (visual hierarchies, memory, knowledge, tools, MCP, permissions, chat) | Available |
| **Model Hub & Universal API Connector** (Ollama, Hugging Face, GitHub, URL, local import, cloud/custom APIs) | Available |
| **Model Playground** (Raw & Agentic modes, vision attachments, in-chat image generation, background runs) | Available |
| **Managed Local Runtime** (automatic hardware detection & isolated PyTorch/Diffusers provisioning on Windows) | Available |
| **Voice & Speech** (offline & cloud TTS/STT, live dictation, auto language detection) | Available |
| **Model Lab** (create, fine-tune, train, evaluate, and quantize models) | Planned |
| **Autonomous Multi-Agent Delegation** (live task handoff across agent hierarchies) | Planned |
| **Native Managed Video Generation** (end-to-end validated local video pipelines) | In Progress |
| **Full Cross-Platform Parity** (verified end-to-end on Windows & Web; macOS, Linux, iOS, Android in progress) | In Progress |

---

## Get Started

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) 3.x (Dart `^3.14.3`)
- **Windows**: Developer Mode enabled + Visual Studio Desktop development with C++
- **Optional**: [Ollama](https://ollama.com/) for local LLM inference

### Run Locally
```bash
git clone https://github.com/AllahWeTrust/Antic.git
cd Antic
flutter pub get
dart run build_runner build
flutter run -d windows
```

### Verify & Build
```bash
flutter analyze
flutter test
bash scripts/build.sh --target web --profile production
```

See [docs/BUILD_AND_RELEASE.md](docs/BUILD_AND_RELEASE.md) for the unified cross-platform build engine (`web`, `windows`, `macos`, `linux`, `android`, `ios`), release packager, and deployment adapters (Vercel, Netlify, Cloudflare Pages, GitHub Pages, Docker, and bare-metal Linux).

---

## Self-Hosting & Server Deployment

ANTIC ships with a standalone, zero-dependency headless server ([bin/antic_server.dart](bin/antic_server.dart)) that serves the compiled **Flutter Web Panel** on `/` and exposes authenticated REST/proxy APIs (`/api/v1/*`) on port `8420`.

### Option 1: Docker Compose (Recommended)

> **Security Requirement (First Deploy):** Headless server deployments (`docker compose`, Dokploy, bare-metal) **require** `ANTIC_ADMIN_EMAIL` and `ANTIC_ADMIN_PASSWORD` (min 8 chars) before first boot. `antic-server` refuses to bind port `8420` without them so first-run setup is never exposed to unauthenticated takeover.

```bash
git clone https://github.com/AllahWeTrust/Antic.git
cd Antic
cp .env.example .env
# Edit .env and set REQUIRED ANTIC_ADMIN_EMAIL, ANTIC_ADMIN_PASSWORD (min 8 chars), and ANTIC_ACCESS_TOKEN
docker compose up -d --build
```
- Data (workspaces, models, media) persists in the `antic-data` volume (`/data`).
- To run **Ollama** alongside ANTIC on the same server (with optional NVIDIA GPU), uncomment the `ollama` service in [docker-compose.yml](docker-compose.yml) and set `OLLAMA_HOST=http://ollama:11434`.

### Option 2: Dokploy (One-Click VPS Deployment)
1. In **Dokploy**, click **Create Service → Compose** (or **Application → Dockerfile**) and connect your ANTIC Git repository.
2. Add a persistent volume mount to `/data`.
3. In the **Environment** tab, set the **required** admin credentials and token **before deploying**:
   ```env
   # REQUIRED on first deploy (server refuses to start without these):
   ANTIC_ADMIN_NAME=Admin
   ANTIC_ADMIN_EMAIL=you@example.com
   ANTIC_ADMIN_PASSWORD=your-strong-password-min-8-chars
   ANTIC_ACCESS_TOKEN=your-strong-secret-token
   ANTIC_PORT=8420
   # Optional local inference proxies:
   OLLAMA_HOST=http://ollama:11434
   COMFYUI_HOST=http://comfyui:8188
   ANTIC_DIFFUSERS_HOST=http://127.0.0.1:18420
   ```
4. In the **Domains** tab, bind `antic.yourdomain.com` → container port `8420` with **HTTPS** enabled.
5. Click **Deploy**. Dokploy automatically monitors `/api/v1/health`.

### Option 3: Without Docker (Bare-Metal Linux + `systemd`)
```bash
git clone https://github.com/AllahWeTrust/Antic.git
cd Antic
chmod +x scripts/install-server.sh
ANTIC_ADMIN_EMAIL=you@example.com ANTIC_ADMIN_PASSWORD=your-strong-password ./scripts/install-server.sh
```
This compiles the native `antic-server` AOT binary + Flutter Web bundle, prompts for required admin credentials if not supplied via env, writes `chmod 600 /etc/antic-server.env`, and installs/starts `antic-server.service`.

Put **Caddy** (automatic HTTPS) in front of port `8420`:
```caddy
antic.yourdomain.com {
  reverse_proxy 127.0.0.1:8420
}
```

### Accessing the Panel
- **Web Browser:** Open `https://antic.yourdomain.com` (or `http://<server-ip>:8420`).
- **ANTIC Desktop App:** Click **Add Workspace → Self-Hosted / Remote Server**, enter `https://antic.yourdomain.com`, and supply your `ANTIC_ACCESS_TOKEN`.

### Server Environment Variables
| Variable | Default | Description |
|---|---|---|
| `ANTIC_HOST` | `0.0.0.0` | Bind address |
| `ANTIC_PORT` | `8420` | HTTP port |
| `ANTIC_DATA_DIR` | `/data` | Persistent storage for SQLite DB, models, and media |
| `DATABASE_URL` | *(SQLite default)* | Empty/`sqlite://...` → SQLite WAL; `postgres://...` → PostgreSQL; `mysql://...` / `mariadb://...` → MySQL/MariaDB |
| `ANTIC_WEB_DIR` | `/app/web` | Compiled Flutter Web static assets (`build/web`) |
| `ANTIC_ADMIN_NAME` | `Admin` | Pre-seeded admin display name on first boot |
| `ANTIC_ADMIN_EMAIL` | **REQUIRED** | **Mandatory on first deploy.** Pre-seeded admin email (server refuses to bind port `8420` without it) |
| `ANTIC_ADMIN_PASSWORD` | **REQUIRED** | **Mandatory on first deploy.** Pre-seeded admin password (min 8 chars, salted+hashed in SQL DB; never exposed to open setup) |
| `ANTIC_ACCESS_TOKEN` | *(recommended)* | Static Bearer / `X-Antic-Token` secret for ANTIC Desktop / remote sync & automation |
| `ANTIC_ALLOW_UNAUTHENTICATED` | `false` | Set `true` only on an isolated private LAN/VPN (never on public internet) |
| `OLLAMA_HOST` | *(empty)* | Upstream Ollama URL proxied at `/api/v1/proxy/ollama` |
| `COMFYUI_HOST` | *(empty)* | Upstream ComfyUI URL proxied at `/api/v1/proxy/comfyui` |
| `ANTIC_DIFFUSERS_HOST` | *(empty)* | Upstream ANTIC Managed Diffusers Runtime URL proxied at `/api/v1/proxy/diffusers` |

---

## Contributing

ANTIC is open-source and in active early development. Bug reports, architectural ideas, and pull requests are welcome at [github.com/AllahWeTrust/Antic](https://github.com/AllahWeTrust/Antic).

Before opening a PR, please run `flutter analyze` and `flutter test`.

> No root `LICENSE` file has been published yet. The bundled Cinzel font is licensed under the SIL Open Font License 1.1 ([assets/fonts/Cinzel-OFL.txt](assets/fonts/Cinzel-OFL.txt)).
