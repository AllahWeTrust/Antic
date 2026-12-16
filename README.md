<p align="center">
  <img src="assets/brand/antic_logo.png" alt="ANTIC Logo" width="136" />
</p>

<h1 align="center">ANTIC</h1>

<p align="center">
  <strong>An Open-Source AI Development &amp; Experimentation Environment</strong><br />
  Build intelligence. Experiment with models. Create autonomous systems. Own your AI infrastructure.
</p>

<p align="center">
  <a href="https://github.com/AllahWeTrust/Antic">
    <img src="https://img.shields.io/badge/GitHub-AllahWeTrust%2FAntic-111827?logo=github&logoColor=white" alt="GitHub Repository" />
  </a>
  <img src="https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white" alt="Flutter" />
  <img src="https://img.shields.io/badge/Dart-%5E3.14.3-0175C2?logo=dart&logoColor=white" alt="Dart ^3.14.3" />
  <img src="https://img.shields.io/badge/Persistence-SQLite%20%28Drift%20v12%29-003B57?logo=sqlite&logoColor=white" alt="Drift SQLite" />
  <img src="https://img.shields.io/badge/State-Riverpod%203-10B981" alt="Riverpod 3" />
</p>

---

## What is ANTIC?

Modern AI development is fragmented across disconnected tools: one client for chatting with cloud APIs, a CLI for pulling local weights, separate scripts for running image or speech models, custom dashboards for MCP servers, and ad-hoc folders for agent prompts and memory.

**ANTIC** brings these workflows into one open-source, cross-platform environment built with Flutter, Dart, Riverpod, and SQLite (Drift). It is designed as a unified workspace for designing multi-agent systems, discovering and managing models across local and remote runtimes, experimenting with inference and multimodal generation, and operating local or self-hosted AI infrastructure on your own hardware.

### Core Architectural Principles

ANTIC enforces strict separation of concerns across its domain model and runtime layers:

1. **Model identity is separate from acquisition source** — An Ollama pull (`qwen3.5:4b`) and a Hugging Face repository (`Qwen/Qwen3.5-4B`) resolve to one canonical model identity while keeping their formats, quantizations, revisions, checksums, and storage paths distinct.
2. **Acquisition is separate from inference** — Downloading or importing weights never assumes they are immediately executable. A model becomes `Ready` only after a compatible runtime executes a real inference check.
3. **Model files are separate from inference runtimes** — Uninstalling or repairing a runtime never deletes downloaded model weights.
4. **Understanding is separate from generation** — Vision-language and video-understanding models (`Text + Image → Text`, `Text + Video → Text`) are never misclassified as image or video generators.
5. **Agent memory is separate from historical conversation retrieval** — Private agent memory (working, short-term, long-term) is strictly isolated from workspace-level conversation recall tools.
6. **Raw Model Mode is separate from Agentic Mode** — Direct model prompting sends no tools, no agent persona, and no automatic memory; Agentic Mode enables permission-gated tool execution and multi-step workflows.
7. **Workspace resources are separate from shared host infrastructure** — Workspaces own agent configurations, model references, conversations, generated media, and permissions; the host installation shares physical model libraries and managed runtimes across local workspaces.
8. **Model Lab is broader than model chatting** — Model Playground handles interactive raw and agentic prompting, while Model Lab is planned for structured experimentation, evaluation, comparison, and future fine-tuning/conversion workflows.

---

## Product Areas & Implementation Status

