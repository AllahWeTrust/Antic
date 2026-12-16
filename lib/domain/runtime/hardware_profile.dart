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
        if (item is Map<String, dynamic>) GpuDeviceInfo.fromJson(item),
    ],
    detectedAt:
        DateTime.tryParse(j['detectedAt']?.toString() ?? '') ?? DateTime.now(),
    notes: [
      for (final n in (j['notes'] as List? ?? const [])) n.toString(),
    ],
  );

  String toJsonString() => jsonEncode(toJson());
}

/// Pinned dependency package plan selected for a specific hardware target.
class RuntimeDependencyPlan {
  const RuntimeDependencyPlan({
    required this.backend,
    required this.pytorchIndexUrl,
    required this.torchVersion,
    required this.diffusersVersion,
    required this.transformersVersion,
    required this.accelerateVersion,
    required this.safetensorsVersion,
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

  List<String> get pinnedRequirements => [
    'torch==$torchVersion',
    'diffusers==$diffusersVersion',
    'transformers==$transformersVersion',
    'accelerate==$accelerateVersion',
    'safetensors==$safetensorsVersion',
    'pillow==11.1.0',
    'sentencepiece==0.2.0',
    'protobuf==5.29.3',
    ...extraPackages,
  ];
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
          torchVersion: '2.5.1+cu124',
          indexUrl: 'https://download.pytorch.org/whl/cu124',
          warnings: warnings,
          blocking: blocking,
        );
      } else if (cudaVer != null && cudaVer >= 12.1) {
        return _buildCudaAssessment(
          profile: profile,
          gpu: gpu,
          backend: ExecutionBackendKind.cuda121,
          torchVersion: '2.5.1+cu121',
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
          torchVersion: '2.5.1+cu118',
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
        torchVersion: '2.5.1',
        diffusersVersion: '0.32.2',
        transformersVersion: '4.48.3',
        accelerateVersion: '1.3.0',
        safetensorsVersion: '0.5.2',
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
      diffusersVersion: '0.32.2',
      transformersVersion: '4.48.3',
      accelerateVersion: '1.3.0',
      safetensorsVersion: '0.5.2',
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
      torchVersion: '2.5.1+cpu',
      diffusersVersion: '0.32.2',
      transformersVersion: '4.48.3',
      accelerateVersion: '1.3.0',
      safetensorsVersion: '0.5.2',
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
