import '../model/canonical_model.dart';

/// Role of an individual file inside a multi-component model repository.
enum WorkflowDependencyRole {
  mandatoryModel('mandatory_model', 'Mandatory Model', true),
  mandatoryTextEncoder('mandatory_text_encoder', 'Mandatory Text Encoder', true),
  mandatoryVae('mandatory_vae', 'Mandatory VAE', true),
  mandatoryAudioComponent('mandatory_audio', 'Mandatory Audio Component', true),
  optionalComponent('optional_component', 'Optional Variant / Component', false),
  loraAdapter('lora_adapter', 'Optional LoRA / Adapter', false),
  auxiliaryUpscaler('auxiliary_upscaler', 'Auxiliary Upscaler / Module', false);

  const WorkflowDependencyRole(this.wireName, this.label, this.isMandatory);

  final String wireName;
  final String label;
  final bool isMandatory;
}

class WorkflowFileEntry {
  const WorkflowFileEntry({
    required this.path,
    this.sizeBytes = 0,
    this.quantization = '',
  });

  final String path;
  final int sizeBytes;
  final String quantization;
}

class ResolvedWorkflowDependency {
  const ResolvedWorkflowDependency({
    required this.path,
    required this.role,
    required this.sizeBytes,
    this.quantization = '',
    this.reason = '',
  });

  final String path;
  final WorkflowDependencyRole role;
  final int sizeBytes;
  final String quantization;
  final String reason;

  bool get isMandatory => role.isMandatory;
}

class DiskSpaceCheckResult {
  const DiskSpaceCheckResult({
    required this.sufficient,
    required this.requiredBytes,
    required this.availableBytes,
    required this.message,
  });

  final bool sufficient;
  final int requiredBytes;
  final int availableBytes;
  final String message;
}

/// Complete, workflow-aware acquisition & runtime-readiness plan for a model
/// repository. Explicitly separates **model recognition** from **runtime
/// execution availability** and distinguishes mandatory components from
/// optional variants, LoRAs, and auxiliary modules.
class ModelWorkflowPlan {
  const ModelWorkflowPlan({
    required this.canonicalModelName,
    required this.canonicalId,
    required this.capabilityProfile,
    required this.recommendedFramework,
    required this.standalone,
    required this.requiresAuthentication,
    required this.runtimeExecutableNow,
    required this.runtimeCompatibilityReason,
    this.authenticationReason = '',
    this.requiredComfyUiNodes = const [],
    this.dependencies = const [],
    this.selectedPrecision = '',
    this.availableVariants = const [],
  });

  final String canonicalModelName;
  final String canonicalId;
  final ModelCapabilityProfile capabilityProfile;
  final String recommendedFramework;
  final bool standalone;
  final bool requiresAuthentication;
  final String authenticationReason;
  final bool runtimeExecutableNow;
  final String runtimeCompatibilityReason;
  final List<String> requiredComfyUiNodes;
  final List<ResolvedWorkflowDependency> dependencies;
  final String selectedPrecision;
  final List<String> availableVariants;

  List<ResolvedWorkflowDependency> get mandatoryDependencies =>
      dependencies.where((d) => d.isMandatory).toList(growable: false);

  List<ResolvedWorkflowDependency> get optionalDependencies => dependencies
      .where((d) => d.role == WorkflowDependencyRole.optionalComponent)
      .toList(growable: false);

  List<ResolvedWorkflowDependency> get loraDependencies => dependencies
      .where((d) => d.role == WorkflowDependencyRole.loraAdapter)
      .toList(growable: false);

  List<ResolvedWorkflowDependency> get auxiliaryDependencies => dependencies
      .where((d) => d.role == WorkflowDependencyRole.auxiliaryUpscaler)
      .toList(growable: false);

  /// Complete installation size (bytes) of all mandatory workflow components.
  int get mandatoryInstallBytes =>
      mandatoryDependencies.fold<int>(0, (sum, d) => sum + d.sizeBytes);