| Area | Status | Summary |
|---|---|---|
| **Agent Studio** | Implemented | Visual Radial, Tree, and Graph agent hierarchies with full per-agent configuration workspace. |
| **Model Hub & Unified Registry** | Implemented | Live Hugging Face browser, deep repo inspection, native Ollama pulls, GitHub Releases, Direct URL, Local Import, canonical variant grouping, and host-level deduplication. |
| **Model Playground** | Implemented | Raw Model Mode and Agentic Mode with streaming, thinking traces, attachments, TTS/STT, model switching, and per-conversation background execution. |
| **Universal AI API Connector** | Implemented | Provider-independent request/response/streaming/tool-calling connector with JSON templates and import/export. |
| **Managed Local Inference Runtime** | Implemented (Windows primary) | Isolated ANTIC-managed Python + PyTorch + Diffusers runtime with automatic GPU/driver detection, lifecycle controls, and workspace media output. |
| **Multimodal AI (Text, Image, Audio, Video)** | Implemented (Text/Image/Speech); Partial (Video) | Text & vision LLMs, managed Diffusers + optional ComfyUI image generation, workspace STT/TTS; Diffusers video pipelines tracked pending validation (ComfyUI video workflow adapter implemented). |
| **Workspace Architecture** | Implemented (Local & HTTP Self-Hosted); Partial (SSH) | Local and self-hosted HTTP workspaces with Drift persistence and shared host storage; SSH provisioner interface is stubbed. |
| **Model Lab** | Planned | Side-by-side model comparison, structured evaluation, parameter sweeps, dataset management, fine-tuning, and model conversion/export. |

### Agent Studio

- **Interactive Hierarchy Canvas**: Organize root orchestrators and child agents in **Radial**, **Tree**, and **Graph** layouts (`lib/presentation/studio/layouts/`), with persistent node positions and contextual actions.
- **Agent Workspace**: Dedicated per-agent configuration environment covering:
  - **Overview** — Identity, parent/child hierarchy context, assigned resources, and runtime status.
  - **Soul** — Purpose, personality, persistent system instructions, behavioral principles, and constraints.
  - **Brain** — Planning behavior, task decomposition, delegation, context management, and error-recovery policies.
  - **Memory** — Working, short-term, and long-term memory records with search, retention policies, and hybrid/recent/relevant retrieval integrated into request construction.
  - **Models** — Primary and fallback workspace model assignments and per-agent generation parameters.
  - **Skills** — Reusable skill instructions, files, enable/disable toggles, and context injection.
  - **Tools** — Schema-validated tool registry routed through a permission-enforcing execution layer.
  - **MCP** — Model Context Protocol server connections (`stdio` and Streamable HTTP) with live capability discovery (tools, resources, prompts) and health checks.
  - **Knowledge** — Indexed workspace files and folders scoped per agent.
  - **Permissions** — Explicit tool, filesystem, and network boundaries.

### Model Hub

- **Multi-Source Acquisition**: Acquire models from **Ollama Library** (native `/api/pull`, preserving Ollama-managed blob storage), **Hugging Face** (live Hub API search with modality, author, framework, and sort filters), **GitHub Releases** (rejecting executable scripts), **Direct URLs** (header/checksum checks), and **Local Import** (inspecting local directories without moving user files).
- **Pre-Download Repository Inspection**: Inspects commit revisions (`sha`), `config.json`, `model_index.json`, `safetensors` metadata, tokenizer/generation configs, `README.md` excerpts, explicit **Input → Output** capabilities, and artifact roles (distinguishing standalone models from LoRAs, VAEs, ControlNets, and tokenizer-only repos).
- **Canonical Identity & Shared Model Library**: Groups multi-source acquisitions under one expandable canonical entry in the Workspace Model Registry. Host-scoped deduplication (`WorkspaceHostId`) prevents duplicate downloads across local workspaces, and reference-counted deletion prevents removing shared weights still referenced by another workspace.

### Model Playground

- **Raw Model Mode**: Direct conversation with the selected model, customizable system prompt, per-conversation model-default temperature, model-native thinking effort flyout (`Off` / `Low` / `Medium` / `High`), image/document/audio attachments (`Ctrl+V` clipboard image paste supported), and optional TTS playback + live STT voice input.
- **Agentic Mode**: Enables controlled local tool execution—workspace-jailed filesystem operations, OS-aware terminal execution with approval gates for destructive commands, and explicit past-conversation recall tools (`search_conversations`, `search_messages`, `get_conversation`, `get_messages`, `get_conversation_summary`).
- **Multi-Conversation Execution**: Switching models preserves conversation history (locked mid-response), and active generations continue running in the background when browsing other chats or app sections, with live thinking indicators and unread badges in the chat sidebar.
- **Shared Rich Rendering**: Markdown, tables, callouts, fenced code blocks with copy button, structured `antic-card` and `antic-chart` blocks, and collapsible scrollable **Thinking** traces with selection and one-click copy.

### Model Lab *(Planned)*

