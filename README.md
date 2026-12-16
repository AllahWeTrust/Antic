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
flutter build windows --release
flutter build web --release
```

---

## Contributing

ANTIC is open-source and in active early development. Bug reports, architectural ideas, and pull requests are welcome at [github.com/AllahWeTrust/Antic](https://github.com/AllahWeTrust/Antic).

Before opening a PR, please run `flutter analyze` and `flutter test`.

> No root `LICENSE` file has been published yet. The bundled Cinzel font is licensed under the SIL Open Font License 1.1 ([assets/fonts/Cinzel-OFL.txt](assets/fonts/Cinzel-OFL.txt)).
