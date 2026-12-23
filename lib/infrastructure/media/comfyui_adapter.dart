import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../domain/media/media_generation.dart';

class ComfyUiHealthResult {
  const ComfyUiHealthResult({
    required this.reachable,
    this.checkpoints = const [],
    this.error,
  });

  final bool reachable;
  final List<String> checkpoints;
  final String? error;
}

/// Real ComfyUI HTTP workflow adapter for local & self-hosted image and video
/// generation. Never routes image/video generation through Ollama's text API.
class ComfyUiMediaAdapter {
  ComfyUiMediaAdapter(this._dio);

  final Dio _dio;
  static const _uuid = Uuid();

  static String _cleanBase(String url) =>
      url.trim().replaceAll(RegExp(r'/+$'), '');

  /// Verifies ComfyUI connectivity (`/system_stats`) and discovers installed
  /// checkpoints (`/object_info/CheckpointLoaderSimple`).
  Future<ComfyUiHealthResult> checkHealthAndCheckpoints(
    String endpointUrl, {
    Map<String, String> headers = const {},
  }) async {
    final base = _cleanBase(endpointUrl);
    if (base.isEmpty) {
      return const ComfyUiHealthResult(
        reachable: false,
        error: 'Enter a ComfyUI endpoint URL (e.g. http://127.0.0.1:8188).',
      );
    }
    try {
      await _dio.get<dynamic>(
        '$base/system_stats',
        options: Options(
          receiveTimeout: const Duration(seconds: 6),
          headers: headers.isEmpty ? null : headers,
        ),
      );
      final checkpoints = <String>[];
      try {
        final info = await _dio.get<Map<String, dynamic>>(
          '$base/object_info/CheckpointLoaderSimple',
          options: Options(
            receiveTimeout: const Duration(seconds: 8),
            headers: headers.isEmpty ? null : headers,
          ),
        );
        final loader = info.data?['CheckpointLoaderSimple'];
        if (loader is Map) {
          final input = loader['input'];
          if (input is Map && input['required'] is Map) {
            final ckptSpec = (input['required'] as Map)['ckpt_name'];
            if (ckptSpec is List &&
                ckptSpec.isNotEmpty &&
                ckptSpec.first is List) {
              for (final item in ckptSpec.first as List) {
                final s = item?.toString().trim() ?? '';
                if (s.isNotEmpty) checkpoints.add(s);
              }
            }
          }
        }
      } catch (_) {}
      return ComfyUiHealthResult(reachable: true, checkpoints: checkpoints);
    } on DioException catch (e) {
      return ComfyUiHealthResult(
        reachable: false,
        error: e.response?.statusCode != null
            ? 'HTTP ${e.response?.statusCode} from ComfyUI at $base'
            : 'ComfyUI unreachable at $base (${e.type.name}).',
      );
    } catch (e) {
      return ComfyUiHealthResult(reachable: false, error: '$e');
    }
  }

