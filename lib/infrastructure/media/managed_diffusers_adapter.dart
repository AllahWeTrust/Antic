import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../domain/media/media_generation.dart';
import '../runtime/managed_runtime_manager.dart';

/// First-party image generation adapter talking directly to ANTIC's managed
/// local PyTorch + Hugging Face Diffusers worker (`127.0.0.1:<port>`).
///
/// Saves all generated outputs directly inside `<workspaceRoot>/media/`
/// (never in runtime temporary folders) and strictly refuses unvalidated video
/// tasks rather than falsely claiming video execution works.
class ManagedDiffusersMediaAdapter {
  ManagedDiffusersMediaAdapter(this._dio, this._runtimeManager);

  final Dio _dio;
  final ManagedRuntimeManager _runtimeManager;
  static const _uuid = Uuid();

  Future<List<GeneratedMediaItem>> generate({
    required String workspaceId,
    required String workspaceRootPath,
    required String modelId,
    required MediaGenerationRequest request,
    void Function(MediaGenerationProgress progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (request.task.isVideo) {
      throw Exception(
        'Video generation (${request.task.label}) is not yet operational in '
        'ANTIC Managed Diffusers Runtime. Video pipeline compatibility is '
        'tracked in the compatibility registry pending end-to-end validation.',
      );
    }
    if (request.checkpointName.trim().isEmpty) {
      throw Exception('Select a local Diffusers model directory or repo first.');
    }
    if (request.task.needsInputImage &&
        (request.inputImagePath == null ||
            request.inputImagePath!.trim().isEmpty)) {
      throw Exception('${request.task.label} requires an input image.');
    }

    onProgress?.call(
      const MediaGenerationProgress(
        stage: 'Ensuring ANTIC Managed Runtime is running…',
        progress: 0.04,
      ),
    );
    await _runtimeManager.start();
    final base = _runtimeManager.state.endpointUrl;

    final mediaDir = Directory(p.join(workspaceRootPath, 'media'));
    if (!await mediaDir.exists()) {
      await mediaDir.create(recursive: true);
    }

    onProgress?.call(
      const MediaGenerationProgress(
        stage: 'Submitting generation job to ANTIC Managed Runtime…',
        progress: 0.08,
      ),
    );

    final submitRes = await _dio.post<Map<String, dynamic>>(
      '$base/generate',
      data: {
        'model_path': request.checkpointName.trim(),
        'task': request.task.wireName,
        'prompt': request.prompt,
        'negative_prompt':
            request.supportsNegativePrompt ? request.negativePrompt : '',
        'supports_negative_prompt': request.supportsNegativePrompt,
        'width': request.width,
        'height': request.height,
        'steps': request.steps,
        'guidance_scale': request.cfgScale,
        if (request.seed != null) 'seed': request.seed,
        'batch_size': request.batchSize.clamp(1, 4),
        'denoise_strength': request.denoiseStrength,
        if (request.task.needsInputImage)
          'input_image_path': request.inputImagePath,
        'cpu_offload': request.cpuOffload,
        'output_dir': mediaDir.path,
      },
      cancelToken: cancelToken,
      options: Options(receiveTimeout: const Duration(seconds: 30)),
    );

    final jobId = submitRes.data?['job_id']?.toString() ?? '';
    if (jobId.isEmpty) {
      throw Exception(
        'ANTIC Managed Runtime did not return a job_id: ${submitRes.data}',
      );
    }

    if (cancelToken != null) {
      unawaited(
        cancelToken.whenCancel.then((_) {
          unawaited(
            _dio
                .post<dynamic>('$base/jobs/$jobId/cancel')
                .catchError((_) => Response(requestOptions: RequestOptions())),
          );
        }),
      );
    }

    // Poll /jobs/<jobId> until completed, failed, or cancelled.
    List<String> outputPaths = const [];
    for (var i = 0; i < 1800; i++) {
      if (cancelToken?.isCancelled == true) {
        throw Exception('Generation cancelled.');
      }
      final pollRes = await _dio.get<Map<String, dynamic>>(
        '$base/jobs/$jobId',
        cancelToken: cancelToken,
        options: Options(receiveTimeout: const Duration(seconds: 10)),
      );
      final job = pollRes.data ?? const {};
      final status = job['status']?.toString() ?? 'running';
      final stage = job['stage']?.toString() ?? 'Generating…';
      final prog = (job['progress'] as num?)?.toDouble() ?? 0.2;

      onProgress?.call(
        MediaGenerationProgress(
          stage: stage,
          progress: prog.clamp(0.0, 1.0),
          promptId: jobId,
        ),
      );

      if (status == 'completed') {
        outputPaths = [
          for (final item in (job['output_paths'] as List? ?? const []))
            item.toString(),
        ];
        break;
      }
      if (status == 'cancelled') {
        throw Exception('Generation cancelled.');
      }
      if (status == 'failed') {
        throw Exception(
          'Managed Diffusers generation failed: ${job['error'] ?? 'Unknown error'}',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }

    if (outputPaths.isEmpty) {
      throw Exception(
        'ANTIC Managed Runtime finished without saving any output images.',
      );
    }

    final now = DateTime.now();
    final paramsJson = jsonEncode({
      'backend': 'antic_managed_diffusers',
      'steps': request.steps,
      'guidance_scale': request.cfgScale,
      if (request.seed != null) 'seed': request.seed,
      'batch_size': request.batchSize,
    });

    final items = <GeneratedMediaItem>[];
    for (final path in outputPaths) {
      if (!await File(path).exists()) {
        throw Exception('Expected generated output file not found: $path');
      }
      items.add(
        GeneratedMediaItem(
          id: _uuid.v4(),
          workspaceId: workspaceId,
          modelId: modelId,
          runtimeEndpoint: base,
          task: request.task,
          prompt: request.prompt,
          negativePrompt: request.negativePrompt,
          filePath: path,
          mimeType: 'image/png',
          width: request.width,
          height: request.height,
          paramsJson: paramsJson,
          createdAt: now,
        ),
      );
    }

    onProgress?.call(
      MediaGenerationProgress(
        stage: 'Saved ${items.length} image(s) to workspace media.',
        progress: 1.0,
        promptId: jobId,
      ),
    );
    return items;
  }
}
