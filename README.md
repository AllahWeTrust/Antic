<p align="center">
  <img src="assets/brand/antic_logo.png" alt="ANTIC Logo" width="136" />
</p>

<h1 align="center">ANTIC — Open-Source AI Development Environment</h1>

<p align="center">
  Build and manage agentic systems. Integrate, create, fine-tune, and train AI models.
</p>

<p align="center">
  <a href="https://github.com/AllahWeTrust/Antic">
    <img src="https://img.shields.io/badge/GitHub-AllahWeTrust%2FAntic-111827?logo=github&logoColor=white" alt="GitHub Repository" />
  </a>
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-%5E3.14.3-0175C2?logo=dart&logoColor=white" alt="Dart ^3.14.3" />
  <img src="https://img.shields.io/badge/SQLite-Drift%20v12-003B57?logo=sqlite&logoColor=white" alt="Drift SQLite v12" />
  <img src="https://img.shields.io/badge/State-Riverpod%203-10B981" alt="Riverpod 3" />
</p>

---

## Overview

**ANTIC** is an open-source, local-first AI development environment built with Flutter, Dart, Riverpod, and Drift/SQLite. Instead of splitting agent design, model discovery, local inference runtimes, MCP tooling, multimodal generation, and model experimentation across separate tools, ANTIC brings them into one workspace you control on your own hardware or self-hosted server.

This README reflects a direct audit of the codebase—clearly separating what is **implemented and working today**, what is **partial or experimental**, and what is **planned** for upcoming milestones (including Model Lab, fine-tuning, and training).

---

## Feature Matrix (Codebase Audit)

| Area | Status | What Exists Today / What Is Missing |
|---|---|---|
| **Workspaces (Local & Self-Hosted HTTP)** | Implemented | Local folders with manifests, bulk delete, virtualized workspace list, JSON settings import/export, and HTTP/WebSocket remote workspace discovery & connection. |
| **SSH Self-Hosted Provisioning** | Stubbed | UI is separated under *Your Server → SSH*, but [`bootstrap.dart`](lib/app/bootstrap.dart) currently binds `UnimplementedSshWorkspaceProvisioner`. |
| **Agent Studio & Agent Workspace** | Implemented | Interactive Radial, Tree, and Graph hierarchy views; floating 4-edge-dockable rail; full per-agent workspace (Overview, Soul, Brain, Memory, Models, Skills, Tools, MCP, Knowledge, Permissions, Chat). |
| **Autonomous Multi-Agent Delegation** | Not Yet Implemented | Hierarchy roles and Brain delegation policies are persisted, and individual agents execute tools/MCP/memory, but live parent-to-child inter-agent task routing is not wired yet. |
| **Model Hub & Unified Registry** | Implemented | Live Hugging Face browser + pre-download repo inspector, native Ollama pulls, GitHub Releases, Direct URL, Local Import, canonical model grouping, host-scoped deduplication, and reference-counted deletion. |
| **Universal AI API Connector** | Implemented | Configurable endpoint, auth, headers, query params, JSON body templates, variable mapping, response/streaming/tool extraction, OpenAPI import/export, plus native OpenAI, Anthropic, Gemini, Ollama, and LM Studio adapters. |
| **Model Playground (Raw & Agentic Mode)** | Implemented | Direct raw prompting + Agentic Mode (workspace-jailed filesystem, PowerShell/POSIX terminal with approval gates, 5 past-conversation recall tools), thinking effort flyout, attachments + `Ctrl+V` image paste, background per-conversation execution, and auto-titling. |
| **Managed Local Runtime (PyTorch + Diffusers)** | Implemented (Image, Windows primary) | Automatic GPU/driver/CUDA detection (`nvidia-smi` + Windows CIM), isolated standalone Python 3.11 + pinned PyTorch/Diffusers worker (`trust_remote_code=False`), install/start/stop/update/repair/uninstall, and workspace image generation + optional ComfyUI adapter. |
| **Video Generation** | Partial | Video repos (e.g. Wan 2.2, LTX-Video) are inspectable and classified as `Validation Pending`. Optional ComfyUI video workflow adapter is implemented; native managed Diffusers video generation is intentionally blocked until end-to-end pipeline validation passes. |
| **Voice & Speech (STT / TTS)** | Implemented (Core); Partial (Extended) | Workspace-scoped provider directory with OS Native offline TTS/STT, Piper, Kokoro, eSpeak NG, whisper.cpp, faster-whisper, OpenAI, ElevenLabs, Google Cloud, Azure, Deepgram, and AssemblyAI implemented; Coqui/sherpa-onnx/Vosk/Cartesia/PlayHT/Speechmatics/Gladia configurable-unverified; Amazon Polly & Transcribe planned (AWS SigV4). |
| **Model Lab (Create, Fine-Tune, Train, Evaluate)** | Planned | Not yet built: no dataset management, side-by-side evaluation/benchmarking, LoRA/SFT training orchestration, or GGUF/ONNX quantization/conversion/export yet. |
| **Cross-Platform Native Parity** | Windows & Web primary | Flutter runners exist for `macos`, `linux`, `android`, and `ios`, while hardware probing, clipboard image paste, OS speech, and managed runtime execution are primarily tested on Windows (plus Web UI). AMD GPU native acceleration on Windows currently falls back to CPU. |