  /// Submits a ComfyUI workflow graph, polls execution progress until done,
  /// downloads the resulting image/video asset into `<workspaceRoot>/media/`,
  /// and returns the persisted [GeneratedMediaItem].
  Future<GeneratedMediaItem> generate({
    required String workspaceId,
    required String workspaceRootPath,
    required String modelId,
    required MediaGenerationRequest request,
    void Function(MediaGenerationProgress progress)? onProgress,
    CancelToken? cancelToken,
    String? remoteProxyBaseUrl,
    Map<String, String> remoteProxyHeaders = const {},
  }) async {
    final base = (remoteProxyBaseUrl != null && remoteProxyBaseUrl.trim().isNotEmpty)
        ? _cleanBase(remoteProxyBaseUrl)
        : _cleanBase(request.endpointUrl);
    final reqOpts = remoteProxyHeaders.isEmpty
        ? null
        : Options(headers: remoteProxyHeaders);
    if (base.isEmpty) {
      throw Exception('ComfyUI runtime endpoint is required.');
    }
    if (request.checkpointName.trim().isEmpty) {
      throw Exception('Select a ComfyUI checkpoint first.');
    }
    if (request.task.needsInputImage &&
        (request.inputImagePath == null ||
            request.inputImagePath!.trim().isEmpty)) {
      throw Exception('${request.task.label} requires an input image.');
    }

    String? uploadedImageName;
    if (request.task.needsInputImage && request.inputImagePath != null) {
      onProgress?.call(
        const MediaGenerationProgress(
          stage: 'Uploading input image to ComfyUI…',
          progress: 0.1,
        ),
      );
      final inputPath = request.inputImagePath!;
      final MultipartFile uploadFile;
      final String fallbackName;
      if (inputPath.startsWith('data:')) {
        final comma = inputPath.indexOf(',');
        if (comma <= 0) {
          throw Exception('Invalid base64 input image.');
        }
        final decoded = base64Decode(inputPath.substring(comma + 1));
        fallbackName = 'input_image.png';
        uploadFile = MultipartFile.fromBytes(decoded, filename: fallbackName);
      } else if (kIsWeb) {
        throw Exception(
          'ComfyUI image upload on Web requires an in-memory image attachment.',
        );
      } else {
        final file = File(inputPath);
        if (!await file.exists()) {
          throw Exception('Input image not found: $inputPath');
        }
        fallbackName = p.basename(file.path);
        uploadFile = await MultipartFile.fromFile(
          file.path,
          filename: fallbackName,
        );
      }
      final form = FormData.fromMap({'image': uploadFile});
      final uploadRes = await _dio.post<Map<String, dynamic>>(
        '$base/upload/image',
        data: form,
        options: reqOpts,
        cancelToken: cancelToken,
      );
      uploadedImageName =
          uploadRes.data?['name']?.toString() ?? fallbackName;
    }

    final seed = request.seed ?? Random().nextInt(1 << 30);
    final workflow = _buildWorkflowGraph(
      request: request,
      seed: seed,
      uploadedImageName: uploadedImageName,
    );

    onProgress?.call(
      const MediaGenerationProgress(
        stage: 'Submitting workflow to ComfyUI…',
        progress: 0.2,
      ),
    );
    final clientId = _uuid.v4();
    final submitRes = await _dio.post<Map<String, dynamic>>(
      '$base/prompt',
      data: {'prompt': workflow, 'client_id': clientId},
      cancelToken: cancelToken,
      options: reqOpts,
    );
    final promptId = submitRes.data?['prompt_id']?.toString() ?? '';
    if (promptId.isEmpty) {
      throw Exception('ComfyUI did not return a prompt_id.');
    }

    if (cancelToken != null) {
      unawaited(
        cancelToken.whenCancel.then((_) {
          unawaited(
            _dio
                .post<dynamic>('$base/interrupt', options: reqOpts)
                .catchError((_) => Response(requestOptions: RequestOptions())),
          );
        }),
      );
    }

    // Poll /history/{promptId} until outputs are available
    Map<String, dynamic>? historyEntry;
    for (var attempt = 0; attempt < 300; attempt++) {
      if (cancelToken?.isCancelled == true) {
        throw Exception('Generation cancelled.');
      }
      final frac = (0.25 + (attempt * 0.02)).clamp(0.25, 0.88);
      onProgress?.call(
        MediaGenerationProgress(
          stage: request.task.isVideo
              ? 'Rendering video frames…'
              : 'Generating image…',
          progress: frac,
          promptId: promptId,
        ),
      );
      final histRes = await _dio.get<Map<String, dynamic>>(
        '$base/history/$promptId',
        cancelToken: cancelToken,
        options: reqOpts,
      );
      final entry = histRes.data?[promptId];
      if (entry is Map<String, dynamic>) {
        final status = entry['status'];
        if (status is Map && status['status_str'] == 'error') {
          throw Exception('ComfyUI workflow failed: ${status['messages'] ?? ''}');
        }
        if (entry['outputs'] is Map &&
            (entry['outputs'] as Map).isNotEmpty) {
          historyEntry = entry;
          break;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }

    if (historyEntry == null) {
      throw Exception('ComfyUI generation timed out waiting for outputs.');
    }

    // Extract first generated image or video asset reference from outputs
    String? outFilename;
    String outSubfolder = '';
    String outType = 'output';
    final outputs = historyEntry['outputs'] as Map<String, dynamic>;
    for (final nodeOut in outputs.values.whereType<Map<String, dynamic>>()) {
      for (final key in const ['gifs', 'videos', 'images']) {
        final list = nodeOut[key];
        if (list is List && list.isNotEmpty && list.first is Map) {
          final first = list.first as Map;
          outFilename = first['filename']?.toString();
          outSubfolder = first['subfolder']?.toString() ?? '';
          outType = first['type']?.toString() ?? 'output';
          break;
        }
      }
      if (outFilename != null) break;
    }
    if (outFilename == null || outFilename.isEmpty) {
      throw Exception('ComfyUI finished without producing any media asset.');
    }

    onProgress?.call(
      MediaGenerationProgress(
        stage: 'Downloading generated asset…',
        progress: 0.92,
        promptId: promptId,
      ),
    );
    final localName =
        '${DateTime.now().millisecondsSinceEpoch}_${p.basename(outFilename)}';
    late final String localPath;
    if (kIsWeb) {
      final q = Uri(
        queryParameters: {
          'filename': outFilename,
          'subfolder': outSubfolder,
          'type': outType,
        },
      ).query;
      localPath = '$base/view?$q';
    } else {
      final mediaDir = Directory(p.join(workspaceRootPath, 'media'));
      if (!await mediaDir.exists()) {
        await mediaDir.create(recursive: true);
      }
      localPath = p.join(mediaDir.path, localName);
      final viewRes = await _dio.get<List<int>>(
        '$base/view',
        queryParameters: {
          'filename': outFilename,
          'subfolder': outSubfolder,
          'type': outType,
        },
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.bytes,
          headers: remoteProxyHeaders.isEmpty ? null : remoteProxyHeaders,
        ),
      );
      await File(localPath).writeAsBytes(viewRes.data ?? const <int>[]);
    }

    final ext = p.extension(localName).toLowerCase();
    final mime = switch (ext) {
      '.mp4' => 'video/mp4',
      '.webm' => 'video/webm',
      '.webp' => request.task.isVideo ? 'video/webp' : 'image/webp',
      '.gif' => 'image/gif',
      '.jpg' || '.jpeg' => 'image/jpeg',
      _ => 'image/png',
    };

    onProgress?.call(
      MediaGenerationProgress(
        stage: 'Saved to workspace media.',
        progress: 1.0,
        promptId: promptId,
      ),
    );

    return GeneratedMediaItem(
      id: _uuid.v4(),
      workspaceId: workspaceId,
      modelId: modelId,
      runtimeEndpoint: base,
      task: request.task,
      prompt: request.prompt,
      negativePrompt: request.negativePrompt,
      filePath: localPath,
      mimeType: mime,
      width: request.width,
      height: request.height,
      durationSeconds: request.task.isVideo ? request.durationSeconds : 0,
      fps: request.task.isVideo ? request.fps : 0,
      createdAt: DateTime.now(),
    );
  }

  Map<String, dynamic> _buildWorkflowGraph({
    required MediaGenerationRequest request,
    required int seed,
    String? uploadedImageName,
  }) {
    final batchSize = request.task.isVideo ? request.frameCount : 1;
    final graph = <String, dynamic>{
      '1': {
        'class_type': 'CheckpointLoaderSimple',
        'inputs': {'ckpt_name': request.checkpointName},
      },
      '2': {
        'class_type': 'CLIPTextEncode',
        'inputs': {'text': request.prompt, 'clip': ['1', 1]},
      },
      '3': {
        'class_type': 'CLIPTextEncode',
        'inputs': {'text': request.negativePrompt, 'clip': ['1', 1]},
      },
    };

    if (request.task.needsInputImage && uploadedImageName != null) {
      graph['4'] = {
        'class_type': 'LoadImage',
        'inputs': {'image': uploadedImageName},
      };
      graph['5'] = {
        'class_type': 'VAEEncode',
        'inputs': {'pixels': ['4', 0], 'vae': ['1', 2]},
      };
    } else {
      graph['5'] = {
        'class_type': 'EmptyLatentImage',
        'inputs': {
          'width': request.width,
          'height': request.height,
          'batch_size': batchSize,
        },
      };
    }

    graph['6'] = {
      'class_type': 'KSampler',
      'inputs': {
        'seed': seed,
        'steps': request.steps,
        'cfg': request.cfgScale,
        'sampler_name': 'euler',
        'scheduler': 'normal',
        'denoise': request.task.needsInputImage ? request.denoiseStrength : 1.0,
        'model': ['1', 0],
        'positive': ['2', 0],
        'negative': ['3', 0],
        'latent_image': ['5', 0],
      },
    };
    graph['7'] = {
      'class_type': 'VAEDecode',
      'inputs': {'samples': ['6', 0], 'vae': ['1', 2]},
    };
    graph['8'] = request.task.isVideo
        ? {
            'class_type': 'SaveAnimatedWEBP',
            'inputs': {
              'filename_prefix': 'antic_video',
              'fps': request.fps,
              'lossless': false,
              'quality': 85,
              'method': 'default',
              'images': ['7', 0],
            },
          }
        : {
            'class_type': 'SaveImage',
            'inputs': {
              'filename_prefix': 'antic_image',
              'images': ['7', 0],
            },
          };

    return graph;
  }
}
