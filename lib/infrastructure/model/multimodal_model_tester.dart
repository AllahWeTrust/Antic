import 'dart:io';

import 'package:path/path.dart' as p;

import '../../domain/media/media_generation.dart';
import '../../domain/model/canonical_model.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_types.dart';
import '../../domain/speech/speech_entities.dart';
import '../media/comfyui_adapter.dart';
import '../media/managed_diffusers_adapter.dart';
import '../speech/speech_gateway.dart';
import 'model_provider_gateway.dart';

class ModalityTestResult {
  const ModalityTestResult({
    required this.ok,
    required this.testedModality,
    required this.summary,
    this.outputText = '',
    this.outputFilePath = '',
    this.durationMs = 0,
    this.error,
  });

  final bool ok;
  final ModelOutputModality testedModality;
  final String summary;
  final String outputText;
  final String outputFilePath;
  final int durationMs;
  final String? error;
}

/// Consistent modality-aware model testing service.
///
/// Tests each model strictly according to its verified output capabilities:
/// - Text: generates actual text
/// - Image: generates and saves an actual image file
/// - Audio: generates and saves an actual audio file
/// - Video: generates and saves an actual video file
///
/// Never marks a model operational based merely on acquisition or file loading.
class MultimodalModelTester {
  const MultimodalModelTester({
    required ModelProviderGateway providerGateway,
    required ManagedDiffusersMediaAdapter managedDiffusers,
    required ComfyUiMediaAdapter comfyUiAdapter,
    required WorkspaceSpeechGateway speechGateway,
  }) : _gateway = providerGateway,
       _diffusers = managedDiffusers,
       _comfyUi = comfyUiAdapter,
       _speech = speechGateway;

  final ModelProviderGateway _gateway;
  final ManagedDiffusersMediaAdapter _diffusers;
  final ComfyUiMediaAdapter _comfyUi;
  final WorkspaceSpeechGateway _speech;