---

## Core Design Principles

1. **Canonical model identity ≠ acquisition source** — Ollama `qwen3.5:4b` and Hugging Face `Qwen/Qwen3.5-4B` group under one canonical identity (`Qwen 3.5 4B`) while preserving separate formats, quantizations, revisions, checksums, and storage paths.
2. **Acquisition ≠ inference** — Downloading weights does not mark a model `Ready`; readiness requires a real inference check through a compatible runtime.
3. **Model weights ≠ inference runtimes** — Uninstalling or repairing a runtime never deletes downloaded model files or Ollama blobs.
4. **Understanding ≠ generation** — Vision-language (`Text + Image → Text`) and video-understanding (`Text + Video → Text`) models are never classified as image or video generators.
5. **Agent memory ≠ conversation retrieval** — Private agent memory (working, short-term, long-term) stays isolated from workspace-level historical conversation recall tools.
6. **Raw Model Mode ≠ Agentic Mode** — Raw mode sends no tools, no agent persona, and no automatic memory; Agentic mode enables permission-gated tools and multi-step execution.
7. **Workspace state ≠ shared host infrastructure** — Workspaces own agents, model references, conversations, generated media, and permissions; local workspaces on the same host share physical model libraries and managed runtimes without duplicating multi-GB files.

---

## What's Implemented Today

### 1. Agent Studio & Agent Workspace
- **Hierarchy Canvas** ([`hierarchy_canvas.dart`](lib/presentation/studio/widgets/hierarchy_canvas.dart), [`hierarchy_layouts.dart`](lib/presentation/studio/layouts/hierarchy_layouts.dart)): Switch between **Radial**, **Tree**, and **Graph** layouts with persistent node coordinates, contextual menus, and hierarchy-derived roles.
- **Per-Agent Configuration** ([`agent_workspace_screen.dart`](lib/presentation/studio/agent_workspace_screen.dart), [`unified_agent_panel.dart`](lib/presentation/studio/widgets/unified_agent_panel.dart)):
  - **Overview, Soul & Brain**: Identity, purpose, personality, system instructions, behavioral principles, constraints, and execution policies.
  - **Memory**: Working, short-term, and long-term records with search, retention, and hybrid/recent/relevant/manual retrieval injected into requests.
  - **Skills, Tools & Permissions**: Assignable skills, schema-validated tools (`read_agent_memory`, `save_agent_memory`, `list_knowledge_files`, plus discovered MCP tools), and permission enforcement via [`AgentExecutionLayer`](lib/application/agent/agent_execution_layer.dart).
  - **MCP Client** ([`mcp_client_service.dart`](lib/infrastructure/agent/mcp_client_service.dart)): Connects to `stdio` and Streamable HTTP MCP servers with live tool, resource, and prompt discovery.
  - **Knowledge** ([`knowledge_indexer.dart`](lib/infrastructure/agent/knowledge_indexer.dart)): Indexes local workspace files and folders into agent context.

