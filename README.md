<p align="center">
  <img src="assets/brand/antic_logo.png" alt="ANTIC Logo" width="136" />
</p>

<h1 align="center">ANTIC — Open-Source AI Development Environment</h1>

<p align="center">
  Build and manage agentic systems. Integrate, create, fine-tune, and train AI models.
</p>

---

**ANTIC** is a local-first, cross-platform AI workbench built with Flutter, Dart, Riverpod, and SQLite (Drift).

Right now, working with AI locally means juggling half a dozen apps: one for Ollama, another for Hugging Face downloads, a separate server for image generation, terminal scripts for MCP servers, and scattered text files for agent prompts and memory. ANTIC puts all of that into a single desktop and web workspace that runs on your own machine or self-hosted server—with no cloud lock-in.

> **Project status:** ANTIC is in active early development (`0.1.0`). Agent Studio, local & cloud model management, Model Playground (raw + agentic chat + image generation), MCP, and Voice/Speech work today. **Model Lab** (datasets, fine-tuning, training, evaluation, and quantization) is planned next.

---

## What works today

### Workspaces
- **Local workspaces** stored in any folder on your machine with a manifest file and local `media/` folder.
- **Self-hosted workspaces** connected over HTTP/WebSocket so remote downloads stay on the server instead of your client.
- **Shared host storage**: multiple local workspaces on the same machine share downloaded weights and local runtimes without duplicating gigabytes of files. Deleting a model from one workspace keeps the files on disk until no workspace references them.
- Export and import workspace settings as JSON.

### Agent Studio
- **Visual agent hierarchies** in **Radial**, **Tree**, and **Graph** layouts with drag-and-drop node positioning and a 4-edge-dockable floating sidebar.
- **Full per-agent workspace**:
  - **Soul & Brain**: purpose, personality, system instructions, constraints, planning and execution settings.
  - **Memory**: working, short-term, and long-term memory with search and automatic retrieval into context.
  - **Skills, Tools & Permissions**: reusable skills, schema-checked tools, and explicit permission boundaries.
  - **MCP (Model Context Protocol)**: connect `stdio` and Streamable HTTP MCP servers with live tool, resource, and prompt discovery.
  - **Knowledge**: index local workspace files and folders per agent.
  - **Chat**: talk directly to any configured agent with streaming, thinking traces, and rich Markdown rendering.

