import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../media/media_generation.dart';
import '../runtime/model_compatibility_registry.dart';
import 'model_entities.dart';
import 'model_types.dart';

/// Describes compatibility of a single inference engine kind for a given model.
class InferenceEngineOption {
  const InferenceEngineOption({
    required this.kind,
    required this.compatible,
    required this.recommended,
    required this.reason,
  });

  final ProviderKind kind;
  final bool compatible;
  final bool recommended;
  final String reason;
}

/// Result of analyzing a [WorkspaceModel] against platform, architecture,
/// format, and acquisition source to guide post-acquisition inference setup.
class InferenceCompatibilityReport {
  const InferenceCompatibilityReport({
    required this.platformLabel,
    required this.recommendedKind,
    required this.recommendationReason,
    required this.autoPreselectedBySource,
    required this.options,
  });

  final String platformLabel;
  final ProviderKind? recommendedKind;
  final String recommendationReason;
  final bool autoPreselectedBySource;
  final List<InferenceEngineOption> options;

  List<ProviderKind> get compatibleKinds => [
    for (final o in options)
      if (o.compatible) o.kind,
  ];

  bool isCompatibleWith(ProviderKind kind) =>
      options.any((o) => o.kind == kind && o.compatible);
}

/// Evaluates compatible inference engines for a [WorkspaceModel] based on its
/// format, architecture, acquisition source, and current host platform.
class InferenceCompatibilityAnalyzer {
  const InferenceCompatibilityAnalyzer._();

  static String currentPlatformLabel() {
    if (kIsWeb) return 'Web';
    if (Platform.isWindows) return 'Windows';
    if (Platform.isMacOS) return 'macOS';
    if (Platform.isLinux) return 'Linux';
    return Platform.operatingSystem;
  }

