import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/model/canonical_model.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_types.dart';
import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/workspace.dart';

/// Handles real model discovery, inspection, disk-space checks, resumable
/// downloads, Ollama pulls, SHA-256 verification, and workspace-host routing.
///
/// Never fakes downloads, checksums, or availability. Never downloads
/// self-hosted workspace models onto the client computer by mistake.
class ModelAcquisitionService {
  ModelAcquisitionService(this._dio);

  final Dio _dio;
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
      final format = ModelFormat.inferFromFilename(name);
      final isWeightOrConfig =
          format != ModelFormat.other ||
          name.endsWith('.json') ||
          name.endsWith('.model');
      if (!isWeightOrConfig) continue;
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
          isCompanion: format == ModelFormat.other,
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

  // ── 2. GitHub Releases API (downloadable assets only, never runs scripts) ─

  Future<List<RemoteModelArtifact>> listGitHubReleaseAssets(
    String ownerRepo, {
    String? token,
  }) async {
    final clean = ownerRepo
        .trim()
        .replaceFirst(RegExp(r'^https?://github\.com/'), '')
        .replaceAll(RegExp(r'/$'), '');
    final res = await _dio.get<List<dynamic>>(
      'https://api.github.com/repos/$clean/releases',
      queryParameters: {'per_page': 5},
      options: Options(
        headers: {
          'Accept': 'application/vnd.github+json',
          if (token != null && token.trim().isNotEmpty)
            'Authorization': 'Bearer ${token.trim()}',
        },
      ),
    );
    final releases = res.data ?? const [];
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
    return out;
  }

  // ── 3. Ollama API (inspect, list & pull with real streaming progress) ─────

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
    String modelIdentifier,
  ) async {
    final base = endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    final target = modelIdentifier.trim();
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '$base/api/tags',
        options: Options(receiveTimeout: const Duration(seconds: 6)),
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
  checkOllamaHealthAndModels(String endpointUrl) async {
    final base = endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    try {
      final tagsRes = await _dio.get<Map<String, dynamic>>(
        '$base/api/tags',
        options: Options(
          connectTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 10),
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
        ),
      );

      final stream = response.data?.stream;
      if (stream == null) {
        throw Exception('Ollama returned an empty response stream.');
      }

      var buffer = '';
      await for (final chunk in stream) {
        buffer += utf8.decode(chunk, allowMalformed: true);
        final lines = buffer.split('\n');
        buffer = lines.removeLast();
        for (final line in lines) {
          final trimmed = line.trim();
          if (trimmed.isEmpty) continue;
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

      final headers = <String, dynamic>{
        if (authToken != null && authToken.trim().isNotEmpty)
          'Authorization': 'Bearer ${authToken.trim()}',
        if (existingBytes > 0) 'Range': 'bytes=$existingBytes-',
      };

      final response = await _dio.get<ResponseBody>(
        task.downloadUrl,
        cancelToken: cancel,
        options: Options(
          headers: headers,
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(hours: 6),
          validateStatus: (code) => code == 200 || code == 206,
        ),
      );

      final isResumed = response.statusCode == 206 && existingBytes > 0;
      final contentLen =
          int.tryParse(response.headers.value('content-length') ?? '') ?? 0;
      final totalBytes = isResumed
          ? existingBytes + contentLen
          : (contentLen > 0 ? contentLen : task.totalBytes);
      final acceptsRanges =
          response.headers.value('accept-ranges')?.toLowerCase() == 'bytes';

      final sink = partFile.openWrite(
        mode: isResumed ? FileMode.append : FileMode.write,
      );
      var received = isResumed ? existingBytes : 0;
      final startedAt = DateTime.now();
      var lastEmit = DateTime.now();

      try {
        final stream = response.data?.stream;
        if (stream == null) throw Exception('Empty download stream.');
        await for (final chunk in stream) {
          sink.add(chunk);
          received += chunk.length;
          final now = DateTime.now();
          if (now.difference(lastEmit).inMilliseconds >= 180) {
            lastEmit = now;
            final elapsed =
                now.difference(startedAt).inMilliseconds / 1000.0;
            final sessionBytes = received - (isResumed ? existingBytes : 0);
            final speed = elapsed > 0.1 ? sessionBytes / elapsed : 0.0;
            final eta = speed > 10 && totalBytes > received
                ? ((totalBytes - received) / speed).round()
                : null;
            onUpdate(
              (t) => t.copyWith(
                totalBytes: totalBytes,
                downloadedBytes: received,
                speedBytesPerSec: speed,
                etaSeconds: () => eta,
                canResume: acceptsRanges || isResumed,
                statusDetail: 'Downloading…',
              ),
            );
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
      }

      // Optional SHA-256 verification when checksum is known.
      var verified = false;
      if (task.expectedSha256.trim().isNotEmpty) {
        onUpdate(
          (t) => t.copyWith(
            status: DownloadStatus.verifying,
            statusDetail: 'Verifying SHA-256 integrity…',
          ),
        );
        final digest = await sha256.bind(partFile.openRead()).first;
        final actual = digest.toString().toLowerCase();
        final expected = task.expectedSha256.trim().toLowerCase();
        if (actual != expected) {
          onUpdate(
            (t) => t.copyWith(
              status: DownloadStatus.failed,
              errorMessage: () =>
                  'Checksum mismatch: expected ${expected.substring(0, 12)}…, got ${actual.substring(0, 12)}…',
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
        onUpdate(
          (t) => t.copyWith(
            status: DownloadStatus.cancelled,
            statusDetail: 'Cancelled (partial file kept for resume)',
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

  /// Inspects a local model directory on the host without moving or deleting
  /// any user files. Detects weight files, companion config/tokenizer files,
  /// architecture (from config.json when present), and validation warnings.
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
    ModelFormat primaryFormat = ModelFormat.other;
    String quantization = '';
    int totalBytes = 0;
    String architecture = '';
    bool metadataVerified = false;

    await for (final entity in dir.list(recursive: false, followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      final stat = await entity.stat();
      final fmt = ModelFormat.inferFromFilename(name);
      if (fmt != ModelFormat.other) {
        weightFiles.add(name);
        totalBytes += stat.size;
        if (primaryFormat == ModelFormat.other) primaryFormat = fmt;
        if (quantization.isEmpty) quantization = _inferQuantization(name);
      } else if (name.endsWith('.json') || name.endsWith('.model')) {
        companionFiles.add(name);
        totalBytes += stat.size;
        if (name == 'config.json') {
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
        }
      }
    }

    final warnings = <String>[];
    if (weightFiles.isEmpty) {
      warnings.add(
        'No recognizable model weights (GGUF, Safetensors, or ONNX) found in this folder.',
      );
    }
    if (primaryFormat == ModelFormat.safetensors) {
      if (!companionFiles.contains('config.json')) {
        warnings.add('Missing config.json companion file.');
      }
      if (!companionFiles.any((f) => f.contains('tokenizer'))) {
        warnings.add('Missing tokenizer configuration file.');
      }
    }

    return LocalImportInspection(
      directoryPath: dirPath,
      name: p.basename(dirPath),
      primaryFormat: primaryFormat,
      quantization: quantization,
      architecture: architecture,
      metadataVerified: metadataVerified,
      weightFiles: weightFiles,
      companionFiles: companionFiles,
      totalBytes: totalBytes,
      warnings: warnings,
    );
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
