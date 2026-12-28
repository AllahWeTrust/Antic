import 'dart:convert';

enum GpuVendor {
  nvidia('nvidia', 'NVIDIA'),
  amd('amd', 'AMD'),
  intel('intel', 'Intel'),
  apple('apple', 'Apple Silicon'),
  unknown('unknown', 'Unknown');

  const GpuVendor(this.wireName, this.label);
  final String wireName;
  final String label;

  static GpuVendor fromWire(String? v) => GpuVendor.values.firstWhere(
    (e) => e.wireName == v,
    orElse: () => GpuVendor.unknown,
  );
}

enum ExecutionBackendKind {
  cuda124('cuda124', 'NVIDIA CUDA 12.4 (PyTorch cu124)'),
  cuda121('cuda121', 'NVIDIA CUDA 12.1 (PyTorch cu121)'),
  cuda118('cuda118', 'NVIDIA CUDA 11.8 (PyTorch cu118)'),
  directMl('directml', 'Windows DirectML (Experimental AMD/Intel)'),
  mps('mps', 'Apple Metal (MPS)'),
  cpu('cpu', 'CPU Inference (Fallback)'),
  unsupported('unsupported', 'Unsupported Hardware');

  const ExecutionBackendKind(this.wireName, this.label);
  final String wireName;
  final String label;

  bool get isGpuAccelerated =>
      this == ExecutionBackendKind.cuda124 ||
      this == ExecutionBackendKind.cuda121 ||
      this == ExecutionBackendKind.cuda118 ||
      this == ExecutionBackendKind.directMl ||
      this == ExecutionBackendKind.mps;

  bool get isCuda =>
      this == ExecutionBackendKind.cuda124 ||
      this == ExecutionBackendKind.cuda121 ||
      this == ExecutionBackendKind.cuda118;

  static ExecutionBackendKind fromWire(String? v) =>
      ExecutionBackendKind.values.firstWhere(
        (e) => e.wireName == v,
        orElse: () => ExecutionBackendKind.cpu,
      );
}

class GpuDeviceInfo {
  const GpuDeviceInfo({
    required this.name,
    required this.vendor,
    this.vramMb = 0,
    this.driverVersion = '',
    this.maxCudaVersion = '',
    this.computeCapability = '',
    this.isIntegrated = false,
  });

  final String name;
  final GpuVendor vendor;
  final int vramMb;
  final String driverVersion;
  final String maxCudaVersion;
  final String computeCapability;
  final bool isIntegrated;

  double get vramGb => vramMb / 1024.0;

  Map<String, dynamic> toJson() => {
    'name': name,
    'vendor': vendor.wireName,
    'vramMb': vramMb,
    'driverVersion': driverVersion,
    'maxCudaVersion': maxCudaVersion,
    'computeCapability': computeCapability,
    'isIntegrated': isIntegrated,
  };

  factory GpuDeviceInfo.fromJson(Map<String, dynamic> j) => GpuDeviceInfo(
    name: j['name']?.toString() ?? '',
    vendor: GpuVendor.fromWire(j['vendor']?.toString()),
    vramMb: (j['vramMb'] as num?)?.toInt() ?? 0,
    driverVersion: j['driverVersion']?.toString() ?? '',
    maxCudaVersion: j['maxCudaVersion']?.toString() ?? '',
    computeCapability: j['computeCapability']?.toString() ?? '',
    isIntegrated: j['isIntegrated'] == true,
  );
}

/// Snapshot of the host machine's compute, memory, GPU, driver, and storage
/// capabilities used before installing any local inference runtime.
class HardwareProfile {
  const HardwareProfile({
    required this.osName,
    required this.osVersion,
    required this.cpuArch,
    required this.cpuCores,
    required this.totalRamMb,
    required this.availableRamMb,
    required this.availableDiskBytes,
    required this.gpus,
    required this.detectedAt,
    this.notes = const [],
  });

  final String osName; // windows, macos, linux
  final String osVersion;
  final String cpuArch; // x86_64, arm64
  final int cpuCores;
  final int totalRamMb;
  final int availableRamMb;
  final int availableDiskBytes;
  final List<GpuDeviceInfo> gpus;
  final DateTime detectedAt;
  final List<String> notes;