### 2. Model Hub, Discovery & Canonical Registry
- **Live Hugging Face Browser & Deep Inspector** ([`model_acquisition_service.dart`](lib/infrastructure/model/model_acquisition_service.dart), [`models_hub_view.dart`](lib/presentation/studio/widgets/models_hub_view.dart)): Queries official `https://huggingface.co/api/models` with modality (`pipeline_tag`), author/org, framework (`transformers`, `diffusers`, `gguf`, `onnx`), and sort filters. Pre-download inspection reads commit `sha`, `config.json`, `model_index.json`, `safetensors` precision/parameters, `README.md` excerpts, Input→Output capabilities, and artifact roles (detecting LoRAs, VAEs, ControlNets, and tokenizer-only repos before downloading).
- **Multi-Source Acquisition**: Native **Ollama** pulls (preserving Ollama-managed storage and automatic engine linking), **Hugging Face** (resumable + gated token support), **GitHub Releases** (blocking executable scripts), **Direct URL** (SHA-256 verification), and **Local Import** (in-place inspection without moving user files).
- **Canonical Grouping & Shared Storage** ([`canonical_model.dart`](lib/domain/model/canonical_model.dart), [`model_blob_store.dart`](lib/domain/model/model_blob_store.dart)): Multi-source variants collapse under one expandable canonical model entry; host-scoped deduplication and reference-counted deletion protect shared weights across workspaces.

### 3. Model Playground & Media Generation
- **Raw Model vs. Agentic Mode** ([`model_playground_view.dart`](lib/presentation/studio/widgets/model_playground_view.dart), [`playground_tool_executor.dart`](lib/infrastructure/playground/playground_tool_executor.dart)): Toggle between clean raw prompting and tool-enabled Agentic Mode (workspace-jailed filesystem tools, PowerShell/POSIX `run_command` with approval dialogs and cancellation, and 5 explicit recall tools in [`ConversationRetrievalService`](lib/infrastructure/playground/conversation_retrieval_service.dart)).
- **Chat UX**: Antigravity-style Thinking effort side-flyout (`Off` / `Low` / `Medium` / `High`), model-family default temperature, `Ctrl+V` clipboard image paste + document/audio attachments, per-conversation background execution with sidebar thinking spinners and unread indicators, model-generated conversation titles, and shared [`RichMessageRenderer`](lib/presentation/studio/widgets/rich_message_renderer.dart) (Markdown, tables, callouts, code blocks + copy, `antic-card`, `antic-chart`, and scrollable/selectable/copyable Thinking traces).
- **Image Generation** ([`media_generation_view.dart`](lib/presentation/studio/widgets/media_generation_view.dart), [`managed_diffusers_adapter.dart`](lib/infrastructure/media/managed_diffusers_adapter.dart), [`comfyui_adapter.dart`](lib/infrastructure/media/comfyui_adapter.dart)): Text-to-image, image-to-image, image editing, seed, batch generation, progress, cancellation, and saving directly into `<workspace>/media/`.

### 4. Managed Local Runtime & Universal AI API Connector
- **Hardware Detection & Managed Runtime** ([`hardware_detector.dart`](lib/infrastructure/runtime/hardware_detector.dart), [`managed_runtime_manager.dart`](lib/infrastructure/runtime/managed_runtime_manager.dart), [`managed_runtime_worker_script.dart`](lib/infrastructure/runtime/managed_runtime_worker_script.dart)): Probes NVIDIA drivers/CUDA (`nvidia-smi`), Windows GPUs/RAM/disk, and provisions an isolated standalone Python 3.11 + pinned PyTorch/Diffusers loopback worker (`trust_remote_code=False`) with resumable `.part` downloads, shared wheel cache, health checks, repair, update, and uninstall.
- **Universal AI API Connector** ([`universal_connector.dart`](lib/domain/model/universal_connector.dart), [`universal_connector_engine.dart`](lib/infrastructure/model/universal_connector_engine.dart)): Provider-independent connector for custom HTTP/SSE/NDJSON inference APIs with import/export (including OpenAPI specs), alongside native OpenAI, Anthropic, Google Gemini, OpenRouter, Ollama, and LM Studio adapters.