  static InferenceCompatibilityReport analyze(
    WorkspaceModel model, {
    String? platformOverride,
  }) {
    final platform = platformOverride ?? currentPlatformLabel();
    final archLabel = model.architecture.isNotEmpty
        ? model.architecture
        : 'detected';

    switch (model.format) {
      case ModelFormat.ollamaBlob:
        return InferenceCompatibilityReport(
          platformLabel: platform,
          recommendedKind: ProviderKind.ollama,
          recommendationReason:
              'Acquired through Ollama Library — Ollama manages this model\'s blob storage and native /api/chat runtime directly on $platform.',
          autoPreselectedBySource:
              model.source == ModelAcquisitionSource.ollamaLibrary,
          options: const [
            InferenceEngineOption(
              kind: ProviderKind.ollama,
              compatible: true,
              recommended: true,
              reason:
                  'Native runtime for Ollama-managed blobs (supports streaming, tools, and vision where model supports it).',
            ),
            InferenceEngineOption(
              kind: ProviderKind.lmStudio,
              compatible: false,
              recommended: false,
              reason: 'LM Studio does not directly execute Ollama-managed blobs.',
            ),
            InferenceEngineOption(
              kind: ProviderKind.openaiCompatible,
              compatible: false,
              recommended: false,
              reason: 'Requires an Ollama runtime endpoint for Ollama blobs.',
            ),
            InferenceEngineOption(
              kind: ProviderKind.customEndpoint,
              compatible: false,
              recommended: false,
              reason: 'Ollama-managed blobs run through Ollama\'s native API.',
            ),
          ],
        );

      case ModelFormat.gguf:
        return InferenceCompatibilityReport(
          platformLabel: platform,
          recommendedKind: ProviderKind.ollama,
          recommendationReason:
              'GGUF ($archLabel) runs natively on $platform via Ollama (local Modelfile import) or LM Studio / llama.cpp OpenAI-compatible servers without altering your original weight file.',
          autoPreselectedBySource: false,
          options: [
            InferenceEngineOption(
              kind: ProviderKind.ollama,
              compatible: true,
              recommended: true,
              reason:
                  'Recommended on $platform for GGUF weights — native streaming, tool calls, and automatic GPU/CPU offloading.',
            ),
            const InferenceEngineOption(
              kind: ProviderKind.lmStudio,
              compatible: true,
              recommended: false,
              reason:
                  'Desktop GGUF runner exposing a local OpenAI-compatible server on port 1234.',
            ),
            const InferenceEngineOption(
              kind: ProviderKind.openaiCompatible,
              compatible: true,
              recommended: false,
              reason:
                  'Compatible with llama.cpp server (llama-server), LocalAI, or vLLM OpenAI-compatible endpoints.',
            ),
            const InferenceEngineOption(
              kind: ProviderKind.customEndpoint,
              compatible: true,
              recommended: false,
              reason: 'Connect any custom local GGUF inference endpoint.',
            ),
          ],
        );

      case ModelFormat.safetensors:
      case ModelFormat.pytorch:
      case ModelFormat.diffusers:
        final caps = ModelModalityCapability.decodeSet(model.capabilitiesJson);
        final matchedSpec = ModelCompatibilityRegistry.findByRepoOrId(
          model.sourceRepo.isNotEmpty ? model.sourceRepo : model.modelIdentifier,
        );
        final isDiffusersMedia =
            model.format == ModelFormat.diffusers ||
            matchedSpec != null ||
            caps.contains(ModelModalityCapability.imageGeneration) ||
            caps.contains(ModelModalityCapability.imageEditing);
        if (isDiffusersMedia) {
          return InferenceCompatibilityReport(
            platformLabel: platform,
            recommendedKind: ProviderKind.anticManagedRuntime,
            recommendationReason:
                'Diffusers Safetensors ($archLabel) runs directly inside ANTIC\'s '
                'first-party managed PyTorch + Diffusers runtime on $platform '
                '(no external Python or ComfyUI required).',
            autoPreselectedBySource: false,
            options: const [
              InferenceEngineOption(
                kind: ProviderKind.anticManagedRuntime,
                compatible: true,
                recommended: true,
                reason:
                    'Recommended — ANTIC-managed isolated PyTorch + Diffusers runtime with automatic hardware detection.',
              ),
              InferenceEngineOption(
                kind: ProviderKind.comfyUi,
                compatible: true,
                recommended: false,
                reason:
                    'Optional external ComfyUI workflow server if you already run ComfyUI.',
              ),
              InferenceEngineOption(
                kind: ProviderKind.customEndpoint,
                compatible: true,
                recommended: false,
                reason:
                    'Connect a custom HTTP inference endpoint serving these weights.',
              ),
              InferenceEngineOption(
                kind: ProviderKind.ollama,
                compatible: false,
                recommended: false,
                reason:
                    'Ollama is for text/multimodal LLMs and does not execute Diffusers image/video pipelines.',
              ),
            ],
          );
        }
        return InferenceCompatibilityReport(
          platformLabel: platform,
          recommendedKind: ProviderKind.openaiCompatible,
          recommendationReason:
              'Safetensors ($archLabel) weights require a Transformers/vLLM/TGI-class OpenAI-compatible inference server (or ANTIC Managed Runtime for Diffusers pipelines) on $platform. Ollama does not execute raw Safetensors files without conversion.',
          autoPreselectedBySource: false,
          options: const [
            InferenceEngineOption(
              kind: ProviderKind.openaiCompatible,
              compatible: true,
              recommended: true,
              reason:
                  'Recommended for LLM Safetensors — connects to vLLM, Text Generation Inference (TGI), or Transformers serve.',
            ),
            InferenceEngineOption(
              kind: ProviderKind.anticManagedRuntime,
              compatible: true,
              recommended: false,
              reason:
                  'ANTIC Managed PyTorch + Diffusers runtime (for Diffusers image models with model_index.json).',
            ),
            InferenceEngineOption(
              kind: ProviderKind.customEndpoint,
              compatible: true,
              recommended: false,
              reason:
                  'Connect a custom HTTP inference endpoint serving these Safetensors weights.',
            ),
            InferenceEngineOption(
              kind: ProviderKind.ollama,
              compatible: false,
              recommended: false,
              reason:
                  'Ollama requires GGUF or an Ollama-imported Modelfile; it cannot directly serve raw Safetensors.',
            ),
            InferenceEngineOption(
              kind: ProviderKind.lmStudio,
              compatible: false,
              recommended: false,
              reason: 'LM Studio primarily runs GGUF/MLX quantized builds.',
            ),
          ],
        );

      case ModelFormat.onnx:
        return InferenceCompatibilityReport(
          platformLabel: platform,
          recommendedKind: ProviderKind.openaiCompatible,
          recommendationReason:
              'ONNX ($archLabel) models require an ONNX Runtime GenAI or OpenAI-compatible local server on $platform. Ollama and LM Studio do not natively execute ONNX graphs.',
          autoPreselectedBySource: false,
          options: const [
            InferenceEngineOption(
              kind: ProviderKind.openaiCompatible,
              compatible: true,
              recommended: true,
              reason:
                  'Connect an ONNX Runtime GenAI / Olive server exposing an OpenAI-compatible API.',
            ),
            InferenceEngineOption(
              kind: ProviderKind.customEndpoint,
              compatible: true,
              recommended: false,
              reason: 'Connect a custom ONNX Runtime HTTP endpoint.',
            ),
            InferenceEngineOption(
              kind: ProviderKind.ollama,
              compatible: false,
              recommended: false,
              reason: 'Ollama does not natively execute ONNX models.',
            ),
            InferenceEngineOption(
              kind: ProviderKind.lmStudio,
              compatible: false,
              recommended: false,
              reason: 'LM Studio does not natively execute ONNX models.',
            ),
          ],
        );

      case ModelFormat.remoteApi:
        return InferenceCompatibilityReport(
          platformLabel: platform,
          recommendedKind: null,
          recommendationReason:
              'Hosted API model — executed remotely through its configured Cloud Provider connection.',
          autoPreselectedBySource: true,
          options: const [],
        );

      case ModelFormat.other:
        return InferenceCompatibilityReport(
          platformLabel: platform,
          recommendedKind: ProviderKind.customEndpoint,
          recommendationReason:
              'Unrecognized local artifact format on $platform — connect a custom or OpenAI-compatible local inference server that supports these files.',
          autoPreselectedBySource: false,
          options: const [
            InferenceEngineOption(
              kind: ProviderKind.customEndpoint,
              compatible: true,
              recommended: true,
              reason: 'Use a custom local inference server for non-standard formats.',
            ),
            InferenceEngineOption(
              kind: ProviderKind.openaiCompatible,
              compatible: true,
              recommended: false,
              reason: 'Use an OpenAI-compatible local endpoint if your runtime supports this format.',
            ),
            InferenceEngineOption(
              kind: ProviderKind.ollama,
              compatible: false,
              recommended: false,
              reason: 'Format is not verified as Ollama-compatible.',
            ),
            InferenceEngineOption(
              kind: ProviderKind.lmStudio,
              compatible: false,
              recommended: false,
              reason: 'Format is not verified as LM Studio-compatible.',
            ),
          ],
        );
    }
  }
}