  double get totalRamGb => totalRamMb / 1024.0;
  double get availableRamGb => availableRamMb / 1024.0;
  double get availableDiskGb => availableDiskBytes / (1024 * 1024 * 1024);

  GpuDeviceInfo? get primaryGpu {
    if (gpus.isEmpty) return null;
    // Prefer discrete NVIDIA, then discrete AMD, then highest VRAM.
    final sorted = [...gpus]
      ..sort((a, b) {
        final scoreA = _gpuPriority(a);
        final scoreB = _gpuPriority(b);
        if (scoreA != scoreB) return scoreB.compareTo(scoreA);
        return b.vramMb.compareTo(a.vramMb);
      });
    return sorted.first;
  }

  static int _gpuPriority(GpuDeviceInfo g) {
    if (g.vendor == GpuVendor.nvidia && !g.isIntegrated) return 4;
    if (g.vendor == GpuVendor.apple) return 3;
    if (g.vendor == GpuVendor.amd && !g.isIntegrated) return 2;
    if (!g.isIntegrated) return 1;
    return 0;
  }

  Map<String, dynamic> toJson() => {
    'osName': osName,
    'osVersion': osVersion,
    'cpuArch': cpuArch,
    'cpuCores': cpuCores,
    'totalRamMb': totalRamMb,
    'availableRamMb': availableRamMb,
    'availableDiskBytes': availableDiskBytes,
    'gpus': [for (final g in gpus) g.toJson()],
    'detectedAt': detectedAt.toIso8601String(),
    'notes': notes,
  };

  factory HardwareProfile.fromJson(Map<String, dynamic> j) => HardwareProfile(
    osName: j['osName']?.toString() ?? 'unknown',
    osVersion: j['osVersion']?.toString() ?? '',
    cpuArch: j['cpuArch']?.toString() ?? 'x86_64',
    cpuCores: (j['cpuCores'] as num?)?.toInt() ?? 1,
    totalRamMb: (j['totalRamMb'] as num?)?.toInt() ?? 0,
    availableRamMb: (j['availableRamMb'] as num?)?.toInt() ?? 0,
    availableDiskBytes: (j['availableDiskBytes'] as num?)?.toInt() ?? 0,
    gpus: [
      for (final item in (j['gpus'] as List? ?? const []))
        if (item is Map) GpuDeviceInfo.fromJson(Map<String, dynamic>.from(item)),
    ],
    detectedAt:
        DateTime.tryParse(j['detectedAt']?.toString() ?? '') ?? DateTime.now(),
    notes: [
      for (final n in (j['notes'] as List? ?? const [])) n.toString(),
    ],
  );

  String toJsonString() => jsonEncode(toJson());
}

/// User-configurable hardware scale adjustments for the host machine
/// (e.g. extra swap/pagefile memory, eGPU / multi-GPU VRAM override, or
/// stricter/looser RAM safety headroom).
class HardwareScaleConfig {
  const HardwareScaleConfig({
    this.extraMemoryGb = 0.0,
    this.vramOverrideGb = 0.0,
    this.ramBudgetPercent = 85,
  });

  /// Additional usable memory (e.g. Windows pagefile / swap / upgraded RAM).
  final double extraMemoryGb;

  /// Optional GPU VRAM override in GB (0 = use auto-detected VRAM).
  final double vramOverrideGb;

  /// Percentage of effective RAM allowed before flagging a model as exceeding
  /// hardware (default 85%, range 50–100%).
  final int ramBudgetPercent;

  bool get hasOverrides =>
      extraMemoryGb > 0 || vramOverrideGb > 0 || ramBudgetPercent != 85;

  HardwareScaleConfig copyWith({
    double? extraMemoryGb,
    double? vramOverrideGb,
    int? ramBudgetPercent,
  }) => HardwareScaleConfig(
    extraMemoryGb: extraMemoryGb ?? this.extraMemoryGb,
    vramOverrideGb: vramOverrideGb ?? this.vramOverrideGb,
    ramBudgetPercent:
        (ramBudgetPercent ?? this.ramBudgetPercent).clamp(50, 100),
  );