  /// Validates available disk space against [mandatoryInstallBytes] plus a
  /// safety margin (default 10%, minimum 512 MB) before allowing downloads.
  DiskSpaceCheckResult checkDiskSpace(
    int availableDiskBytes, {
    int minMarginBytes = 512 * 1024 * 1024,
  }) {
    final margin = (mandatoryInstallBytes * 0.10).round();
    final needed =
        mandatoryInstallBytes + (margin > minMarginBytes ? margin : minMarginBytes);
    final ok = availableDiskBytes >= needed;
    final reqGb = (mandatoryInstallBytes / (1024 * 1024 * 1024)).toStringAsFixed(2);
    final availGb = (availableDiskBytes / (1024 * 1024 * 1024)).toStringAsFixed(2);
    return DiskSpaceCheckResult(
      sufficient: ok,
      requiredBytes: needed,
      availableBytes: availableDiskBytes,
      message: ok
          ? 'Disk space OK ($availGb GB free for $reqGb GB mandatory installation).'
          : 'Insufficient disk space: $reqGb GB required (+ safety margin), only $availGb GB available.',
    );
  }

  /// Never marks a model Ready until EVERY mandatory dependency is installed
  /// and verified on disk.
  bool areAllMandatoryInstalled(Set<String> installedPaths) {
    if (mandatoryDependencies.isEmpty) return false;
    final normalizedInstalled = installedPaths
        .map((p) => p.replaceAll('\\', '/').toLowerCase())
        .toSet();
    for (final dep in mandatoryDependencies) {
      final norm = dep.path.replaceAll('\\', '/').toLowerCase();
      final base = norm.contains('/') ? norm.split('/').last : norm;
      if (!normalizedInstalled.contains(norm) &&
          !normalizedInstalled.any((p) => p.endsWith('/$base') || p == base)) {
        return false;
      }
    }
    return true;
  }
}

/// Resolves canonical model identity, workflow dependencies (mandatory vs
/// optional vs LoRA vs auxiliary), precision priority (FP8 over BF16 when
/// available), and runtime compatibility for multimodal HF repositories.
class ModelWorkflowResolver {
  const ModelWorkflowResolver._();

  static ModelWorkflowPlan resolve({
    required String repoId,
    required List<WorkflowFileEntry> files,
    String pipelineTag = '',
    String pipelineClassName = '',
    String architecture = '',
    List<String> tags = const [],
    String modelCardExcerpt = '',
    bool isGated = false,
    bool hasAuthToken = false,
    bool hasComfyUiConnected = false,
    Set<String> installedComfyUiNodes = const {},
  }) {
    final filePaths = files.map((f) => f.path).toList(growable: false);
    final profile = ModelCapabilityClassifier.classify(
      repoOrIdentifier: repoId,
      pipelineTag: pipelineTag,
      pipelineClassName: pipelineClassName,
      architecture: architecture,
      tags: tags,
      filePaths: filePaths,
      modelCardExcerpt: modelCardExcerpt,
    );
    final lowerRepo = repoId.toLowerCase();
    final lowerPaths = filePaths
        .map((p) => p.replaceAll('\\', '/').toLowerCase())
        .toList();

    // ── Case 1: Qwen-Image-2512 (Comfy-Org/Qwen-Image_ComfyUI) ──────────────
    final isQwenImage =
        lowerRepo.contains('qwen-image') ||
        lowerRepo.contains('qwen_image') ||
        lowerPaths.any((p) => p.contains('qwen_image_2512'));
    if (isQwenImage) {
      return _resolveQwenImage2512(
        repoId: repoId,
        files: files,
        profile: profile,
        isGated: isGated,
        hasAuthToken: hasAuthToken,
        hasComfyUiConnected: hasComfyUiConnected,
      );
    }

    // ── Case 2: LTX-2.5 (Lightricks/LTX-2.5) ────────────────────────────────
    final isLtx25 =
        lowerRepo.contains('ltx-2.5') ||
        lowerRepo.contains('ltx2.5') ||
        lowerPaths.any((p) => p.contains('ltx-2.5') || p.contains('ltx2.5'));
    if (isLtx25) {
      return _resolveLtx25(
        repoId: repoId,
        files: files,
        profile: profile,
        isGated: true, // LTX-2.5 is a gated Hugging Face repository
        hasAuthToken: hasAuthToken,
        hasComfyUiConnected: hasComfyUiConnected,
        installedComfyUiNodes: installedComfyUiNodes,
      );
    }

    // ── Case 3: General ComfyUI / multi-file repository ─────────────────────
    return _resolveGeneral(
      repoId: repoId,
      files: files,
      profile: profile,
      pipelineClassName: pipelineClassName,
      isGated: isGated,
      hasAuthToken: hasAuthToken,
      hasComfyUiConnected: hasComfyUiConnected,
    );
  }