Model Lab is the planned experimentation workbench for workflows beyond interactive prompting:

- **Planned**: Multi-model side-by-side prompting and structured evaluation runs, prompt/parameter sweep comparisons, architecture and capability benchmarking, dataset management, LoRA/fine-tuning orchestration, and model quantization/conversion/export workflows.
- **Available today** as foundational building blocks: Model Playground generation parameter controls, modality-aware real inference testing (`MultimodalModelTester`), and hardware/pipeline compatibility analysis.

### Inference & Runtime Management

- **Hardware Detection** (`lib/infrastructure/runtime/hardware_detector.dart`): Detects OS, CPU architecture/cores, system RAM, free disk space, NVIDIA GPUs via `nvidia-smi` (driver version and max supported CUDA version), and Windows GPUs via CIM (`Win32_VideoController`). Never blindly installs CUDA without verifying driver compatibility.
- **ANTIC Managed Runtime** (`lib/infrastructure/runtime/managed_runtime_manager.dart`): Provisions an isolated, host-shared Python + PyTorch + Hugging Face Diffusers environment under `<AppSupport>/ANTIC/runtimes/` using verified standalone Python builds, a shared wheel cache, pinned dependencies, resumable downloads (`.part` + SHA-256), and a loopback-only local worker (`trust_remote_code=False`).
- **Lifecycle Controls**: Supports install, automatic start/health check, stop, restart, update, repair, developer diagnostics/logs, and uninstall (strictly preserving model weights).

### Multimodal AI

ANTIC models explicit input modalities (`Text`, `Image`, `Audio`, `Video`) independently from output modalities (`Text`, `Image`, `Audio`, `Video`, `Structured Output`, `Tool Calling`):

- **Text & Vision Understanding**: Supported across local Ollama, OpenAI-compatible servers, and cloud providers according to each model's resolved capabilities.
- **Image Generation & Editing**: Supported via ANTIC's managed PyTorch/Diffusers runtime (text-to-image, image-to-image, image editing, seed, batch generation) and optional external **ComfyUI** workflow server, saving outputs directly to `<workspace>/media/`.
- **Audio & Speech**: Workspace-scoped **Voice & Speech** subsystem (`lib/infrastructure/speech/`) with unified provider connections, OS-native TTS (with automatic language detection), OpenAI/ElevenLabs/custom HTTP speech adapters, microphone recording, and real-time transcription bar.
- **Video Understanding & Generation**: Video-understanding models are classified as `Text + Video → Text`. Video-generation repositories (e.g. Diffusers video pipelines) are fully inspectable and classified with `Validation Pending` status; execution is supported through the optional ComfyUI video workflow adapter, while managed Diffusers video execution remains pending end-to-end pipeline validation.

### Universal AI API Connector

Instead of hardcoding separate forms for every inference API, ANTIC provides a configurable **Universal AI API Connector** (`lib/domain/model/universal_connector.dart`, `lib/infrastructure/model/universal_connector_engine.dart`) alongside native protocol adapters (`OpenAI Responses`, `OpenAI Chat Completions`, `Anthropic Messages`, `Google Gemini GenerateContent`, `Ollama Chat`):

- Configurable base URL, endpoint path, HTTP method, authentication placement, headers, query parameters, JSON body templates, variable mapping, response extraction, SSE/NDJSON streaming parsing, tool-call normalization, and import/export of connector definitions (including OpenAPI specs).
- Supports multiple registered models per connection and never exposes credentials in logs or inspection previews.

### Workspace Architecture & Deployment Modes

- **Local Workspaces**: Stored in a user-selected directory on the host machine with a workspace manifest, local `media/` output folder, and SQLite metadata. Local workspaces on the same host share the installation-level model library and managed runtime without duplicating files.
- **Self-Hosted Workspaces**: Connects to remote self-hosted ANTIC workspaces over HTTP/WebSocket APIs (`HttpRemoteWorkspaceGateway`, `WebSocketRealtimeConnector`). Artifact downloads target the workspace host rather than accidentally downloading onto the client machine.
- **SSH Provisioning** *(Partially Implemented)*: Separated in the workspace connection UI; backend SSH provisioning is currently bound to `UnimplementedSshWorkspaceProvisioner`.
- ANTIC does **not** require or include ANTIC-managed cloud hosting.