  Map<String, dynamic> toJson() => {
    'extraMemoryGb': extraMemoryGb,
    'vramOverrideGb': vramOverrideGb,
    'ramBudgetPercent': ramBudgetPercent,
  };

  factory HardwareScaleConfig.fromJson(Map<String, dynamic> j) =>
      HardwareScaleConfig(
        extraMemoryGb: ((j['extraMemoryGb'] ??
                    j['extra_memory_gb'] ??
                    j['maxRamGb'] ??
                    j['max_ram_gb']) as num?)
                ?.toDouble() ??
            0.0,
        vramOverrideGb: ((j['vramOverrideGb'] ??
                    j['vram_override_gb'] ??
                    j['maxVramGb'] ??
                    j['max_vram_gb']) as num?)
                ?.toDouble() ??
            0.0,
        ramBudgetPercent: (((j['ramBudgetPercent'] ??
                        j['ram_budget_percent'] ??
                        j['memoryLimitPercent']) as num?)
                    ?.toInt() ??
                85)
            .clamp(50, 100),
      );

  /// Merges partial JSON overrides onto this config so unspecified sliders
  /// keep their current values instead of resetting to defaults.
  HardwareScaleConfig mergeJson(Map<String, dynamic> j) {
    final extra = j['extraMemoryGb'] ??
        j['extra_memory_gb'] ??
        j['maxRamGb'] ??
        j['max_ram_gb'];
    final vram = j['vramOverrideGb'] ??
        j['vram_override_gb'] ??
        j['maxVramGb'] ??
        j['max_vram_gb'];
    final pct = j['ramBudgetPercent'] ??
        j['ram_budget_percent'] ??
        j['memoryLimitPercent'];
    return copyWith(
      extraMemoryGb: extra is num ? extra.toDouble() : null,
      vramOverrideGb: vram is num ? vram.toDouble() : null,
      ramBudgetPercent: pct is num ? pct.toInt() : null,
    );
  }
}

enum HardwareFitLevel {
  unknown('Unknown'),
  comfortable('Fits Hardware'),
  tight('Tight Fit'),
  exceedsHardware('Exceeds Hardware');

  const HardwareFitLevel(this.label);
  final String label;

  bool get shouldGateDownload => this == HardwareFitLevel.exceedsHardware;
}

/// Result of comparing a model's estimated size against host RAM, VRAM, and disk.
class HardwareMemoryFit {
  const HardwareMemoryFit({
    required this.level,
    required this.modelBytes,
    required this.effectiveRamGb,
    required this.usableRamBudgetGb,
    required this.effectiveVramGb,
    required this.availableDiskGb,
    required this.summary,
    this.warnings = const [],
    this.blockingReasons = const [],
  });

  final HardwareFitLevel level;
  final int modelBytes;
  final double effectiveRamGb;
  final double usableRamBudgetGb;
  final double effectiveVramGb;
  final double availableDiskGb;
  final String summary;
  final List<String> warnings;
  final List<String> blockingReasons;

  double get modelGb => modelBytes / (1024 * 1024 * 1024);
  bool get shouldGateDownload => level.shouldGateDownload;
}

/// Universal pre-download hardware fit evaluator used across all acquisition
/// sources (Hugging Face, Ollama, GitHub, Direct URL).
class HardwareMemoryFitEvaluator {
  const HardwareMemoryFitEvaluator._();

