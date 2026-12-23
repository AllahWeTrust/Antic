import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/model/canonical_model.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_types.dart';
import '../../domain/model/ollama_catalog.dart';
import '../../domain/runtime/model_workflow_resolver.dart';
import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/workspace.dart';
import 'ollama_web_catalog_adapter.dart';

/// Resolved repository-level download package for any Hugging Face repository
/// (single-file Safetensors, sharded Safetensors, Diffusers pipeline, ComfyUI
/// workflow, GGUF, ONNX, etc.).
class HfModelPackagePlan {
  const HfModelPackagePlan({
    required this.repoId,
    required this.revision,
    required this.officialRepoUrl,
    required this.packageFormatLabel,
    required this.detectedFormat,
    required this.requiredFiles,
    required this.weightFiles,
    required this.shardIndexFiles,
    required this.configAndTokenizerFiles,
    required this.optionalFiles,
    required this.shardCount,
    required this.totalRequiredBytes,
  });

  final String repoId;
  final String revision;
  final String officialRepoUrl;
  final String packageFormatLabel;
  final ModelFormat detectedFormat;
  final List<RemoteModelArtifact> requiredFiles;
  final List<RemoteModelArtifact> weightFiles;
  final List<RemoteModelArtifact> shardIndexFiles;
  final List<RemoteModelArtifact> configAndTokenizerFiles;
  final List<RemoteModelArtifact> optionalFiles;
  final int shardCount;
  final int totalRequiredBytes;

  bool get isSharded => shardCount > 1;

