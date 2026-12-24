import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/app_prefs_provider.dart';
import '../../../application/providers.dart';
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

  static Uint8List? _decodeDataUri(String path) {
    if (!path.startsWith('data:')) return null;
    try {
      return UriData.parse(path).contentAsBytes();
    } catch (_) {
      return null;
    }
  }

  static bool canDisplay(String path, Workspace workspace) {
    if (path.trim().isEmpty) return false;
    if (path.startsWith('data:')) return true;
    if (!kIsWeb && File(path).existsSync()) return true;
    if (path.startsWith('http://') || path.startsWith('https://')) return true;
    if (kIsWeb) return true;
    return workspace.deployment == DeploymentType.custom ||
        workspace.deployment == DeploymentType.cloud;
  }

  /// Fetches any allowed media/attachment file (image, video, audio, document)
  /// from local disk, inline `data:` URI, direct `http(s)` URL (attaching
  /// Host auth token when hitting the workspace proxy), or `/api/v1/fs/file`.
  static Future<Uint8List?> fetchBytes({
    required WidgetRef ref,
    required Workspace workspace,
    required String path,
  }) async {
    if (path.trim().isEmpty) return null;
    final dataBytes = _decodeDataUri(path);
    if (dataBytes != null) return dataBytes;
    if (!kIsWeb && File(path).existsSync()) {
      return File(path).readAsBytes();
    }
    final key = '${workspace.id}::$path';
    final cached = _cache[key];
    if (cached != null) return cached;

    if (path.startsWith('http://') || path.startsWith('https://')) {
      try {
        final uri = Uri.tryParse(path);
        final headers = <String, String>{};
        if (uri != null &&
            (uri.path.contains('/api/v1/proxy/') ||
                uri.path.contains('/api/v1/fs/'))) {
          final prefs = ref.read(appPrefsStoreProvider);
          final tok = (await prefs.read('remote_token_ws_${workspace.id}') ??
                  await prefs.read('remote_token_${uri.origin}') ??
                  '')
              .trim();
          if (tok.isNotEmpty) {
            headers['Authorization'] = 'Bearer $tok';
            headers['X-Antic-Token'] = tok;
          }
        }
        final directDio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 12),
            receiveTimeout: const Duration(seconds: 60),
            responseType: ResponseType.bytes,
            validateStatus: (s) => s != null && s < 500,
          ),
        );
        final res = await directDio.get<List<int>>(
          path,
          options: Options(headers: headers.isEmpty ? null : headers),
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
      return null;
    }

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
    final savePath = await ref
        .read(nativeFilePickerProvider)
        .pickSaveFile(suggestedName: suggestedName);
    if (savePath == null || savePath.isEmpty) return false;
    if (!path.startsWith('data:') &&
        !path.startsWith('http://') &&
        !path.startsWith('https://') &&
        await File(path).exists()) {
      await File(path).copy(savePath);
      return true;
    }
    final bytes = await fetchBytes(
      ref: ref,
      workspace: workspace,
      path: path,
    );
    if (bytes == null) return false;
    await File(savePath).writeAsBytes(bytes);
    return true;
  }

  @override
  ConsumerState<RemoteAwareImage> createState() => _RemoteAwareImageState();
}

class _RemoteAwareImageState extends ConsumerState<RemoteAwareImage> {
  Uint8List? _bytes;
  bool _hasLocalFile = false;
  bool _loading = false;
  bool _failed = false;
  String? _errorDetail;

  bool get _isPotentialLocalPath =>
      !kIsWeb &&
      widget.path.isNotEmpty &&
      !widget.path.startsWith('data:') &&
      !widget.path.startsWith('http://') &&
      !widget.path.startsWith('https://');

  bool get _isDirectUrl =>
      (widget.path.startsWith('http://') ||
          widget.path.startsWith('https://')) &&
      !widget.path.contains('/api/v1/proxy/') &&
      !widget.path.contains('/api/v1/fs/');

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
      _hasLocalFile = false;
      _failed = false;
      _loadIfNeeded();
    }
  }

  Future<void> _loadIfNeeded() async {
    if (_isDirectUrl || widget.path.trim().isEmpty) return;

    final requestedKey = _cacheKey;
    final requestedPath = widget.path;
    if (_isPotentialLocalPath) {
      try {
        if (await File(requestedPath).exists()) {
          if (!mounted || _cacheKey != requestedKey) return;
          setState(() {
            _hasLocalFile = true;
            _loading = false;
            _failed = false;
          });
          return;
        }
      } catch (_) {}
      if (!mounted || _cacheKey != requestedKey) return;
    }

    final inlineBytes = RemoteAwareImage._decodeDataUri(widget.path);
    if (inlineBytes != null) {
      setState(() {
        _bytes = inlineBytes;
        _loading = false;
        _failed = false;
      });
      return;
    }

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
      final data = await RemoteAwareImage.fetchBytes(
        ref: ref,
        workspace: widget.workspace,
        path: requestedPath,
      );
      if (!mounted || _cacheKey != requestedKey) return;
      if (data != null && data.isNotEmpty) {
        setState(() {
          _bytes = data;
          _loading = false;
          _failed = false;
          _errorDetail = null;
        });
        return;
      }
      setState(() {
        _loading = false;
        _failed = true;
        _errorDetail = 'Could not load image from server';
      });
    } catch (e) {
      if (!mounted || _cacheKey != requestedKey) return;
      debugPrint('[RemoteAwareImage] Error loading ${widget.path}: $e');
      setState(() {
        _loading = false;
        _failed = true;
        _errorDetail = '$e';
      });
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