  static HardwareMemoryFit evaluate({
    required int modelBytes,
    required HardwareProfile? hardware,
    HardwareScaleConfig scale = const HardwareScaleConfig(),
    List<String> extraBlockingIssues = const [],
  }) {
    if (hardware == null) {
      return HardwareMemoryFit(
        level: extraBlockingIssues.isNotEmpty
            ? HardwareFitLevel.exceedsHardware
            : HardwareFitLevel.unknown,
        modelBytes: modelBytes,
        effectiveRamGb: 0,
        usableRamBudgetGb: 0,
        effectiveVramGb: 0,
        availableDiskGb: 0,
        summary: extraBlockingIssues.isNotEmpty
            ? extraBlockingIssues.first
            : 'Hardware profile not yet detected.',
        blockingReasons: extraBlockingIssues,
      );
    }

    final detectedRamGb = hardware.totalRamGb;
    final effectiveRamGb = detectedRamGb + scale.extraMemoryGb;
    final usableRamBudgetGb = effectiveRamGb * (scale.ramBudgetPercent / 100.0);
    final detectedVramGb = hardware.primaryGpu?.vramGb ?? 0.0;
    final effectiveVramGb =
        scale.vramOverrideGb > 0 ? scale.vramOverrideGb : detectedVramGb;
    final availableDiskGb = hardware.availableDiskGb;
    final modelGb = modelBytes / (1024 * 1024 * 1024);

    final warnings = <String>[];
    final blocking = <String>[...extraBlockingIssues];

    if (modelBytes > 0) {
      // 1. Disk space check (require at least 1.1× model size for staging).
      if (availableDiskGb > 0 && modelGb * 1.1 > availableDiskGb) {
        blocking.add(
          'Insufficient disk space: model needs ~${modelGb.toStringAsFixed(1)} GB '
          'but only ${availableDiskGb.toStringAsFixed(1)} GB is free.',
        );
      }

      // 2. RAM / VRAM check: weights must fit in either GPU VRAM or usable RAM.
      final fitsInVram = effectiveVramGb > 0 && modelGb <= effectiveVramGb * 0.9;
      if (!fitsInVram && effectiveRamGb > 0) {
        if (modelGb > usableRamBudgetGb) {
          blocking.add(
            'Model size (~${modelGb.toStringAsFixed(1)} GB) exceeds your machine\'s '
            'usable memory budget (${usableRamBudgetGb.toStringAsFixed(1)} GB of '
            '${effectiveRamGb.toStringAsFixed(1)} GB RAM'
            '${effectiveVramGb > 0 ? ", ${effectiveVramGb.toStringAsFixed(1)} GB VRAM" : ""}). '
            'Loading it will likely fail with out-of-memory unless you free RAM or scale hardware.',
          );
        } else if (modelGb > effectiveRamGb * 0.6) {
          warnings.add(
            'Tight memory fit (~${modelGb.toStringAsFixed(1)} GB on '
            '${effectiveRamGb.toStringAsFixed(1)} GB RAM'
            '${effectiveVramGb > 0 ? ", ${effectiveVramGb.toStringAsFixed(1)} GB VRAM" : ""}). '
            'Close other heavy apps before loading.',
          );
        }
      }
    }

    if (blocking.isNotEmpty) {
      return HardwareMemoryFit(
        level: HardwareFitLevel.exceedsHardware,
        modelBytes: modelBytes,
        effectiveRamGb: effectiveRamGb,
        usableRamBudgetGb: usableRamBudgetGb,
        effectiveVramGb: effectiveVramGb,
        availableDiskGb: availableDiskGb,
        summary: blocking.first,
        warnings: warnings,
        blockingReasons: blocking,
      );
    }

    if (warnings.isNotEmpty) {
      return HardwareMemoryFit(
        level: HardwareFitLevel.tight,
        modelBytes: modelBytes,
        effectiveRamGb: effectiveRamGb,
        usableRamBudgetGb: usableRamBudgetGb,
        effectiveVramGb: effectiveVramGb,
        availableDiskGb: availableDiskGb,
        summary: warnings.first,
        warnings: warnings,
      );
    }

    final fitLabel = effectiveVramGb > 0 && modelGb > 0 && modelGb <= effectiveVramGb * 0.9
        ? 'Fits GPU VRAM (${effectiveVramGb.toStringAsFixed(1)} GB)'
        : modelGb > 0
            ? 'Fits host memory (${effectiveRamGb.toStringAsFixed(1)} GB RAM'
                '${effectiveVramGb > 0 ? " · ${effectiveVramGb.toStringAsFixed(1)} GB VRAM" : ""})'
            : 'Compatible with host hardware';

    return HardwareMemoryFit(
      level: HardwareFitLevel.comfortable,
      modelBytes: modelBytes,
      effectiveRamGb: effectiveRamGb,
      usableRamBudgetGb: usableRamBudgetGb,
      effectiveVramGb: effectiveVramGb,
      availableDiskGb: availableDiskGb,
      summary: fitLabel,
    );
  }
}

