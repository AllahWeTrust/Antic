import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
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
    String? remoteProxyBaseUrl,
    Map<String, String> remoteProxyHeaders = const {},
    String? remoteOutputDir,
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

    final viaHostProxy =
        remoteProxyBaseUrl != null && remoteProxyBaseUrl.trim().isNotEmpty;
    late final bool isRemoteWorker;
    late final String base;
    late final Map<String, String> authHeaders;
    late final String outputDirPath;

    if (viaHostProxy) {
      isRemoteWorker = false;
      base = remoteProxyBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
      authHeaders = remoteProxyHeaders;
      outputDirPath = (remoteOutputDir ?? '').trim();
    } else {
      onProgress?.call(
        const MediaGenerationProgress(
          stage: 'Ensuring ANTIC Managed Runtime is running…',
          progress: 0.04,
        ),
      );
      await _runtimeManager.start();
      isRemoteWorker = _runtimeManager.state.isUsingRemoteWorker;
      base = _runtimeManager.state.activeEndpointUrl;
      authHeaders = _runtimeManager.remoteAuthHeaders();

      final mediaDir = Directory(p.join(workspaceRootPath, 'media'));
      if (!await mediaDir.exists()) {
        await mediaDir.create(recursive: true);
      }
      outputDirPath = mediaDir.path;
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
        if (outputDirPath.isNotEmpty) 'output_dir': outputDirPath,
        if (isRemoteWorker) 'return_base64': true,
      },
      cancelToken: cancelToken,
      options: Options(
        headers: authHeaders,
        receiveTimeout: const Duration(seconds: 30),
      ),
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
                .post<dynamic>(
                  '$base/jobs/$jobId/cancel',
                  options: Options(headers: authHeaders),
                )
                .catchError((_) => Response(requestOptions: RequestOptions())),
          );
        }),
      );
    }

    // Poll /jobs/<jobId> until completed, failed, or cancelled.
    // Never abort an actively-sampling CPU generation after a short fixed cutoff:
    // keep polling as long as the worker reports running (up to 45 minutes max).
    List<String> outputPaths = const [];
    Map<String, dynamic> runtimeDiagnostics = const {};
    var lastStatus = 'running';
    for (var i = 0; i < 5400; i++) {
      if (cancelToken?.isCancelled == true) {
        throw Exception('Generation cancelled.');
      }
      final pollRes = await _dio.get<Map<String, dynamic>>(
        '$base/jobs/$jobId',
        cancelToken: cancelToken,
        options: Options(
          headers: authHeaders,
          receiveTimeout: const Duration(seconds: 15),
        ),
      );
      final job = pollRes.data ?? const {};
      final status = job['status']?.toString() ?? 'running';
      lastStatus = status;
      final stage = job['stage']?.toString() ?? 'Generating…';
      final prog = (job['progress'] as num?)?.toDouble() ?? 0.2;

      onProgress?.call(
        MediaGenerationProgress(
          stage: stage,
          progress: prog.clamp(0.0, 1.0),
          promptId: jobId,
          previewPath: job['preview_path']?.toString(),
          previewStep: (job['preview_step'] as num?)?.toInt() ?? 0,
        ),
      );

      if (status == 'completed') {
        outputPaths = [
          for (final item in (job['output_paths'] as List? ?? const []))
            item.toString(),
        ];
        final b64Images = job['output_images_b64'];
        if (!kIsWeb && !viaHostProxy && b64Images is List && b64Images.isNotEmpty) {
          final ts = DateTime.now().millisecondsSinceEpoch;
          final savedLocal = <String>[];
          for (var idx = 0; idx < b64Images.length; idx++) {
            final bytes = base64Decode(b64Images[idx].toString());
            final localFile = File(p.join(outputDirPath, 'antic_${ts}_$idx.png'));
            await localFile.writeAsBytes(bytes, flush: true);
            savedLocal.add(localFile.path);
          }
          outputPaths = savedLocal;
        }
        final rawDiag = job['diagnostics'];
        if (rawDiag is Map) {
          runtimeDiagnostics = Map<String, dynamic>.from(rawDiag);
        }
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
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }

    if (outputPaths.isEmpty) {
      if (lastStatus != 'completed') {
        throw Exception(
          'Generation timed out while still $lastStatus (try fewer steps or smaller resolution on CPU).',
        );
      }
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
      if (runtimeDiagnostics.isNotEmpty) 'diagnostics': runtimeDiagnostics,
    });

    final items = <GeneratedMediaItem>[];
    for (final path in outputPaths) {
      if (!kIsWeb && !viaHostProxy && !await File(path).exists()) {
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