### 5. Voice & Speech
- **Unified Workspace Speech System** ([`speech_types.dart`](lib/domain/speech/speech_types.dart), [`speech_adapters.dart`](lib/infrastructure/speech/speech_adapters.dart), [`voice_speech_settings_view.dart`](lib/presentation/studio/widgets/voice_speech_settings_view.dart)): Workspace-scoped STT & TTS connections, real-time microphone recording bar ([`live_voice_bar.dart`](lib/presentation/studio/widgets/live_voice_bar.dart)), and automatic language detection ([`language_detector.dart`](lib/domain/speech/language_detector.dart)) for TTS playback.

---

## What's Coming Next (Roadmap)

### Next Up (In Progress / Near-Term)
- **Unified Model-First Registry Polish**: Ensuring every acquired local image, audio, and video model registers as a first-class workspace model alongside LLMs while keeping runtime infrastructure unobtrusive.
- **Managed Diffusers Video Generation**: End-to-end validation of Diffusers video pipelines (such as Wan 2.2 and LTX-Video) with real video output verification.
- **Live Multi-Agent Orchestration & Delegation**: Wiring parent-to-child agent delegation, inter-agent messaging, and multi-step hierarchy execution across Agent Studio nodes.
- **SSH Self-Hosted Workspace Provisioning**: Replacing `UnimplementedSshWorkspaceProvisioner` with real SSH transport, key/password auth, and remote workspace bootstrapping.
- **Checkpoint-Native Generation Defaults**: Reading `PARAMETER temperature` from Ollama `/api/show` and `generation_config.json` from Hugging Face repos rather than relying only on model-family defaults.

### Planned Milestones (Model Lab & Training)
- **Model Lab**: Dedicated experimentation workbench for side-by-side multi-model prompting, structured evaluation benchmarks, prompt/parameter sweeps, and capability inspection.
- **Datasets & Fine-Tuning**: Dataset management, LoRA/QLoRA/SFT fine-tuning workflows, training progress & loss telemetry, and checkpoint evaluation.
- **Model Creation, Conversion & Optimization**: Quantization (GGUF/GPTQ/AWQ/FP8), Safetensors-to-GGUF conversion, weight merging, and export pipelines.
- **Expanded Hardware & Platform Support**: Full macOS (Metal/MPS) and Linux (CUDA/ROCm) managed runtime verification, AMD Windows GPU acceleration where officially supported, and AWS SigV4 support for Amazon Polly & Transcribe.

---

## Architecture

Clean layered architecture under [`lib/`](lib/):

```mermaid
flowchart TD
    P["Presentation (lib/presentation/)<br/>Onboarding · Agent Studio · Agent Workspace · Models Hub · Playground · Media Generation · Settings"]
    A["Application (lib/application/)<br/>Riverpod Controllers & Services (Workspace, AgentStudio, ModelHub, Speech, ExecutionLayer)"]
    D["Domain (lib/domain/)<br/>Pure Dart Entities, Canonical Models, Capability Classifier, Hardware Profile, Contracts & Ports"]
    I["Infrastructure (lib/infrastructure/)<br/>Drift/SQLite v12 · Acquisition · Provider Gateway & Universal Connector · Tool Executor · MCP · Managed Runtime · Speech"]
    H["Host & External Runtimes<br/>SQLite · Shared Model Library · Isolated Python/PyTorch Worker · Ollama · Hugging Face · ComfyUI · Cloud/Custom APIs"]

    P --> A
    A --> D
    I --> D
    A --> I
    I --> H
```