/// User-configurable runtime package version preferences.
///
/// `'latest'` (default) always installs/upgrades to the newest compatible release
/// from PyPI / PyTorch wheel index. Setting a concrete version string (e.g.
/// `'0.43.0'`) pins that package to the user-selected version.
class RuntimeVersionPreferences {
  const RuntimeVersionPreferences({
    this.autoUpdate = true,
    this.diffusersVersion = 'latest',
    this.transformersVersion = 'latest',
    this.torchVersion = 'latest',
  });

  final bool autoUpdate;
  final String diffusersVersion;
  final String transformersVersion;
  final String torchVersion;

  static bool isLatest(String v) =>
      v.trim().isEmpty || v.trim().toLowerCase() == 'latest';

  RuntimeVersionPreferences copyWith({
    bool? autoUpdate,
    String? diffusersVersion,
    String? transformersVersion,
    String? torchVersion,
  }) => RuntimeVersionPreferences(
    autoUpdate: autoUpdate ?? this.autoUpdate,
    diffusersVersion: diffusersVersion ?? this.diffusersVersion,
    transformersVersion: transformersVersion ?? this.transformersVersion,
    torchVersion: torchVersion ?? this.torchVersion,
  );

  Map<String, dynamic> toJson() => {
    'autoUpdate': autoUpdate,
    'diffusersVersion': diffusersVersion,
    'transformersVersion': transformersVersion,
    'torchVersion': torchVersion,
  };

  factory RuntimeVersionPreferences.fromJson(Map<String, dynamic> j) =>
      RuntimeVersionPreferences(
        autoUpdate: (j['autoUpdate'] ?? j['auto_update']) != false,
        diffusersVersion:
            (j['diffusersVersion'] ?? j['diffusers_version'])?.toString() ??
            'latest',
        transformersVersion:
            (j['transformersVersion'] ?? j['transformers_version'])
                ?.toString() ??
            'latest',
        torchVersion:
            (j['torchVersion'] ?? j['torch_version'])?.toString() ?? 'latest',
      );

  /// Merges partial JSON overrides onto this preferences object so toggling
  /// one flag (e.g. `autoUpdate`) never wipes pinned package versions.
  RuntimeVersionPreferences mergeJson(Map<String, dynamic> j) {
    final auto = j['autoUpdate'] ?? j['auto_update'];
    final diff = j['diffusersVersion'] ?? j['diffusers_version'];
    final trans = j['transformersVersion'] ?? j['transformers_version'];
    final torch = j['torchVersion'] ?? j['torch_version'];
    return copyWith(
      autoUpdate: auto is bool ? auto : null,
      diffusersVersion: diff?.toString().trim(),
      transformersVersion: trans?.toString().trim(),
      torchVersion: torch?.toString().trim(),
    );
  }
}

/// Dependency package plan selected for a specific hardware target.
class RuntimeDependencyPlan {
  const RuntimeDependencyPlan({
    required this.backend,
    required this.pytorchIndexUrl,
    this.torchVersion = 'latest',
    this.diffusersVersion = 'latest',
    this.transformersVersion = 'latest',
    this.accelerateVersion = 'latest',
    this.safetensorsVersion = 'latest',
    required this.estimatedDownloadBytes,
    required this.estimatedDiskBytes,
    this.extraPackages = const [],
  });

  final ExecutionBackendKind backend;
  final String pytorchIndexUrl;
  final String torchVersion;
  final String diffusersVersion;
  final String transformersVersion;
  final String accelerateVersion;
  final String safetensorsVersion;
  final int estimatedDownloadBytes;
  final int estimatedDiskBytes;
  final List<String> extraPackages;

  static String _spec(String pkg, String ver) =>
      RuntimeVersionPreferences.isLatest(ver) ? pkg : '$pkg==${ver.trim()}';

