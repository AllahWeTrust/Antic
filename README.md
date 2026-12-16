<p align="center">
  <img src="assets/brand/antic_logo.png" alt="ANTIC — Local AI Agent Studio & Multimodal Model Runtime" width="140" />
</p>

<h1 align="center">ANTIC — Open-Source AI Agent Studio, Local LLM Workspace & Multimodal Runtime</h1>

<p align="center">
  <strong>Ancient Intelligence · Future Technology</strong><br />
  Build, orchestrate, and run persistent multi-agent AI teams, local LLMs (Ollama & Hugging Face), MCP servers, and managed PyTorch/Diffusers image generation — all in one fast, cross-platform desktop & web workspace.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-3.x-0175C2?logo=dart&logoColor=white" alt="Dart" />
  <img src="https://img.shields.io/badge/Database-SQLite%20%2F%20Drift-003B57?logo=sqlite&logoColor=white" alt="SQLite Drift" />
  <img src="https://img.shields.io/badge/Local%20AI-Ollama%20%7C%20Hugging%20Face%20%7C%20Diffusers-10B981" alt="Local AI" />
  <img src="https://img.shields.io/badge/Protocols-MCP%20%7C%20Universal%20API%20Connector-10B981" alt="MCP and Universal API Connector" />
  <img src="https://img.shields.io/badge/Platforms-Windows%20%7C%20macOS%20%7C%20Linux%20%7C%20Web-111827" alt="Cross-Platform" />
</p>

---

## What is ANTIC?

**ANTIC** is an open-source, local-first **AI Agent Studio** and **multimodal local AI workbench** built with Flutter, Dart, Riverpod, and Drift/SQLite. Unlike basic chat wrappers, ANTIC gives developers, researchers, and power users a single workspace to:

- **Design & orchestrate multi-agent hierarchies** in interactive **Radial**, **Tree**, and **Graph** views.
- **Configure every agent deeply** — Soul (identity & constraints), Brain (execution strategy), Working/Short-Term/Long-Term Memory, Models, Skills, Tools, **MCP (Model Context Protocol)** servers, Knowledge files, and Permissions.
- **Browse, inspect, and download models directly inside the app** from **Ollama Library**, **Hugging Face**, **GitHub Releases**, **Direct URLs**, and **Local Import** — with canonical model grouping, SHA-256 verification, and host-level deduplication across workspaces.
- **Run local image generation with zero manual Python/ComfyUI setup** via ANTIC's first-party managed **PyTorch + Hugging Face Diffusers** runtime (automatic NVIDIA CUDA / CPU hardware detection) plus optional **ComfyUI** integration.
- **Connect any cloud or self-hosted AI API** (OpenAI, Anthropic Claude, Google Gemini, OpenRouter, vLLM, llama.cpp, LM Studio, or custom endpoints) through one **Universal AI API Connector** — without hardcoded provider lock-in.

---

## Key Features

### 1. Visual Multi-Agent Studio & Agent Workspace
- **3 Interactive Hierarchy Views**: Switch between **Radial**, **Tree**, and **Graph** layouts with drag-and-drop positioning and live status indicators.
- **Complete Agent Configuration**: Dedicated workspace per agent covering **Overview**, **Soul**, **Brain**, **Memory** (working / short-term / long-term + hybrid retrieval), **Models**, **Skills**, **Tools**, **MCP Servers** (stdio & Streamable HTTP with live tool/resource discovery), **Knowledge** indexing, and **Permissions**.
- **Rich Message Rendering**: Shared Markdown renderer across Agent Chat and Model Playground with syntax-styled code blocks + 1-click copy, tables, callouts, structured `antic-card` / `antic-chart` blocks, and collapsible live **Thinking** traces (`Thought for Xs`) with selectable/copyable reasoning.

### 2. Unified Model Discovery, Acquisition & Canonical Registry
- **Built-in Hugging Face Browser**: Search Hugging Face live with modality filters (**Text**, **Image Generation**, **Image Editing**, **Audio TTS**, **Speech STT**, **Video**, **Multimodal VLM**, **Embeddings**), author/org, framework (`transformers`, `diffusers`, `gguf`, `onnx`), and sort controls.
- **Pre-Download Deep Inspection**: Inspects `config.json`, `model_index.json`, `safetensors` metadata, commit SHA, license, model card, explicit **Input → Output** capabilities, and detects non-standalone artifacts (LoRAs, VAEs, adapters) before downloading.
- **Native Ollama Integration**: Pulls models via Ollama's native API while preserving Ollama-managed blob storage and automatic inference linking.
- **Canonical Identity & Shared Host Storage**: Groups related acquisitions (e.g., Ollama `qwen3.5:4b` and Hugging Face `Qwen/Qwen3.5-4B`) as variants under one model entry, shares physical weights across local workspaces with reference-counted safe deletion, and never duplicates multi-GB files.