---

## Architecture

ANTIC follows a clean layered architecture under [`lib/`](lib/):

```mermaid
flowchart TD
    P["Presentation Layer (lib/presentation/)<br/>Onboarding · Agent Studio · Agent Workspace · Models Hub · Playground · Media Generation · Settings"]
    A["Application Layer (lib/application/)<br/>Riverpod Controllers & Use Cases (Workspace, AgentStudio, ModelHub, Speech)"]
    D["Domain Layer (lib/domain/)<br/>Pure Dart Entities, Canonical Models, Capability Classifier, Hardware Profile, Contracts & Ports"]
    I["Infrastructure Layer (lib/infrastructure/)<br/>Drift/SQLite v12 · Acquisition · Provider Gateway & Universal Connector · Tool Executor · MCP Client · Managed Runtime · Speech"]
    H["Host & External Runtimes<br/>SQLite DB · Shared Model Library · Isolated Python/PyTorch Worker · Ollama · Hugging Face · ComfyUI · Cloud/Custom APIs"]

    P --> A
    A --> D
    I --> D
    A --> I
    I --> H
```

### Repository Structure

| Directory | Responsibility |
|---|---|
| [`lib/app/`](lib/app/) | Composition root ([`bootstrap.dart`](lib/app/bootstrap.dart)), GoRouter routing ([`routes.dart`](lib/app/routes.dart)), app shell ([`app.dart`](lib/app/app.dart)). |
| [`lib/core/`](lib/core/) | Dynamic 4-color palette theme ([`lib/core/theme/`](lib/core/theme/)), 5-tier responsive layout breakpoints ([`lib/core/layout/`](lib/core/layout/)), reusable UI widgets ([`lib/core/widgets/`](lib/core/widgets/)). |
| [`lib/domain/`](lib/domain/) | Pure Dart domain models and ports: `agent/`, `communication/`, `media/`, `model/`, `platform/`, `playground/`, `runtime/`, `speech/`, `workspace/`. Zero Flutter UI dependencies. |
| [`lib/application/`](lib/application/) | Riverpod providers ([`providers.dart`](lib/application/providers.dart)) and controllers under `agent/`, `model/`, `speech/`, and `workspace/`. |
| [`lib/infrastructure/`](lib/infrastructure/) | Drift SQLite database ([`app_database.dart`](lib/infrastructure/persistence/app_database.dart), schema v12), acquisition & provider gateways, universal connector engine, managed runtime manager & Python worker, hardware detector, MCP client, tool executor, conversation retrieval, speech adapters, and media adapters. |
| [`lib/presentation/`](lib/presentation/) | Screens and widgets for `onboarding/`, `studio/` (Agent Studio, Agent Workspace, Models Hub, Model Playground, Media Generation), `workspace/`, and `settings/`. |
| [`test/`](test/) | Unit, integration, E2E, and widget tests across `application/`, `infrastructure/`, and `presentation/`. |

---

## Technology Stack

Verified from [`pubspec.yaml`](pubspec.yaml) and the repository implementation:

- **Framework & Language**: Flutter 3.x, Dart SDK `^3.14.3`
- **State Management & Routing**: `flutter_riverpod` (`^3.5.0`), `go_router` (`^18.2.0`)
- **Persistence**: SQLite via `drift` (`^2.36.0`) and `drift_flutter` (`^0.3.1`), schema version 12
- **Networking**: `dio` (`^5.11.1`), `web_socket_channel` (`^3.0.3`)
- **Serialization & Utilities**: `freezed_annotation`, `json_annotation`, `crypto`, `file_selector`, `path_provider`, `path`, `uuid`, `material_ui`
- **Local & External Integrations**:
  - Native Ollama HTTP API (`/api/tags`, `/api/show`, `/api/pull`, `/api/chat`, `/api/delete`)
  - Official Hugging Face Hub API (`/api/models`, `/tree`, `config.json`, `model_index.json`, `README.md`)
  - First-party isolated Python 3.11 + PyTorch + Hugging Face Diffusers local worker (`antic_diffusers_worker.py`)
  - Optional external ComfyUI workflow HTTP API
  - Model Context Protocol (MCP) over `stdio` and Streamable HTTP
  - Platform-native Windows hardware probing (`nvidia-smi`, CIM/PowerShell), clipboard image paste, and OS TTS