### Model Hub & Unified Registry
- **Browse Hugging Face inside the app**: live search with modality filters (Text, Image Gen, Image Edit, Audio TTS, Speech STT, Video, Multimodal, Embeddings), author, framework (`transformers`, `diffusers`, `gguf`, `onnx`), and sort controls.
- **Pre-download inspection**: inspects `config.json`, `model_index.json`, commit SHA, precision, license, README excerpt, Input → Output capabilities, and warns when a repo is a LoRA/VAE/adapter rather than a standalone model.
- **Multiple sources**: native **Ollama** pulls (keeping Ollama's own blob storage), **Hugging Face** (single files or full multi-file Diffusers repos with nested folders), **GitHub Releases**, **Direct URLs** (resumable + SHA-256), and **Local Import**.
- **One clean registry**: groups related acquisitions (e.g. Ollama `qwen3.5:4b` and Hugging Face `Qwen/Qwen3.5-4B`) under one expandable model entry with modality filters (`All`, `Text`, `Image`, `Audio`, `Video`).
- **Universal AI API Connector**: connect OpenAI, Anthropic, Google Gemini, OpenRouter, LM Studio, or any custom HTTP/SSE/NDJSON endpoint with configurable request/response mappings and OpenAPI import/export.

### Model Playground & In-Chat Image Generation
- **Raw Model Mode**: clean, direct prompting with model-family default temperatures, model-native **Thinking effort** flyout (`Off` / `Low` / `Medium` / `High`), image/document/audio attachments (`Ctrl+V` clipboard paste works), and full conversation history.
- **Agentic Mode**: gives the selected model workspace-jailed filesystem tools, PowerShell/shell command execution (with approval prompts for destructive commands), and explicit recall tools to search your past chats.
- **Image generation right in chat**: select a local image model (e.g. Diffusers models like Z-Image Turbo or FLUX.2 Klein) and the chat adapts with model-specific controls (aspect/resolution, steps, guidance scale and negative prompt only when supported, seed, batch size, image-to-image reference strength) and renders generated PNGs inline with **Save As**.
- **Background execution**: models keep thinking and streaming even when you switch chats or browse elsewhere in the app, with live spinners and unread dots in the sidebar.
- **Rich rendering**: Markdown, tables, callouts, copyable code blocks, `antic-card` / `antic-chart` blocks, and scrollable, selectable, copyable Thinking traces.

### Managed Local Runtime (No Manual Python or ComfyUI Needed)
- Automatically detects your OS, RAM, disk, NVIDIA driver, and supported CUDA version (`nvidia-smi` + Windows CIM) without blindly installing broken CUDA builds.
- Installs an isolated standalone Python 3.11 + pinned PyTorch + Hugging Face Diffusers runtime under ANTIC's app data folder (`trust_remote_code=False`), with Start/Stop, Update, Repair, Diagnostics, and Uninstall (never touching your model weights).
- Optional external **ComfyUI** server support is also included.

### Voice & Speech
- Workspace-scoped **STT & TTS** directory supporting offline OS-native speech (Windows `System.Speech`, macOS `say`, Linux `espeak-ng`), Piper, Kokoro, eSpeak NG, whisper.cpp, faster-whisper, OpenAI, ElevenLabs, Google Cloud, Azure, Deepgram, and AssemblyAI.
- Real-time microphone recording bar and automatic language detection for TTS playback.

---

## What's not built yet

Being upfront about what is still in progress or planned:

- **Model Lab (Create, Fine-Tune, Train, Evaluate)**: dataset management, LoRA/QLoRA/SFT fine-tuning, side-by-side model evaluation/benchmarking, and GGUF/ONNX quantization & conversion are **planned**, not built yet.
- **Managed Diffusers Video Generation**: video repos (e.g. Wan 2.2, LTX-Video) can be searched and inspected, and ComfyUI has a video workflow path, but native managed Diffusers video generation is disabled until end-to-end video validation passes.
- **Autonomous Multi-Agent Delegation**: agents can be arranged in hierarchies and run tools individually, but live parent-to-child task delegation across nodes is not wired yet.
- **SSH Workspace Provisioning**: the SSH tab exists in the UI, but the backend provisioner is currently a stub (`UnimplementedSshWorkspaceProvisioner`).
- **AMD GPU Native Acceleration on Windows**: detected honestly and routed to CPU fallback instead of installing unsupported CUDA builds.
- **AWS Speech Providers**: Amazon Polly and Amazon Transcribe are marked *Planned* (AWS SigV4 signing not implemented yet).
- **Platform parity**: primarily developed and tested on **Windows** and **Web**. Flutter targets for macOS, Linux, Android, and iOS exist in the repo, but native hardware probing, clipboard paste, and runtime testing have not been verified end-to-end on those platforms yet.

---

## Quick Start

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) 3.x (Dart `^3.14.3`)
- **Windows desktop**: Developer Mode enabled + Visual Studio **Desktop development with C++** workload
- **Optional**: [Ollama](https://ollama.com/) installed locally (`http://127.0.0.1:11434`)

### Run locally

```bash
git clone https://github.com/AllahWeTrust/Antic.git
cd Antic
flutter pub get
dart run build_runner build
flutter run -d windows
```

### Test & build

```bash
flutter analyze
flutter test

flutter build windows --release
flutter build web --release
```

---

## Project Layout

```text
lib/
├── app/            # App entry, GoRouter routes, dependency bootstrap
├── core/           # Dynamic 4-color theme, 5-tier responsive layout, shared UI widgets
├── domain/         # Pure Dart models, capability classifiers, hardware & connector contracts
├── application/    # Riverpod controllers (Workspaces, Agent Studio, Model Hub, Speech)
├── infrastructure/ # Drift/SQLite v12 DB, Ollama/HF/MCP/Speech adapters, Managed Runtime
└── presentation/   # Onboarding, Agent Studio, Agent Workspace, Models Hub, Playground, Settings
```

---

## Contributing & License

Issues and pull requests are welcome at [github.com/AllahWeTrust/Antic](https://github.com/AllahWeTrust/Antic). Keep `lib/domain/` free of Flutter imports, use `AnticColors` instead of hardcoded colors, and make sure `flutter analyze` and `flutter test` pass before opening a PR.

No root `LICENSE` file has been added yet. The bundled `Cinzel` font is licensed under the SIL Open Font License 1.1 ([`assets/fonts/Cinzel-OFL.txt`](assets/fonts/Cinzel-OFL.txt)).
