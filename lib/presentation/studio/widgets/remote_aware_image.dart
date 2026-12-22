import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/app_prefs_provider.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/server_address.dart';
import '../../../domain/workspace/workspace.dart';

/// Displays a local image on Desktop when the file exists on disk, or fetches
/// the image bytes over authenticated HTTP (`GET /api/v1/fs/file?path=...`)
/// from the connected ANTIC server / same-origin Web host when running on Web
/// or viewing a remote synced workspace.
class RemoteAwareImage extends ConsumerStatefulWidget {
  const RemoteAwareImage({
    super.key,
    required this.path,
    required this.workspace,
    this.fit = BoxFit.contain,
    this.width,
    this.height,
    this.fallbackHeight = 160,
    this.fallbackIconSize = 36,
  });

  final String path;
  final Workspace workspace;
  final BoxFit fit;
  final double? width;
  final double? height;
  final double fallbackHeight;
  final double fallbackIconSize;

  static final Map<String, Uint8List> _cache = <String, Uint8List>{};

  static bool canDisplay(String path, Workspace workspace) {
    if (path.trim().isEmpty) return false;
    if (!kIsWeb && File(path).existsSync()) return true;
    if (path.startsWith('http://') || path.startsWith('https://')) return true;
    if (kIsWeb) return true;
    return workspace.deployment == DeploymentType.custom ||
        workspace.deployment == DeploymentType.cloud;
  }

  /// Fetches any allowed media/attachment file (image, video, audio, document)
  /// from local disk or from the connected ANTIC server via `/api/v1/fs/file`.
  static Future<Uint8List?> fetchBytes({
    required WidgetRef ref,
    required Workspace workspace,
    required String path,
  }) async {
    if (path.trim().isEmpty) return null;
    if (!kIsWeb && File(path).existsSync()) {
      return File(path).readAsBytes();
    }
    final key = '${workspace.id}::$path';
    final cached = _cache[key];
    if (cached != null) return cached;

    final candidates = <String>[];
    final loc = workspace.location.trim();
    if (workspace.deployment == DeploymentType.custom ||
        workspace.deployment == DeploymentType.cloud) {
      try {
        final parsed = parseServerAddress(loc).origin;
        if (parsed.isNotEmpty) candidates.add(parsed);
      } catch (_) {}
    }
    if (kIsWeb) {
      final base = Uri.base.origin;
      if (base.isNotEmpty && !candidates.contains(base)) {
        candidates.add(base);
      }
    }
    if (candidates.isEmpty) return null;

    final prefs = ref.read(appPrefsStoreProvider);
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 60),
        responseType: ResponseType.bytes,
        validateStatus: (s) => s != null && s < 500,
      ),
    );
    for (final origin in candidates) {
      final token = (await prefs.read('remote_token_ws_${workspace.id}') ??
              await prefs.read('remote_token_$origin') ??
              '')
          .trim();
      final uri = Uri.parse('$origin/api/v1/fs/file').replace(
        queryParameters: {'path': path},
      );
      try {
        final res = await dio.getUri<List<int>>(
          uri,
          options: Options(
            headers: {
              if (token.isNotEmpty) 'Authorization': 'Bearer $token',
            },
          ),
        );
        if (res.statusCode == 200 && res.data != null && res.data!.isNotEmpty) {
          final data = Uint8List.fromList(res.data!);
          if (data.length <= 25 * 1024 * 1024) {
            if (_cache.length > 80) _cache.remove(_cache.keys.first);
            _cache[key] = data;
          }
          return data;
        }
      } catch (_) {}
    }
    return null;
  }

  /// Saves or downloads any media/attachment file across Desktop (local or
  /// remote synced workspace) and Web (browser download).
  static Future<bool> saveOrDownloadFile({
    required WidgetRef ref,
    required Workspace workspace,
    required String path,
    required String suggestedName,
  }) async {
    if (kIsWeb) {
      final bytes = await fetchBytes(
        ref: ref,
        workspace: workspace,
        path: path,
      );
      if (bytes == null) return false;
      final xfile = XFile.fromData(bytes, name: suggestedName);
      await xfile.saveTo(suggestedName);
      return true;
    }
    final loc = await getSaveLocation(suggestedName: suggestedName);
    if (loc == null || loc.path.isEmpty) return false;
    if (File(path).existsSync()) {
      await File(path).copy(loc.path);
      return true;
    }
    final bytes = await fetchBytes(
      ref: ref,
      workspace: workspace,
      path: path,
    );
    if (bytes == null) return false;
    await File(loc.path).writeAsBytes(bytes);
    return true;
  }

  @override
  ConsumerState<RemoteAwareImage> createState() => _RemoteAwareImageState();
}