  /// Builds pip requirement specs honoring [prefs]. Defaults to latest
  /// compatible releases from PyPI / the hardware-matched PyTorch wheel index
  /// so new model architectures work out of the box without code changes.
  List<String> requirementsFor([
    RuntimeVersionPreferences prefs = const RuntimeVersionPreferences(),
  ]) {
    final torchSpec = !RuntimeVersionPreferences.isLatest(prefs.torchVersion)
        ? 'torch==${prefs.torchVersion.trim()}'
        : _spec('torch', torchVersion);
    final diffSpec = !RuntimeVersionPreferences.isLatest(prefs.diffusersVersion)
        ? 'diffusers==${prefs.diffusersVersion.trim()}'
        : _spec('diffusers', diffusersVersion);
    final transSpec =
        !RuntimeVersionPreferences.isLatest(prefs.transformersVersion)
            ? 'transformers==${prefs.transformersVersion.trim()}'
            : _spec('transformers', transformersVersion);
    return [
      torchSpec,
      diffSpec,
      transSpec,
      _spec('accelerate', accelerateVersion),
      _spec('safetensors', safetensorsVersion),
      'pillow',
      'imageio',
      'imageio-ffmpeg',
      'sentencepiece',
      'protobuf',
      if (backend.isCuda) 'bitsandbytes',
      if (backend.isCuda) 'triton-windows; platform_system == "Windows"',
      ...extraPackages,
    ];
  }

  List<String> get pinnedRequirements => requirementsFor();
}

/// Verified hardware compatibility assessment for ANTIC's managed local
/// PyTorch/Diffusers runtime. Never blindly installs CUDA just because an
/// NVIDIA GPU is present — verifies driver & CUDA version compatibility first.
class HardwareCompatibilityAssessment {
  const HardwareCompatibilityAssessment({
    required this.profile,
    required this.selectedBackend,
    required this.canRunImageGeneration,
    required this.canRunGpuAccelerated,
    required this.summary,
    required this.reason,
    required this.dependencyPlan,
    this.warnings = const [],
    this.blockingIssues = const [],
  });

  final HardwareProfile profile;
  final ExecutionBackendKind selectedBackend;
  final bool canRunImageGeneration;
  final bool canRunGpuAccelerated;
  final String summary;
  final String reason;
  final RuntimeDependencyPlan? dependencyPlan;
  final List<String> warnings;
  final List<String> blockingIssues;
}

class HardwareCompatibilityAnalyzer {
  const HardwareCompatibilityAnalyzer._();

  static const int _minDiskBytesForCudaRuntime = 8 * 1024 * 1024 * 1024; // 8 GB
  static const int _minDiskBytesForCpuRuntime = 3 * 1024 * 1024 * 1024; // 3 GB
  static const int _minRamMbForCpuFallback = 12 * 1024; // 12 GB

  static double? _parseVersionNumber(String raw) {
    final m = RegExp(r'(\d+\.\d+)').firstMatch(raw.trim());
    if (m == null) return null;
    return double.tryParse(m.group(1)!);
  }

