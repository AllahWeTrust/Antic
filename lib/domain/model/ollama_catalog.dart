import 'package:dio/dio.dart';

import '../runtime/hardware_profile.dart';

/// A model family returned from the official Ollama public library.
class OllamaCatalogModel {
  const OllamaCatalogModel({
    required this.name,
    required this.slug,
    this.description = '',
    this.capabilities = const [],
    this.parameterSizes = const [],
    this.pullCountLabel = '',
    this.pullCountExact = 0,
    this.tagCount = 0,
    this.updatedLabel = '',
    this.contextWindow = '',
    this.isCloud = false,
  });

  /// Display name (e.g. `deepseek-r1`, `qwen3`, `namespace/model`).
  final String name;

  /// Canonical library path slug (e.g. `deepseek-r1` or `user/model`).
  final String slug;

  final String description;
  final List<String> capabilities;
  final List<String> parameterSizes;
  final String pullCountLabel;
  final int pullCountExact;
  final int tagCount;
  final String updatedLabel;
  final String contextWindow;
  final bool isCloud;

  bool get supportsVision =>
      capabilities.any((c) => c.toLowerCase() == 'vision');
  bool get supportsTools => capabilities.any((c) => c.toLowerCase() == 'tools');
  bool get supportsThinking =>
      capabilities.any((c) => c.toLowerCase() == 'thinking');
}

/// Paginated result from searching the Ollama public library.
class OllamaCatalogSearchPage {
  const OllamaCatalogSearchPage({
    required this.query,
    required this.page,
    required this.items,
    required this.hasMore,
  });

  final String query;
  final int page;
  final List<OllamaCatalogModel> items;
  final bool hasMore;
}

/// A concrete published tag/variant for an Ollama model family.
class OllamaCatalogVariant {
  const OllamaCatalogVariant({
    required this.fullTag,
    required this.tag,
    this.digest = '',
    this.sizeLabel = '',
    this.sizeBytes = 0,
    this.contextWindow = '',
    this.inputModality = '',
    this.quantization = '',
    this.updatedLabel = '',
    this.isCloud = false,
    this.alreadyInstalled = false,
  });

  /// Exact pull identifier passed to Ollama `/api/pull` (e.g. `deepseek-r1:8b`).
  final String fullTag;

  /// Tag portion after `:` (e.g. `8b`, `latest`, `8b-llama-distill-q4_K_M`).
  final String tag;

  final String digest;
  final String sizeLabel;
  final int sizeBytes;
  final String contextWindow;
  final String inputModality;
  final String quantization;
  final String updatedLabel;
  final bool isCloud;
  final bool alreadyInstalled;

  String get formattedSize {
    if (sizeLabel.isNotEmpty) return sizeLabel;
    if (sizeBytes <= 0) return 'Size resolved on pull';
    if (sizeBytes >= 1024 * 1024 * 1024) {
      return '${(sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(0)} MB';
  }

  OllamaCatalogVariant copyWith({bool? alreadyInstalled}) =>
      OllamaCatalogVariant(
        fullTag: fullTag,
        tag: tag,
        digest: digest,
        sizeLabel: sizeLabel,
        sizeBytes: sizeBytes,
        contextWindow: contextWindow,
        inputModality: inputModality,
        quantization: quantization,
        updatedLabel: updatedLabel,
        isCloud: isCloud,
        alreadyInstalled: alreadyInstalled ?? this.alreadyInstalled,
      );
}

/// Hardware & disk compatibility advisory for a selected Ollama variant.
/// Never silently substitutes a smaller model; surfaces honest warnings only.
class OllamaHardwareAdvisory {
  const OllamaHardwareAdvisory({
    required this.warnings,
    required this.fitsDisk,
    required this.fitsRam,
    required this.fitsVram,
  });

  final List<String> warnings;
  final bool fitsDisk;
  final bool fitsRam;
  final bool fitsVram;

  bool get hasWarnings => warnings.isNotEmpty;

  static OllamaHardwareAdvisory evaluate({
    required OllamaCatalogVariant variant,
    int? availableDiskBytes,
    HardwareProfile? hardware,
  }) {
    final warnings = <String>[];
    var fitsDisk = true;
    var fitsRam = true;
    var fitsVram = true;

    final bytes = variant.sizeBytes;
    if (bytes > 0) {
      final gb = bytes / (1024 * 1024 * 1024);
      if (availableDiskBytes != null && availableDiskBytes > 0) {
        final freeGb = availableDiskBytes / (1024 * 1024 * 1024);
        // Require a small ~10% headroom for Ollama layer extraction.
        if (bytes * 1.1 > availableDiskBytes) {
          fitsDisk = false;
          warnings.add(
            'Low disk space: ${variant.fullTag} needs ~${gb.toStringAsFixed(1)} GB, '
            'only ${freeGb.toStringAsFixed(1)} GB available.',
          );
        }
      }
      if (hardware != null) {
        final totalRamGb = hardware.totalRamMb / 1024.0;
        // Rough runtime memory overhead (~1.2x weight size for KV cache + buffers).
        if (totalRamGb > 0 && gb * 1.15 > totalRamGb) {
          fitsRam = false;
          warnings.add(
            'May exceed system RAM: ~${gb.toStringAsFixed(1)} GB model on '
            '${totalRamGb.toStringAsFixed(1)} GB total RAM.',
          );
        }
        final gpu = hardware.gpus.where((g) => !g.isIntegrated).firstOrNull ??
            hardware.gpus.firstOrNull;
        if (gpu != null && gpu.vramMb > 0) {
          final vramGb = gpu.vramMb / 1024.0;
          if (gb > vramGb) {
            fitsVram = false;
            warnings.add(
              'Exceeds ${gpu.name} VRAM (${vramGb.toStringAsFixed(1)} GB): '
              'Ollama will partially offload layers to CPU/RAM.',
            );
          }
        }
      }
    }

    return OllamaHardwareAdvisory(
      warnings: warnings,
      fitsDisk: fitsDisk,
      fitsRam: fitsRam,
      fitsVram: fitsVram,
    );
  }
}

/// Replaceable adapter interface for searching the public Ollama model library
/// and resolving published variants/tags.
abstract class OllamaCatalogAdapter {
  Future<OllamaCatalogSearchPage> searchModels(
    String query, {
    int page = 1,
    CancelToken? cancelToken,
  });

  Future<List<OllamaCatalogVariant>> listModelVariants(
    String modelSlug, {
    CancelToken? cancelToken,
  });
}