class _RemoteAwareImageState extends ConsumerState<RemoteAwareImage> {
  Uint8List? _bytes;
  bool _loading = false;
  bool _failed = false;
  String? _errorDetail;

  bool get _hasLocalFile =>
      !kIsWeb && widget.path.isNotEmpty && File(widget.path).existsSync();

  bool get _isDirectUrl =>
      widget.path.startsWith('http://') || widget.path.startsWith('https://');

  String get _cacheKey => '${widget.workspace.id}::${widget.path}';

  @override
  void initState() {
    super.initState();
    _loadIfNeeded();
  }

  @override
  void didUpdateWidget(covariant RemoteAwareImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        oldWidget.workspace.id != widget.workspace.id ||
        oldWidget.workspace.location != widget.workspace.location) {
      _bytes = null;
      _failed = false;
      _loadIfNeeded();
    }
  }

  Future<void> _loadIfNeeded() async {
    if (_hasLocalFile || _isDirectUrl || widget.path.trim().isEmpty) return;

    final cached = RemoteAwareImage._cache[_cacheKey];
    if (cached != null) {
      setState(() {
        _bytes = cached;
        _loading = false;
      });
      return;
    }

    setState(() {
      _loading = true;
      _failed = false;
      _errorDetail = null;
    });

    try {
      final candidates = <String>[];
      final loc = widget.workspace.location.trim();
      if (widget.workspace.deployment == DeploymentType.custom ||
          widget.workspace.deployment == DeploymentType.cloud) {
        try {
          final parsed = parseServerAddress(loc).origin;
          if (parsed.isNotEmpty) candidates.add(parsed);
        } catch (_) {}
      }
      if (kIsWeb) {
        final base = Uri.base.origin;
        if (base.isNotEmpty && !candidates.contains(base)) {
          candidates.add(base);
        }
      }
      if (candidates.isEmpty) {
        if (mounted) {
          setState(() {
            _loading = false;
            _failed = true;
            _errorDetail = 'No server URL available';
          });
        }
        return;
      }

      final prefs = ref.read(appPrefsStoreProvider);
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 20),
          responseType: ResponseType.bytes,
          validateStatus: (s) => s != null && s < 500,
        ),
      );

      String? lastErr;
      for (final origin in candidates) {
        final token = (await prefs.read('remote_token_ws_${widget.workspace.id}') ??
                await prefs.read('remote_token_$origin') ??
                '')
            .trim();
        final uri = Uri.parse('$origin/api/v1/fs/file').replace(
          queryParameters: {'path': widget.path},
        );
        try {
          final res = await dio.getUri<List<int>>(
            uri,
            options: Options(
              headers: {
                if (token.isNotEmpty) 'Authorization': 'Bearer $token',
              },
            ),
          );
          if (!mounted) return;
          if (res.statusCode == 200 && res.data != null && res.data!.isNotEmpty) {
            final data = Uint8List.fromList(res.data!);
            if (RemoteAwareImage._cache.length > 80) {
              RemoteAwareImage._cache.remove(RemoteAwareImage._cache.keys.first);
            }
            RemoteAwareImage._cache[_cacheKey] = data;
            setState(() {
              _bytes = data;
              _loading = false;
              _failed = false;
              _errorDetail = null;
            });
            return;
          }
          lastErr = 'HTTP ${res.statusCode} from $origin';
        } catch (e) {
          lastErr = '$e';
        }
      }
      if (mounted) {
        debugPrint('[RemoteAwareImage] Failed to load ${widget.path}: $lastErr');
        setState(() {
          _loading = false;
          _failed = true;
          _errorDetail = lastErr;
        });
      }
    } catch (e) {
      if (mounted) {
        debugPrint('[RemoteAwareImage] Error loading ${widget.path}: $e');
        setState(() {
          _loading = false;
          _failed = true;
          _errorDetail = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_hasLocalFile) {
      return Image.file(
        File(widget.path),
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
      );
    }
    if (_isDirectUrl) {
      return Image.network(
        widget.path,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
      );
    }
    if (_bytes != null) {
      return Image.memory(
        _bytes!,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
      );
    }
    if (_loading) {
      return SizedBox(
        width: widget.width,
        height: widget.height ?? widget.fallbackHeight,
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AnticColors.emerald,
            ),
          ),
        ),
      );
    }
    return Tooltip(
      message: _errorDetail ?? 'Image unavailable',
      child: Container(
        width: widget.width,
        height: widget.height ?? widget.fallbackHeight,
        alignment: Alignment.center,
        child: Icon(
          _failed ? Icons.broken_image_outlined : Icons.image_outlined,
          size: widget.fallbackIconSize,
          color: AnticColors.emerald,
        ),
      ),
    );
  }
}