  /// Evaluates a [HardwareProfile] and selects the highest verified compatible
  /// PyTorch/Diffusers execution backend.
  static HardwareCompatibilityAssessment assess(HardwareProfile profile) {
    final warnings = <String>[];
    final blocking = <String>[];
    final gpu = profile.primaryGpu;

    // 1. NVIDIA GPU path — verify driver + CUDA compatibility strictly!
    if (gpu != null && gpu.vendor == GpuVendor.nvidia) {
      final cudaVer = _parseVersionNumber(gpu.maxCudaVersion);
      final driverVer = _parseVersionNumber(gpu.driverVersion);

      if (cudaVer == null && driverVer == null) {
        // NVIDIA GPU detected (e.g., via WMI), but nvidia-smi / driver version
        // could not be verified. Never blindly install CUDA!
        warnings.add(
          'NVIDIA GPU "${gpu.name}" detected, but driver CUDA compatibility '
          'could not be verified via nvidia-smi. Install or update NVIDIA Game '
          'Ready / Studio drivers to enable CUDA acceleration.',
        );
      } else if (cudaVer != null && cudaVer >= 12.4) {
        if (gpu.vramMb < 4096) {
          warnings.add(
            'GPU has ${gpu.vramGb.toStringAsFixed(1)} GB VRAM. Most modern '
            'diffusion models require at least 6–8 GB VRAM; CPU offload will be enabled.',
          );
        }
        return _buildCudaAssessment(
          profile: profile,
          gpu: gpu,
          backend: ExecutionBackendKind.cuda124,
          torchVersion: 'latest',
          indexUrl: 'https://download.pytorch.org/whl/cu124',
          warnings: warnings,
          blocking: blocking,
        );
      } else if (cudaVer != null && cudaVer >= 12.1) {
        return _buildCudaAssessment(
          profile: profile,
          gpu: gpu,
          backend: ExecutionBackendKind.cuda121,
          torchVersion: 'latest',
          indexUrl: 'https://download.pytorch.org/whl/cu121',
          warnings: warnings,
          blocking: blocking,
        );
      } else if (cudaVer != null && cudaVer >= 11.8) {
        warnings.add(
          'NVIDIA driver supports up to CUDA ${gpu.maxCudaVersion}. Selecting '
          'PyTorch cu118 build. Updating drivers enables faster CUDA 12.4 kernels.',
        );
        return _buildCudaAssessment(
          profile: profile,
          gpu: gpu,
          backend: ExecutionBackendKind.cuda118,
          torchVersion: 'latest',
          indexUrl: 'https://download.pytorch.org/whl/cu118',
          warnings: warnings,
          blocking: blocking,
        );
      } else {
        // Outdated NVIDIA driver (< CUDA 11.8) — explicitly explain limitation.
        final msg =
            'NVIDIA GPU "${gpu.name}" has driver ${gpu.driverVersion} '
            '(max CUDA ${gpu.maxCudaVersion.isEmpty ? "unknown" : gpu.maxCudaVersion}), '
            'which is below the minimum CUDA 11.8 required by PyTorch 2.5. '
            'Update your NVIDIA driver for GPU acceleration.';
        warnings.add(msg);
        return _buildCpuOrUnsupportedFallback(
          profile: profile,
          reason: msg,
          warnings: warnings,
          blocking: blocking,
        );
      }
    }

    // 2. Apple Silicon (macOS MPS)
    if (profile.osName == 'macos' &&
        (profile.cpuArch == 'arm64' || gpu?.vendor == GpuVendor.apple)) {
      final plan = const RuntimeDependencyPlan(
        backend: ExecutionBackendKind.mps,
        pytorchIndexUrl: 'https://pypi.org/simple',
        estimatedDownloadBytes: 650 * 1024 * 1024,
        estimatedDiskBytes: 2200 * 1024 * 1024,
      );
      if (profile.availableDiskBytes > 0 &&
          profile.availableDiskBytes < _minDiskBytesForCpuRuntime) {
        blocking.add(
          'Insufficient disk space (${profile.availableDiskGb.toStringAsFixed(1)} GB free; '
          'at least 3.0 GB required for the managed runtime).',
        );
      }
      return HardwareCompatibilityAssessment(
        profile: profile,
        selectedBackend: ExecutionBackendKind.mps,
        canRunImageGeneration: blocking.isEmpty,
        canRunGpuAccelerated: true,
        summary: 'Apple Silicon Metal (MPS) Ready',
        reason:
            'Apple Silicon detected. PyTorch MPS acceleration is natively supported.',
        dependencyPlan: plan,
        warnings: warnings,
        blockingIssues: blocking,
      );
    }

    // 3. AMD GPU on Windows — honest assessment, never over-promising unsupported ROCm
    if (gpu != null && gpu.vendor == GpuVendor.amd) {
      if (profile.osName == 'windows') {
        warnings.add(
          'AMD GPU "${gpu.name}" detected on Windows. Native PyTorch CUDA is '
          'not available for AMD GPUs, and PyTorch ROCm on Windows has limited '
          'Diffusers coverage. ANTIC will not attempt an incompatible CUDA '
          'install; CPU fallback is available if system RAM is sufficient.',
        );
      } else {
        warnings.add(
          'AMD GPU "${gpu.name}" detected on ${profile.osName}. Falling back to '
          'CPU unless a verified ROCm build is explicitly configured.',
        );
      }
      return _buildCpuOrUnsupportedFallback(
        profile: profile,
        reason:
            'AMD GPU "${gpu.name}" is not supported by ANTIC\'s CUDA backend on '
            '${profile.osName}.',
        warnings: warnings,
        blocking: blocking,
      );
    }

    // 4. Intel or Integrated GPU / No discrete GPU — CPU fallback check
    final reason = gpu != null
        ? '${gpu.vendor.label} GPU "${gpu.name}" does not support PyTorch CUDA '
            'acceleration.'
        : 'No discrete GPU detected on this machine.';
    return _buildCpuOrUnsupportedFallback(
      profile: profile,
      reason: reason,
      warnings: warnings,
      blocking: blocking,
    );
  }