---

## Screenshots

> Screenshots are not yet committed to the repository.
>
> To add product visuals, place PNG/WebP captures under `docs/screenshots/` (for example: `agent_studio.png`, `models_hub.png`, `model_playground.png`, `media_generation.png`) and reference them here using relative Markdown links.

---

## Installation & Development

### Prerequisites

- **Flutter SDK** (3.x) with Dart `^3.14.3` on `PATH`
- **Windows desktop builds** *(primary tested desktop target)*: Windows Developer Mode enabled + Visual Studio with the **Desktop development with C++** workload
- **Optional**: [Ollama](https://ollama.com/) running locally (`http://127.0.0.1:11434`) for Ollama Library models

### Setup

```bash
git clone https://github.com/AllahWeTrust/Antic.git
cd Antic
flutter pub get
dart run build_runner build
```

### Run

```bash
# Windows desktop (primary target)
flutter run -d windows

# Web (Chrome)
flutter run -d chrome
```

> Platform runners for `macos`, `linux`, `android`, and `ios` exist in the repository structure, while active runtime and native integration testing currently targets **Windows** and **Web**.

### Analyze & Test

```bash
flutter analyze
flutter test
```

To test workspace list virtualization with a large synthetic dataset:

```bash
flutter run -d windows --dart-define=ANTIC_DEMO_BULK=500
```

### Release Builds

```bash
flutter build windows --release
flutter build web --release
```

---

## Roadmap

### Available

- Visual Agent Studio (Radial, Tree, Graph) and full Agent Workspace (Soul, Brain, Memory, Models, Skills, Tools, MCP, Knowledge, Permissions)
- Unified Model Hub (Ollama native pull, live Hugging Face browser & pre-download inspector, GitHub Releases, Direct URL, Local Import)
- Canonical model identity grouping and shared host-level model library with reference-counted deletion
- Model Playground with Raw Model Mode, Agentic Mode, workspace-jailed tools, conversation recall, streaming thinking traces, attachments, and background per-conversation execution
- Universal AI API Connector + native OpenAI, Anthropic, Gemini, and Ollama adapters
- Managed local PyTorch + Diffusers runtime with automatic hardware detection and workspace media generation (plus optional ComfyUI backend)
- Workspace-scoped Voice & Speech (STT/TTS) architecture

### In Development

- End-to-end validation of managed Diffusers video generation pipelines (`Wan 2.2`, `LTX-Video`)
- SSH-based self-hosted workspace provisioning backend
- Expanded macOS and Linux hardware probing and managed runtime verification

### Planned

- **Model Lab**: side-by-side model comparisons, structured evaluation suites, and inference parameter benchmarking
- **Training & Model Workflows**: dataset management, LoRA fine-tuning, quantization, and model export/conversion
- Additional local speech and audio generation runtimes (e.g. Piper, Kokoro, whisper.cpp)
- Expanded multi-agent execution orchestration and inter-agent delegation workflows

---

## Contributing

Contributions, architectural discussions, bug reports, and pull requests are welcome at [github.com/AllahWeTrust/Antic](https://github.com/AllahWeTrust/Antic).

- **Bug Reports**: Include OS, target platform (`windows`/`web`), steps to reproduce, and relevant diagnostics or logs.
- **Feature Proposals & Architecture**: Open an issue describing the use case and how it fits ANTIC's domain/runtime boundaries before large PRs.
- **Pull Requests**:
  - Keep domain logic in `lib/domain/` free of Flutter UI imports.
  - Preserve dynamic theming (`AnticColors`) with no hardcoded UI colors.
  - Run `flutter analyze` (0 issues) and `flutter test` before submitting, and add tests for new domain/infrastructure behavior.

---

## License

No root `LICENSE` file is currently committed to this repository. Until a project license is added to the repository root, all rights remain reserved by the repository owner.

The bundled `Cinzel` display font is licensed separately under the SIL Open Font License 1.1; see [`assets/fonts/Cinzel-OFL.txt`](assets/fonts/Cinzel-OFL.txt).