  String get formattedTotalSize {
    if (totalRequiredBytes <= 0) return 'size unknown';
    if (totalRequiredBytes < 1024 * 1024) {
      return '${(totalRequiredBytes / 1024).toStringAsFixed(1)} KB';
    }
    if (totalRequiredBytes < 1024 * 1024 * 1024) {
      return '${(totalRequiredBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(totalRequiredBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

/// Handles real model discovery, inspection, disk-space checks, resumable
/// downloads, Ollama pulls, SHA-256 verification, and workspace-host routing.
///
/// Never fakes downloads, checksums, or availability. Never downloads
/// self-hosted workspace models onto the client computer by mistake.
class ModelAcquisitionService {
  ModelAcquisitionService(this._dio, {OllamaCatalogAdapter? ollamaCatalog})
    : _ollamaCatalog = ollamaCatalog ?? OllamaWebCatalogAdapter(_dio);

  final Dio _dio;
  final OllamaCatalogAdapter _ollamaCatalog;
  final Map<String, CancelToken> _cancelTokens = {};

  /// Default local storage folder for a local workspace's downloaded models.
  Future<String> defaultModelsDirectory(Workspace workspace) async {
    if (workspace.deployment != DeploymentType.local) {
      return '${workspace.location}/models (on workspace host)';
    }
    if (!kIsWeb && workspace.location.isNotEmpty) {
      return p.join(workspace.location, 'models');
    }
    final appDir = await getApplicationSupportDirectory();
    return p.join(appDir.path, 'models', workspace.id);
  }

  /// Checks available disk space in bytes on the local host (returns null if
  /// unavailable on the current platform).
  Future<int?> checkAvailableDiskBytes(String directoryPath) async {
    if (kIsWeb) return null;
    try {
      if (Platform.isWindows) {
        final drive = directoryPath.length >= 2 && directoryPath[1] == ':'
            ? directoryPath.substring(0, 1).toUpperCase()
            : 'C';
        final result = await Process.run('powershell', [
          '-NoProfile',
          '-Command',
          '(Get-PSDrive -Name $drive).Free',
        ]);
        if (result.exitCode == 0) {
          return int.tryParse(result.stdout.toString().trim());
        }
      } else if (Platform.isLinux || Platform.isMacOS) {
        final dir = Directory(directoryPath).existsSync()
            ? directoryPath
            : Directory.current.path;
        final result = await Process.run('df', ['-k', dir]);
        if (result.exitCode == 0) {
          final lines = result.stdout.toString().trim().split('\n');
          if (lines.length >= 2) {
            final cols = lines[1].trim().split(RegExp(r'\s+'));
            if (cols.length >= 4) {
              final kb = int.tryParse(cols[3]);
              if (kb != null) return kb * 1024;
            }
          }
        }
      }
    } catch (_) {}
    return null;
  }

  // ── 1. Hugging Face Hub API ───────────────────────────────────────────────

  Future<List<RemoteRepoSummary>> searchHuggingFace(
    String query, {
    String? token,
    HfSearchFilter? filter,
  }) async {
    final f = filter ?? HfSearchFilter(query: query);
    final q = (f.query.isNotEmpty ? f.query : query).trim();
    final hasAnyFilter =
        q.isNotEmpty ||
        f.author.trim().isNotEmpty ||
        f.pipelineTag.trim().isNotEmpty ||
        f.library.trim().isNotEmpty ||
        f.extraTags.isNotEmpty;
    if (!hasAnyFilter && f.sort == 'downloads') {
      // Allow browsing top/recent models even with empty query when called via browser
    }

    final params = <String, dynamic>{
      if (q.isNotEmpty) 'search': q,
      if (f.author.trim().isNotEmpty) 'author': f.author.trim(),
      if (f.pipelineTag.trim().isNotEmpty) 'pipeline_tag': f.pipelineTag.trim(),
      if (f.library.trim().isNotEmpty) 'library': f.library.trim(),
      if (f.extraTags.isNotEmpty) 'filter': f.extraTags.join(','),
      'limit': f.limit.clamp(1, 40),
      'sort': f.sort,
      'direction': -1,
    };

    final res = await _dio.get<List<dynamic>>(
      'https://huggingface.co/api/models',
      queryParameters: params,
      options: Options(
        headers: {
          if (token != null && token.trim().isNotEmpty)
            'Authorization': 'Bearer ${token.trim()}',
        },
      ),
    );
    final list = res.data ?? const [];
    return list.whereType<Map<String, dynamic>>().map((m) {
      final id = m['id'] as String? ?? '';
      final tags =
          (m['tags'] as List<dynamic>?)?.whereType<String>().toList() ??
          const <String>[];
      final licTag = tags.where((t) => t.startsWith('license:')).firstOrNull;
      final license = licTag != null ? licTag.substring('license:'.length) : '';
      final gatedRaw = m['gated'];
      final gated =
          gatedRaw == true || (gatedRaw is String && gatedRaw != 'false');
      final st = m['safetensors'] as Map<String, dynamic>?;
      final totalParams = (st?['total'] as num?)?.toInt();
      final paramStr = totalParams == null
          ? ''
          : totalParams >= 1000000000
              ? '${(totalParams / 1000000000).toStringAsFixed(1)}B'
              : '${(totalParams / 1000000).toStringAsFixed(0)}M';
      return RemoteRepoSummary(
        repoId: id,
        author: m['author'] as String? ??
            (id.contains('/') ? id.split('/').first : ''),
        downloads: (m['downloads'] as num?)?.toInt() ?? 0,
        likes: (m['likes'] as num?)?.toInt() ?? 0,
        pipelineTag: m['pipeline_tag'] as String? ?? '',
        libraryName: m['library_name'] as String? ?? '',
        tags: tags,
        license: license,
        gated: gated,
        lastModified: DateTime.tryParse(m['lastModified']?.toString() ?? ''),
        parameterCount: paramStr,
      );
    }).toList(growable: false);
  }

  Future<List<RemoteModelArtifact>> listHuggingFaceFiles(
    String repoId, {
    String revision = 'main',
    String? token,
  }) async {
    final cleanRepo = repoId.trim();
    final cleanRev = revision.trim().isEmpty ? 'main' : revision.trim();
    final res = await _dio.get<List<dynamic>>(
      'https://huggingface.co/api/models/$cleanRepo/tree/$cleanRev',
      queryParameters: {'recursive': true},
      options: Options(
        headers: {
          if (token != null && token.trim().isNotEmpty)
            'Authorization': 'Bearer ${token.trim()}',
        },
      ),
    );
    final items = res.data ?? const [];
    final out = <RemoteModelArtifact>[];
    for (final raw in items) {
      if (raw is! Map<String, dynamic>) continue;
      if (raw['type'] != 'file') continue;
      final path = raw['path'] as String? ?? '';
      if (path.isEmpty) continue;
      final name = p.basename(path);
      final lowerName = name.toLowerCase();
      final format = ModelFormat.inferFromFilename(name);
      // Passe-partout filter: include all weights and all runtime companion
      // files (configs, tokenizers, jinja templates, vocab, yaml, bpe, spm,
      // etc.), excluding only non-runtime documentation/media/VCS junk.
      const ignoredExts = {
        '.md', '.markdown', '.rst', '.png', '.jpg', '.jpeg', '.webp', '.gif',
        '.bmp', '.svg', '.ico', '.mp4', '.mov', '.webm', '.avi', '.pdf',
        '.html', '.css', '.js', '.ipynb', '.wav', '.mp3', '.flac',
      };
      const ignoredExact = {
        '.gitattributes', '.gitignore', 'license', 'license.txt', 'license.md',
        'notice', 'notice.txt', '.ds_store', 'thumbs.db', 'readme', 'readme.txt',
      };
      final ext = p.extension(lowerName);
      final isIgnoredJunk = ignoredExact.contains(lowerName) ||
          ignoredExts.contains(ext) ||
          lowerName.startsWith('license.');
      if (isIgnoredJunk) continue;
      final isBinaryWeight =
          lowerName.endsWith('.bin') ||
          lowerName.endsWith('.pt') ||
          lowerName.endsWith('.pth') ||
          lowerName.endsWith('.ckpt');
      final lfs = raw['lfs'] as Map<String, dynamic>?;
      final size =
          (lfs?['size'] as num?)?.toInt() ?? (raw['size'] as num?)?.toInt() ?? 0;
      final sha = lfs?['oid'] as String? ?? '';
      out.add(
        RemoteModelArtifact(
          name: name,
          path: path,
          downloadUrl:
              'https://huggingface.co/$cleanRepo/resolve/$cleanRev/$path',
          sizeBytes: size,
          format: format,
          quantization: _inferQuantization(name),
          sha256: sha,
          isCompanion: format == ModelFormat.other && !isBinaryWeight,
        ),
      );
    }
    // Sort weight files first, largest first
    out.sort((a, b) {
      final aW = a.format != ModelFormat.other ? 0 : 1;
      final bW = b.format != ModelFormat.other ? 0 : 1;
      if (aW != bW) return aW.compareTo(bW);
      return b.sizeBytes.compareTo(a.sizeBytes);
    });
    return out;
  }

  /// Generic, repository-level complete model package detector.
  ///
  /// Works across all Hugging Face repository layouts without hardcoding any
  /// model-specific filenames:
  /// - Sharded Safetensors (e.g. `Qwen/Qwen3.5-4B` with `00001-of-00002` + index + config/tokenizer)
  /// - Single-file Safetensors / PyTorch
  /// - Diffusers multi-component pipelines (`model_index.json`)
  /// - ComfyUI split-component workflows (preferring FP8 over BF16)
  /// - GGUF repositories (selects best default quantization + split shards + mmproj)
  /// - ONNX repositories (`.onnx` + `.onnx_data` + config/tokenizer)
  static HfModelPackagePlan resolveCompleteModelPackage(
    List<RemoteModelArtifact> allFiles, {
    required String repoId,
    String revision = 'main',
  }) {
    final cleanRepo = repoId.trim();
    final cleanRev = revision.trim().isEmpty ? 'main' : revision.trim();
    final officialUrl = 'https://huggingface.co/$cleanRepo';

    final shardPattern = RegExp(r'-(\d{5})-of-(\d{5})\.', caseSensitive: false);
    bool isDocOrAsset(String lowerPath) {
      final base = lowerPath.contains('/')
          ? lowerPath.substring(lowerPath.lastIndexOf('/') + 1)
          : lowerPath;
      if (base == 'readme.md' ||
          base == 'license' ||
          base == 'license.txt' ||
          base == 'license.md' ||
          base == 'notice' ||
          base == '.gitattributes' ||
          base == '.gitignore') {
        return true;
      }
      if (lowerPath.startsWith('docs/') ||
          lowerPath.startsWith('assets/') ||
          lowerPath.startsWith('images/') ||
          lowerPath.startsWith('examples/')) {
        return true;
      }
      return lowerPath.endsWith('.md') ||
          lowerPath.endsWith('.png') ||
          lowerPath.endsWith('.jpg') ||
          lowerPath.endsWith('.jpeg') ||
          lowerPath.endsWith('.webp') ||
          lowerPath.endsWith('.gif') ||
          lowerPath.endsWith('.mp4') ||
          lowerPath.endsWith('.svg');
    }

    bool isShardIndex(String lowerPath) =>
        lowerPath.endsWith('.safetensors.index.json') ||
        lowerPath.endsWith('.bin.index.json') ||
        lowerPath.endsWith('.index.json');

    bool isConfigOrTokenizer(String lowerPath) {
      if (isDocOrAsset(lowerPath) || isShardIndex(lowerPath)) return false;
      final base = lowerPath.contains('/')
          ? lowerPath.substring(lowerPath.lastIndexOf('/') + 1)
          : lowerPath;
      if (base == 'config.json' ||
          base == 'model_index.json' ||
          base == 'generation_config.json' ||
          base == 'tokenizer.json' ||
          base == 'tokenizer_config.json' ||
          base == 'vocab.json' ||
          base == 'vocab.txt' ||
          base == 'merges.txt' ||
          base == 'tokenizer.model' ||
          base == 'spiece.model' ||
          base == 'sentencepiece.bpe.model' ||
          base == 'special_tokens_map.json' ||
          base == 'added_tokens.json' ||
          base == 'preprocessor_config.json' ||
          base == 'processor_config.json' ||
          base == 'video_preprocessor_config.json' ||
          base == 'feature_extractor_config.json' ||
          base == 'scheduler_config.json' ||
          base == 'chat_template.jinja' ||
          base == 'chat_template.json' ||
          base == 'params.json' ||
          base == 'quantize_config.json') {
        return true;
      }
      if ((base.startsWith('configuration_') ||
              base.startsWith('modeling_') ||
              base.startsWith('tokenization_') ||
              base.startsWith('processing_')) &&
          base.endsWith('.py')) {
        return true;
      }
      return false;
    }

    bool isWeightFile(String lowerPath) =>
        lowerPath.endsWith('.safetensors') ||
        lowerPath.endsWith('.gguf') ||
        lowerPath.endsWith('.onnx') ||
        lowerPath.endsWith('.onnx_data') ||
        lowerPath.endsWith('.bin') ||
        lowerPath.endsWith('.pt') ||
        lowerPath.endsWith('.pth') ||
        lowerPath.endsWith('.ckpt');

    final hasModelIndex = allFiles.any(
      (f) => f.path.replaceAll('\\', '/').toLowerCase() == 'model_index.json',
    );
    final ggufFiles = allFiles
        .where((f) => f.path.toLowerCase().endsWith('.gguf'))
        .toList(growable: false);
    final safetensorsFiles = allFiles
        .where((f) => f.path.toLowerCase().endsWith('.safetensors'))
        .toList(growable: false);
    final onnxFiles = allFiles
        .where(
          (f) =>
              f.path.toLowerCase().endsWith('.onnx') ||
              f.path.toLowerCase().endsWith('.onnx_data'),
        )
        .toList(growable: false);

    final workflowPlan = ModelWorkflowResolver.resolve(
      repoId: cleanRepo,
      files: [
        for (final f in allFiles)
          WorkflowFileEntry(path: f.path, sizeBytes: f.sizeBytes),
      ],
    );

    final List<RemoteModelArtifact> selectedWeights;
    final List<RemoteModelArtifact> selectedIndexes;
    final List<RemoteModelArtifact> selectedConfigs;
    final String formatLabel;
    final ModelFormat detectedFormat;

    if (hasModelIndex) {
      // Diffusers pipeline repository
      final essential = selectEssentialDiffusersFiles(
        allFiles,
        repoId: cleanRepo,
      );
      selectedWeights = essential
          .where((f) => isWeightFile(f.path.toLowerCase()))
          .toList(growable: false);
      selectedIndexes = essential
          .where((f) => isShardIndex(f.path.toLowerCase()))
          .toList(growable: false);
      selectedConfigs = essential
          .where(
            (f) =>
                !isWeightFile(f.path.toLowerCase()) &&
                !isShardIndex(f.path.toLowerCase()) &&
                !isDocOrAsset(f.path.toLowerCase()),
          )
          .toList(growable: false);
      formatLabel = 'Diffusers Pipeline';
      detectedFormat = ModelFormat.safetensors;
    } else if (workflowPlan.recommendedFramework == 'ComfyUI' &&
        workflowPlan.mandatoryDependencies.isNotEmpty) {
      // ComfyUI split-component multimodal repository (Qwen-Image, LTX-2.5, etc.)
      final mandatoryPaths = {
        for (final d in workflowPlan.mandatoryDependencies)
          d.path.replaceAll('\\', '/').toLowerCase(),
      };
      selectedWeights = allFiles
          .where(
            (f) => mandatoryPaths.contains(
              f.path.replaceAll('\\', '/').toLowerCase(),
            ),
          )
          .toList(growable: false);
      selectedIndexes = allFiles
          .where((f) => isShardIndex(f.path.toLowerCase()))
          .toList(growable: false);
      selectedConfigs = allFiles
          .where((f) => isConfigOrTokenizer(f.path.replaceAll('\\', '/').toLowerCase()))
          .toList(growable: false);
      formatLabel = workflowPlan.selectedPrecision.isNotEmpty
          ? 'ComfyUI (${workflowPlan.selectedPrecision})'
          : 'ComfyUI Workflow';
      detectedFormat = ModelFormat.safetensors;
    } else if (ggufFiles.isNotEmpty && safetensorsFiles.isEmpty) {
      // GGUF repository: pick recommended quantization (+ split shards & mmproj)
      final mmproj = ggufFiles
          .where((f) => f.path.toLowerCase().contains('mmproj'))
          .toList(growable: false);
      final modelGgufs = ggufFiles
          .where((f) => !f.path.toLowerCase().contains('mmproj'))
          .toList(growable: false);
      const quantPref = [
        'q4_k_m',
        'q4_k_s',
        'q5_k_m',
        'q4_0',
        'q6_k',
        'q8_0',
        'iq4_xs',
        'bf16',
        'f16',
      ];
      RemoteModelArtifact? chosen;
      for (final q in quantPref) {
        final match = modelGgufs
            .where((f) => f.path.toLowerCase().contains(q))
            .firstOrNull;
        if (match != null) {
          chosen = match;
          break;
        }
      }
      chosen ??= modelGgufs.isNotEmpty ? modelGgufs.first : ggufFiles.first;
      // Include all shards if the chosen GGUF is split (e.g. -00001-of-00002.gguf)
      final chosenNorm = chosen.path.replaceAll('\\', '/');
      final shardMatch = shardPattern.firstMatch(chosenNorm);
      final List<RemoteModelArtifact> chosenShards;
      if (shardMatch != null) {
        final stem = chosenNorm.substring(0, shardMatch.start).toLowerCase();
        chosenShards = modelGgufs
            .where((f) =>
                f.path.replaceAll('\\', '/').toLowerCase().startsWith(stem))
            .toList(growable: false);
      } else {
        chosenShards = [chosen];
      }
      selectedWeights = [
        ...chosenShards,
        if (mmproj.isNotEmpty) mmproj.first,
      ];
      selectedIndexes = const [];
      selectedConfigs = allFiles
          .where((f) => isConfigOrTokenizer(f.path.replaceAll('\\', '/').toLowerCase()))
          .toList(growable: false);
      final qLabel = chosen.quantization.isNotEmpty
          ? ' (${chosen.quantization})'
          : '';
      formatLabel = chosenShards.length > 1
          ? 'Sharded GGUF$qLabel'
          : 'GGUF$qLabel';
      detectedFormat = ModelFormat.gguf;
    } else if (onnxFiles.isNotEmpty && safetensorsFiles.isEmpty) {
      // ONNX repository
      selectedWeights = onnxFiles;
      selectedIndexes = const [];
      selectedConfigs = allFiles
          .where((f) => isConfigOrTokenizer(f.path.replaceAll('\\', '/').toLowerCase()))
          .toList(growable: false);
      formatLabel = 'ONNX';
      detectedFormat = ModelFormat.onnx;
    } else {
      // Standard Transformers / Safetensors (single-file or sharded like Qwen/Qwen3.5-4B)
      // Prefer safetensors over legacy .bin/.pt duplicates if safetensors exist.
      final candidateWeights = safetensorsFiles.isNotEmpty
          ? safetensorsFiles
          : allFiles
                .where((f) => isWeightFile(f.path.toLowerCase()))
                .toList(growable: false);

      // Exclude optional LoRA adapters when standalone base weights exist.
      final baseWeights = candidateWeights
          .where((f) => !f.path.toLowerCase().contains('lora'))
          .toList(growable: false);
      selectedWeights = baseWeights.isNotEmpty ? baseWeights : candidateWeights;
      selectedIndexes = allFiles
          .where((f) => isShardIndex(f.path.toLowerCase()))
          .where(
            (f) =>
                safetensorsFiles.isEmpty ||
                f.path.toLowerCase().contains('safetensors'),
          )
          .toList(growable: false);
      selectedConfigs = allFiles
          .where((f) => isConfigOrTokenizer(f.path.replaceAll('\\', '/').toLowerCase()))
          .toList(growable: false);
      final hasShards =
          selectedWeights.length > 1 ||
          selectedIndexes.isNotEmpty ||
          selectedWeights.any((f) => shardPattern.hasMatch(f.path));
      if (safetensorsFiles.isNotEmpty) {
        formatLabel = hasShards
            ? 'Sharded Safetensors'
            : 'Single-file Safetensors';
        detectedFormat = ModelFormat.safetensors;
      } else {
        formatLabel = hasShards ? 'Sharded Weights' : 'Single-file Model';
        detectedFormat = ModelFormat.other;
      }
    }

    // Preserve repository file order and deduplicate by normalized path.
    final requiredPathSet = <String>{
      for (final f in [
        ...selectedWeights,
        ...selectedIndexes,
        ...selectedConfigs,
      ])
        f.path.replaceAll('\\', '/').toLowerCase(),
    };
    final requiredFiles = allFiles
        .where(
          (f) => requiredPathSet.contains(
            f.path.replaceAll('\\', '/').toLowerCase(),
          ),
        )
        .toList(growable: false);
    final optionalFiles = allFiles
        .where(
          (f) => !requiredPathSet.contains(
            f.path.replaceAll('\\', '/').toLowerCase(),
          ),
        )
        .toList(growable: false);

    final totalBytes = requiredFiles.fold<int>(0, (s, f) => s + f.sizeBytes);
    final shardCount = selectedWeights.length;

    return HfModelPackagePlan(
      repoId: cleanRepo,
      revision: cleanRev,
      officialRepoUrl: officialUrl,
      packageFormatLabel: formatLabel,
      detectedFormat: detectedFormat,
      requiredFiles: requiredFiles,
      weightFiles: selectedWeights,
      shardIndexFiles: selectedIndexes,
      configAndTokenizerFiles: selectedConfigs,
      optionalFiles: optionalFiles,
      shardCount: shardCount,
      totalRequiredBytes: totalBytes,
    );
  }

  /// Filters a Diffusers repository file list to the single cleanest runnable
  /// weight set so ANTIC never downloads 30+ GB of duplicate `.bin`, `.ckpt`,
  /// `onnx/`, `openvino/`, or redundant root single-file checkpoints alongside
  /// subfolder weights.
  static List<RemoteModelArtifact> selectEssentialDiffusersFiles(
    List<RemoteModelArtifact> allFiles, {
    String repoId = '',
  }) {
    final hasModelIndex = allFiles.any(
      (f) => f.path.toLowerCase() == 'model_index.json',
    );
    if (!hasModelIndex) {
      // ComfyUI / split-component multimodal repositories (e.g. Qwen-Image-2512,
      // LTX-2.5) do not ship model_index.json. Resolve mandatory workflow
      // dependencies (preferring FP8 over BF16, excluding optional LoRAs and
      // auxiliary upscalers) rather than downloading every file in the repo.
      final workflowPlan = ModelWorkflowResolver.resolve(
        repoId: repoId,
        files: [
          for (final f in allFiles)
            WorkflowFileEntry(path: f.path, sizeBytes: f.sizeBytes),
        ],
      );
      if (workflowPlan.mandatoryDependencies.isNotEmpty) {
        final mandatoryPaths = {
          for (final d in workflowPlan.mandatoryDependencies)
            d.path.replaceAll('\\', '/').toLowerCase(),
        };
        final matched = allFiles
            .where(
              (f) => mandatoryPaths.contains(
                f.path.replaceAll('\\', '/').toLowerCase(),
              ),
            )
            .toList();
        if (matched.isNotEmpty) return matched;
      }
      return allFiles;
    }

    // Check whether Diffusers component subfolders contain weights (unet/,
    // transformer/, vae/, text_encoder/, etc.).
    final hasSubfolderWeights = allFiles.any((f) {
      final norm = f.path.replaceAll('\\', '/').toLowerCase();
      if (!norm.contains('/')) return false;
      if (norm.startsWith('onnx/') ||
          norm.startsWith('openvino/') ||
          norm.startsWith('flax/') ||
          norm.startsWith('coreml/')) {
        return false;
      }
      return norm.endsWith('.safetensors') || norm.endsWith('.bin');
    });

    // Group weight files by directory to deduplicate variants (e.g. safetensors
    // vs .bin, or fp32 vs fp16 in the same folder).
    final dirHasSafetensors = <String, bool>{};
    for (final f in allFiles) {
      final norm = f.path.replaceAll('\\', '/').toLowerCase();
      final dir = norm.contains('/')
          ? norm.substring(0, norm.lastIndexOf('/'))
          : '';
      if (norm.endsWith('.safetensors')) {
        dirHasSafetensors[dir] = true;
      }
    }

    final selected = <RemoteModelArtifact>[];
    for (final f in allFiles) {
      final norm = f.path.replaceAll('\\', '/').toLowerCase();
      // Skip non-Diffusers export folders.
      if (norm.startsWith('onnx/') ||
          norm.startsWith('openvino/') ||
          norm.startsWith('flax/') ||
          norm.startsWith('coreml/')) {
        continue;
      }

      final isRoot = !norm.contains('/');
      final isWeight =
          norm.endsWith('.safetensors') ||
          norm.endsWith('.bin') ||
          norm.endsWith('.ckpt') ||
          norm.endsWith('.pt') ||
          norm.endsWith('.pth') ||
          norm.endsWith('.onnx');

      // When Diffusers subfolder weights exist, skip redundant root single-file
      // checkpoints (e.g. sd_xl_turbo_1.0.safetensors = 6.9 GB duplicate).
      if (isRoot && isWeight && hasSubfolderWeights) {
        continue;
      }

      final dir = isRoot ? '' : norm.substring(0, norm.lastIndexOf('/'));

      if (isWeight) {
        // Prefer safetensors over legacy .bin/.ckpt/.pt in the same folder.
        if (!norm.endsWith('.safetensors') &&
            (dirHasSafetensors[dir] ?? false)) {
          continue;
        }
        // If a folder has BOTH standard safetensors and fp16 safetensors
        // (and not sharded), keep only the standard (non-variant) or fp16 set
        // cleanly: prefer non-variant safetensors unless only fp16 exists,
        // wait — for local consumer GPUs, fp16 is 2x smaller and standard in
        // Diffusers, while standard non-fp16 is the default for from_pretrained
        // without variant="fp16". Keep non-fp16 when present so
        // from_pretrained(model_path) loads cleanly without variant flags!
        final isVariantFile =
            norm.contains('.fp16.') ||
            norm.contains('_fp16.') ||
            norm.contains('.bf16.') ||
            norm.contains('.non_ema.') ||
            norm.contains('.ema.');
        final hasNonVariantInDir = allFiles.any((other) {
          final oNorm = other.path.replaceAll('\\', '/').toLowerCase();
          final oDir = oNorm.contains('/')
              ? oNorm.substring(0, oNorm.lastIndexOf('/'))
              : '';
          if (oDir != dir || !oNorm.endsWith('.safetensors')) return false;
          return !oNorm.contains('.fp16.') &&
              !oNorm.contains('_fp16.') &&
              !oNorm.contains('.bf16.') &&
              !oNorm.contains('.non_ema.') &&
              !oNorm.contains('.ema.');
        });
        if (isVariantFile && hasNonVariantInDir) {
          continue;
        }
      }

      selected.add(f);
    }

    return selected.isEmpty ? allFiles : selected;
  }

  // ── 2. GitHub Releases API (downloadable assets only, never runs scripts) ─

  Future<List<RemoteModelArtifact>> listGitHubReleaseAssets(
    String ownerRepo, {
    String? token,
  }) async {
    var clean = ownerRepo.trim();
    // Strip query string (?utm_source=...), fragment (#...), protocol, and host.
    clean = clean.split('?').first.split('#').first.trim();
    clean = clean
        .replaceFirst(RegExp(r'^https?://(www\.)?github\.com/', caseSensitive: false), '')
        .replaceAll(RegExp(r'\.git$', caseSensitive: false), '')
        .replaceAll(RegExp(r'^/+|/+$'), '');
    // Keep strictly "owner/repo" even if the user pasted /releases, /tree/main, etc.
    final segs = clean.split('/').where((s) => s.isNotEmpty).toList();
    if (segs.length < 2) {
      throw Exception(
        'Enter a valid GitHub repository (e.g. "owner/repo" or "https://github.com/owner/repo").',
      );
    }
    clean = '${segs[0]}/${segs[1]}';

    final res = await _dio.get<dynamic>(
      'https://api.github.com/repos/$clean/releases',
      queryParameters: {'per_page': 5},
      options: Options(
        validateStatus: (s) => s != null && s < 500,
        headers: {
          'Accept': 'application/vnd.github+json',
          if (token != null && token.trim().isNotEmpty)
            'Authorization': 'Bearer ${token.trim()}',
        },
      ),
    );
    if (res.statusCode == 404) {
      throw Exception('GitHub repository "$clean" was not found (or is private).');
    }
    if (res.statusCode == 403) {
      final msg = res.data is Map ? (res.data['message']?.toString() ?? '') : '';
      throw Exception(
        msg.isNotEmpty
            ? 'GitHub API limit / access denied: $msg'
            : 'GitHub API rate limit reached or access denied for "$clean".',
      );
    }
    if (res.statusCode != null && res.statusCode! >= 400) {
      final msg = res.data is Map ? (res.data['message']?.toString() ?? '') : '';
      throw Exception('GitHub API error (${res.statusCode}): $msg');
    }
    if (res.data is! List) {
      throw Exception('Unexpected GitHub Releases response for "$clean".');
    }
    final releases = res.data as List<dynamic>;
    final out = <RemoteModelArtifact>[];
    for (final rel in releases) {
      if (rel is! Map<String, dynamic>) continue;
      final assets = rel['assets'] as List<dynamic>? ?? const [];
      for (final a in assets) {
        if (a is! Map<String, dynamic>) continue;
        final name = a['name'] as String? ?? '';
        final url = a['browser_download_url'] as String? ?? '';
        if (name.isEmpty || url.isEmpty) continue;
        // Never allow executable scripts as model artifacts.
        final lower = name.toLowerCase();
        if (lower.endsWith('.sh') ||
            lower.endsWith('.bat') ||
            lower.endsWith('.ps1') ||
            lower.endsWith('.exe')) {
          continue;
        }
        out.add(
          RemoteModelArtifact(
            name: name,
            path: name,
            downloadUrl: url,
            sizeBytes: (a['size'] as num?)?.toInt() ?? 0,
            format: ModelFormat.inferFromFilename(name),
            quantization: _inferQuantization(name),
          ),
        );
      }
    }
    if (out.isEmpty) {
      throw Exception(
        'No downloadable release assets found in "$clean". '
        'GitHub Releases only lists published model/binary assets; '
        'for model weights hosted on Hugging Face, use the Hugging Face tab.',
      );
    }
    return out;
  }

  // ── 3. Ollama API (inspect, list & pull with real streaming progress) ─────

  /// Searches the official public Ollama library via the replaceable
  /// [OllamaCatalogAdapter]. Never uses a hardcoded model list.
  Future<OllamaCatalogSearchPage> searchOllamaCatalog(
    String query, {
    int page = 1,
    CancelToken? cancelToken,
  }) => _ollamaCatalog.searchModels(query, page: page, cancelToken: cancelToken);

  /// Retrieves actual published variants/tags for an Ollama model family and
  /// annotates which ones are already installed on the local Ollama daemon.
  Future<({
    List<OllamaCatalogVariant> variants,
    bool endpointReachable,
  })> listOllamaCatalogVariants(
    String modelSlug, {
    String endpointUrl = 'http://127.0.0.1:11434',
    CancelToken? cancelToken,
  }) async {
    final variants = await _ollamaCatalog.listModelVariants(
      modelSlug,
      cancelToken: cancelToken,
    );
    final base = endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    var reachable = false;
    final installedNames = <String>{};
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '$base/api/tags',
        cancelToken: cancelToken,
        options: Options(
          receiveTimeout: const Duration(seconds: 4),
          sendTimeout: const Duration(seconds: 4),
        ),
      );
      reachable = true;
      final list = (res.data?['models'] as List?) ?? const [];
      for (final m in list) {
        if (m is Map<String, dynamic>) {
          final n = (m['name'] as String? ?? '').trim();
          if (n.isNotEmpty) installedNames.add(n);
        }
      }
    } catch (_) {}

    final merged = variants
        .map(
          (v) => v.copyWith(
            alreadyInstalled: installedNames.contains(v.fullTag),
          ),
        )
        .toList(growable: false);
    return (variants: merged, endpointReachable: reachable);
  }

  /// Inspects an Ollama Library model identifier (e.g. `llama3.2` or
  /// `qwen2.5-coder:7b`) by querying the Ollama OCI registry manifest for real
  /// layer sizes and checking the local Ollama endpoint for installed tags and
  /// `/api/show` metadata when reachable. Never fakes sizes or availability.
  Future<OllamaModelInspection> inspectOllamaModel(
    String query, {
    String endpointUrl = 'http://127.0.0.1:11434',
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      throw Exception('Enter an Ollama model identifier (e.g. llama3.2:3b).');
    }
    final hasColon = trimmed.contains(':');
    final modelName = hasColon ? trimmed.split(':').first.trim() : trimmed;
    final requestedTag = hasColon ? trimmed.split(':').last.trim() : 'latest';
    final base = endpointUrl.trim().replaceAll(RegExp(r'/$'), '');

    // Check installed tags on the Ollama endpoint if reachable.
    var reachable = false;
    final installedByName = <String, Map<String, dynamic>>{};
    try {
      final tagsRes = await _dio.get<Map<String, dynamic>>(
        '$base/api/tags',
        options: Options(receiveTimeout: const Duration(seconds: 4)),
      );
      reachable = true;
      final list = tagsRes.data?['models'] as List<dynamic>? ?? const [];
      for (final item in list.whereType<Map<String, dynamic>>()) {
        final n = item['name'] as String? ?? '';
        if (n.isNotEmpty) installedByName[n] = item;
      }
    } catch (_) {
      reachable = false;
    }

    // Query Ollama public OCI registry manifest for verified size & digest.
    int verifiedSize = 0;
    String digest = '';
    var manifestVerified = false;
    final repoPath = modelName.contains('/') ? modelName : 'library/$modelName';
    try {
      final manifestRes = await _dio.get<Map<String, dynamic>>(
        'https://registry.ollama.ai/v2/$repoPath/manifests/$requestedTag',
        options: Options(
          headers: const {
            'Accept':
                'application/vnd.docker.distribution.manifest.v2+json, application/vnd.oci.image.manifest.v1+json',
          },
          receiveTimeout: const Duration(seconds: 8),
        ),
      );
      final layers = manifestRes.data?['layers'] as List<dynamic>? ?? const [];
      var sum = 0;
      for (final l in layers.whereType<Map<String, dynamic>>()) {
        sum += (l['size'] as num?)?.toInt() ?? 0;
        if (digest.isEmpty &&
            (l['mediaType']?.toString().contains('model') ?? false)) {
          digest = l['digest']?.toString() ?? '';
        }
      }
      if (sum > 0) {
        verifiedSize = sum;
        manifestVerified = true;
      }
    } catch (_) {
      // Registry unreachable or tag not found; fall back honestly.
    }

    // Check /api/show if this exact tag is already installed on the endpoint.
    String architecture = '';
    String parameterCount = '';
    String quantization = '';
    const license = '';
    final fullTag = '$modelName:$requestedTag';
    final installedEntry = installedByName[fullTag] ?? installedByName[trimmed];
    if (installedEntry != null) {
      verifiedSize =
          (installedEntry['size'] as num?)?.toInt() ?? verifiedSize;
      final details = installedEntry['details'] as Map<String, dynamic>?;
      architecture = details?['family']?.toString() ?? '';
      parameterCount = details?['parameter_size']?.toString() ?? '';
      quantization = details?['quantization_level']?.toString() ?? '';
      manifestVerified = true;
    }

    final variants = <OllamaModelVariant>[
      OllamaModelVariant(
        fullTag: fullTag,
        tag: requestedTag,
        sizeBytes: verifiedSize,
        quantization: quantization,
        digest: digest,
        alreadyInstalled: installedEntry != null,
      ),
      for (final entry in installedByName.entries)
        if (entry.key.startsWith('$modelName:') && entry.key != fullTag)
          OllamaModelVariant(
            fullTag: entry.key,
            tag: entry.key.split(':').last,
            sizeBytes: (entry.value['size'] as num?)?.toInt() ?? 0,
            quantization:
                (entry.value['details'] as Map<String, dynamic>?)?['quantization_level']
                    ?.toString() ??
                '',
            alreadyInstalled: true,
          ),
    ];

    final note = !reachable
        ? 'Local Ollama service was not reachable at $base. Start Ollama before pulling, or update the endpoint.'
        : manifestVerified
        ? 'Native Ollama pull: Ollama manages its own internal model blob storage.'
        : 'Metadata could not be pre-verified from Ollama Registry; size will be reported during pull.';

    return OllamaModelInspection(
      modelName: modelName,
      endpointUrl: base,
      variants: variants,
      architecture: architecture,
      parameterCount: parameterCount,
      license: license,
      endpointReachable: reachable,
      verified: manifestVerified,
      note: note,
    );
  }

  /// Fetches accurate installed model metadata (real total byte size, family,
  /// parameter count, quantization) directly from Ollama's `/api/tags`.
  /// Returns null fields if unavailable rather than placeholder sizes.
  Future<({int? sizeBytes, String architecture, String parameterCount, String quantization})>
  fetchOllamaInstalledModelInfo(
    String endpointUrl,
    String modelIdentifier, {
    Map<String, String> headers = const {},
  }) async {
    final base = endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    final target = modelIdentifier.trim();
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '$base/api/tags',
        options: Options(
          receiveTimeout: const Duration(seconds: 6),
          headers: headers.isEmpty ? null : headers,
        ),
      );
      final models = res.data?['models'] as List<dynamic>? ?? const [];
      for (final raw in models.whereType<Map<String, dynamic>>()) {
        final name = raw['name']?.toString() ?? '';
        if (name == target ||
            name == '$target:latest' ||
            name.split(':').first == target) {
          final size = (raw['size'] as num?)?.toInt();
          final details = raw['details'] as Map<String, dynamic>?;
          return (
            sizeBytes: (size != null && size > 0) ? size : null,
            architecture: details?['family']?.toString() ?? '',
            parameterCount: details?['parameter_size']?.toString() ?? '',
            quantization: details?['quantization_level']?.toString() ?? '',
          );
        }
      }
    } catch (_) {}
    return (
      sizeBytes: null,
      architecture: '',
      parameterCount: '',
      quantization: '',
    );
  }

  /// Independently verifies Ollama server connectivity (`/api/tags` + optional
  /// `/api/version`) and returns the list of installed model tags without
  /// triggering model loading or generation.
  Future<({bool reachable, String version, List<String> installedTags, String? error})>
  checkOllamaHealthAndModels(
    String endpointUrl, {
    Map<String, String> headers = const {},
  }) async {
    final base = endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    try {
      final tagsRes = await _dio.get<Map<String, dynamic>>(
        '$base/api/tags',
        options: Options(
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 10),
          headers: headers.isEmpty ? null : headers,
        ),
      );
      final rawModels = tagsRes.data?['models'] as List<dynamic>? ?? const [];
      final tags = [
        for (final m in rawModels.whereType<Map<String, dynamic>>())
          if ((m['name']?.toString() ?? '').isNotEmpty) m['name'].toString(),
      ];
      var version = '';
      try {
        final vRes = await _dio.get<Map<String, dynamic>>(
          '$base/api/version',
          options: Options(
            connectTimeout: const Duration(seconds: 3),
            receiveTimeout: const Duration(seconds: 4),
            headers: headers.isEmpty ? null : headers,
          ),
        );
        version = vRes.data?['version']?.toString() ?? '';
      } catch (_) {}
      return (
        reachable: true,
        version: version,
        installedTags: tags,
        error: null,
      );
    } on DioException catch (e) {
      return (
        reachable: false,
        version: '',
        installedTags: const <String>[],
        error: e.message ?? e.type.name,
      );
    } catch (e) {
      return (
        reachable: false,
        version: '',
        installedTags: const <String>[],
        error: e.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  Future<List<String>> listOllamaModels(String endpointUrl) async {
    final base = endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    final res = await _dio.get<Map<String, dynamic>>('$base/api/tags');
    final models = res.data?['models'] as List<dynamic>? ?? const [];
    return models
        .whereType<Map<String, dynamic>>()
        .map((m) => m['name'] as String? ?? '')
        .where((n) => n.isNotEmpty)
        .toList(growable: false);
  }

  Future<void> pullOllamaModel({
    required Workspace workspace,
    required String endpointUrl,
    required String modelIdentifier,
    required String taskId,
    required void Function(ModelDownloadTask Function(ModelDownloadTask) update)
        onUpdate,
    Map<String, String> headers = const {},
  }) async {
    final cancel = CancelToken();
    _cancelTokens[taskId] = cancel;
    final base = endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    final startedAt = DateTime.now();

    try {
      onUpdate(
        (t) => t.copyWith(
          status: DownloadStatus.downloading,
          statusDetail: 'Connecting to Ollama at $base…',
        ),
      );
      final response = await _dio.post<ResponseBody>(
        '$base/api/pull',
        data: {'name': modelIdentifier.trim(), 'stream': true},
        cancelToken: cancel,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(hours: 6),
          headers: headers.isEmpty ? null : headers,
        ),
      );

      final stream = response.data?.stream;
      if (stream == null) {
        throw Exception('Ollama returned an empty response stream.');
      }

      void handleOllamaLine(String line) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) return;
        final map = jsonDecode(trimmed) as Map<String, dynamic>;
        if (map['error'] != null) {
          throw Exception(map['error'].toString());
        }
        final status = map['status'] as String? ?? 'Pulling…';
        final total = (map['total'] as num?)?.toInt() ?? 0;
        final completed = (map['completed'] as num?)?.toInt() ?? 0;
        final elapsedSec =
            DateTime.now().difference(startedAt).inMilliseconds / 1000.0;
        final speed = elapsedSec > 0.2 ? completed / elapsedSec : 0.0;
        final eta = speed > 10 && total > completed
            ? ((total - completed) / speed).round()
            : null;

        onUpdate(
          (t) => t.copyWith(
            totalBytes: total > 0 ? total : t.totalBytes,
            downloadedBytes: completed > 0 ? completed : t.downloadedBytes,
            speedBytesPerSec: speed,
            etaSeconds: () => eta,
            status: status == 'success'
                ? DownloadStatus.completed
                : DownloadStatus.downloading,
            statusDetail: status,
          ),
        );
      }

      var buffer = '';
      await for (final chunk in stream) {
        buffer += utf8.decode(chunk, allowMalformed: true);
        final lines = buffer.split('\n');
        buffer = lines.removeLast();
        for (final line in lines) {
          handleOllamaLine(line);
        }
      }
      if (buffer.trim().isNotEmpty) {
        handleOllamaLine(buffer);
      }
      onUpdate(
        (t) => t.copyWith(
          status: DownloadStatus.completed,
          statusDetail: 'Pulled into Ollama',
        ),
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        onUpdate(
          (t) => t.copyWith(
            status: DownloadStatus.cancelled,
            statusDetail: 'Cancelled',
          ),
        );
      } else {
        onUpdate(
          (t) => t.copyWith(
            status: DownloadStatus.failed,
            errorMessage: () =>
                'Ollama pull failed at $base: ${e.message ?? e.type.name}',
          ),
        );
      }
    } catch (e) {
      onUpdate(
        (t) => t.copyWith(
          status: DownloadStatus.failed,
          errorMessage: () => '$e',
        ),
      );
    } finally {
      _cancelTokens.remove(taskId);
    }
  }

  // ── 4. Direct / Hugging Face / GitHub Artifact Download ───────────────────

  Future<String?> downloadArtifact({
    required Workspace workspace,
    required ModelDownloadTask task,
    String? authToken,
    required void Function(ModelDownloadTask Function(ModelDownloadTask) update)
        onUpdate,
    bool allowChecksumRetry = true,
  }) async {
    // Host guard: NEVER download a self-hosted workspace's model onto the client.
    if (workspace.deployment != DeploymentType.local) {
      return _dispatchRemoteHostDownload(
        workspace: workspace,
        task: task,
        onUpdate: onUpdate,
      );
    }
    if (kIsWeb) {
      onUpdate(
        (t) => t.copyWith(
          status: DownloadStatus.failed,
          errorMessage: () =>
              'Direct local disk downloads are not supported in browser builds. Use a native desktop app or self-hosted workspace.',
        ),
      );
      return null;
    }

    final cancel = CancelToken();
    _cancelTokens[task.id] = cancel;

    try {
      onUpdate(
        (t) => t.copyWith(
          status: DownloadStatus.checkingSpace,
          statusDetail: 'Checking available disk space…',
        ),
      );

      final dir = Directory(task.targetDirectory);
      if (!dir.existsSync()) dir.createSync(recursive: true);

      final rawRel = task.variant.isNotEmpty
          ? task.variant
          : Uri.tryParse(task.downloadUrl)?.pathSegments.lastOrNull ??
                '${task.modelName}.bin';
      final safeSegments = rawRel
          .replaceAll('\\', '/')
          .split('/')
          .where((s) => s.isNotEmpty && s != '.' && s != '..')
          .map(_safeFileName)
          .toList(growable: false);
      final targetPath = safeSegments.isEmpty
          ? p.join(dir.path, _safeFileName('${task.modelName}.bin'))
          : p.joinAll([dir.path, ...safeSegments]);
      await File(targetPath).parent.create(recursive: true);
      final partFile = File('$targetPath.part');
      final existingBytes = partFile.existsSync() ? partFile.lengthSync() : 0;

      // Disk space check when totalBytes is known.
      final freeBytes = await checkAvailableDiskBytes(dir.path);
      if (freeBytes != null &&
          task.totalBytes > 0 &&
          freeBytes < (task.totalBytes - existingBytes) + 64 * 1024 * 1024) {
        onUpdate(
          (t) => t.copyWith(
            status: DownloadStatus.failed,
            errorMessage: () =>
                'Insufficient disk space on ${dir.path}. Need ${_fmtBytes(task.totalBytes)}, available ${_fmtBytes(freeBytes)}.',
          ),
        );
        return null;
      }

      onUpdate(
        (t) => t.copyWith(
          targetFilePath: targetPath,
          downloadedBytes: existingBytes,
          status: DownloadStatus.downloading,
          statusDetail: existingBytes > 0 ? 'Resuming download…' : 'Downloading…',
        ),
      );

      // Stream with idle-stall protection:
      // 1) For large files (>= 32 MB) where the server supports HTTP Range and
      //    no single-stream `.part` is already in progress, open 6 parallel
      //    HTTP Range connections (saturating bandwidth past per-stream CDN
      //    throttling on Hugging Face / CloudFront).
      // 2) Otherwise fall back to the single-stream resumable loop below.
      var totalBytes = task.totalBytes;
      var acceptsRanges = false;
      var received = existingBytes;
      var lastEmit = DateTime.now();
      var windowStart = DateTime.now();
      var windowBytes = 0;
      var smoothedSpeed = 0.0;

      const parallelThresholdBytes = 32 * 1024 * 1024;
      const parallelStreams = 4;
      final hasExistingSegments =
          File('${partFile.path}.seg0').existsSync();
      final canTryParallel =
          (existingBytes == 0 || hasExistingSegments) &&
          (task.totalBytes == 0 || task.totalBytes >= parallelThresholdBytes);

      var completedViaParallel = false;
      if (canTryParallel && !cancel.isCancelled) {
        final probe = await _probeRangeSupport(
          url: task.downloadUrl,
          authToken: authToken,
          cancel: cancel,
        );
        if (probe.supportsRanges &&
            probe.totalBytes >= parallelThresholdBytes &&
            !cancel.isCancelled) {
          totalBytes = probe.totalBytes;
          acceptsRanges = true;
          try {
            final parallelReceived = await _downloadParallelRanges(
              url: task.downloadUrl,
              partFile: partFile,
              totalBytes: totalBytes,
              streamCount: parallelStreams,
              authToken: authToken,
              cancel: cancel,
              onUpdate: onUpdate,
            );
            received = parallelReceived;
            completedViaParallel = true;
          } catch (e) {
            // If cancelled or unauthorized (401/403), propagate immediately.
            final isAuthErr = e is DioException &&
                (e.response?.statusCode == 401 ||
                    e.response?.statusCode == 403);
            if (cancel.isCancelled || isAuthErr) rethrow;
            // Otherwise clean up partial segments and transparently fall back
            // to the resilient single-stream downloader.
            for (var i = 0; i < parallelStreams; i++) {
              final seg = File('${partFile.path}.seg$i');
              if (seg.existsSync()) {
                try {
                  seg.deleteSync();
                } catch (_) {}
              }
            }
            onUpdate(
              (t) => t.copyWith(
                status: DownloadStatus.downloading,
                speedBytesPerSec: 0,
                statusDetail: 'Switching to single-stream download…',
              ),
            );
          }
        }
      }

      if (!completedViaParallel) {
      for (var attempt = 0; attempt < 5; attempt++) {
        if (cancel.isCancelled) break;
        var resumeFrom = partFile.existsSync() ? partFile.lengthSync() : 0;
        // If .part is already 100% on disk (interrupted right before rename),
        // skip HTTP completely and proceed straight to SHA-256 + rename.
        if (task.totalBytes > 0 && resumeFrom == task.totalBytes) {
          totalBytes = task.totalBytes;
          received = resumeFrom;
          break;
        }
        // If .part somehow grew larger than expected, reset it cleanly.
        if (task.totalBytes > 0 && resumeFrom > task.totalBytes) {
          try {
            partFile.deleteSync();
          } catch (_) {}
          resumeFrom = 0;
        }
        final headers = <String, dynamic>{
          if (authToken != null && authToken.trim().isNotEmpty)
            'Authorization': 'Bearer ${authToken.trim()}',
          if (resumeFrom > 0) 'Range': 'bytes=$resumeFrom-',
        };

        final response = await _dio.get<ResponseBody>(
          task.downloadUrl,
          cancelToken: cancel,
          options: Options(
            headers: headers,
            responseType: ResponseType.stream,
            receiveTimeout: const Duration(hours: 6),
            validateStatus: (code) => code == 200 || code == 206 || code == 416,
          ),
        );

        if (response.statusCode == 416) {
          try {
            await response.data?.stream.drain<void>();
          } catch (_) {}
          final cr = response.headers.value('content-range') ?? '';
          final slash = cr.lastIndexOf('/');
          final serverTotal = slash > 0
              ? int.tryParse(cr.substring(slash + 1).trim()) ?? 0
              : 0;
          if (serverTotal > 0 && resumeFrom == serverTotal) {
            totalBytes = serverTotal;
            received = resumeFrom;
            break;
          }
          // Stale or oversize .part — wipe and restart cleanly from byte 0.
          try {
            if (partFile.existsSync()) partFile.deleteSync();
          } catch (_) {}
          received = 0;
          continue;
        }

        final isResumed = response.statusCode == 206 && resumeFrom > 0;
        final contentLen =
            int.tryParse(response.headers.value('content-length') ?? '') ?? 0;
        totalBytes = isResumed
            ? resumeFrom + contentLen
            : (contentLen > 0 ? contentLen : task.totalBytes);
        acceptsRanges =
            response.headers.value('accept-ranges')?.toLowerCase() == 'bytes';

        final raf = await partFile.open(
          mode: isResumed ? FileMode.append : FileMode.write,
        );
        received = isResumed ? resumeFrom : 0;
        windowStart = DateTime.now();
        windowBytes = 0;
        final writeBuf = BytesBuilder(copy: false);
        var stalled = false;

        try {
          final stream = response.data?.stream;
          if (stream == null) throw Exception('Empty download stream.');
          await for (final chunk in stream.timeout(
            const Duration(seconds: 25),
          )) {
            if (cancel.isCancelled) break;
            writeBuf.add(chunk);
            received += chunk.length;
            windowBytes += chunk.length;
            // Write in 2 MB blocks via RandomAccessFile (no fsync stall on
            // OneDrive/antivirus filter drivers while keeping RAM low).
            if (writeBuf.length >= 2 * 1024 * 1024) {
              await raf.writeFrom(writeBuf.takeBytes());
            }
            if (cancel.isCancelled) break;
            final now = DateTime.now();
            final emitMs = now.difference(lastEmit).inMilliseconds;
            if (emitMs >= 500) {
              lastEmit = now;
              final winSec =
                  now.difference(windowStart).inMilliseconds / 1000.0;
              if (winSec >= 0.4) {
                final instant = windowBytes / winSec;
                smoothedSpeed = smoothedSpeed <= 0
                    ? instant
                    : (smoothedSpeed * 0.6 + instant * 0.4);
                if (winSec >= 3.0) {
                  windowStart = now;
                  windowBytes = 0;
                }
              }
              final eta = smoothedSpeed > 10 && totalBytes > received
                  ? ((totalBytes - received) / smoothedSpeed).round()
                  : null;
              onUpdate(
                (t) => t.copyWith(
                  totalBytes: totalBytes,
                  downloadedBytes: received,
                  speedBytesPerSec: smoothedSpeed,
                  etaSeconds: () => eta,
                  canResume: acceptsRanges || isResumed,
                  statusDetail: 'Downloading…',
                ),
              );
            }
          }
          if (writeBuf.isNotEmpty) {
            await raf.writeFrom(writeBuf.takeBytes());
          }
        } on TimeoutException {
          if (writeBuf.isNotEmpty) {
            await raf.writeFrom(writeBuf.takeBytes());
          }
          stalled = true;
        } finally {
          await raf.close();
        }

        if (cancel.isCancelled) break;
        if (!stalled) break;
        if (attempt == 4) {
          throw Exception(
            'Download stalled (no data received for 25s). Click Resume to continue.',
          );
        }
        onUpdate(
          (t) => t.copyWith(
            status: DownloadStatus.downloading,
            downloadedBytes: received,
            speedBytesPerSec: 0,
            statusDetail: 'Connection stalled — auto-resuming (${attempt + 1}/4)…',
          ),
        );
      }
      }

      if (cancel.isCancelled) {
        final isPaused = cancel.cancelError?.error?.toString() == 'paused';
        if (!isPaused) {
          for (var i = 0; i < parallelStreams; i++) {
            final seg = File('${partFile.path}.seg$i');
            if (seg.existsSync()) {
              try {
                seg.deleteSync();
              } catch (_) {}
            }
          }
        }
        onUpdate(
          (t) => t.copyWith(
            status: isPaused ? DownloadStatus.paused : DownloadStatus.cancelled,
            downloadedBytes: received,
            speedBytesPerSec: 0,
            etaSeconds: () => null,
            canResume: true,
            statusDetail: isPaused
                ? 'Paused — click Resume to continue.'
                : 'Cancelled.',
          ),
        );
        return null;
      }

      // Optional SHA-256 verification on a background Isolate so hashing
      // multi-GB .safetensors/.gguf files NEVER freezes the Flutter UI thread.
      var verified = false;
      if (task.expectedSha256.trim().isNotEmpty) {
        onUpdate(
          (t) => t.copyWith(
            totalBytes: totalBytes > 0 ? totalBytes : received,
            downloadedBytes: received,
            status: DownloadStatus.verifying,
            statusDetail: 'Verifying SHA-256 integrity…',
          ),
        );
        final actual = await compute(_computeFileSha256, partFile.path);
        final expected = task.expectedSha256.trim().toLowerCase();
        if (actual != expected) {
          // Delete the corrupted .part file (and any segment files).
          try {
            if (await partFile.exists()) await partFile.delete();
            for (var s = 0; s < 8; s++) {
              final seg = File('${partFile.path}.seg$s');
              if (await seg.exists()) await seg.delete();
            }
          } catch (_) {}
          // Automatically re-download cleanly once instead of making the user
          // click Resume a second time.
          if (allowChecksumRetry && !cancel.isCancelled) {
            _cancelTokens.remove(task.id);
            onUpdate(
              (t) => t.copyWith(
                downloadedBytes: 0,
                status: DownloadStatus.downloading,
                statusDetail:
                    'Corrupted partial file cleared — re-downloading cleanly…',
              ),
            );
            return await downloadArtifact(
              workspace: workspace,
              task: task,
              authToken: authToken,
              onUpdate: onUpdate,
              allowChecksumRetry: false,
            );
          }
          onUpdate(
            (t) => t.copyWith(
              status: DownloadStatus.failed,
              errorMessage: () =>
                  'Checksum mismatch after clean retry: expected ${expected.substring(0, 12)}…, got ${actual.substring(0, 12)}…',
            ),
          );
          return null;
        }
        verified = true;
      }

      final finalFile = File(targetPath);
      if (finalFile.existsSync()) finalFile.deleteSync();
      await partFile.rename(targetPath);

      onUpdate(
        (t) => t.copyWith(
          targetFilePath: targetPath,
          totalBytes: totalBytes > 0 ? totalBytes : received,
          downloadedBytes: received,
          verifiedChecksum: verified,
          status: DownloadStatus.completed,
          statusDetail: verified ? 'Verified & Ready' : 'Downloaded',
        ),
      );
      return targetPath;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        final isPaused = e.error?.toString() == 'paused';
        onUpdate(
          (t) => t.copyWith(
            status: isPaused ? DownloadStatus.paused : DownloadStatus.cancelled,
            speedBytesPerSec: 0,
            etaSeconds: () => null,
            statusDetail: isPaused
                ? 'Paused — click Resume to continue.'
                : 'Cancelled.',
            canResume: true,
          ),
        );
      } else {
        onUpdate(
          (t) => t.copyWith(
            status: DownloadStatus.failed,
            errorMessage: () => e.message ?? 'Download failed (${e.type.name})',
            canResume: true,
          ),
        );
      }
      return null;
    } catch (e) {
      onUpdate(
        (t) => t.copyWith(
          status: DownloadStatus.failed,
          errorMessage: () => '$e',
        ),
      );
      return null;
    } finally {
      _cancelTokens.remove(task.id);
    }
  }

  Future<String?> _dispatchRemoteHostDownload({
    required Workspace workspace,
    required ModelDownloadTask task,
    required void Function(ModelDownloadTask Function(ModelDownloadTask) update)
        onUpdate,
  }) async {
    onUpdate(
      (t) => t.copyWith(
        status: DownloadStatus.downloading,
        statusDetail:
            'Requesting download on self-hosted workspace host (${workspace.location})…',
      ),
    );
    try {
      final base = workspace.location.trim().replaceAll(RegExp(r'/$'), '');
      final res = await _dio.post<Map<String, dynamic>>(
        '$base/api/v1/workspaces/${Uri.encodeComponent(workspace.id)}/models/download',
        data: {
          'source': task.source.wireName,
          'repoId': task.repoId,
          'downloadUrl': task.downloadUrl,
          'modelName': task.modelName,
          'variant': task.variant,
          'format': task.format.wireName,
          'expectedSha256': task.expectedSha256,
        },
      );
      final hostPath = res.data?['hostPath'] as String? ?? '';
      onUpdate(
        (t) => t.copyWith(
          targetFilePath: hostPath,
          status: DownloadStatus.completed,
          statusDetail: 'Downloaded on workspace server',
        ),
      );
      return hostPath;
    } catch (e) {
      onUpdate(
        (t) => t.copyWith(
          status: DownloadStatus.failed,
          errorMessage: () =>
              'Self-hosted workspace server (${workspace.location}) could not execute host-side model download. '
              'Client-side fallback is blocked by design so models stay on the workspace host. ($e)',
        ),
      );
      return null;
    }
  }

  /// Fetches deep verified repository metadata (commit SHA, license,
  /// architecture, Diffusers `model_index.json` pipeline class, parameter
  /// count, gated status, I/O capabilities, artifact role, and model card
  /// excerpt) from Hugging Face Hub API before acquisition.
  Future<HfRepoMetadata> inspectHuggingFaceRepo(
    String repoId, {
    String revision = 'main',
    String? token,
    List<String> knownFiles = const [],
  }) async {
    final cleanRepo = repoId.trim();
    final cleanRev = revision.trim().isEmpty ? 'main' : revision.trim();
    final headers = <String, dynamic>{
      if (token != null && token.trim().isNotEmpty)
        'Authorization': 'Bearer ${token.trim()}',
    };
    final res = await _dio.get<Map<String, dynamic>>(
      'https://huggingface.co/api/models/$cleanRepo',
      options: Options(headers: headers),
    );
    final data = res.data ?? const <String, dynamic>{};
    final card = data['cardData'] as Map<String, dynamic>?;
    final cfg = data['config'] as Map<String, dynamic>?;
    final st = data['safetensors'] as Map<String, dynamic>?;
    final tags = (data['tags'] as List<dynamic>?)?.whereType<String>().toList() ??
        const <String>[];
    final siblings = (data['siblings'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map((s) => s['rfilename']?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .toList() ??
        const <String>[];
    final allFiles = knownFiles.isNotEmpty ? knownFiles : siblings;

    String license = card?['license']?.toString() ?? '';
    if (license.isEmpty) {
      final tag = tags.where((t) => t.startsWith('license:')).firstOrNull;
      if (tag != null) license = tag.substring('license:'.length);
    }

    final archList = cfg?['architectures'] as List<dynamic>?;
    final arch = archList?.isNotEmpty == true
        ? archList!.first.toString()
        : (cfg?['model_type']?.toString() ?? '');
    var pipelineClass = '';
    final diffusersCfg = cfg?['diffusers'] as Map<String, dynamic>?;
    if (diffusersCfg?['_class_name'] != null) {
      pipelineClass = diffusersCfg!['_class_name'].toString();
    }

    final hasModelIndex =
        allFiles.any((f) => f.toLowerCase() == 'model_index.json');
    final hasTokenizerConfig = allFiles.any(
      (f) => f.toLowerCase().contains('tokenizer'),
    );
    final hasGenerationConfig = allFiles.any(
      (f) => f.toLowerCase().endsWith('generation_config.json'),
    );

    // Fetch model_index.json when present to inspect exact Diffusers pipeline class.
    if (hasModelIndex && pipelineClass.isEmpty) {
      try {
        final idxRes = await _dio.get<dynamic>(
          'https://huggingface.co/$cleanRepo/resolve/$cleanRev/model_index.json',
          options: Options(
            headers: headers,
            receiveTimeout: const Duration(seconds: 6),
          ),
        );
        final parsed = idxRes.data is Map
            ? idxRes.data as Map
            : (idxRes.data is String ? jsonDecode(idxRes.data as String) : null);
        if (parsed is Map && parsed['_class_name'] != null) {
          pipelineClass = parsed['_class_name'].toString();
        }
      } catch (_) {}
    }

    // Fetch a short README model-card excerpt when available (best-effort).
    var cardExcerpt = '';
    if (allFiles.any((f) => f.toLowerCase() == 'readme.md')) {
      try {
        final mdRes = await _dio.get<String>(
          'https://huggingface.co/$cleanRepo/resolve/$cleanRev/README.md',
          options: Options(
            headers: headers,
            responseType: ResponseType.plain,
            receiveTimeout: const Duration(seconds: 5),
          ),
        );
        final rawMd = (mdRes.data ?? '').replaceFirst(
          RegExp(r'^---[\s\S]*?---\s*'),
          '',
        );
        final trimmed = rawMd.trim();
        cardExcerpt =
            trimmed.length > 500 ? '${trimmed.substring(0, 500)}…' : trimmed;
      } catch (_) {}
    }

    final totalParams = (st?['total'] as num?)?.toInt();
    final paramStr = totalParams == null
        ? ''
        : totalParams >= 1000000000
            ? '${(totalParams / 1000000000).toStringAsFixed(1)}B'
            : '${(totalParams / 1000000).toStringAsFixed(0)}M';

    final paramsMap = st?['parameters'] as Map<String, dynamic>?;
    final precision = paramsMap != null && paramsMap.isNotEmpty
        ? paramsMap.keys.join(', ')
        : (cfg?['torch_dtype']?.toString() ?? '');

    final gatedRaw = data['gated'];
    final gated = gatedRaw == true || (gatedRaw is String && gatedRaw != 'false');
    final pipelineTag = data['pipeline_tag']?.toString() ?? '';
    final libraryName = data['library_name']?.toString() ?? '';

    final capProfile = ModelCapabilityClassifier.classify(
      repoOrIdentifier: cleanRepo,
      pipelineTag: pipelineTag,
      pipelineClassName: pipelineClass,
      architecture: arch,
      tags: tags,
      filePaths: allFiles,
      modelCardExcerpt: cardExcerpt,
    );

    return HfRepoMetadata(
      repoId: cleanRepo,
      author: data['author']?.toString() ??
          (cleanRepo.contains('/') ? cleanRepo.split('/').first : ''),
      commitSha: data['sha']?.toString() ?? '',
      architecture: arch.isNotEmpty ? arch : pipelineClass,
      pipelineClassName: pipelineClass,
      libraryName: libraryName,
      parameterCount: paramStr,
      license: license,
      gated: gated,
      pipelineTag: pipelineTag,
      tags: tags,
      precision: precision,
      description: card?['summary']?.toString() ?? '',
      modelCardExcerpt: cardExcerpt,
      hasTokenizerConfig: hasTokenizerConfig,
      hasGenerationConfig: hasGenerationConfig,
      hasModelIndex: hasModelIndex,
      capabilityProfile: capProfile,
      verified: true,
    );
  }

  static const Set<String> _knownComponentDirs = {
    'unet',
    'transformer',
    'vae',
    'text_encoder',
    'text_encoder_2',
    'text_encoder_3',
    'tokenizer',
    'tokenizer_2',
    'tokenizer_3',
    'scheduler',
    'feature_extractor',
    'image_encoder',
    'safety_checker',
    'controlnet',
  };

  /// Matches numbered shard patterns:
  /// - `model-00001-of-00003.safetensors`
  /// - `pytorch_model-00001-of-00002.bin`
  /// - `qwen-q4_k_m-00001-of-00004.gguf`
  static final RegExp _shardPattern = RegExp(
    r'^(.+?)-(\d{2,6})-of-(\d{2,6})(\.[a-z0-9]+)$',
    caseSensitive: false,
  );

  /// Recursively inspects a local model directory on the host without moving
  /// or deleting any user files. Recognizes nested Diffusers pipelines,
  /// Safetensors/GGUF/PyTorch/ONNX weights, multi-shard completeness,
  /// `model_index.json`, `config.json`, `adapter_config.json`, and runs the
  /// unified [ModelCapabilityClassifier] pipeline.
  Future<LocalImportInspection> inspectLocalDirectory(String dirPath) async {
    if (kIsWeb) {
      throw Exception('Local directory inspection is not available on web.');
    }
    final dir = Directory(dirPath);
    if (!await dir.exists()) {
      throw Exception('Directory does not exist: $dirPath');
    }

    final weightFiles = <String>[];
    final companionFiles = <String>[];
    final allRelPaths = <String>[];
    final componentDirs = <String>{};
    final indexExpectedFiles = <String>{};
    ModelFormat primaryFormat = ModelFormat.other;
    String quantization = '';
    int totalBytes = 0;
    String architecture = '';
    String pipelineClassName = '';
    String baseModelName = '';
    bool hasModelIndex = false;
    bool hasAdapterConfig = false;
    bool metadataVerified = false;
    final warnings = <String>[];

    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final relPath = p
          .relative(entity.path, from: dir.path)
          .replaceAll('\\', '/');
      if (relPath.startsWith('.git/') ||
          relPath.contains('/.git/') ||
          relPath.endsWith('.part')) {
        continue;
      }

      allRelPaths.add(relPath);
      final segments = relPath.split('/');
      if (segments.length > 1) {
        final topDir = segments.first.toLowerCase();
        if (_knownComponentDirs.contains(topDir)) {
          componentDirs.add(segments.first);
        }
      }

      final name = p.basename(entity.path);
      final lowerName = name.toLowerCase();
      final stat = await entity.stat();
      final fmt = ModelFormat.inferFromFilename(name);

      if (fmt != ModelFormat.other) {
        weightFiles.add(relPath);
        totalBytes += stat.size;
        if (primaryFormat == ModelFormat.other) {
          primaryFormat = fmt;
        } else if (primaryFormat == ModelFormat.pytorch &&
            (fmt == ModelFormat.safetensors || fmt == ModelFormat.gguf)) {
          primaryFormat = fmt;
        }
        if (quantization.isEmpty) quantization = _inferQuantization(name);

        // Verify GGUF binary header magic when file has content.
        if (fmt == ModelFormat.gguf && stat.size >= 4) {
          try {
            final raf = await entity.open(mode: FileMode.read);
            final header = await raf.read(4);
            await raf.close();
            if (header.length == 4 &&
                String.fromCharCodes(header) == 'GGUF') {
              metadataVerified = true;
            }
          } catch (_) {}
        }
      } else if (lowerName.endsWith('.json') ||
          lowerName.endsWith('.model') ||
          lowerName == 'merges.txt' ||
          lowerName == 'vocab.txt' ||
          lowerName == 'tokenizer.txt') {
        companionFiles.add(relPath);
        totalBytes += stat.size;

        if (lowerName == 'model_index.json' && segments.length == 1) {
          hasModelIndex = true;
          try {
            final parsed =
                jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
            final cls = parsed['_class_name']?.toString().trim() ?? '';
            if (cls.isNotEmpty) {
              pipelineClassName = cls;
              if (architecture.isEmpty) architecture = cls;
              metadataVerified = true;
            }
          } catch (_) {}
        } else if (lowerName == 'adapter_config.json') {
          hasAdapterConfig = true;
          try {
            final parsed =
                jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
            baseModelName =
                parsed['base_model_name_or_path']?.toString().trim() ?? '';
            final peftType = parsed['peft_type']?.toString().trim() ?? '';
            if (peftType.isNotEmpty && architecture.isEmpty) {
              architecture = '$peftType Adapter';
            }
            metadataVerified = true;
          } catch (_) {}
        } else if (lowerName == 'config.json' && segments.length == 1) {
          try {
            final parsed =
                jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
            final archs = parsed['architectures'] as List<dynamic>?;
            if (archs != null && archs.isNotEmpty) {
              architecture = archs.first.toString();
              metadataVerified = true;
            } else if (parsed['model_type'] != null) {
              architecture = parsed['model_type'].toString();
              metadataVerified = true;
            }
          } catch (_) {}
        } else if (lowerName.endsWith('.index.json')) {
          try {
            final parsed =
                jsonDecode(await entity.readAsString()) as Map<String, dynamic>;
            final weightMap = parsed['weight_map'];
            if (weightMap is Map) {
              final dirPrefix = segments.length > 1
                  ? '${segments.sublist(0, segments.length - 1).join('/')}/'
                  : '';
              for (final v in weightMap.values) {
                final shardRel = '$dirPrefix${v.toString()}';
                indexExpectedFiles.add(shardRel);
              }
            }
          } catch (_) {}
        }
      }
    }

    if (hasModelIndex && weightFiles.isNotEmpty) {
      primaryFormat = ModelFormat.diffusers;
    }

    // Validate shard completeness (both numbered shard filenames and *.index.json).
    final shardGroups = <String, List<String>>{};
    final missingShards = <String>[];
    final presentLower = weightFiles.map((w) => w.toLowerCase()).toSet();

    for (final expected in indexExpectedFiles) {
      if (!presentLower.contains(expected.toLowerCase())) {
        missingShards.add(expected);
      }
    }

    final numberedSets =
        <String, ({int total, Set<int> found, String ext, String dir})>{};
    for (final rel in weightFiles) {
      final base = p.basename(rel);
      final m = _shardPattern.firstMatch(base);
      if (m != null) {
        final stem = m.group(1)!;
        final idx = int.tryParse(m.group(2)!) ?? 0;
        final total = int.tryParse(m.group(3)!) ?? 0;
        final ext = m.group(4)!;
        final relDir = rel.contains('/')
            ? rel.substring(0, rel.lastIndexOf('/'))
            : '';
        final groupKey = relDir.isEmpty ? '$stem$ext' : '$relDir/$stem$ext';
        shardGroups.putIfAbsent(groupKey, () => <String>[]).add(rel);
        final entry = numberedSets.putIfAbsent(
          groupKey,
          () => (total: total, found: <int>{}, ext: ext, dir: relDir),
        );
        entry.found.add(idx);
      }
    }

    for (final entry in numberedSets.entries) {
      final total = entry.value.total;
      if (total <= 1) continue;
      final pad = total.toString().length.clamp(5, 6);
      final stem = entry.key.substring(
        0,
        entry.key.length - entry.value.ext.length,
      );
      for (var i = 1; i <= total; i++) {
        if (!entry.value.found.contains(i)) {
          final miss =
              '$stem-${i.toString().padLeft(pad, '0')}-of-${total.toString().padLeft(pad, '0')}${entry.value.ext}';
          if (!missingShards.contains(miss)) {
            missingShards.add(miss);
          }
        }
      }
    }

    if (weightFiles.isEmpty) {
      warnings.add(
        'No recognizable model weights (GGUF, Safetensors, PyTorch, or ONNX) found in this folder.',
      );
    }
    if (missingShards.isNotEmpty) {
      warnings.add(
        'Incomplete sharded model: missing ${missingShards.length} shard file(s) (${missingShards.take(3).join(', ')}).',
      );
    }
    if (primaryFormat == ModelFormat.safetensors &&
        !hasModelIndex &&
        !hasAdapterConfig) {
      if (!companionFiles.any((f) => p.basename(f).toLowerCase() == 'config.json')) {
        warnings.add('Missing config.json companion file.');
      }
      if (!companionFiles.any((f) => f.toLowerCase().contains('tokenizer'))) {
        warnings.add('Missing tokenizer configuration file.');
      }
    }

    final folderName = p.basename(dirPath);
    final capProfile = ModelCapabilityClassifier.classify(
      repoOrIdentifier: folderName,
      pipelineClassName: pipelineClassName,
      architecture: architecture,
      filePaths: allRelPaths,
    );
    final artifactRole = hasAdapterConfig
        ? ModelArtifactRole.loraAdapter
        : capProfile.artifactRole;

    if (artifactRole == ModelArtifactRole.loraAdapter) {
      warnings.add(
        baseModelName.isNotEmpty
            ? 'Detected LoRA / PEFT adapter (base model: $baseModelName) — component, not a standalone model.'
            : 'Detected LoRA / PEFT adapter — component, not a standalone model.',
      );
    } else if (artifactRole == ModelArtifactRole.vaeComponent ||
        artifactRole == ModelArtifactRole.controlNet ||
        artifactRole == ModelArtifactRole.tokenizerOnly) {
      warnings.add(
        'Detected ${artifactRole.label} — supporting component, not a standalone executable model.',
      );
    }

    final isComplete = weightFiles.isNotEmpty && missingShards.isEmpty;

    return LocalImportInspection(
      directoryPath: dirPath,
      name: folderName,
      primaryFormat: primaryFormat,
      quantization: quantization,
      architecture: architecture,
      pipelineClassName: pipelineClassName,
      artifactRole: artifactRole,
      capabilityProfile: capProfile.copyWith(artifactRole: artifactRole),
      metadataVerified: metadataVerified,
      weightFiles: weightFiles,
      companionFiles: companionFiles,
      componentDirs: componentDirs.toList(growable: false),
      shardGroups: shardGroups,
      missingShards: missingShards,
      hasModelIndex: hasModelIndex,
      hasAdapterConfig: hasAdapterConfig,
      baseModelName: baseModelName,
      isComplete: isComplete,
      totalBytes: totalBytes,
      warnings: warnings,
    );
  }

  /// Groups an arbitrary multi-file selection (such as multi-shard Safetensors,
  /// split GGUFs, index JSONs, and companion config/tokenizer files) into
  /// coherent logical [LocalImportInspection] entries instead of registering
  /// each shard as a separate model.
  Future<List<LocalImportInspection>> inspectLocalFiles(
    List<String> filePaths,
  ) async {
    if (filePaths.isEmpty) return const [];

    final companions = <String>[];
    final groupedWeights = <String, List<String>>{};
    final standaloneFiles = <String>[];

    for (final fp in filePaths) {
      final name = p.basename(fp);
      final fmt = ModelFormat.inferFromFilename(name);
      if (fmt == ModelFormat.other) {
        companions.add(fp);
        continue;
      }
      final m = _shardPattern.firstMatch(name);
      if (m != null) {
        final stem = m.group(1)!;
        final ext = m.group(4)!;
        final dir = p.dirname(fp);
        final key = '$dir::$stem$ext';
        groupedWeights.putIfAbsent(key, () => <String>[]).add(fp);
      } else {
        standaloneFiles.add(fp);
      }
    }

    // If user selected multiple non-shard files in one folder together with
    // config.json / adapter_config.json, attach companions from same directory.
    final results = <LocalImportInspection>[];

    Future<LocalImportInspection> buildInspection({
      required String name,
      required String primaryPath,
      required List<String> weights,
      required List<String> relatedCompanions,
    }) async {
      var totalBytes = 0;
      var primaryFormat = ModelFormat.other;
      var quantization = '';
      var architecture = '';
      var baseModelName = '';
      var hasAdapterConfig = false;
      var metadataVerified = false;
      final weightNames = <String>[];
      final companionNames = <String>[];
      final expectedFromIndex = <String>{};
      final warnings = <String>[];

      for (final wf in weights) {
        final f = File(wf);
        final bn = p.basename(wf);
        weightNames.add(bn);
        final fmt = ModelFormat.inferFromFilename(bn);
        if (primaryFormat == ModelFormat.other) primaryFormat = fmt;
        if (quantization.isEmpty) quantization = _inferQuantization(bn);
        if (f.existsSync()) {
          final sz = f.lengthSync();
          totalBytes += sz;
          if (fmt == ModelFormat.gguf && sz >= 4) {
            try {
              final raf = await f.open(mode: FileMode.read);
              final hdr = await raf.read(4);
              await raf.close();
              if (hdr.length == 4 && String.fromCharCodes(hdr) == 'GGUF') {
                metadataVerified = true;
              }
            } catch (_) {}
          }
        }
      }

      for (final cf in relatedCompanions) {
        final f = File(cf);
        final bn = p.basename(cf);
        final lower = bn.toLowerCase();
        companionNames.add(bn);
        if (!f.existsSync()) continue;
        totalBytes += f.lengthSync();
        if (lower == 'config.json') {
          try {
            final parsed =
                jsonDecode(await f.readAsString()) as Map<String, dynamic>;
            final archs = parsed['architectures'] as List<dynamic>?;
            if (archs != null && archs.isNotEmpty) {
              architecture = archs.first.toString();
              metadataVerified = true;
            } else if (parsed['model_type'] != null) {
              architecture = parsed['model_type'].toString();
              metadataVerified = true;
            }
          } catch (_) {}
        } else if (lower == 'adapter_config.json') {
          hasAdapterConfig = true;
          try {
            final parsed =
                jsonDecode(await f.readAsString()) as Map<String, dynamic>;
            baseModelName =
                parsed['base_model_name_or_path']?.toString().trim() ?? '';
            metadataVerified = true;
          } catch (_) {}
        } else if (lower.endsWith('.index.json')) {
          try {
            final parsed =
                jsonDecode(await f.readAsString()) as Map<String, dynamic>;
            final wm = parsed['weight_map'];
            if (wm is Map) {
              for (final v in wm.values) {
                expectedFromIndex.add(v.toString());
              }
            }
          } catch (_) {}
        }
      }

      // Shard completeness check
      final missingShards = <String>[];
      final shardGroups = <String, List<String>>{};
      final presentLower = weightNames.map((w) => w.toLowerCase()).toSet();
      for (final exp in expectedFromIndex) {
        if (!presentLower.contains(exp.toLowerCase())) {
          missingShards.add(exp);
        }
      }
      int? expectedShardTotal;
      final foundIdx = <int>{};
      String shardStem = '';
      String shardExt = '';
      for (final wn in weightNames) {
        final m = _shardPattern.firstMatch(wn);
        if (m != null) {
          shardStem = m.group(1)!;
          foundIdx.add(int.tryParse(m.group(2)!) ?? 0);
          expectedShardTotal = int.tryParse(m.group(3)!);
          shardExt = m.group(4)!;
        }
      }
      if (expectedShardTotal != null && expectedShardTotal > 1) {
        shardGroups['$shardStem$shardExt'] = weightNames;
        final pad = expectedShardTotal.toString().length.clamp(5, 6);
        for (var i = 1; i <= expectedShardTotal; i++) {
          if (!foundIdx.contains(i)) {
            final miss =
                '$shardStem-${i.toString().padLeft(pad, '0')}-of-${expectedShardTotal.toString().padLeft(pad, '0')}$shardExt';
            if (!missingShards.contains(miss)) missingShards.add(miss);
          }
        }
      }

      if (primaryFormat == ModelFormat.other) {
        warnings.add('Unrecognized model file format.');
      }
      if (missingShards.isNotEmpty) {
        warnings.add(
          'Incomplete sharded model: missing ${missingShards.length} shard(s) (${missingShards.take(3).join(', ')}).',
        );
      }

      final allFiles = [...weightNames, ...companionNames];
      final capProfile = ModelCapabilityClassifier.classify(
        repoOrIdentifier: name,
        architecture: architecture,
        filePaths: allFiles,
      );
      final role = hasAdapterConfig
          ? ModelArtifactRole.loraAdapter
          : capProfile.artifactRole;
      if (role == ModelArtifactRole.loraAdapter) {
        warnings.add(
          baseModelName.isNotEmpty
              ? 'Detected LoRA / PEFT adapter (base model: $baseModelName) — component, not a standalone model.'
              : 'Detected LoRA / PEFT adapter — component, not a standalone model.',
        );
      }

      return LocalImportInspection(
        directoryPath: primaryPath,
        name: name,
        primaryFormat: primaryFormat,
        quantization: quantization,
        architecture: architecture,
        artifactRole: role,
        capabilityProfile: capProfile.copyWith(artifactRole: role),
        metadataVerified: metadataVerified,
        weightFiles: weightNames,
        companionFiles: companionNames,
        shardGroups: shardGroups,
        missingShards: missingShards,
        hasAdapterConfig: hasAdapterConfig,
        baseModelName: baseModelName,
        isComplete:
            primaryFormat != ModelFormat.other && missingShards.isEmpty,
        totalBytes: totalBytes,
        warnings: warnings,
      );
    }

    for (final entry in groupedWeights.entries) {
      final weights = entry.value..sort();
      final dir = p.dirname(weights.first);
      final m = _shardPattern.firstMatch(p.basename(weights.first));
      final stem = m != null ? m.group(1)! : p.basenameWithoutExtension(weights.first);
      final ext = m != null ? m.group(4)! : '';
      final dirCompanions =
          companions.where((c) => p.dirname(c) == dir).toList(growable: false);
      results.add(
        await buildInspection(
          name: '$stem$ext',
          primaryPath: weights.length > 1 ? dir : weights.first,
          weights: weights,
          relatedCompanions: dirCompanions,
        ),
      );
    }

    for (final sf in standaloneFiles) {
      final dir = p.dirname(sf);
      final dirCompanions =
          companions.where((c) => p.dirname(c) == dir).toList(growable: false);
      results.add(
        await buildInspection(
          name: p.basename(sf),
          primaryPath: sf,
          weights: [sf],
          relatedCompanions: dirCompanions,
        ),
      );
    }

    return results;
  }

  /// Validates archive entry paths listed by `tar -tvf` to block zip-slip,
  /// path traversal (`..`), absolute paths, drive prefixes, and symlinks.
  static ({bool safe, int estimatedBytes, String? rejectionReason})
      validateArchiveListing(String tarVerboseOutput) {
    var totalEstimated = 0;
    for (final rawLine in tarVerboseOutput.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      // Reject symlinks and hardlinks (`l` / `h` mode prefix, ` -> `, or ` link to `).
      if (line.startsWith('l') ||
          line.startsWith('h') ||
          line.contains(' -> ') ||
          line.contains(' link to ')) {
        return (
          safe: false,
          estimatedBytes: 0,
          rejectionReason:
              'Archive rejected for security: symbolic/hard links are not allowed ($line).',
        );
      }
      // Support both:
      // - GNU tar -tvf (6 cols): `-rw-r--r-- user/group 12345 2026-12-16 12:00 path/to/file`
      // - BSD tar -tvf (9 cols): `-rw-r--r--  0 user group  12345 Dec 16 2026 path/to/file`
      final parts = line.split(RegExp(r'\s+'));
      if (parts.length < 6) continue;
      final isGnuTar =
          parts.length >= 6 &&
          RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(parts[3]);
      final sizeIdx = isGnuTar ? 2 : 4;
      final pathStartIdx = isGnuTar ? 5 : 8;
      if (parts.length <= pathStartIdx) continue;
      final size = int.tryParse(parts[sizeIdx]) ?? 0;
      totalEstimated += size;
      final entryPath = parts.sublist(pathStartIdx).join(' ').trim();
      if (entryPath.isEmpty) continue;
      final normalized = entryPath.replaceAll('\\', '/');
      if (normalized.startsWith('/') ||
          RegExp(r'^[A-Za-z]:').hasMatch(normalized) ||
          normalized.contains('\u0000') ||
          normalized.split('/').any((seg) => seg == '..')) {
        return (
          safe: false,
          estimatedBytes: 0,
          rejectionReason:
              'Archive rejected for security: unsafe path traversal entry "$entryPath".',
        );
      }
    }
    return (safe: true, estimatedBytes: totalEstimated, rejectionReason: null);
  }

  /// Safely validates and extracts a `.zip`, `.tar`, `.tar.gz`, or `.tgz`
  /// model archive into managed host model storage, then runs
  /// [inspectLocalDirectory] on the extracted model directory.
  Future<LocalImportInspection> extractAndInspectArchive({
    required String archivePath,
    required String modelsRootDirectory,
    void Function(String stage, double progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (kIsWeb) {
      throw Exception('Archive import is not available on web.');
    }
    final archiveFile = File(archivePath);
    if (!await archiveFile.exists()) {
      throw Exception('Archive does not exist: $archivePath');
    }
    if (!ModelFormat.isArchiveFilename(archivePath)) {
      throw Exception(
        'Unsupported archive format. Supported: .zip, .tar, .tar.gz, .tgz.',
      );
    }

    onProgress?.call('Inspecting archive entries for safety…', 0.10);
    final listRes = await Process.run('tar', ['-tvf', archivePath]);
    if (listRes.exitCode != 0) {
      throw Exception(
        'Unable to read archive "${p.basename(archivePath)}": ${listRes.stderr.toString().trim()}',
      );
    }
    if (cancelToken?.isCancelled == true) {
      throw Exception('Archive import cancelled.');
    }

    final check = validateArchiveListing(listRes.stdout.toString());
    if (!check.safe) {
      throw Exception(check.rejectionReason ?? 'Unsafe archive rejected.');
    }

    // Check available disk space before extraction (with 64 MB headroom).
    final rootDir = Directory(modelsRootDirectory);
    if (!await rootDir.exists()) {
      await rootDir.create(recursive: true);
    }
    final freeBytes = await checkAvailableDiskBytes(rootDir.path);
    if (freeBytes != null &&
        check.estimatedBytes > 0 &&
        freeBytes < check.estimatedBytes + 64 * 1024 * 1024) {
      throw Exception(
        'Insufficient disk space to extract archive. Need ${_fmtBytes(check.estimatedBytes)}, available ${_fmtBytes(freeBytes)}.',
      );
    }

    // Create a unique destination folder so unrelated existing models are never overwritten.
    var baseName = p.basename(archivePath);
    for (final ext in ['.tar.gz', '.tgz', '.tar', '.zip']) {
      if (baseName.toLowerCase().endsWith(ext)) {
        baseName = baseName.substring(0, baseName.length - ext.length);
        break;
      }
    }
    final safeFolder = _safeFileName(baseName.isEmpty ? 'imported-model' : baseName);
    var destDir = Directory(p.join(rootDir.path, safeFolder));
    if (await destDir.exists()) {
      destDir = Directory(
        p.join(
          rootDir.path,
          '${safeFolder}_${DateTime.now().millisecondsSinceEpoch}',
        ),
      );
    }
    await destDir.create(recursive: true);

    onProgress?.call('Extracting archive into managed model storage…', 0.35);
    final proc = await Process.start(
      'tar',
      ['-xf', archivePath, '-C', destDir.path],
    );
    if (cancelToken != null) {
      unawaited(cancelToken.whenCancel.then((_) => proc.kill()));
    }
    final stderrBuf = StringBuffer();
    proc.stderr.transform(utf8.decoder).listen(stderrBuf.write);
    final exitCode = await proc.exitCode;

    if (cancelToken?.isCancelled == true) {
      try {
        await destDir.delete(recursive: true);
      } catch (_) {}
      throw Exception('Archive extraction cancelled.');
    }
    if (exitCode != 0) {
      try {
        await destDir.delete(recursive: true);
      } catch (_) {}
      throw Exception(
        'Failed to extract archive "${p.basename(archivePath)}": ${stderrBuf.toString().trim()}',
      );
    }

    // If the archive wrapped all files inside a single top-level directory,
    // inspect that inner model directory directly.
    var inspectTarget = destDir.path;
    final topEntries = await destDir.list(followLinks: false).toList();
    if (topEntries.length == 1 && topEntries.first is Directory) {
      inspectTarget = topEntries.first.path;
    }

    onProgress?.call('Inspecting extracted model contents…', 0.80);
    final inspection = await inspectLocalDirectory(inspectTarget);
    onProgress?.call('Extraction complete', 1.0);
    return inspection;
  }

  /// Lightweight 1-byte Range probe to verify whether the CDN/origin supports
  /// multi-connection HTTP Range requests and determine exact byte length.
  Future<({bool supportsRanges, int totalBytes})> _probeRangeSupport({
    required String url,
    required String? authToken,
    required CancelToken cancel,
  }) async {
    try {
      final res = await _dio.get<ResponseBody>(
        url,
        cancelToken: cancel,
        options: Options(
          headers: {
            if (authToken != null && authToken.trim().isNotEmpty)
              'Authorization': 'Bearer ${authToken.trim()}',
            'Range': 'bytes=0-0',
          },
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(seconds: 12),
          validateStatus: (code) => code == 206 || code == 200,
        ),
      );
      // Drain the 1-byte probe stream cleanly so the socket returns to pool.
      try {
        await res.data?.stream.drain<void>();
      } catch (_) {}
      if (res.statusCode != 206) {
        return (supportsRanges: false, totalBytes: 0);
      }
      final cr = res.headers.value('content-range') ?? '';
      // Format: `bytes 0-0/6938078334`
      final slashIdx = cr.lastIndexOf('/');
      final total = slashIdx > 0
          ? int.tryParse(cr.substring(slashIdx + 1).trim()) ?? 0
          : 0;
      return (supportsRanges: total > 0, totalBytes: total);
    } catch (_) {
      return (supportsRanges: false, totalBytes: 0);
    }
  }

  /// Downloads a large file across [streamCount] concurrent HTTP `Range`
  /// connections (one `.seg<i>` file per slice), reporting live combined
  /// throughput/ETA, supporting per-segment pause/resume and stall retries,
  /// then assembling the slices sequentially into [partFile].
  Future<int> _downloadParallelRanges({
    required String url,
    required File partFile,
    required int totalBytes,
    required int streamCount,
    required String? authToken,
    required CancelToken cancel,
    required void Function(ModelDownloadTask Function(ModelDownloadTask))
        onUpdate,
  }) async {
    final sliceSize = (totalBytes / streamCount).ceil();
    final segFiles = <File>[];
    final segStarts = <int>[];
    final segEnds = <int>[];
    final segReceived = List<int>.filled(streamCount, 0);

    for (var i = 0; i < streamCount; i++) {
      final start = i * sliceSize;
      if (start >= totalBytes) break;
      final end = ((i + 1) * sliceSize - 1).clamp(start, totalBytes - 1);
      final f = File('${partFile.path}.seg$i');
      segFiles.add(f);
      segStarts.add(start);
      segEnds.add(end);
      segReceived[i] = f.existsSync() ? f.lengthSync() : 0;
    }
    final activeCount = segFiles.length;

    var windowStart = DateTime.now();
    var windowBytes = 0;
    var smoothedSpeed = 0.0;

    final progressTimer = Timer.periodic(const Duration(milliseconds: 450), (_) {
      if (cancel.isCancelled) return;
      final totalDone = segReceived.fold<int>(0, (a, b) => a + b);
      final now = DateTime.now();
      final winSec = now.difference(windowStart).inMilliseconds / 1000.0;
      if (winSec >= 0.4) {
        final instant = windowBytes / winSec;
        smoothedSpeed = smoothedSpeed <= 0
            ? instant
            : (smoothedSpeed * 0.55 + instant * 0.45);
        if (winSec >= 3.0) {
          windowStart = now;
          windowBytes = 0;
        }
      }
      final eta = smoothedSpeed > 10 && totalBytes > totalDone
          ? ((totalBytes - totalDone) / smoothedSpeed).round()
          : null;
      onUpdate(
        (t) => t.copyWith(
          totalBytes: totalBytes,
          downloadedBytes: totalDone,
          speedBytesPerSec: smoothedSpeed,
          etaSeconds: () => eta,
          canResume: true,
          statusDetail: 'Downloading ($activeCount× parallel)…',
        ),
      );
    });

    Future<void> downloadSegment(int idx) async {
      // Stagger starts slightly to avoid burst 429 rate-limits on CDN edges.
      if (idx > 0) {
        await Future<void>.delayed(Duration(milliseconds: idx * 150));
      }
      final segFile = segFiles[idx];
      final segStart = segStarts[idx];
      final segEnd = segEnds[idx];
      final expectedLen = segEnd - segStart + 1;

      for (var attempt = 0; attempt < 5; attempt++) {
        if (cancel.isCancelled) return;
        final existing = segFile.existsSync() ? segFile.lengthSync() : 0;
        if (existing >= expectedLen) {
          segReceived[idx] = expectedLen;
          return;
        }
        final reqStart = segStart + existing;
        Response<ResponseBody> response;
        try {
          response = await _dio.get<ResponseBody>(
            url,
            cancelToken: cancel,
            options: Options(
              headers: {
                if (authToken != null && authToken.trim().isNotEmpty)
                  'Authorization': 'Bearer ${authToken.trim()}',
                'Range': 'bytes=$reqStart-$segEnd',
              },
              responseType: ResponseType.stream,
              receiveTimeout: const Duration(hours: 6),
              validateStatus: (code) => code == 206,
            ),
          );
        } on DioException catch (e) {
          if (cancel.isCancelled || CancelToken.isCancel(e)) return;
          final code = e.response?.statusCode;
          if (code == 401 || code == 403 || attempt == 4) rethrow;
          await Future<void>.delayed(Duration(milliseconds: 1200 * (attempt + 1)));
          continue;
        }

        final raf = await segFile.open(
          mode: existing > 0 ? FileMode.append : FileMode.write,
        );
        final writeBuf = BytesBuilder(copy: false);
        var segDone = existing;
        var transientErr = false;

        try {
          final stream = response.data?.stream;
          if (stream == null) throw Exception('Empty segment stream.');
          await for (final chunk in stream.timeout(
            const Duration(seconds: 25),
          )) {
            if (cancel.isCancelled) break;
            writeBuf.add(chunk);
            segDone += chunk.length;
            segReceived[idx] = segDone;
            windowBytes += chunk.length;
            if (writeBuf.length >= 1024 * 1024) {
              await raf.writeFrom(writeBuf.takeBytes());
            }
          }
          if (writeBuf.isNotEmpty) {
            await raf.writeFrom(writeBuf.takeBytes());
          }
        } on TimeoutException {
          if (writeBuf.isNotEmpty) {
            await raf.writeFrom(writeBuf.takeBytes());
          }
          transientErr = true;
        } on SocketException {
          if (writeBuf.isNotEmpty) {
            await raf.writeFrom(writeBuf.takeBytes());
          }
          transientErr = true;
        } on HttpException {
          if (writeBuf.isNotEmpty) {
            await raf.writeFrom(writeBuf.takeBytes());
          }
          transientErr = true;
        } finally {
          await raf.close();
        }

        if (cancel.isCancelled) return;
        if (!transientErr && segDone >= expectedLen) return;
        if (attempt == 4) {
          throw Exception(
            'Segment ${idx + 1}/$activeCount failed after retries.',
          );
        }
        await Future<void>.delayed(Duration(milliseconds: 1200 * (attempt + 1)));
      }
    }

    try {
      await Future.wait([
        for (var i = 0; i < activeCount; i++) downloadSegment(i),
      ]);
    } finally {
      progressTimer.cancel();
    }

    final finalReceived = segReceived.fold<int>(0, (a, b) => a + b);
    if (cancel.isCancelled) return finalReceived;

    // Assemble segments sequentially into partFile in 4 MB chunks.
    onUpdate(
      (t) => t.copyWith(
        totalBytes: totalBytes,
        downloadedBytes: totalBytes,
        speedBytesPerSec: 0,
        etaSeconds: () => null,
        statusDetail: 'Assembling downloaded segments…',
      ),
    );
    final outRaf = await partFile.open(mode: FileMode.write);
    try {
      for (final segFile in segFiles) {
        final inRaf = await segFile.open(mode: FileMode.read);
        try {
          while (true) {
            final block = await inRaf.read(4 * 1024 * 1024);
            if (block.isEmpty) break;
            await outRaf.writeFrom(block);
          }
        } finally {
          await inRaf.close();
        }
        try {
          await segFile.delete();
        } catch (_) {}
      }
    } finally {
      await outRaf.close();
    }

    return finalReceived;
  }

  void pauseDownload(String taskId) {
    _cancelTokens[taskId]?.cancel('paused');
  }

  void cancelDownload(String taskId) {
    _cancelTokens[taskId]?.cancel('User cancelled');
  }

  static String _inferQuantization(String filename) {
    final m = RegExp(
      r'(Q\d_[A-Z0-9_]+|FP16|BF16|INT4|INT8|F16|F32)',
      caseSensitive: false,
    ).firstMatch(filename);
    return m?.group(0)?.toUpperCase() ?? '';
  }

  static String _safeFileName(String raw) =>
      raw.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');

  static String _fmtBytes(int bytes) {
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

/// Fast SHA-256 helper: uses native hardware-accelerated OS tools (`certutil`
/// on Windows, `shasum`/`sha256sum` on macOS/Linux) which hash 8 GB in ~3s
/// instead of 3 minutes in pure-Dart JIT, falling back to `package:crypto`.
Future<String> _computeFileSha256(String filePath) async {
  try {
    if (Platform.isWindows) {
      final res = await Process.run('certutil', ['-hashfile', filePath, 'SHA256']);
      if (res.exitCode == 0) {
        for (final line in res.stdout.toString().split(RegExp(r'\r?\n'))) {
          final cleaned = line.replaceAll(RegExp(r'\s+'), '').toLowerCase();
          if (RegExp(r'^[a-f0-9]{64}$').hasMatch(cleaned)) {
            return cleaned;
          }
        }
      }
    } else if (Platform.isMacOS) {
      final res = await Process.run('shasum', ['-a', '256', filePath]);
      if (res.exitCode == 0) {
        final hash = res.stdout.toString().trim().split(RegExp(r'\s+')).first.toLowerCase();
        if (RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) return hash;
      }
    } else if (Platform.isLinux) {
      final res = await Process.run('sha256sum', [filePath]);
      if (res.exitCode == 0) {
        final hash = res.stdout.toString().trim().split(RegExp(r'\s+')).first.toLowerCase();
        if (RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) return hash;
      }
    }
  } catch (_) {}
  final digest = await sha256.bind(File(filePath).openRead()).first;
  return digest.toString().toLowerCase();
}