  static HardwareCompatibilityAssessment _buildCudaAssessment({
    required HardwareProfile profile,
    required GpuDeviceInfo gpu,
    required ExecutionBackendKind backend,
    required String torchVersion,
    required String indexUrl,
    required List<String> warnings,
    required List<String> blocking,
  }) {
    if (profile.availableDiskBytes > 0 &&
        profile.availableDiskBytes < _minDiskBytesForCudaRuntime) {
      blocking.add(
        'Insufficient disk space for CUDA runtime '
        '(${profile.availableDiskGb.toStringAsFixed(1)} GB free; at least 8.0 GB required).',
      );
    }
    final plan = RuntimeDependencyPlan(
      backend: backend,
      pytorchIndexUrl: indexUrl,
      torchVersion: torchVersion,
      estimatedDownloadBytes: 2650 * 1024 * 1024, // ~2.65 GB wheels + python
      estimatedDiskBytes: 6200 * 1024 * 1024, // ~6.2 GB unpacked
    );
    return HardwareCompatibilityAssessment(
      profile: profile,
      selectedBackend: backend,
      canRunImageGeneration: blocking.isEmpty,
      canRunGpuAccelerated: true,
      summary:
          '${gpu.name} (${gpu.vramGb.toStringAsFixed(1)} GB VRAM) · ${backend.label}',
      reason:
          'Verified NVIDIA driver ${gpu.driverVersion} (CUDA ${gpu.maxCudaVersion}) '
          'compatible with PyTorch $torchVersion.',
      dependencyPlan: plan,
      warnings: warnings,
      blockingIssues: blocking,
    );
  }

  static HardwareCompatibilityAssessment _buildCpuOrUnsupportedFallback({
    required HardwareProfile profile,
    required String reason,
    required List<String> warnings,
    required List<String> blocking,
  }) {
    if (profile.totalRamMb > 0 && profile.totalRamMb < _minRamMbForCpuFallback) {
      blocking.add(
        'System RAM (${profile.totalRamGb.toStringAsFixed(1)} GB) is below the '
        '12 GB minimum required for practical CPU diffusion fallback.',
      );
      return HardwareCompatibilityAssessment(
        profile: profile,
        selectedBackend: ExecutionBackendKind.unsupported,
        canRunImageGeneration: false,
        canRunGpuAccelerated: false,
        summary: 'Unsupported Hardware for Local Image Generation',
        reason: '$reason Insufficient system RAM for CPU fallback.',
        dependencyPlan: null,
        warnings: warnings,
        blockingIssues: blocking,
      );
    }

    if (profile.availableDiskBytes > 0 &&
        profile.availableDiskBytes < _minDiskBytesForCpuRuntime) {
      blocking.add(
        'Insufficient disk space (${profile.availableDiskGb.toStringAsFixed(1)} GB free; '
        'at least 3.0 GB required for CPU runtime).',
      );
    }

    warnings.add(
      'CPU-only inference is significantly slower than GPU inference (often '
      'minutes per image). Recommended only for lightweight/distilled models.',
    );

    final plan = const RuntimeDependencyPlan(
      backend: ExecutionBackendKind.cpu,
      pytorchIndexUrl: 'https://download.pytorch.org/whl/cpu',
      estimatedDownloadBytes: 420 * 1024 * 1024, // ~420 MB
      estimatedDiskBytes: 1500 * 1024 * 1024, // ~1.5 GB
    );

    return HardwareCompatibilityAssessment(
      profile: profile,
      selectedBackend: ExecutionBackendKind.cpu,
      canRunImageGeneration: blocking.isEmpty,
      canRunGpuAccelerated: false,
      summary:
          'CPU Fallback (${profile.cpuCores} cores, ${profile.totalRamGb.toStringAsFixed(0)} GB RAM)',
      reason: '$reason CPU inference is available as a slower fallback.',
      dependencyPlan: plan,
      warnings: warnings,
      blockingIssues: blocking,
    );
  }
}