  Future<ModalityTestResult> testModel({
    required String workspaceId,
    required String workspaceRootPath,
    required WorkspaceModel model,
    ProviderConnection? connection,
    SpeechProviderConnection? speechConnection,
  }) async {
    final started = DateTime.now();
    final caps = ModelCapabilityClassifier.classify(
      repoOrIdentifier:
          model.sourceRepo.isNotEmpty ? model.sourceRepo : model.modelIdentifier,
      architecture: model.architecture,
    );

    try {
      // 1. Video generation model
      if (caps.outputs.contains(ModelOutputModality.video)) {
        if (connection?.kind == ProviderKind.comfyUi) {
          final item = await _comfyUi.generate(
            workspaceId: workspaceId,
            workspaceRootPath: workspaceRootPath,
            modelId: model.id,
            request: MediaGenerationRequest(
              task: MediaGenerationTask.textToVideo,
              backend: MediaGenerationBackendKind.comfyUi,
              endpointUrl: connection!.endpointUrl,
              checkpointName: model.modelIdentifier,
              prompt: 'Gentle ocean waves at sunrise',
              width: 512,
              height: 320,
              steps: 8,
              durationSeconds: 1,
              fps: 8,
            ),
          );
          final f = File(item.filePath);
          if (!await f.exists() || await f.length() == 0) {
            throw Exception('Video output file is missing or empty.');
          }
          return ModalityTestResult(
            ok: true,
            testedModality: ModelOutputModality.video,
            summary: 'Generated and saved video (${item.width}×${item.height}).',
            outputFilePath: item.filePath,
            durationMs: DateTime.now().difference(started).inMilliseconds,
          );
        }
        throw Exception(
          'No validated video generation runtime connected for "${model.name}". '
          'Connect a validated video backend before marking this video model Ready.',
        );
      }

      // 2. Image generation model
      if (caps.outputs.contains(ModelOutputModality.image)) {
        final target =
            model.localPath.isNotEmpty ? model.localPath : model.modelIdentifier;
        final List<GeneratedMediaItem> items;
        if (connection?.kind == ProviderKind.comfyUi) {
          items = [
            await _comfyUi.generate(
              workspaceId: workspaceId,
              workspaceRootPath: workspaceRootPath,
              modelId: model.id,
              request: MediaGenerationRequest(
                task: MediaGenerationTask.textToImage,
                backend: MediaGenerationBackendKind.comfyUi,
                endpointUrl: connection!.endpointUrl,
                checkpointName: model.modelIdentifier,
                prompt: 'Minimal emerald geometric emblem',
                width: 512,
                height: 512,
                steps: 8,
              ),
            ),
          ];
        } else {
          items = await _diffusers.generate(
            workspaceId: workspaceId,
            workspaceRootPath: workspaceRootPath,
            modelId: model.id,
            request: MediaGenerationRequest(
              task: MediaGenerationTask.textToImage,
              backend: MediaGenerationBackendKind.anticManagedDiffusers,
              endpointUrl: connection?.endpointUrl ?? 'http://127.0.0.1:18420',
              checkpointName: target,
              prompt: 'Minimal emerald geometric emblem',
              width: 512,
              height: 512,
              steps: 4,
              cfgScale: 0.0,
            ),
          );
        }
        if (items.isEmpty ||
            !await File(items.first.filePath).exists() ||
            await File(items.first.filePath).length() == 0) {
          throw Exception('Image generation did not produce a valid image file.');
        }
        return ModalityTestResult(
          ok: true,
          testedModality: ModelOutputModality.image,
          summary: 'Generated and saved image (${items.first.width}×${items.first.height}).',
          outputFilePath: items.first.filePath,
          durationMs: DateTime.now().difference(started).inMilliseconds,
        );
      }

      // 3. Audio generation (TTS) model
      if (caps.outputs.contains(ModelOutputModality.audio)) {
        if (speechConnection == null) {
          throw Exception(
            'No local or cloud audio/TTS runtime configured for "${model.name}".',
          );
        }
        final synth = await _speech.synthesize(
          connection: speechConnection,
          request: AnticTtsRequest(
            text: 'ANTIC audio runtime verification succeeded.',
            voiceId: model.modelIdentifier,
          ),
        );
        if (synth.audioBytes.isEmpty) {
          throw Exception(
            'Audio generation returned no audio bytes (spoken locally or failed).',
          );
        }
        final audioDir = Directory(p.join(workspaceRootPath, 'media'));
        await audioDir.create(recursive: true);
        final ext = synth.audioFormat.isNotEmpty ? synth.audioFormat : 'wav';
        final outPath = p.join(
          audioDir.path,
          'antic_audio_test_${DateTime.now().millisecondsSinceEpoch}.$ext',
        );
        await File(outPath).writeAsBytes(synth.audioBytes);
        return ModalityTestResult(
          ok: true,
          testedModality: ModelOutputModality.audio,
          summary:
              'Generated and saved audio (${synth.audioBytes.length} bytes).',
          outputFilePath: outPath,
          durationMs: DateTime.now().difference(started).inMilliseconds,
        );
      }

      // 4. Text / Multimodal-understanding LLM
      if (connection == null) {
        throw Exception(
          'No inference runtime connection linked to "${model.name}".',
        );
      }
      final res = await _gateway.executeInteraction(
        provider: connection,
        request: AnticInteractionRequest(
          modelIdentifier: model.modelIdentifier,
          messages: [
            AnticInteractionMessage.human('Reply with exactly: OK'),
          ],
          reasoning: const AnticReasoningConfig(enabled: false, effort: 'Off'),
          temperature: 0.0,
          maxTokens: 16,
          stream: false,
        ),
      );
      if (res.text.trim().isEmpty) {
        throw Exception('Model returned an empty text response.');
      }
      return ModalityTestResult(
        ok: true,
        testedModality: ModelOutputModality.text,
        summary: 'Generated text response.',
        outputText: res.text.trim(),
        durationMs: DateTime.now().difference(started).inMilliseconds,
      );
    } catch (e) {
      return ModalityTestResult(
        ok: false,
        testedModality: caps.outputs.isNotEmpty
            ? caps.outputs.first
            : ModelOutputModality.text,
        summary: 'Inference test failed.',
        durationMs: DateTime.now().difference(started).inMilliseconds,
        error: e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }
}