### 3. Managed Local AI Inference Runtime (No Manual Python Setup)
- **Zero-Setup PyTorch + Diffusers Runtime**: Bootstraps an isolated, ANTIC-managed Python environment with pinned dependencies, resumable downloads, health checks, repair, and uninstall (never deleting model weights).
- **Hardware-Aware Provisioning**: Automatically detects GPU vendor, VRAM, driver version, compatible CUDA version (`cu124`/`cu121`/`cu118`), system RAM, and disk space before installing.
- **Unified Media Generation**: Text-to-image, image-to-image, image editing, seed, and batch generation saved directly to `<workspace>/media/`, with optional external ComfyUI backend support.

### 4. Agentic Model Playground & Multimodal Chat
- **Raw Model vs. Agentic Mode**: Switch seamlessly between raw direct model prompting and tool-enabled **Agentic Mode** (workspace-jailed filesystem tools, terminal command execution with approval gates, and explicit past-conversation recall tools).
- **Antigravity-Style Model & Thinking Effort Selector**: Hover any reasoning model to adjust **Thinking effort** (`Off` / `Low` / `Medium` / `High`) and model-specific default **Temperature**.
- **Multimodal & Voice**: Paste images (`Ctrl+V`), attach documents/images/audio, use **Speech-to-Text (STT)** live voice input and **Text-to-Speech (TTS)** playback with automatic language detection.

---

## Comparison

| Capability | Basic LLM Chat UI | ANTIC |
|---|---|---|
| Visual Multi-Agent Hierarchy (Radial / Tree / Graph) | No | Yes |
| Local Ollama + Live Hugging Face Browser + GGUF/Safetensors | Partial | Yes |
| Managed Local PyTorch/Diffusers Image Runtime (No Python Setup) | No | Yes |
| Native MCP (Model Context Protocol) Server Discovery & Tools | Limited | Yes |
| Universal Provider-Agnostic AI API Connector | No | Yes |
| Cross-Workspace Model Deduplication & Ref-Counted Storage | No | Yes |
| Raw Model + Tool-Calling Agentic Playground + Voice STT/TTS | Partial | Yes |

---

## Architecture

Clean, layered Clean-Architecture structure under `lib/`:

- `lib/domain/` — Pure Dart entities, canonical model identities, capability classifiers, hardware profiles, universal connector & interaction contracts, and repository ports (zero Flutter dependencies).
- `lib/application/` — Riverpod controllers and use cases (`WorkspaceService`, `AgentStudioController`, `ModelHubController`, `WorkspaceSpeechController`).
- `lib/infrastructure/` — Drift/SQLite persistence (`AppDatabase`, schema v12), `ManagedRuntimeManager`, `HardwareDetector`, `ModelAcquisitionService`, `ModelProviderGateway`, `UniversalConnectorEngine`, `PlaygroundToolExecutor`, `ConversationRetrievalService`, `McpClientService`, `ManagedDiffusersMediaAdapter`, `ComfyUiMediaAdapter`, and `WorkspaceSpeechGateway`.
- `lib/core/` — Dynamic 4-color theme system (`AnticColors`), responsive 5-tier layout system, and reusable UI primitives.
- `lib/presentation/` — Workspace onboarding, Agent Studio canvas, Agent Workspace, Models Hub, Model Playground, Media Generation, and Voice & Speech settings.
- `lib/app/` — Composition root (`bootstrap.dart`) and GoRouter navigation (`app.dart`, `routes.dart`).

---

## Quick Start

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) 3.x (Dart 3.x)
- For Windows desktop builds: Windows Developer Mode + Visual Studio **Desktop development with C++** workload
- Optional: [Ollama](https://ollama.com/) installed locally for Ollama Library models

### Install, Generate & Test

```powershell
flutter pub get
dart run build_runner build
flutter analyze
flutter test
```

### Run & Build

```powershell
# Windows Desktop
flutter run -d windows
flutter build windows --release

# Web
flutter run -d chrome
flutter build web --release

# macOS / Linux
flutter run -d macos
flutter run -d linux
```

To test list virtualization with a large workspace dataset, pass `--dart-define=ANTIC_DEMO_BULK=500`.

---

## Frequently Asked Questions (FAQ)

**Does ANTIC require a cloud account or paid API key?**
No. ANTIC is local-first. You can run local LLMs via Ollama or OpenAI-compatible servers and local image models via ANTIC's managed PyTorch/Diffusers runtime completely offline, or connect OpenAI, Anthropic, Gemini, OpenRouter, or any custom endpoint whenever you want.

**Do I need to install Python, PyTorch, or ComfyUI manually for image generation?**
No. ANTIC detects your GPU/drivers automatically and provisions an isolated, shared PyTorch + Diffusers runtime on demand without requiring system Python or an external ComfyUI installation.

**Are downloaded models duplicated across workspaces?**
No. Local model weights and managed runtimes live in shared host-level storage with reference-counted deletion, while each workspace stores only its own model registrations, agent assignments, settings, and conversations.

---

## Keywords & Topics

`ai-agents` · `agent-studio` · `multi-agent-orchestration` · `local-llm` · `ollama-gui` · `huggingface-browser` · `diffusers` · `pytorch` · `image-generation` · `mcp-client` · `model-context-protocol` · `ai-workspace` · `flutter-desktop` · `dart` · `sqlite` · `open-source-ai` · `self-hosted-ai` · `voice-ai`