  static ModelWorkflowPlan _resolveQwenImage2512({
    required String repoId,
    required List<WorkflowFileEntry> files,
    required ModelCapabilityProfile profile,
    required bool isGated,
    required bool hasAuthToken,
    required bool hasComfyUiConnected,
  }) {
    final weightFiles = files
        .where((f) => _isWeight(f.path.toLowerCase()))
        .toList(growable: false);
    final hasFp8Model = weightFiles.any(
      (f) => _isQwen2512Model(f.path.toLowerCase()) && _isFp8(f.path),
    );
    final hasFp8Encoder = weightFiles.any(
      (f) => _isTextEncoder(f.path.toLowerCase()) && _isFp8(f.path),
    );

    final deps = <ResolvedWorkflowDependency>[];
    final variants = <String>{};
    var pickedModel = false;
    var pickedEncoder = false;
    var pickedVae = false;

    // Sort so FP8 files come before BF16/FP32 and 2512 comes before older builds.
    final sorted = [...weightFiles]..sort((a, b) {
      final a2512 = a.path.toLowerCase().contains('2512') ? 0 : 1;
      final b2512 = b.path.toLowerCase().contains('2512') ? 0 : 1;
      if (a2512 != b2512) return a2512.compareTo(b2512);
      final aP = _precisionRank(a.path);
      final bP = _precisionRank(b.path);
      if (aP != bP) return aP.compareTo(bP);
      return a.sizeBytes.compareTo(b.sizeBytes);
    });

    for (final f in sorted) {
      final lp = f.path.replaceAll('\\', '/').toLowerCase();
      final q = _detectQuant(f.path);
      if (q.isNotEmpty) variants.add(q);

      if (_isLora(lp)) {
        deps.add(
          ResolvedWorkflowDependency(
            path: f.path,
            role: WorkflowDependencyRole.loraAdapter,
            sizeBytes: f.sizeBytes,
            quantization: q,
            reason: 'Optional LoRA adapter.',
          ),
        );
      } else if (_isVae(lp)) {
        final isPrimaryVae = !pickedVae && lp.contains('qwen_image_vae');
        if (isPrimaryVae || (!pickedVae && _isVae(lp))) {
          pickedVae = true;
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.mandatoryVae,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Mandatory Qwen-Image VAE decoder.',
            ),
          );
        } else {
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.optionalComponent,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Alternative VAE file.',
            ),
          );
        }
      } else if (_isTextEncoder(lp)) {
        final preferThis = !pickedEncoder && (!hasFp8Encoder || _isFp8(lp));
        if (preferThis) {
          pickedEncoder = true;
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.mandatoryTextEncoder,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Mandatory Qwen 2.5 VL 7B text encoder (FP8 preferred).',
            ),
          );
        } else {
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.optionalComponent,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Optional BF16/alternative text encoder variant.',
            ),
          );
        }
      } else if (_isQwen2512Model(lp) || lp.contains('diffusion_models/')) {
        final preferThis = !pickedModel && (!hasFp8Model || _isFp8(lp));
        if (preferThis) {
          pickedModel = true;
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.mandatoryModel,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Mandatory Qwen-Image-2512 diffusion model (FP8 preferred over BF16).',
            ),
          );
        } else {
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.optionalComponent,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Optional precision/model variant (skipped in favor of FP8).',
            ),
          );
        }
      } else {
        deps.add(
          ResolvedWorkflowDependency(
            path: f.path,
            role: WorkflowDependencyRole.optionalComponent,
            sizeBytes: f.sizeBytes,
            quantization: q,
            reason: 'Auxiliary repository file.',
          ),
        );
      }
    }

    const requiredNodes = ['UNETLoader', 'CLIPLoader', 'VAELoader'];
    return ModelWorkflowPlan(
      canonicalModelName: 'Qwen-Image-2512',
      canonicalId: 'qwen-image-2512',
      capabilityProfile: profile,
      recommendedFramework: 'ComfyUI',
      standalone: true,
      requiresAuthentication: isGated,
      authenticationReason: isGated && !hasAuthToken
          ? 'Gated Hugging Face repository; add a valid HF token.'
          : '',
      runtimeExecutableNow: hasComfyUiConnected,
      runtimeCompatibilityReason: hasComfyUiConnected
          ? 'ComfyUI connected and compatible with Qwen-Image-2512 workflow.'
          : 'Model recognized (Qwen-Image-2512), but ComfyUI runtime is not connected. Connect ComfyUI to execute this workflow.',
      requiredComfyUiNodes: requiredNodes,
      dependencies: deps,
      selectedPrecision: hasFp8Model ? 'FP8' : 'BF16',
      availableVariants: variants.toList()..sort(),
    );
  }

  static ModelWorkflowPlan _resolveLtx25({
    required String repoId,
    required List<WorkflowFileEntry> files,
    required ModelCapabilityProfile profile,
    required bool isGated,
    required bool hasAuthToken,
    required bool hasComfyUiConnected,
    required Set<String> installedComfyUiNodes,
  }) {
    final weightFiles = files
        .where((f) => _isWeight(f.path.toLowerCase()))
        .toList(growable: false);
    final hasDistilledBase = weightFiles.any(
      (f) =>
          !_isLora(f.path.toLowerCase()) &&
          !_isUpscaler(f.path.toLowerCase()) &&
          f.path.toLowerCase().contains('distilled'),
    );
    final hasFp8Distilled = weightFiles.any(
      (f) =>
          !_isLora(f.path.toLowerCase()) &&
          !_isUpscaler(f.path.toLowerCase()) &&
          f.path.toLowerCase().contains('distilled') &&
          _isFp8(f.path),
    );

    final sorted = [...weightFiles]..sort((a, b) {
      final aDist = a.path.toLowerCase().contains('distilled') ? 0 : 1;
      final bDist = b.path.toLowerCase().contains('distilled') ? 0 : 1;
      if (aDist != bDist) return aDist.compareTo(bDist);
      return _precisionRank(a.path).compareTo(_precisionRank(b.path));
    });

    final deps = <ResolvedWorkflowDependency>[];
    final variants = <String>{};
    var pickedBase = false;
    var pickedEncoder = false;
    var pickedVae = false;
    var pickedAudio = false;

    for (final f in sorted) {
      final lp = f.path.replaceAll('\\', '/').toLowerCase();
      final q = _detectQuant(f.path);
      if (q.isNotEmpty) variants.add(q);

      if (_isLora(lp)) {
        deps.add(
          ResolvedWorkflowDependency(
            path: f.path,
            role: WorkflowDependencyRole.loraAdapter,
            sizeBytes: f.sizeBytes,
            quantization: q,
            reason: 'Optional LTX-2.5 LoRA adapter (not required for base inference).',
          ),
        );
      } else if (_isUpscaler(lp)) {
        deps.add(
          ResolvedWorkflowDependency(
            path: f.path,
            role: WorkflowDependencyRole.auxiliaryUpscaler,
            sizeBytes: f.sizeBytes,
            quantization: q,
            reason: 'Auxiliary spatial/temporal upscaler module.',
          ),
        );
      } else if (lp.contains('audio') || lp.contains('vocoder')) {
        if (!pickedAudio) {
          pickedAudio = true;
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.mandatoryAudioComponent,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Mandatory LTX-2.5 audio synthesis / vocoder component.',
            ),
          );
        } else {
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.optionalComponent,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Alternative audio component.',
            ),
          );
        }
      } else if (_isTextEncoder(lp) || lp.contains('gemma')) {
        if (!pickedEncoder) {
          pickedEncoder = true;
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.mandatoryTextEncoder,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Mandatory text encoder for LTX-2.5 workflow.',
            ),
          );
        } else {
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.optionalComponent,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Alternative text encoder variant.',
            ),
          );
        }
      } else if (_isVae(lp)) {
        if (!pickedVae) {
          pickedVae = true;
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.mandatoryVae,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Mandatory LTX-2.5 video VAE.',
            ),
          );
        } else {
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.optionalComponent,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Alternative VAE.',
            ),
          );
        }
      } else {
        final matchesPreferred =
            (!hasDistilledBase || lp.contains('distilled')) &&
            (!hasFp8Distilled || _isFp8(lp));
        if (!pickedBase && matchesPreferred) {
          pickedBase = true;
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.mandatoryModel,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Mandatory standalone LTX-2.5 distilled video+audio checkpoint.',
            ),
          );
        } else {
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: WorkflowDependencyRole.optionalComponent,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: 'Optional LTX-2.5 checkpoint variant (dev/BF16).',
            ),
          );
        }
      }
    }

    const requiredNodes = [
      'ComfyUI-LTXVideo',
      'LTXVBaseSampler',
      'LTXVAudioVAEDecode',
    ];
    final lowerInstalled = installedComfyUiNodes
        .map((n) => n.toLowerCase())
        .toSet();
    final missingNodes = requiredNodes
        .where((n) => !lowerInstalled.contains(n.toLowerCase()))
        .toList(growable: false);
    final runtimeReady = hasComfyUiConnected && missingNodes.isEmpty;
    final runtimeReason = !hasComfyUiConnected
        ? 'Model recognized (LTX-2.5 Video + Audio), but ComfyUI is not connected. Connect ComfyUI with ${requiredNodes.join(", ")} to execute.'
        : missingNodes.isNotEmpty
            ? 'ComfyUI is connected, but required LTX-2.5 custom nodes are missing: ${missingNodes.join(", ")}.'
            : 'ComfyUI connected with required LTX-2.5 video + audio workflow nodes.';

    return ModelWorkflowPlan(
      canonicalModelName: 'LTX-2.5',
      canonicalId: 'ltx-2.5',
      capabilityProfile: profile,
      recommendedFramework: 'ComfyUI',
      standalone: true,
      requiresAuthentication: isGated,
      authenticationReason: !hasAuthToken
          ? 'Lightricks/LTX-2.5 is a gated Hugging Face repository. Accept the license on Hugging Face and provide a valid HF access token.'
          : 'Gated repository authorized with Hugging Face token.',
      runtimeExecutableNow: runtimeReady,
      runtimeCompatibilityReason: runtimeReason,
      requiredComfyUiNodes: requiredNodes,
      dependencies: deps,
      selectedPrecision: hasFp8Distilled ? 'FP8' : 'BF16',
      availableVariants: variants.toList()..sort(),
    );
  }

  static ModelWorkflowPlan _resolveGeneral({
    required String repoId,
    required List<WorkflowFileEntry> files,
    required ModelCapabilityProfile profile,
    required String pipelineClassName,
    required bool isGated,
    required bool hasAuthToken,
    required bool hasComfyUiConnected,
  }) {
    final canonical = CanonicalModelResolver.resolve(identifier: repoId);
    final lowerPaths = files
        .map((f) => f.path.replaceAll('\\', '/').toLowerCase())
        .toList();
    final isComfyLayout =
        repoId.toLowerCase().contains('comfyui') ||
        lowerPaths.any(
          (p) => p.contains('split_files/') || p.contains('diffusion_models/'),
        );

    final deps = <ResolvedWorkflowDependency>[];
    final variants = <String>{};

    // Group candidate mandatory components by their logical component key
    // (role + normalized stem) so competing precisions/variants (e.g. FP8 vs
    // BF16, distilled vs dev) deduplicate automatically for ANY repository,
    // while sharded files (00001-of-00004) stay grouped together.
    final componentGroups =
        <String, Map<String, List<WorkflowFileEntry>>>{};
    final groupRoles = <String, WorkflowDependencyRole>{};

    for (final f in files) {
      final lp = f.path.replaceAll('\\', '/').toLowerCase();
      if (!_isWeight(lp)) continue;
      final q = _detectQuant(f.path);
      if (q.isNotEmpty) variants.add(q);

      if (_isLora(lp)) {
        deps.add(
          ResolvedWorkflowDependency(
            path: f.path,
            role: WorkflowDependencyRole.loraAdapter,
            sizeBytes: f.sizeBytes,
            quantization: q,
            reason: 'Optional LoRA / adapter (never required for standalone execution).',
          ),
        );
        continue;
      }
      if (_isUpscaler(lp) || _isAuxiliary(lp)) {
        deps.add(
          ResolvedWorkflowDependency(
            path: f.path,
            role: WorkflowDependencyRole.auxiliaryUpscaler,
            sizeBytes: f.sizeBytes,
            quantization: q,
            reason: 'Optional auxiliary module / upscaler.',
          ),
        );
        continue;
      }

      final role = _isAudioComponent(lp)
          ? WorkflowDependencyRole.mandatoryAudioComponent
          : _isVae(lp)
              ? WorkflowDependencyRole.mandatoryVae
              : _isTextEncoder(lp)
                  ? WorkflowDependencyRole.mandatoryTextEncoder
                  : WorkflowDependencyRole.mandatoryModel;

      // For ComfyUI / flat multi-variant repos, group by role + base component
      // stem (stripping precision, distilled/dev, and shard suffixes).
      final groupKey = '${role.wireName}::${_normalizeComponentStem(lp)}';
      final variantKey = _variantSignature(lp);
      groupRoles[groupKey] = role;
      componentGroups
          .putIfAbsent(groupKey, () => <String, List<WorkflowFileEntry>>{})
          .putIfAbsent(variantKey, () => <WorkflowFileEntry>[])
          .add(f);
    }

    String selectedPrecision = '';
    for (final entry in componentGroups.entries) {
      final role = groupRoles[entry.key]!;
      final variantMap = entry.value;
      // Pick the single best variant per component: prefer distilled/turbo
      // ahead of dev/full when both exist, and FP8 > FP16 > BF16 > FP32.
      final sortedVariantKeys = variantMap.keys.toList()
        ..sort((a, b) {
          final repA = variantMap[a]!.first.path;
          final repB = variantMap[b]!.first.path;
          final rankA = _genericVariantRank(repA);
          final rankB = _genericVariantRank(repB);
          if (rankA != rankB) return rankA.compareTo(rankB);
          return a.compareTo(b);
        });

      final winningKey = sortedVariantKeys.first;
      for (final vKey in sortedVariantKeys) {
        final isWinner = vKey == winningKey;
        for (final f in variantMap[vKey]!) {
          final q = _detectQuant(f.path);
          if (isWinner &&
              role == WorkflowDependencyRole.mandatoryModel &&
              selectedPrecision.isEmpty) {
            selectedPrecision = q.isNotEmpty ? q : 'DEFAULT';
          }
          deps.add(
            ResolvedWorkflowDependency(
              path: f.path,
              role: isWinner ? role : WorkflowDependencyRole.optionalComponent,
              sizeBytes: f.sizeBytes,
              quantization: q,
              reason: isWinner
                  ? 'Selected ${role.label}${q.isNotEmpty ? " ($q)" : ""}.'
                  : 'Alternative precision/variant (not selected by default).',
            ),
          );
        }
      }
    }

    return ModelWorkflowPlan(
      canonicalModelName: canonical.displayName,
      canonicalId: canonical.canonicalId,
      capabilityProfile: profile,
      recommendedFramework: isComfyLayout
          ? 'ComfyUI'
          : (pipelineClassName.isNotEmpty
                ? 'ANTIC Managed Diffusers Runtime'
                : 'Local Inference Runtime'),
      standalone: profile.artifactRole.isStandalone,
      requiresAuthentication: isGated,
      authenticationReason: isGated && !hasAuthToken
          ? 'Gated Hugging Face repository; provide an authorized HF token.'
          : '',
      runtimeExecutableNow: isComfyLayout ? hasComfyUiConnected : true,
      runtimeCompatibilityReason: isComfyLayout && !hasComfyUiConnected
          ? 'ComfyUI-packaged model recognized, but no ComfyUI engine is connected.'
          : 'Compatible with ${isComfyLayout ? "ComfyUI" : "local inference runtime"}.',
      dependencies: deps,
      selectedPrecision: selectedPrecision,
      availableVariants: variants.toList()..sort(),
    );
  }

  static bool _isAudioComponent(String lp) =>
      lp.contains('/audio/') ||
      lp.startsWith('audio/') ||
      lp.contains('audio_vae') ||
      lp.contains('vocoder');

  static bool _isAuxiliary(String lp) =>
      lp.contains('controlnet') ||
      lp.contains('ip_adapter') ||
      lp.contains('ipadapter') ||
      lp.contains('/redux/');

  /// Strips shard indices, extensions, precision tokens, and distilled/dev
  /// tags so competing variants of the same logical component share a group.
  static String _normalizeComponentStem(String lp) {
    final base = lp.contains('/') ? lp.split('/').last : lp;
    var stem = base
        .replaceAll(
          RegExp(r'\.(safetensors|gguf|ckpt|bin|pt|pth)$', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'-\d{4,5}-of-\d{4,5}$'), '')
        .replaceAll(
          RegExp(
            r'[-_](fp8_e4m3fn|fp8_e5m2|fp8_scaled|fp8|e4m3fn|e5m2|scaled|bf16|fp16|fp32|int8|int4|distilled|dev|turbo|schnell|full|q\d[a-z0-9_]*)',
            caseSensitive: false,
          ),
          '',
        );
    stem = stem.replaceAll(RegExp(r'[-_]+'), '_').trim();
    return stem.isEmpty ? 'model' : stem;
  }

  /// Identifies a specific variant while ignoring shard indices so all shards
  /// of the same variant stay together.
  static String _variantSignature(String lp) {
    final base = lp.contains('/') ? lp.split('/').last : lp;
    return base
        .replaceAll(
          RegExp(r'\.(safetensors|gguf|ckpt|bin|pt|pth)$', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'-\d{4,5}-of-\d{4,5}$'), '');
  }

  static int _genericVariantRank(String path) {
    final l = path.toLowerCase();
    final precisionScore = _precisionRank(path); // 0=fp8, 1=fp16, 2=bf16, 3=fp32
    final variantBonus = (l.contains('distilled') || l.contains('turbo'))
        ? 0
        : (l.contains('dev') || l.contains('full'))
            ? 10
            : 5;
    return variantBonus + precisionScore;
  }

  static bool _isWeight(String lp) =>
      lp.endsWith('.safetensors') ||
      lp.endsWith('.gguf') ||
      lp.endsWith('.ckpt') ||
      lp.endsWith('.bin') ||
      lp.endsWith('.pt') ||
      lp.endsWith('.pth');

  static bool _isLora(String lp) =>
      lp.contains('/loras/') ||
      lp.startsWith('loras/') ||
      lp.contains('lora') ||
      lp.contains('lycoris');

  static bool _isUpscaler(String lp) =>
      lp.contains('upscal') ||
      lp.contains('spatial_upsamp') ||
      lp.contains('temporal_upsamp') ||
      lp.contains('latent_upscal');

  static bool _isVae(String lp) =>
      lp.contains('/vae/') ||
      lp.startsWith('vae/') ||
      lp.contains('_vae') ||
      lp.endsWith('vae.safetensors');

  static bool _isTextEncoder(String lp) =>
      lp.contains('/text_encoders/') ||
      lp.startsWith('text_encoders/') ||
      lp.contains('text_encoder') ||
      lp.contains('qwen_2.5_vl') ||
      lp.contains('t5xxl') ||
      lp.contains('clip_');

  static bool _isQwen2512Model(String lp) =>
      lp.contains('qwen_image_2512') || lp.contains('qwen-image-2512');

  static bool _isFp8(String path) {
    final l = path.toLowerCase();
    return l.contains('fp8') || l.contains('e4m3fn') || l.contains('e5m2');
  }

  static int _precisionRank(String path) {
    final l = path.toLowerCase();
    if (l.contains('fp8') || l.contains('e4m3fn') || l.contains('e5m2')) return 0;
    if (l.contains('fp16')) return 1;
    if (l.contains('bf16')) return 2;
    if (l.contains('fp32')) return 3;
    return 1;
  }

  static String _detectQuant(String path) {
    final l = path.toLowerCase();
    if (l.contains('fp8_e4m3fn')) return 'FP8_E4M3FN';
    if (l.contains('fp8_scaled')) return 'FP8_SCALED';
    if (l.contains('fp8')) return 'FP8';
    if (l.contains('bf16')) return 'BF16';
    if (l.contains('fp16')) return 'FP16';
    if (l.contains('fp32')) return 'FP32';
    return '';
  }
}