- [`lib/app/`](lib/app/) — Composition root ([`bootstrap.dart`](lib/app/bootstrap.dart)), GoRouter routes ([`routes.dart`](lib/app/routes.dart)), app shell ([`app.dart`](lib/app/app.dart)).
- [`lib/core/`](lib/core/) — Dynamic 4-color theme ([`antic_colors.dart`](lib/core/theme/antic_colors.dart)), 5-tier responsive scaling ([`screen_tier.dart`](lib/core/layout/screen_tier.dart)), edge-docking layout ([`edge_dock_layout.dart`](lib/core/layout/edge_dock_layout.dart)), reusable UI primitives.
- [`lib/domain/`](lib/domain/) — Pure Dart domain layer with zero Flutter UI imports (`agent/`, `communication/`, `media/`, `model/`, `platform/`, `playground/`, `runtime/`, `speech/`, `workspace/`).
- [`lib/application/`](lib/application/) — Riverpod providers ([`providers.dart`](lib/application/providers.dart)) and controllers.
- [`lib/infrastructure/`](lib/infrastructure/) — Drift SQLite database ([`app_database.dart`](lib/infrastructure/persistence/app_database.dart), schema v12) and concrete adapters.
- [`lib/presentation/`](lib/presentation/) — Feature screens and widgets.
- [`test/`](test/) — Unit, integration, E2E, and widget tests across `application/`, `infrastructure/`, and `presentation/`.

---

## Tech Stack

Verified from [`pubspec.yaml`](pubspec.yaml):

- **UI & Language**: Flutter 3.x, Dart SDK `^3.14.3`, `material_ui` (`^1.1.0`)
- **State & Navigation**: `flutter_riverpod` (`^3.5.0`), `go_router` (`^18.2.0`)
- **Persistence**: SQLite via `drift` (`^2.36.0`) and `drift_flutter` (`^0.3.1`), schema version 12
- **Networking**: `dio` (`^5.11.1`), `web_socket_channel` (`^3.0.3`)
- **Codegen & Utilities**: `freezed_annotation`, `json_annotation`, `crypto`, `file_selector`, `path_provider`, `path`, `uuid`
- **Local & Remote AI Integrations**: Ollama HTTP API, Hugging Face Hub API, isolated Python 3.11 + PyTorch + Diffusers worker, ComfyUI HTTP API, MCP (`stdio` & Streamable HTTP), and Windows native hardware/clipboard/speech integration.

---

## Screenshots

> No screenshots are committed to the repository yet.
> Add captures under `docs/screenshots/` and embed them here with relative Markdown links when ready.

---

## Getting Started

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) 3.x (Dart `^3.14.3`)
- **Windows desktop** *(primary target)*: Windows Developer Mode + Visual Studio **Desktop development with C++** workload
- **Optional**: [Ollama](https://ollama.com/) running locally for Ollama Library models

### Install, Generate & Run

```bash
git clone https://github.com/AllahWeTrust/Antic.git
cd Antic
flutter pub get
dart run build_runner build
flutter run -d windows
```

### Test & Build

```bash
flutter analyze
flutter test

# Release builds
flutter build windows --release
flutter build web --release
```

Pass `--dart-define=ANTIC_DEMO_BULK=500` to test workspace list virtualization with a large dataset.

---

## Contributing

Issues, architectural discussions, and pull requests are welcome at [github.com/AllahWeTrust/Antic](https://github.com/AllahWeTrust/Antic).

- Keep `lib/domain/` free of Flutter UI imports.
- Use `AnticColors` tokens—never hardcode UI colors.
- Ensure `flutter analyze` reports 0 issues and `flutter test` passes before opening a PR.

---

## License

No root `LICENSE` file is currently committed to this repository; until one is added, all rights remain reserved by the repository owner.

The bundled `Cinzel` font is licensed under the SIL Open Font License 1.1 ([`assets/fonts/Cinzel-OFL.txt`](assets/fonts/Cinzel-OFL.txt)).
