import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../application/usage/ai_usage_service.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../core/widgets/antic_secret_field.dart';
import '../../../core/widgets/antic_segmented.dart';
import '../../../domain/model/canonical_model.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_specification.dart';
import '../../../domain/model/model_types.dart';
import '../../../domain/model/ollama_catalog.dart';
import '../../../domain/runtime/hardware_profile.dart';
import '../../../domain/runtime/host_runtime_suite.dart';
import '../../../domain/runtime/model_workflow_resolver.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/workspace.dart';
import '../../../infrastructure/model/model_acquisition_service.dart';
import '../../../infrastructure/model/ollama_web_catalog_adapter.dart';
import 'host_runtime_suite_section.dart';
import 'inference_engine_config_panel.dart';
import 'model_edit_dialog.dart';
import 'model_info_panel.dart';
import 'model_playground_view.dart';
import 'universal_connector_view.dart';
import 'usage_widgets.dart';

enum _ModelsSectionTab { local, cloud }

/// Dedicated workspace-scoped **Models** sidebar destination:
/// - **Local**: local runtimes (Ollama, LM Studio, local servers), Hugging Face,
///   GitHub Releases, Direct URL, Local Import, and local registered models.
/// - **Cloud**: third-party API providers (OpenAI, Anthropic, Google Gemini,
///   OpenRouter, Custom Endpoint) with vector logos and cloud registered models.
/// - **Model Playground**: opened on-demand when prompting a specific model.
class ModelsHubView extends ConsumerStatefulWidget {
  const ModelsHubView({
    super.key,
    required this.workspace,
    this.onPlaygroundOpenChanged,
  });

  final Workspace workspace;
  final ValueChanged<bool>? onPlaygroundOpenChanged;

  @override
  ConsumerState<ModelsHubView> createState() => _ModelsHubViewState();
}

class _ModelsHubViewState extends ConsumerState<ModelsHubView> {
  _ModelsSectionTab _tab = _ModelsSectionTab.local;
  String? _playgroundModelId;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final hub = ref.watch(modelHubControllerProvider(widget.workspace.id));
    final ctrl = ref.read(
      modelHubControllerProvider(widget.workspace.id).notifier,
    );
    return Column(
      children: [
        Expanded(
          child: hub.isLoading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : _playgroundModelId != null
              ? ModelPlaygroundView(
                  workspace: widget.workspace,
                  hub: hub,
                  controller: ctrl,
                  initialModelId: _playgroundModelId,
                  onBack: () {
                    setState(() => _playgroundModelId = null);
                    widget.onPlaygroundOpenChanged?.call(false);
                  },
                )
              : _ModelHubTab(
                  workspace: widget.workspace,
                  hub: hub,
                  controller: ctrl,
                  activeTab: _tab,
                  onTabChanged: (t) => setState(() => _tab = t),
                  onOpenPlayground: (modelId) {
                    final activeConv = hub.playgroundConversations
                        .where((c) => c.id == hub.activePlaygroundConvId)
                        .firstOrNull;
                    if (activeConv == null || activeConv.modelId != modelId) {
                      final matchingConv = hub.playgroundConversations
                          .where((c) => c.modelId == modelId)
                          .firstOrNull;
                      if (matchingConv != null) {
                        ctrl.selectPlaygroundConversation(matchingConv.id);
                      } else {
                        ctrl.clearActivePlaygroundConversation();
                      }
                    }
                    setState(() => _playgroundModelId = modelId);
                    widget.onPlaygroundOpenChanged?.call(true);
                  },
                ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 1. UNIFIED MODELS HUB (Card 1: Local | Cloud Switch; Card 2: All Models)
// ─────────────────────────────────────────────────────────────────────────────

enum _AcquireMode { huggingFace, ollama, directUrl, localImport }

class _ModelHubTab extends ConsumerStatefulWidget {
  const _ModelHubTab({
    required this.workspace,
    required this.hub,
    required this.controller,
    required this.activeTab,
    required this.onTabChanged,
    required this.onOpenPlayground,
  });

  final Workspace workspace;
  final ModelHubState hub;
  final ModelHubController controller;
  final _ModelsSectionTab activeTab;
  final ValueChanged<_ModelsSectionTab> onTabChanged;
  final ValueChanged<String> onOpenPlayground;

  @override
  ConsumerState<_ModelHubTab> createState() => _ModelHubTabState();
}

class _ModelHubTabState extends ConsumerState<_ModelHubTab> {
  _AcquireMode _mode = _AcquireMode.huggingFace;
  final _storageDirCtrl = TextEditingController();

  // Hugging Face live browser & inspector
  final _hfQueryCtrl = TextEditingController();
  final _hfAuthorCtrl = TextEditingController();
  final _hfRevisionCtrl = TextEditingController(text: 'main');
  final _hfTokenCtrl = TextEditingController();
  String _hfLibrary = '';
  String _hfSort = 'downloads';
  List<RemoteRepoSummary> _hfRepos = const [];
  List<RemoteModelArtifact> _hfFiles = const [];
  final Set<String> _hfSelectedPaths = {};
  bool _hfShowRepoFiles = false;
  HfRepoMetadata? _hfMeta;
  String? _hfSelectedRepo;
  bool _hfLoading = false;
  String? _hfError;
  int? _freeDiskBytes;
  String? _importNotice;
  bool _importIsError = false;
  String? _directUrlError;

  // Ollama catalog search & variant resolution
  final _ollamaEndpointCtrl = TextEditingController(
    text: 'http://127.0.0.1:11434',
  );
  final _ollamaModelCtrl = TextEditingController();
  Timer? _ollamaDebounce;
  CancelToken? _ollamaSearchCancel;
  CancelToken? _ollamaVariantsCancel;
  List<OllamaCatalogModel> _ollamaResults = const [];
  int _ollamaPage = 1;
  bool _ollamaHasMore = false;
  bool _ollamaLoadingMore = false;
  OllamaCatalogModel? _ollamaSelectedModel;
  List<OllamaCatalogVariant> _ollamaVariants = const [];
  OllamaCatalogVariant? _ollamaSelectedVariant;
  bool _ollamaVariantsLoading = false;
  bool _ollamaDaemonReachable = true;
  OllamaModelInspection? _ollamaInspection;
  bool _ollamaLoading = false;
  String? _ollamaError;

  // Direct URL
  final _directUrlCtrl = TextEditingController();
  final _directNameCtrl = TextEditingController();
  final _directShaCtrl = TextEditingController();

  // Archive import progress
  bool _extractingArchive = false;
  double _archiveProgress = 0.0;
  String _archiveStage = '';
  CancelToken? _archiveCancel;

  /// Evaluates model size + compatibility against host RAM/VRAM/Disk (honoring
  /// the user's Hardware Scale settings). If the model exceeds current hardware
  /// or has blocking compatibility issues, does NOT start the download unless
  /// the user explicitly clicks **Proceed Anyway**.
  Future<void> _guardHardwareFitBeforeDownload({
    required String modelLabel,
    required int modelBytes,
    List<String> extraBlockingIssues = const [],
    required FutureOr<void> Function() onProceed,
  }) async {
    final rt = ref.read(managedRuntimeManagerProvider).state;
    final fit = HardwareMemoryFitEvaluator.evaluate(
      modelBytes: modelBytes,
      hardware: rt.hardwareProfile,
      scale: rt.hardwareScale,
      extraBlockingIssues: extraBlockingIssues,
    );
    if (!fit.shouldGateDownload) {
      await onProceed();
      return;
    }

    if (!mounted) return;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AnticColors.surfaceRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: AnticColors.danger.withValues(alpha: 0.55)),
        ),
        title: Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: AnticColors.danger,
              size: 20,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Model Unsupported on Current Hardware',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                modelLabel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.textPrimary,
                ),
              ),
              if (modelBytes > 0) ...[
                const SizedBox(height: 4),
                Text(
                  'Estimated size: ${fit.modelGb.toStringAsFixed(2)} GB · '
                  'Host usable RAM: ${fit.usableRamBudgetGb.toStringAsFixed(1)} GB'
                  '${fit.effectiveVramGb > 0 ? " · VRAM: ${fit.effectiveVramGb.toStringAsFixed(1)} GB" : ""}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontFamily: 'monospace',
                    color: AnticColors.textMuted,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              for (final reason in fit.blockingReasons) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '• ',
                        style: TextStyle(
                          fontSize: 12,
                          color: AnticColors.danger,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          reason,
                          style: TextStyle(
                            fontSize: 12,
                            color: AnticColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                'Download was paused to prevent out-of-memory failures. You can adjust '
                'your machine\'s Hardware Scale (RAM/pagefile/VRAM budget) in Settings → '
                'Inference Runtimes, or click Proceed Anyway to download anyway.',
                style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
              ),
            ],
          ),
        ),
        actions: [
          AnticButton(
            label: 'Cancel',
            variant: AnticButtonVariant.ghost,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          AnticButton(
            key: const ValueKey('hw-gate-proceed-anyway-btn'),
            label: 'Proceed Anyway',
            variant: AnticButtonVariant.outline,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (proceed == true) {
      await onProceed();
    }
  }

  List<String> _hfExtraBlockingIssues() {
    final meta = _hfMeta;
    if (meta == null) return const [];
    final issues = <String>[];
    final role = meta.capabilityProfile?.artifactRole;
    if (role != null && !role.isStandalone) {
      issues.add(
        'This repository is a ${role.label}, not a standalone executable model.',
      );
    }
    if (meta.gated && _hfTokenCtrl.text.trim().isEmpty) {
      issues.add(
        'Gated Hugging Face repository — authorize access on Hugging Face and enter a valid HF token above before downloading.',
      );
    }
    return issues;
  }

  Widget _buildHfWorkflowPlanCard() {
    final meta = _hfMeta;
    if (meta == null || _hfFiles.isEmpty) return const SizedBox.shrink();

    final hasComfyUiConnected = widget.hub.providers.any(
      (p) => p.kind == ProviderKind.comfyUi && p.isConnected,
    );
    final plan = ModelWorkflowResolver.resolve(
      repoId: meta.repoId,
      files: [
        for (final f in _hfFiles)
          WorkflowFileEntry(
            path: f.path,
            sizeBytes: f.sizeBytes,
            quantization: f.quantization,
          ),
      ],
      pipelineTag: meta.pipelineTag,
      pipelineClassName: meta.pipelineClassName,
      architecture: meta.architecture,
      tags: meta.tags,
      modelCardExcerpt: meta.modelCardExcerpt,
      isGated: meta.gated,
      hasAuthToken: _hfTokenCtrl.text.trim().isNotEmpty,
      hasComfyUiConnected: hasComfyUiConnected,
    );

    if (plan.dependencies.isEmpty) return const SizedBox.shrink();

    final rt = ref.watch(managedRuntimeStateProvider).asData?.value ??
        ref.read(managedRuntimeManagerProvider).state;
    final availDisk = rt.hardwareProfile?.availableDiskBytes ?? 0;
    final diskCheck = availDisk > 0 && plan.mandatoryInstallBytes > 0
        ? plan.checkDiskSpace(availDisk)
        : null;
    final mandatoryGb =
        (plan.mandatoryInstallBytes / (1024 * 1024 * 1024)).toStringAsFixed(2);
    final runtimeColor = plan.runtimeExecutableNow
        ? AnticColors.emerald
        : AnticColors.heritageGold;

    Widget rolePill(String label, int count, Color color) {
      if (count <= 0) return const SizedBox.shrink();
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AnticRadii.pill),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(
          '$label ($count)',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      );
    }

    return Container(
      key: const ValueKey('hf-workflow-plan-card'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Workflow Plan · ${plan.canonicalModelName}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AnticColors.textPrimary,
                ),
              ),
              rolePill(plan.recommendedFramework, 1, AnticColors.emerald),
              if (plan.selectedPrecision.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AnticColors.surfaceRaised,
                    borderRadius: BorderRadius.circular(AnticRadii.pill),
                    border: Border.all(color: AnticColors.hairline),
                  ),
                  child: Text(
                    'Default: ${plan.selectedPrecision}',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AnticColors.textSecondary,
                    ),
                  ),
                ),
              if (plan.mandatoryInstallBytes > 0)
                Text(
                  'Mandatory install: $mandatoryGb GB',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          // Runtime compatibility status (separated from model recognition)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                plan.runtimeExecutableNow
                    ? Icons.check_circle_outline_rounded
                    : Icons.info_outline_rounded,
                size: 14,
                color: runtimeColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  plan.runtimeCompatibilityReason,
                  style: TextStyle(
                    fontSize: 11.2,
                    color: runtimeColor,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          if (plan.requiredComfyUiNodes.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Required ComfyUI nodes: ${plan.requiredComfyUiNodes.join(", ")}',
              style: TextStyle(
                fontSize: 10.8,
                color: AnticColors.textMuted,
              ),
            ),
          ],
          if (plan.requiresAuthentication &&
              _hfTokenCtrl.text.trim().isEmpty) ...[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 14,
                  color: AnticColors.heritageGold,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    plan.authenticationReason.isNotEmpty
                        ? plan.authenticationReason
                        : 'Gated repository — accept the license on Hugging Face and provide a valid HF access token.',
                    style: TextStyle(
                      fontSize: 11,
                      color: AnticColors.heritageGold,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (diskCheck != null && !diskCheck.sufficient) ...[
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.disc_full_outlined,
                  size: 14,
                  color: AnticColors.danger,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    diskCheck.message,
                    style: TextStyle(
                      fontSize: 11,
                      color: AnticColors.danger,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              rolePill(
                'Mandatory',
                plan.mandatoryDependencies.length,
                AnticColors.emerald,
              ),
              rolePill(
                'Optional Variants',
                plan.optionalDependencies.length,
                AnticColors.textSecondary,
              ),
              rolePill(
                'LoRAs',
                plan.loraDependencies.length,
                AnticColors.heritageGold,
              ),
              rolePill(
                'Auxiliary / Upscalers',
                plan.auxiliaryDependencies.length,
                AnticColors.textMuted,
              ),
            ],
          ),
          if (plan.mandatoryDependencies.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final dep in plan.mandatoryDependencies)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_rounded,
                      size: 12,
                      color: AnticColors.emerald,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        '${dep.path.split('/').last}  ·  ${dep.role.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: AnticColors.textSecondary,
                        ),
                      ),
                    ),
                    if (dep.sizeBytes > 0)
                      Text(
                        '${(dep.sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AnticColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _initDefaultDir();
  }

  @override
  void didUpdateWidget(covariant _ModelHubTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final pendingId = widget.hub.pendingInferenceConfigModelId;
    if (pendingId != null &&
        pendingId != oldWidget.hub.pendingInferenceConfigModelId &&
        widget.hub.models.any((m) => m.id == pendingId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.controller.dismissPendingInferenceConfig();
        showInferenceEngineConfigDialog(
          context: context,
          workspaceId: widget.workspace.id,
          modelId: pendingId,
        );
      });
    }
  }

  Future<void> _initDefaultDir() async {
    final acq = ref.read(modelAcquisitionServiceProvider);
    final dir = await acq.defaultModelsDirectory(widget.workspace);
    final free = widget.workspace.deployment == DeploymentType.local
        ? await acq.checkAvailableDiskBytes(dir)
        : null;
    if (mounted) {
      setState(() {
        _storageDirCtrl.text = dir;
        _freeDiskBytes = free;
      });
    }
    await widget.controller.recoverPartialDownloads(widget.workspace);
  }

  @override
  void dispose() {
    _storageDirCtrl.dispose();
    _hfQueryCtrl.dispose();
    _hfAuthorCtrl.dispose();
    _hfRevisionCtrl.dispose();
    _hfTokenCtrl.dispose();
    _ollamaDebounce?.cancel();
    _ollamaSearchCancel?.cancel('Disposed');
    _ollamaVariantsCancel?.cancel('Disposed');
    _ollamaEndpointCtrl.dispose();
    _ollamaModelCtrl.dispose();
    _directUrlCtrl.dispose();
    _directNameCtrl.dispose();
    _directShaCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchHf() async {
    final q = _hfQueryCtrl.text.trim();
    setState(() {
      _hfLoading = true;
      _hfError = null;
      _hfFiles = const [];
      _hfMeta = null;
    });
    try {
      final acq = ref.read(modelAcquisitionServiceProvider);
      if (q.contains('/') &&
          _hfLibrary.isEmpty &&
          _hfAuthorCtrl.text.trim().isEmpty) {
        // Direct repo ID entered — inspect its metadata and files immediately.
        final files = await acq.listHuggingFaceFiles(
          q,
          revision: _hfRevisionCtrl.text,
          token: _hfTokenCtrl.text,
        );
        final meta = await acq
            .inspectHuggingFaceRepo(
              q,
              revision: _hfRevisionCtrl.text,
              token: _hfTokenCtrl.text,
              knownFiles: [for (final f in files) f.path],
            )
            .catchError((_) => HfRepoMetadata(repoId: q));
        if (!mounted) return;
        setState(() {
          _hfSelectedRepo = q;
          _hfFiles = files;
          _hfMeta = meta;
          _hfSelectedPaths.clear();
          _hfRepos = const [];
          _hfLoading = false;
        });
      } else {
        final repos = await acq.searchHuggingFace(
          q,
          token: _hfTokenCtrl.text,
          filter: HfSearchFilter(
            query: q,
            author: _hfAuthorCtrl.text.trim(),
            library: _hfLibrary,
            sort: _hfSort,
            limit: 18,
          ),
        );
        if (!mounted) return;
        setState(() {
          _hfRepos = repos;
          _hfSelectedRepo = null;
          _hfLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hfError = '$e';
        _hfLoading = false;
      });
    }
  }

  Future<void> _inspectHfRepo(String repoId) async {
    setState(() {
      _hfLoading = true;
      _hfError = null;
      _hfSelectedRepo = repoId;
    });
    try {
      final acq = ref.read(modelAcquisitionServiceProvider);
      final files = await acq.listHuggingFaceFiles(
        repoId,
        revision: _hfRevisionCtrl.text,
        token: _hfTokenCtrl.text,
      );
      final meta = await acq
          .inspectHuggingFaceRepo(
            repoId,
            revision: _hfRevisionCtrl.text,
            token: _hfTokenCtrl.text,
            knownFiles: [for (final f in files) f.path],
          )
          .catchError((_) => HfRepoMetadata(repoId: repoId));
      if (!mounted) return;
      setState(() {
        _hfFiles = files;
        _hfMeta = meta;
        _hfSelectedPaths.clear();
        _hfLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hfError = '$e';
        _hfLoading = false;
      });
    }
  }

  void _onOllamaQueryChanged(String value) {
    _ollamaDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _ollamaSearchCancel?.cancel('Cleared');
      setState(() {
        _ollamaResults = const [];
        _ollamaHasMore = false;
        _ollamaPage = 1;
        _ollamaError = null;
      });
      return;
    }
    // Debounce typing to avoid unnecessary network requests.
    _ollamaDebounce = Timer(const Duration(milliseconds: 380), () {
      if (!mounted) return;
      if (!trimmed.contains(':')) {
        _searchOllamaCatalog(reset: true);
      }
    });
  }

  Future<void> _searchOllamaCatalog({bool reset = true}) async {
    final q = _ollamaModelCtrl.text.trim();
    if (q.isEmpty) return;
    _ollamaDebounce?.cancel();

    // If user typed an explicit `model:tag` identifier, inspect it directly.
    if (reset && q.contains(':')) {
      return _inspectOllamaExactTag(q);
    }

    _ollamaSearchCancel?.cancel('Superseded');
    final cancel = CancelToken();
    _ollamaSearchCancel = cancel;
    final nextPage = reset ? 1 : _ollamaPage + 1;

    setState(() {
      if (reset) {
        _ollamaLoading = true;
        _ollamaError = null;
        _ollamaInspection = null;
        _ollamaSelectedModel = null;
        _ollamaVariants = const [];
        _ollamaSelectedVariant = null;
      } else {
        _ollamaLoadingMore = true;
      }
    });

    try {
      final page = await ref
          .read(modelAcquisitionServiceProvider)
          .searchOllamaCatalog(q, page: nextPage, cancelToken: cancel);
      if (!mounted || cancel.isCancelled) return;
      setState(() {
        _ollamaResults = reset
            ? page.items
            : [..._ollamaResults, ...page.items];
        _ollamaPage = page.page;
        _ollamaHasMore = page.hasMore;
        _ollamaLoading = false;
        _ollamaLoadingMore = false;
      });
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel || !mounted) return;
      setState(() {
        _ollamaError =
            'Could not search Ollama library (${e.message ?? e.type.name}). You can still enter an exact tag like model:tag.';
        _ollamaLoading = false;
        _ollamaLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ollamaError = e.toString().replaceFirst('Exception: ', '');
        _ollamaLoading = false;
        _ollamaLoadingMore = false;
      });
    }
  }

  Future<void> _selectOllamaModel(OllamaCatalogModel model) async {
    _ollamaVariantsCancel?.cancel('Superseded');
    final cancel = CancelToken();
    _ollamaVariantsCancel = cancel;
    setState(() {
      _ollamaSelectedModel = model;
      _ollamaVariants = const [];
      _ollamaSelectedVariant = null;
      _ollamaVariantsLoading = true;
      _ollamaInspection = null;
      _ollamaError = null;
    });
    try {
      final res = await ref
          .read(modelAcquisitionServiceProvider)
          .listOllamaCatalogVariants(
            model.slug,
            endpointUrl: _ollamaEndpointCtrl.text,
            cancelToken: cancel,
          );
      if (!mounted || cancel.isCancelled) return;
      final defaultVariant = OllamaWebCatalogAdapter.pickSensibleDefault(
        res.variants,
      );
      setState(() {
        _ollamaVariants = res.variants;
        _ollamaSelectedVariant = defaultVariant;
        _ollamaDaemonReachable = res.endpointReachable;
        _ollamaVariantsLoading = false;
      });
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel || !mounted) return;
      setState(() {
        _ollamaError =
            'Failed to load tags for ${model.name}: ${e.message ?? e.type.name}';
        _ollamaVariantsLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ollamaError = e.toString().replaceFirst('Exception: ', '');
        _ollamaVariantsLoading = false;
      });
    }
  }

  Future<void> _inspectOllamaExactTag(String q) async {
    setState(() {
      _ollamaLoading = true;
      _ollamaError = null;
      _ollamaInspection = null;
      _ollamaSelectedModel = null;
      _ollamaVariants = const [];
      _ollamaSelectedVariant = null;
    });
    try {
      final info = await ref
          .read(modelAcquisitionServiceProvider)
          .inspectOllamaModel(q, endpointUrl: _ollamaEndpointCtrl.text);
      if (!mounted) return;
      setState(() {
        _ollamaInspection = info;
        _ollamaLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ollamaError = e.toString().replaceFirst('Exception: ', '');
        _ollamaLoading = false;
      });
    }
  }

  Widget _miniBadge(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(5),
      border: Border.all(color: color.withValues(alpha: 0.35)),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: color),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isLocalWs = widget.workspace.deployment == DeploymentType.local;

    return AnticKeyboardScrollScope(
      builder: (context, scrollCtrl) => SingleChildScrollView(
        controller: scrollCtrl,
        padding: const EdgeInsets.symmetric(
          horizontal: Gap.xxl,
          vertical: Gap.lg,
        ),
        child: Center(
          child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Acquire / Connect Model (Local | Cloud switch tied to this card)
              AnticPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.activeTab == _ModelsSectionTab.local
                                ? 'Local Models & Runtimes'
                                : 'Universal AI API Connector',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: Gap.sm),
                        AnticSegmented<_ModelsSectionTab>(
                          keyPrefix: 'models-tab',
                          selected: widget.activeTab,
                          onChanged: widget.onTabChanged,
                          segments: const [
                            AnticSegment(
                              value: _ModelsSectionTab.local,
                              label: 'Local',
                              icon: Icons.memory_rounded,
                            ),
                            AnticSegment(
                              value: _ModelsSectionTab.cloud,
                              label: 'Cloud',
                              icon: Icons.cloud_outlined,
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (widget.activeTab == _ModelsSectionTab.cloud)
                      UniversalConnectorView(
                        workspace: widget.workspace,
                        hub: widget.hub,
                        controller: widget.controller,
                      )
                    else ...[
                      Row(
                        children: [
                          Icon(
                            isLocalWs
                                ? Icons.computer_rounded
                                : Icons.dns_outlined,
                            size: 14,
                            color: AnticColors.emerald,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              isLocalWs
                                  ? 'Local Workspace Host — saved on this machine'
                                      '${_freeDiskBytes != null ? ' · Available disk: ${(_freeDiskBytes! / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB' : ''}'
                                  : 'Self-Hosted Workspace (${widget.workspace.location}) — downloads target the workspace server.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AnticColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Gap.sm),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final (m, label, icon) in const [
                            (_AcquireMode.ollama, 'Ollama', Icons.terminal_rounded),
                            (_AcquireMode.huggingFace, 'Hugging Face', Icons.hub_outlined),
                            (_AcquireMode.directUrl, 'Direct URL', Icons.link_rounded),
                            (_AcquireMode.localImport, 'Local Import', Icons.upload_file_rounded),
                          ])
                            ChoiceChip(
                              key: ValueKey('acquire-${m.name}'),
                              avatar: Icon(icon, size: 15),
                              label: Text(label),
                              selected: _mode == m,
                              onSelected: (_) => setState(() => _mode = m),
                            ),
                        ],
                      ),
                      const SizedBox(height: Gap.md),
                      if (_mode != _AcquireMode.ollama &&
                          _mode != _AcquireMode.localImport &&
                          isLocalWs) ...[
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _storageDirCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Host storage directory',
                                  prefixIcon: Icon(
                                    Icons.folder_outlined,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: Gap.sm),
                            AnticButton(
                              label: 'Choose',
                              variant: AnticButtonVariant.outline,
                              onPressed: () async {
                                final dir = await ref
                                    .read(nativeFilePickerProvider)
                                    .pickDirectory(
                                      initialDirectory: _storageDirCtrl.text,
                                    );
                                if (dir != null && mounted) {
                                  _storageDirCtrl.text = dir;
                                }
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: Gap.md),
                      ],
                      _buildAcquisitionBody(isLocalWs),
                      ...() {
                        final active = widget.hub.downloads
                            .where((t) => t.status.isActive)
                            .toList(growable: false);
                        final paused = widget.hub.downloads
                            .where((t) => t.status == DownloadStatus.paused)
                            .toList(growable: false);
                        final failed = widget.hub.downloads
                            .where((t) => t.status == DownloadStatus.failed)
                            .toList(growable: false);
                        final ordered = <ModelDownloadTask>[
                          ...active,
                          ...paused,
                          ...failed,
                        ];
                        // Deduplicate by repo/URL so the same model never shows
                        // twice, while keeping every distinct download visible.
                        final seenKeys = <String>{};
                        final visible = <ModelDownloadTask>[];
                        for (final t in ordered) {
                          final key = t.repoId.trim().isNotEmpty
                              ? 'repo:${t.repoId.trim().toLowerCase()}'
                              : (t.downloadUrl.trim().isNotEmpty
                                  ? 'url:${t.downloadUrl.trim().toLowerCase()}'
                                  : 'id:${t.id}');
                          if (seenKeys.add(key)) {
                            visible.add(t);
                          }
                        }
                        if (visible.isEmpty) return const <Widget>[];
                        return [
                          const SizedBox(height: Gap.md),
                          for (final t in visible)
                            _DownloadTaskTile(
                              task: t,
                              onPause: () =>
                                  widget.controller.pauseDownload(t.id),
                              onCancel: () =>
                                  widget.controller.cancelDownload(t.id),
                              onRetry: () => widget.controller.retryDownload(
                                widget.workspace,
                                t,
                              ),
                              onDismiss: (t.status == DownloadStatus.failed ||
                                      t.status == DownloadStatus.paused)
                                  ? () => widget.controller.dismissDownload(t.id)
                                  : null,
                            ),
                        ];
                      }(),
                    ],
                  ],
                ),
              ),

              // 2. Registered Workspace Models (all modalities in one scrollable list)
              const SizedBox(height: Gap.lg),
              AnticPanel(
                key: const ValueKey('workspace-model-registry-card'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Workspace Model Registry',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message:
                              'Overview of paid third-party model costs & live provider billing',
                          child: AnticButton(
                            key: const ValueKey(
                              'models-api-costs-overview-btn',
                            ),
                            label: 'Model Costs',
                            icon: Icons.bar_chart_rounded,
                            variant: AnticButtonVariant.outline,
                            onPressed: () => showGlobalUsageOverviewModal(
                              context,
                              workspace: widget.workspace,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${formatCompactCount(widget.hub.models.length)} registered',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.md),
                    if (widget.hub.models.isEmpty)
                      Text(
                        'No models registered in this workspace yet. Download a local model above or connect a provider under Cloud.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AnticColors.textMuted,
                        ),
                      )
                    else
                      Builder(
                        builder: (context) {
                          final groups = CanonicalModelResolver
                              .groupByCanonicalIdentity(widget.hub.models);
                          bool isPaidThirdParty(WorkspaceModel m) {
                            if (m.category != ModelCategory.remoteApi) {
                              return false;
                            }
                            final prov = m.providerConnectionId == null
                                ? null
                                : widget.hub.providers
                                      .where(
                                        (p) => p.id == m.providerConnectionId,
                                      )
                                      .firstOrNull;
                            return prov == null ||
                                !AiUsageService.isProviderUnbilled(prov);
                          }
                          final hasMultiVariant =
                              groups.any((g) => g.variantCount > 1);
                          final minH = hasMultiVariant ? 220.0 : 96.0;
                          final listH =
                              (groups.length * 96.0).clamp(minH, 440.0);
                          return SizedBox(
                            height: listH,
                            child: AnticInfiniteScrollList(
                              key: const ValueKey('registered-models-list'),
                              pageSize: 25,
                              cacheExtent: 180,
                              itemCount: groups.length,
                              itemBuilder: (context, i) {
                                final group = groups[i];
                                if (group.variantCount == 1) {
                                  final m = group.primary;
                                  return _RegisteredModelTile(
                                    model: m,
                                    canonicalLabel: group.identity.displayName,
                                    showModelCosts: isPaidThirdParty(m),
                                    onPrompt: () =>
                                        widget.onOpenPlayground(m.id),
                                    onConfigureEngine: () =>
                                        showInferenceEngineConfigDialog(
                                          context: context,
                                          workspaceId: widget.workspace.id,
                                          modelId: m.id,
                                        ),
                                    onEdit: () => showEditModelDialog(
                                      context: context,
                                      workspaceId: widget.workspace.id,
                                      model: m,
                                    ),
                                    onInspect: () =>
                                        _showModelDetailsDialog(m),
                                    onDelete: () async {
                                      final ok = await confirmAnticDelete(
                                        context,
                                        title: 'Delete Model?',
                                        message:
                                            'Delete "${m.name}" from this workspace and remove its files from disk (kept only if another workspace still references them)?',
                                        confirmLabel: 'Delete',
                                      );
                                      if (ok) {
                                        final msg = await widget.controller
                                            .deleteModelAndFiles(m);
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                                SnackBar(content: Text(msg)),
                                              );
                                        }
                                      }
                                    },
                                  );
                                }
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: AnticColors.surfaceInput,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: AnticColors.hairline,
                                    ),
                                  ),
                                  child: ExpansionTile(
                                    key: PageStorageKey(
                                      'model-group-${group.identity.displayName}-${group.primary.id}',
                                    ),
                                    tilePadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 2,
                                    ),
                                    childrenPadding: const EdgeInsets.fromLTRB(
                                      10,
                                      0,
                                      10,
                                      8,
                                    ),
                                    title: Row(
                                      children: [
                                        Icon(
                                          Icons.layers_outlined,
                                          size: 16,
                                          color: AnticColors.emerald,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            group.identity.displayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AnticColors.emerald
                                                .withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(
                                              AnticRadii.pill,
                                            ),
                                          ),
                                          child: Text(
                                            '${formatCompactCount(group.variantCount)} variants',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                              color: AnticColors.emerald,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    subtitle: Text(
                                      group.variants
                                          .map(
                                            (v) =>
                                                '${v.source.label} (${v.format.label}${v.quantization.isNotEmpty ? " · ${v.quantization}" : ""})',
                                          )
                                          .join('  |  '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AnticColors.textMuted,
                                      ),
                                    ),
                                    children: [
                                      for (final m in group.variants)
                                        _RegisteredModelTile(
                                          model: m,
                                          showModelCosts: isPaidThirdParty(m),
                                          onPrompt: () =>
                                              widget.onOpenPlayground(m.id),
                                          onConfigureEngine: () =>
                                              showInferenceEngineConfigDialog(
                                                context: context,
                                                workspaceId:
                                                    widget.workspace.id,
                                                modelId: m.id,
                                              ),
                                          onEdit: () => showEditModelDialog(
                                            context: context,
                                            workspaceId: widget.workspace.id,
                                            model: m,
                                          ),
                                          onInspect: () =>
                                              _showModelDetailsDialog(m),
                                          onDelete: () async {
                                            final ok = await confirmAnticDelete(
                                              context,
                                              title: 'Delete Variant?',
                                              message:
                                                  'Delete "${m.name}" (${m.source.label}) from this workspace and remove its files from disk (kept only if another workspace still references them)?',
                                              confirmLabel: 'Delete',
                                            );
                                            if (ok) {
                                              final msg = await widget
                                                  .controller
                                                  .deleteModelAndFiles(m);
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                      SnackBar(
                                                        content: Text(msg),
                                                      ),
                                                    );
                                              }
                                            }
                                          },
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildAcquisitionBody(bool isLocalWs) {
    switch (_mode) {
      case _AcquireMode.huggingFace:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: const ValueKey('hf-search-input'),
                    controller: _hfQueryCtrl,
                    onSubmitted: (_) => _searchHf(),
                    decoration: const InputDecoration(
                      labelText: 'Search Hugging Face or enter owner/repo',
                      hintText: 'Qwen3.5-4B, Z-Image-Turbo, or owner/repo',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: TextField(
                    controller: _hfRevisionCtrl,
                    decoration: const InputDecoration(labelText: 'Revision'),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                AnticButton(
                  key: const ValueKey('hf-browse-btn'),
                  label: 'Inspect',
                  busy: _hfLoading,
                  onPressed: _searchHf,
                ),
              ],
            ),
            const SizedBox(height: Gap.sm),
            Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.sm,
              children: [
                SizedBox(
                  width: 160,
                  child: TextField(
                    controller: _hfAuthorCtrl,
                    onSubmitted: (_) => _searchHf(),
                    decoration: const InputDecoration(
                      labelText: 'Author / Org',
                      hintText: 'Qwen, meta-llama',
                      isDense: true,
                    ),
                  ),
                ),
                SizedBox(
                  width: 150,
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _hfLibrary,
                    dropdownColor: AnticColors.obsidian,
                    decoration: const InputDecoration(
                      labelText: 'Framework',
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(value: '', child: Text('Any')),
                      DropdownMenuItem(
                        value: 'transformers',
                        child: Text('Transformers'),
                      ),
                      DropdownMenuItem(
                        value: 'diffusers',
                        child: Text('Diffusers'),
                      ),
                      DropdownMenuItem(value: 'gguf', child: Text('GGUF')),
                      DropdownMenuItem(value: 'onnx', child: Text('ONNX')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _hfLibrary = v);
                        _searchHf();
                      }
                    },
                  ),
                ),
                SizedBox(
                  width: 155,
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _hfSort,
                    dropdownColor: AnticColors.obsidian,
                    decoration: const InputDecoration(
                      labelText: 'Sort by',
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'downloads',
                        child: Text('Most Downloaded'),
                      ),
                      DropdownMenuItem(
                        value: 'likes',
                        child: Text('Most Liked'),
                      ),
                      DropdownMenuItem(
                        value: 'lastModified',
                        child: Text('Recently Updated'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _hfSort = v);
                        _searchHf();
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: Gap.sm),
            AnticSecretField(
              controller: _hfTokenCtrl,
              decoration: const InputDecoration(
                labelText: 'Hugging Face token (optional, for gated repos)',
              ),
            ),
            if (_hfError != null) ...[
              const SizedBox(height: Gap.sm),
              InlineMessage.error(_hfError!),
            ],
            if (_hfRepos.isNotEmpty) ...[
              const SizedBox(height: Gap.md),
              Container(
                height: (_hfRepos.length * 54.0).clamp(64.0, 220.0),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: AnticInfiniteScrollList(
                    pageSize: 25,
                    cacheExtent: 160,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    itemCount: _hfRepos.length,
                  itemBuilder: (context, i) {
                    final r = _hfRepos[i];
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: Text(
                        r.repoId,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${r.pipelineTag.isEmpty ? 'Model' : r.pipelineTag}'
                        '${r.libraryName.isEmpty ? '' : ' · ${r.libraryName}'}'
                        '${r.parameterCount.isEmpty ? '' : ' · ${r.parameterCount}'}'
                        '${r.license.isEmpty ? '' : ' · ${r.license}'}'
                        ' · ${formatCompactCount(r.downloads)} dl · ${formatCompactCount(r.likes)} ♥'
                        '${r.gated ? ' · Gated' : ''}',
                        style: TextStyle(
                          fontSize: 11,
                          color: AnticColors.textMuted,
                        ),
                      ),
                      trailing: AnticButton(
                        label: 'Inspect',
                        variant: AnticButtonVariant.outline,
                        onPressed: () => _inspectHfRepo(r.repoId),
                      ),
                    );
                  },
                ),
                ),
              ),
            ],
            if (_hfFiles.isNotEmpty) ...[
              const SizedBox(height: Gap.md),
              if (_hfMeta != null) ...[
                if (_hfMeta!.capabilityProfile != null &&
                    !_hfMeta!.capabilityProfile!.artifactRole.isStandalone)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InlineMessage.error(
                      'Warning: ${_hfMeta!.capabilityProfile!.artifactRole.label}. '
                      'This repository is not a standalone runnable model.',
                    ),
                  ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    Chip(
                      label: Text(ModelLifecycleStatus.repositoryInspected.label),
                    ),
                    if (_hfMeta!.capabilityProfile != null)
                      Builder(
                        builder: (context) {
                          final cap = _hfMeta!.capabilityProfile!;
                          final isVideo = cap.outputs.contains(
                            ModelOutputModality.video,
                          );
                          final status = !cap.artifactRole.isStandalone
                              ? ModelLifecycleStatus.unsupported
                              : isVideo
                                  ? ModelLifecycleStatus.validationPending
                                  : ModelLifecycleStatus.acquisitionAvailable;
                          return Chip(
                            label: Text(
                              status.label,
                              style: TextStyle(
                                color: status == ModelLifecycleStatus.unsupported
                                    ? AnticColors.danger
                                    : status ==
                                            ModelLifecycleStatus
                                                .validationPending
                                        ? AnticColors.heritageGold
                                        : AnticColors.emerald,
                              ),
                            ),
                          );
                        },
                      ),
                    Chip(
                      label: Text(
                        'Canonical: ${CanonicalModelResolver.resolve(identifier: _hfMeta!.repoId).displayName}',
                      ),
                    ),
                    if (_hfMeta!.capabilityProfile != null)
                      Chip(
                        label: Text(
                          'I/O: ${_hfMeta!.capabilityProfile!.ioSummary}',
                        ),
                      ),
                    if (_hfMeta!.architecture.isNotEmpty)
                      Chip(label: Text('Arch: ${_hfMeta!.architecture}')),
                    if (_hfMeta!.parameterCount.isNotEmpty)
                      Chip(label: Text('Params: ${_hfMeta!.parameterCount}')),
                    if (_hfMeta!.precision.isNotEmpty)
                      Chip(label: Text('Precision: ${_hfMeta!.precision}')),
                    if (_hfMeta!.license.isNotEmpty)
                      Chip(label: Text('License: ${_hfMeta!.license}')),
                    if (_hfMeta!.commitSha.isNotEmpty)
                      Chip(
                        label: Text(
                          'Rev: ${_hfMeta!.commitSha.substring(0, _hfMeta!.commitSha.length.clamp(0, 8))}',
                        ),
                      ),
                    if (_hfMeta!.gated)
                      Chip(
                        label: Text(
                          'Gated repo (HF token required)',
                          style: TextStyle(color: AnticColors.heritageGold),
                        ),
                      ),
                  ],
                ),
                if (_hfMeta!.modelCardExcerpt.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AnticColors.surfaceInput,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AnticColors.hairline),
                    ),
                    child: Text(
                      _hfMeta!.modelCardExcerpt,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                _buildHfWorkflowPlanCard(),
                const SizedBox(height: 6),
              ],
              // ── Complete Model Package Action Card (all HF repos) ──────────
              Builder(
                builder: (context) {
                  final activeRepoId =
                      _hfSelectedRepo ?? _hfQueryCtrl.text.trim();
                  final pkg =
                      ModelAcquisitionService.resolveCompleteModelPackage(
                        _hfFiles,
                        repoId: activeRepoId,
                        revision: _hfRevisionCtrl.text.trim(),
                      );
                  final rt =
                      ref.watch(managedRuntimeStateProvider).asData?.value ??
                      ref.read(managedRuntimeManagerProvider).state;
                  final fit = HardwareMemoryFitEvaluator.evaluate(
                    modelBytes: pkg.totalRequiredBytes,
                    hardware: rt.hardwareProfile,
                    scale: rt.hardwareScale,
                    extraBlockingIssues: _hfExtraBlockingIssues(),
                  );
                  final fitColor = switch (fit.level) {
                    HardwareFitLevel.comfortable => AnticColors.emerald,
                    HardwareFitLevel.tight => AnticColors.heritageGold,
                    HardwareFitLevel.exceedsHardware => AnticColors.danger,
                    HardwareFitLevel.unknown => AnticColors.textMuted,
                  };
                  final destLabel = widget.workspace.deployment ==
                          DeploymentType.local
                      ? 'Local Machine'
                      : 'Remote Server (${widget.workspace.location})';
                  final shardLabel = pkg.isSharded
                      ? '${pkg.shardCount} weight shards'
                      : '${pkg.shardCount} weight file';

                  return Container(
                    key: const ValueKey('hf-complete-package-card'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AnticColors.surfaceRaised,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AnticColors.emerald.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Complete Model Package',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AnticColors.textPrimary,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AnticColors.emerald.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AnticRadii.pill,
                                ),
                                border: Border.all(
                                  color: AnticColors.emerald.withValues(
                                    alpha: 0.45,
                                  ),
                                ),
                              ),
                              child: Text(
                                pkg.packageFormatLabel,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: AnticColors.emerald,
                                ),
                              ),
                            ),
                            if (fit.level != HardwareFitLevel.unknown)
                              Tooltip(
                                message: fit.summary,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: fitColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(
                                      AnticRadii.pill,
                                    ),
                                    border: Border.all(
                                      color: fitColor.withValues(alpha: 0.5),
                                    ),
                                  ),
                                  child: Text(
                                    fit.level.label,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: fitColor,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${pkg.requiredFiles.length} required files ($shardLabel + ${pkg.configAndTokenizerFiles.length + pkg.shardIndexFiles.length} config/tokenizer/index) · Total: ${pkg.formattedTotalSize} · Destination: $destLabel',
                          style: TextStyle(
                            fontSize: 11.2,
                            color: AnticColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            AnticButton(
                              key: const ValueKey('hf-acquire-full-repo-btn'),
                              label:
                                  'Download Complete Model (${pkg.formattedTotalSize})',
                              icon: Icons.download_for_offline_rounded,
                              onPressed: pkg.requiredFiles.isEmpty
                                  ? null
                                  : () => _guardHardwareFitBeforeDownload(
                                        modelLabel: activeRepoId,
                                        modelBytes: pkg.totalRequiredBytes,
                                        extraBlockingIssues:
                                            _hfExtraBlockingIssues(),
                                        onProceed: () => widget.controller
                                            .acquireHuggingFaceRepository(
                                          workspace: widget.workspace,
                                          repoId: activeRepoId,
                                          files: pkg.requiredFiles,
                                          targetDirectory:
                                              _storageDirCtrl.text.trim(),
                                          metadata: _hfMeta,
                                          revision:
                                              _hfRevisionCtrl.text.trim(),
                                          authToken: _hfTokenCtrl.text.trim(),
                                        ),
                                      ),
                            ),
                            AnticButton(
                              key: const ValueKey('hf-open-official-repo-btn'),
                              label: 'Open Official Repository',
                              icon: Icons.open_in_new_rounded,
                              variant: AnticButtonVariant.outline,
                              onPressed: () async {
                                final url = pkg.officialRepoUrl;
                                await Clipboard.setData(
                                  ClipboardData(text: url),
                                );
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Official Hugging Face repository copied: $url',
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),
              // ── Expandable Repository Files (Advanced / Individual Downloads)
              Row(
                children: [
                  InkWell(
                    key: const ValueKey('hf-toggle-repo-files-btn'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => setState(
                      () => _hfShowRepoFiles = !_hfShowRepoFiles,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _hfShowRepoFiles
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 18,
                            color: AnticColors.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Repository Files in ${_hfSelectedRepo ?? ''} (${formatCompactCount(_hfFiles.length)}) — Advanced',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AnticColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (_hfSelectedPaths.isNotEmpty)
                    AnticButton(
                      label: 'Download Selected (${formatCompactCount(_hfSelectedPaths.length)})',
                      icon: Icons.download_rounded,
                      variant: AnticButtonVariant.outline,
                      onPressed: () {
                        final chosen = _hfFiles
                            .where((f) => _hfSelectedPaths.contains(f.path))
                            .toList(growable: false);
                        final chosenBytes = chosen.fold<int>(
                          0,
                          (sum, f) => sum + f.sizeBytes,
                        );
                        _guardHardwareFitBeforeDownload(
                          modelLabel:
                              _hfSelectedRepo ?? _hfQueryCtrl.text.trim(),
                          modelBytes: chosenBytes,
                          extraBlockingIssues: _hfExtraBlockingIssues(),
                          onProceed: () {
                            if (_hfMeta?.hasModelIndex == true ||
                                chosen.length > 1) {
                              widget.controller.acquireHuggingFaceRepository(
                                workspace: widget.workspace,
                                repoId: _hfSelectedRepo ??
                                    _hfQueryCtrl.text.trim(),
                                files: chosen,
                                targetDirectory: _storageDirCtrl.text.trim(),
                                metadata: _hfMeta,
                                revision: _hfRevisionCtrl.text.trim(),
                                authToken: _hfTokenCtrl.text.trim(),
                              );
                            } else {
                              for (final f in chosen) {
                                widget.controller.startArtifactDownload(
                                  workspace: widget.workspace,
                                  source: ModelAcquisitionSource.huggingFace,
                                  repoId: _hfSelectedRepo ??
                                      _hfQueryCtrl.text.trim(),
                                  modelName: f.name,
                                  variant: f.path,
                                  format: f.format,
                                  quantization: f.quantization,
                                  downloadUrl: f.downloadUrl,
                                  targetDirectory: _storageDirCtrl.text.trim(),
                                  totalBytes: f.sizeBytes,
                                  expectedSha256: f.sha256,
                                  revision: _hfRevisionCtrl.text.trim(),
                                  architecture: _hfMeta?.architecture ?? '',
                                  parameterCount:
                                      _hfMeta?.parameterCount ?? '',
                                  license: _hfMeta?.license ?? '',
                                  pipelineTag: _hfMeta?.pipelineTag ?? '',
                                  pipelineClassName:
                                      _hfMeta?.pipelineClassName ?? '',
                                  metadataVerified: _hfMeta?.verified ?? false,
                                  authToken: _hfTokenCtrl.text.trim(),
                                );
                              }
                            }
                            if (mounted) {
                              setState(() => _hfSelectedPaths.clear());
                            }
                          },
                        );
                      },
                    ),
                ],
              ),
              if (_hfShowRepoFiles) ...[
              const SizedBox(height: 6),
              Container(
                height: (_hfFiles.length * 52.0).clamp(64.0, 230.0),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: AnticInfiniteScrollList(
                    pageSize: 25,
                    cacheExtent: 160,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    itemCount: _hfFiles.length,
                  itemBuilder: (context, i) {
                    final f = _hfFiles[i];
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      leading: Checkbox(
                        value: _hfSelectedPaths.contains(f.path),
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            _hfSelectedPaths.add(f.path);
                          } else {
                            _hfSelectedPaths.remove(f.path);
                          }
                        }),
                      ),
                      title: Text(
                        f.path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                      subtitle: Text(
                        '${f.isCompanion ? 'Config / Tokenizer' : f.format.label}'
                        '${f.quantization.isEmpty ? '' : ' · ${f.quantization}'}'
                        ' · ${f.formattedSize}'
                        '${f.sha256.isEmpty ? '' : ' · SHA-256 verified'}',
                        style: TextStyle(
                          fontSize: 11,
                          color: AnticColors.textMuted,
                        ),
                      ),
                      trailing: AnticButton(
                        label: 'Download',
                        icon: Icons.download_rounded,
                        variant: AnticButtonVariant.outline,
                        onPressed: () => _guardHardwareFitBeforeDownload(
                          modelLabel: f.name,
                          modelBytes: f.sizeBytes,
                          extraBlockingIssues: _hfExtraBlockingIssues(),
                          onProceed: () =>
                              widget.controller.startArtifactDownload(
                            workspace: widget.workspace,
                            source: ModelAcquisitionSource.huggingFace,
                            repoId: _hfSelectedRepo ?? _hfQueryCtrl.text.trim(),
                            modelName: f.name,
                            variant: f.path,
                            format: f.format,
                            quantization: f.quantization,
                            downloadUrl: f.downloadUrl,
                            targetDirectory: _storageDirCtrl.text.trim(),
                            totalBytes: f.sizeBytes,
                            expectedSha256: f.sha256,
                            revision: _hfRevisionCtrl.text.trim(),
                            architecture: _hfMeta?.architecture ?? '',
                            parameterCount: _hfMeta?.parameterCount ?? '',
                            license: _hfMeta?.license ?? '',
                            pipelineTag: _hfMeta?.pipelineTag ?? '',
                            pipelineClassName:
                                _hfMeta?.pipelineClassName ?? '',
                            metadataVerified: _hfMeta?.verified ?? false,
                            authToken: _hfTokenCtrl.text.trim(),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                ),
              ),
              ],
            ],
          ],
        );

      case _AcquireMode.ollama:
        final rtHardware = ref
            .watch(managedRuntimeStateProvider)
            .asData
            ?.value
            .hardwareProfile;
        final selectedVar = _ollamaSelectedVariant;
        final advisory = selectedVar == null
            ? null
            : OllamaHardwareAdvisory.evaluate(
                variant: selectedVar,
                availableDiskBytes: _freeDiskBytes,
                hardware: rtHardware,
              );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('ollama-model-input'),
                    controller: _ollamaModelCtrl,
                    onChanged: _onOllamaQueryChanged,
                    onSubmitted: (_) => _searchOllamaCatalog(reset: true),
                    decoration: const InputDecoration(
                      labelText: 'Search Ollama Library or enter model:tag',
                      hintText: 'deepseek, qwen, llama3.2, or deepseek-r1:8b',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                AnticButton(
                  key: const ValueKey('ollama-search-btn'),
                  label: _ollamaModelCtrl.text.trim().contains(':')
                      ? 'Inspect'
                      : 'Search',
                  busy: _ollamaLoading,
                  onPressed: () => _searchOllamaCatalog(reset: true),
                ),
              ],
            ),
            const SizedBox(height: Gap.sm),
            TextField(
              controller: _ollamaEndpointCtrl,
              decoration: InputDecoration(
                labelText: 'Ollama host endpoint',
                hintText: 'http://127.0.0.1:11434',
                suffixIcon: Tooltip(
                  message:
                      'Native Ollama pull (storage managed internally by Ollama).',
                  waitDuration: const Duration(milliseconds: 220),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 15,
                    color: AnticColors.textMuted,
                  ),
                ),
                suffixIconConstraints: const BoxConstraints(
                  minWidth: 28,
                  minHeight: 28,
                ),
              ),
            ),
            const SizedBox(height: Gap.sm),
            HostRuntimeSuiteSection(
              workspaceId: widget.workspace.id,
              deployment: widget.workspace.deployment,
              remoteHostLabel: widget.workspace.location,
              kinds: const [HostRuntimeKind.ollama],
              compact: true,
              onlyShowWhenInactive: true,
              onComponentReady: (_) async {
                if (mounted) {
                  setState(() {
                    _ollamaDaemonReachable = true;
                    _ollamaError = null;
                  });
                }
              },
            ),
            if (_ollamaError != null) ...[
              const SizedBox(height: Gap.sm),
              InlineMessage.error(_ollamaError!),
            ],
            // 1. Live Ollama catalog search results
            if (_ollamaResults.isNotEmpty) ...[
              const SizedBox(height: Gap.md),
              Row(
                children: [
                  Text(
                    'Ollama Library results (${formatCompactCount(_ollamaResults.length)}${_ollamaHasMore ? '+' : ''})',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  if (_ollamaSelectedModel != null)
                    TextButton(
                      onPressed: () => setState(() {
                        _ollamaSelectedModel = null;
                        _ollamaVariants = const [];
                        _ollamaSelectedVariant = null;
                      }),
                      child: const Text(
                        'Clear selection',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                key: const ValueKey('ollama-search-results'),
                height: ((_ollamaResults.length + (_ollamaHasMore ? 1 : 0)) *
                        84.0)
                    .clamp(84.0, 230.0),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: AnticInfiniteScrollList(
                  pageSize: 25,
                  cacheExtent: 180,
                  padding: const EdgeInsets.all(6),
                  itemCount: _ollamaResults.length,
                  externalHasMore: _ollamaHasMore,
                  onLoadMoreExternal: () async {
                    if (!_ollamaHasMore || _ollamaLoadingMore) return false;
                    final before = _ollamaResults.length;
                    await _searchOllamaCatalog(reset: false);
                    return mounted && _ollamaResults.length > before;
                  },
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final item = _ollamaResults[i];
                    final isSelected = _ollamaSelectedModel?.slug == item.slug;
                    return InkWell(
                      key: ValueKey('ollama-result-${item.slug}'),
                      onTap: () => _selectOllamaModel(item),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AnticColors.emerald.withValues(alpha: 0.12)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.name,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: isSelected
                                          ? AnticColors.emerald
                                          : AnticColors.textPrimary,
                                    ),
                                  ),
                                ),
                                if (item.pullCountLabel.isNotEmpty)
                                  Text(
                                    '${item.pullCountLabel} pulls',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AnticColors.textMuted,
                                    ),
                                  ),
                                if (item.tagCount > 0) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    '${formatCompactCount(item.tagCount)} tags',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AnticColors.textMuted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (item.description.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                item.description,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AnticColors.textSecondary,
                                ),
                              ),
                            ],
                            if (item.capabilities.isNotEmpty ||
                                item.parameterSizes.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Wrap(
                                spacing: 5,
                                runSpacing: 4,
                                children: [
                                  for (final c in item.capabilities)
                                    _miniBadge(c, AnticColors.emerald),
                                  for (final s in item.parameterSizes.take(8))
                                    _miniBadge(s, AnticColors.textSecondary),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            // 2. Selected model family -> published variant resolution & pull
            if (_ollamaSelectedModel != null) ...[
              const SizedBox(height: Gap.md),
              Container(
                key: const ValueKey('ollama-variant-panel'),
                padding: const EdgeInsets.all(Gap.md),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AnticColors.emeraldLine),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${_ollamaSelectedModel!.name} — Select Variant',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (_ollamaVariantsLoading)
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          Text(
                            '${_ollamaVariants.length} published tag(s)',
                            style: TextStyle(
                              fontSize: 11,
                              color: AnticColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                    if (!_ollamaVariantsLoading && !_ollamaDaemonReachable) ...[
                      const SizedBox(height: 6),
                      InlineMessage.info(
                        'Ollama daemon at ${_ollamaEndpointCtrl.text.trim()} is not currently reachable. Start Ollama before pulling.',
                      ),
                    ],
                    if (!_ollamaVariantsLoading && _ollamaVariants.isEmpty) ...[
                      const SizedBox(height: 6),
                      InlineMessage.info(
                        'No published tags were found for "${_ollamaSelectedModel!.name}".',
                      ),
                    ],
                    if (_ollamaVariants.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        height: (_ollamaVariants.length * 56.0)
                            .clamp(56.0, 190.0),
                        child: AnticInfiniteScrollList(
                          pageSize: 25,
                          cacheExtent: 160,
                          itemCount: _ollamaVariants.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, idx) {
                            final v = _ollamaVariants[idx];
                            final active =
                                _ollamaSelectedVariant?.fullTag == v.fullTag;
                            return InkWell(
                              key: ValueKey('ollama-variant-${v.fullTag}'),
                              onTap: () =>
                                  setState(() => _ollamaSelectedVariant = v),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                color: active
                                    ? AnticColors.emerald.withValues(
                                        alpha: 0.14,
                                      )
                                    : Colors.transparent,
                                child: Row(
                                  children: [
                                    Icon(
                                      active
                                          ? Icons.radio_button_checked_rounded
                                          : Icons.radio_button_off_rounded,
                                      size: 16,
                                      color: active
                                          ? AnticColors.emerald
                                          : AnticColors.textMuted,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            v.fullTag,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: active
                                                  ? FontWeight.w600
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                          Text(
                                            [
                                              v.formattedSize,
                                              if (v.quantization.isNotEmpty)
                                                v.quantization,
                                              if (v.contextWindow.isNotEmpty)
                                                '${v.contextWindow} ctx',
                                              if (v.inputModality.isNotEmpty)
                                                v.inputModality,
                                              if (v.alreadyInstalled)
                                                'Already in Ollama',
                                            ].join(' · '),
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: AnticColors.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    if (selectedVar != null) ...[
                      if (advisory != null && advisory.hasWarnings) ...[
                        const SizedBox(height: 8),
                        for (final w in advisory.warnings)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: InlineMessage.info(w),
                          ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Resolved pull tag: ${selectedVar.fullTag}'
                              '${selectedVar.sizeLabel.isNotEmpty ? ' (${selectedVar.sizeLabel})' : ''}',
                              style: TextStyle(
                                fontSize: 12,
                                color: AnticColors.textSecondary,
                              ),
                            ),
                          ),
                          AnticButton(
                            key: const ValueKey('ollama-pull-selected-btn'),
                            label: selectedVar.alreadyInstalled
                                ? 'Sync & Register'
                                : 'Pull ${selectedVar.tag}',
                            icon: Icons.download_rounded,
                            onPressed: () => _guardHardwareFitBeforeDownload(
                              modelLabel: selectedVar.fullTag,
                              modelBytes: selectedVar.alreadyInstalled
                                  ? 0
                                  : selectedVar.sizeBytes,
                              onProceed: () =>
                                  widget.controller.startOllamaPull(
                                workspace: widget.workspace,
                                endpointUrl: _ollamaEndpointCtrl.text.trim(),
                                modelIdentifier: selectedVar.fullTag,
                                quantization: selectedVar.quantization,
                                expectedBytes: selectedVar.sizeBytes,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
            // 3. Direct exact-tag inspection fallback (e.g. user entered `llama3.2:3b`)
            if (_ollamaInspection != null) ...[
              const SizedBox(height: Gap.md),
              if (_ollamaInspection!.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: Gap.sm),
                  child: _ollamaInspection!.endpointReachable
                      ? InlineMessage.info(_ollamaInspection!.note)
                      : InlineMessage.error(_ollamaInspection!.note),
                ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  Chip(label: Text('Model: ${_ollamaInspection!.modelName}')),
                  if (_ollamaInspection!.architecture.isNotEmpty)
                    Chip(
                      label: Text('Arch: ${_ollamaInspection!.architecture}'),
                    ),
                  if (_ollamaInspection!.parameterCount.isNotEmpty)
                    Chip(
                      label: Text(
                        'Params: ${_ollamaInspection!.parameterCount}',
                      ),
                    ),
                  const Chip(label: Text('Storage: Ollama-managed')),
                ],
              ),
              const SizedBox(height: Gap.sm),
              for (final v in _ollamaInspection!.variants)
                Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      v.fullTag,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    subtitle: Text(
                      '${v.formattedSize}'
                      '${v.quantization.isEmpty ? '' : ' · ${v.quantization}'}'
                      '${v.alreadyInstalled ? ' · Already in Ollama' : ''}'
                      '${v.digest.isNotEmpty ? ' · ${v.digest.substring(0, v.digest.length.clamp(0, 19))}' : ''}',
                    ),
                    trailing: AnticButton(
                      label: v.alreadyInstalled ? 'Sync & Register' : 'Pull',
                      icon: Icons.download_rounded,
                      variant: AnticButtonVariant.outline,
                      onPressed: () => _guardHardwareFitBeforeDownload(
                        modelLabel: v.fullTag,
                        modelBytes: v.alreadyInstalled ? 0 : v.sizeBytes,
                        onProceed: () => widget.controller.startOllamaPull(
                          workspace: widget.workspace,
                          endpointUrl: _ollamaInspection!.endpointUrl,
                          modelIdentifier: v.fullTag,
                          architecture: _ollamaInspection!.architecture,
                          parameterCount: _ollamaInspection!.parameterCount,
                          quantization: v.quantization,
                          expectedBytes: v.sizeBytes,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ],
        );

      case _AcquireMode.directUrl:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _directUrlCtrl,
              decoration: const InputDecoration(
                labelText: 'Direct downloadable artifact URL',
                hintText: 'https://example.com/models/model-Q4_K_M.gguf',
              ),
            ),
            const SizedBox(height: Gap.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _directNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Model filename / label',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: TextField(
                    controller: _directShaCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Expected SHA-256 (optional)',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                AnticButton(
                  label: 'Download',
                  icon: Icons.download_rounded,
                  onPressed: () async {
                    final url = _directUrlCtrl.text.trim();
                    if (url.isEmpty) return;
                    final fallbackName =
                        Uri.tryParse(url)?.pathSegments.lastOrNull ?? 'model.gguf';
                    final name = _directNameCtrl.text.trim().isEmpty
                        ? fallbackName
                        : _directNameCtrl.text.trim();
                    try {
                      setState(() => _directUrlError = null);
                      await widget.controller.startArtifactDownload(
                        workspace: widget.workspace,
                        source: ModelAcquisitionSource.directUrl,
                        repoId: url,
                        modelName: name,
                        variant: name,
                        format: ModelFormat.inferFromFilename(name),
                        quantization: '',
                        downloadUrl: url,
                        targetDirectory: _storageDirCtrl.text.trim(),
                        expectedSha256: _directShaCtrl.text.trim(),
                      );
                    } catch (e) {
                      if (mounted) {
                        setState(
                          () => _directUrlError =
                              e.toString().replaceFirst('Exception: ', ''),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
            if (_directUrlError != null) ...[
              const SizedBox(height: Gap.sm),
              InlineMessage.error(_directUrlError!),
            ],
          ],
        );

      case _AcquireMode.localImport:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!isLocalWs)
              const InlineMessage.info(
                'Local file import is only available on Local workspaces so self-hosted workspaces do not register client-side file paths.',
              )
            else ...[
              Wrap(
                spacing: Gap.sm,
                runSpacing: Gap.sm,
                children: [
                  AnticButton(
                    key: const ValueKey('models-local-import-btn'),
                    label: 'Import Model Files',
                    icon: Icons.upload_file_rounded,
                    onPressed: _extractingArchive
                        ? null
                        : () async {
                            final files = await ref
                                .read(nativeFilePickerProvider)
                                .pickFiles(
                                  allowMultiple: true,
                                  allowedExtensions: const [
                                    'gguf',
                                    'safetensors',
                                    'onnx',
                                    'bin',
                                    'pt',
                                    'pth',
                                    'ckpt',
                                    'json',
                                    'zip',
                                    'tar',
                                    'gz',
                                    'tgz',
                                  ],
                                );
                            if (files.isEmpty) return;
                            try {
                              final results = await widget.controller
                                  .registerLocalImport(
                                    workspace: widget.workspace,
                                    files: files,
                                    archiveExtractRoot: _storageDirCtrl.text
                                        .trim(),
                                  );
                              if (mounted) {
                                final warnings = [
                                  for (final r in results) ...r.warnings,
                                ];
                                setState(() {
                                  _importIsError = false;
                                  _importNotice = warnings.isEmpty
                                      ? 'Registered ${results.length} logical model(s) from ${files.length} file(s).'
                                      : 'Registered ${results.length} item(s) with notes: ${warnings.join(' ')}';
                                });
                              }
                            } catch (e) {
                              if (mounted) {
                                setState(() {
                                  _importIsError = true;
                                  _importNotice = e.toString().replaceFirst(
                                    'Exception: ',
                                    '',
                                  );
                                });
                              }
                            }
                          },
                  ),
                  AnticButton(
                    key: const ValueKey('models-local-folder-btn'),
                    label: 'Import Model Folder',
                    icon: Icons.folder_open_rounded,
                    variant: AnticButtonVariant.outline,
                    onPressed: _extractingArchive
                        ? null
                        : () async {
                            final dir = await ref
                                .read(nativeFilePickerProvider)
                                .pickDirectory(
                                  initialDirectory: _storageDirCtrl.text,
                                );
                            if (dir == null) return;
                            try {
                              final info = await widget.controller
                                  .registerLocalDirectoryImport(
                                    workspace: widget.workspace,
                                    dirPath: dir,
                                  );
                              if (mounted) {
                                setState(() {
                                  _importIsError = false;
                                  _importNotice = info.warnings.isEmpty
                                      ? 'Imported "${info.name}" (${info.primaryFormat.label} · ${info.weightFiles.length} weight(s), ${info.companionFiles.length} companion file(s)).'
                                      : 'Imported "${info.name}" (${info.primaryFormat.label}) with notes: ${info.warnings.join(' ')}';
                                });
                              }
                            } catch (e) {
                              if (mounted) {
                                setState(() {
                                  _importIsError = true;
                                  _importNotice = e.toString().replaceFirst(
                                    'Exception: ',
                                    '',
                                  );
                                });
                              }
                            }
                          },
                  ),
                  AnticButton(
                    key: const ValueKey('models-local-archive-btn'),
                    label: 'Import Archive (.zip / .tar.gz)',
                    icon: Icons.archive_outlined,
                    variant: AnticButtonVariant.outline,
                    onPressed: _extractingArchive
                        ? null
                        : () async {
                            final files = await ref
                                .read(nativeFilePickerProvider)
                                .pickFiles(
                                  allowMultiple: false,
                                  allowedExtensions: const [
                                    'zip',
                                    'tar',
                                    'gz',
                                    'tgz',
                                  ],
                                );
                            if (files.isEmpty) return;
                            final cancel = CancelToken();
                            setState(() {
                              _extractingArchive = true;
                              _archiveProgress = 0.05;
                              _archiveStage = 'Preparing archive extraction…';
                              _archiveCancel = cancel;
                              _importNotice = null;
                            });
                            try {
                              final info = await widget.controller
                                  .registerLocalArchiveImport(
                                    workspace: widget.workspace,
                                    archivePath: files.first.path,
                                    targetModelsRoot: _storageDirCtrl.text
                                        .trim(),
                                    cancelToken: cancel,
                                    onProgress: (stage, prog) {
                                      if (!mounted) return;
                                      setState(() {
                                        _archiveStage = stage;
                                        _archiveProgress = prog;
                                      });
                                    },
                                  );
                              if (mounted) {
                                setState(() {
                                  _extractingArchive = false;
                                  _archiveCancel = null;
                                  _importIsError = false;
                                  _importNotice = info.warnings.isEmpty
                                      ? 'Extracted & registered "${info.name}" (${info.primaryFormat.label} · ${info.weightFiles.length} weight(s)).'
                                      : 'Extracted "${info.name}" with notes: ${info.warnings.join(' ')}';
                                });
                              }
                            } catch (e) {
                              if (mounted) {
                                setState(() {
                                  _extractingArchive = false;
                                  _archiveCancel = null;
                                  _importIsError = true;
                                  _importNotice = e.toString().replaceFirst(
                                    'Exception: ',
                                    '',
                                  );
                                });
                              }
                            }
                          },
                  ),
                ],
              ),
              if (_extractingArchive) ...[
                const SizedBox(height: Gap.sm),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _archiveStage,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AnticColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: _archiveProgress.clamp(0.0, 1.0),
                              minHeight: 5,
                              color: AnticColors.emerald,
                              backgroundColor: AnticColors.hairline,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    TextButton(
                      onPressed: () => _archiveCancel?.cancel('User cancelled'),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              ],
              if (_importNotice != null) ...[
                const SizedBox(height: Gap.sm),
                _importIsError
                    ? InlineMessage.error(_importNotice!)
                    : InlineMessage.info(_importNotice!),
              ],
            ],
          ],
        );
    }
  }

  Future<void> _showModelDetailsDialog(WorkspaceModel model) async {
    final renameCtrl = TextEditingController(text: model.name);
    List<String> manifest = const [];
    try {
      final decoded = jsonDecode(model.manifestJson);
      if (decoded is List) {
        manifest = decoded.map((e) => e.toString()).toList(growable: false);
      }
    } catch (_) {}

    await showDialog<void>(
      context: context,
      barrierColor: AnticColors.barrier,
      builder: (ctx) => Dialog(
        backgroundColor: AnticColors.obsidian,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AnticRadii.panel),
          side: BorderSide(color: AnticColors.emeraldLine),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 580),
          child: Padding(
            padding: const EdgeInsets.all(Gap.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        model.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const Divider(height: 1),
                const SizedBox(height: Gap.sm),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: renameCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Display name',
                                ),
                              ),
                            ),
                            const SizedBox(width: Gap.sm),
                            AnticButton(
                              label: 'Rename',
                              variant: AnticButtonVariant.outline,
                              onPressed: () async {
                                await widget.controller.renameModel(
                                  model,
                                  renameCtrl.text,
                                );
                                if (ctx.mounted) Navigator.of(ctx).pop();
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: Gap.md),
                        _metaRow('Identifier', model.modelIdentifier),
                        _metaRow('Category', model.category.label),
                        _metaRow('Source', model.source.label),
                        if (model.sourceRepo.isNotEmpty)
                          _metaRow('Repository', model.sourceRepo),
                        if (model.revision.isNotEmpty)
                          _metaRow('Revision', model.revision),
                        _metaRow(
                          'Architecture',
                          model.architecture.isEmpty
                              ? 'Unavailable'
                              : '${model.architecture}${model.metadataVerified ? ' (verified)' : ' (inferred)'}',
                        ),
                        if (model.parameterCount.isNotEmpty)
                          _metaRow('Parameters', model.parameterCount),
                        if (model.license.isNotEmpty)
                          _metaRow('License', model.license),
                        _metaRow(
                          'Format',
                          '${model.format.label}${model.quantization.isEmpty ? '' : ' · ${model.quantization}'}',
                        ),
                        _metaRow('Size', model.formattedSize),
                        if (model.localPath.isNotEmpty)
                          _metaRow('Host path', model.localPath),
                        if (model.checksumSha256.isNotEmpty)
                          _metaRow('SHA-256', model.checksumSha256),
                        _metaRow('Validation', model.validationStatus),
                        if (model.validationNotes.isNotEmpty)
                          _metaRow('Notes', model.validationNotes),
                        const SizedBox(height: Gap.sm),
                        const Divider(height: 1),
                        const SizedBox(height: Gap.sm),
                        _buildInferenceEngineSelector(ctx, model),
                        if (manifest.isNotEmpty) ...[
                          const SizedBox(height: Gap.sm),
                          Text(
                            'File Manifest (${formatCompactCount(manifest.length)}):',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AnticColors.textSecondary,
                            ),
                          ),
                          for (final f in manifest.take(12))
                            Text(
                              '• $f',
                              style: TextStyle(
                                fontSize: 11,
                                color: AnticColors.textMuted,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Gap.md),
                Wrap(
                  spacing: Gap.sm,
                  runSpacing: Gap.sm,
                  alignment: WrapAlignment.end,
                  children: [
                    AnticButton(
                      label: 'Unregister (Keep Files)',
                      variant: AnticButtonVariant.outline,
                      onPressed: () async {
                        await widget.controller.deleteModel(model.id);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                    ),
                    if (model.localPath.isNotEmpty)
                      AnticButton(
                        label: 'Delete Files & Unregister',
                        variant: AnticButtonVariant.ghost,
                        onPressed: () async {
                          final ok = await confirmAnticDelete(
                            ctx,
                            title: 'Delete Model & Files?',
                            message:
                                'Delete "${model.name}" from this workspace and remove its files from disk (kept only if another workspace still references them)?',
                            confirmLabel: 'Delete',
                          );
                          if (!ok) return;
                          final msg = await widget.controller
                              .deleteModelAndFiles(model);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (mounted) {
                            setState(() {
                              _importIsError = false;
                              _importNotice = msg;
                            });
                          }
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    renameCtrl.dispose();
  }

  Widget _buildInferenceEngineSelector(
    BuildContext dialogCtx,
    WorkspaceModel model,
  ) {
    return Consumer(
      builder: (context, ref, _) {
        final hub = ref.watch(modelHubControllerProvider(widget.workspace.id));
        final liveModel =
            hub.models.where((m) => m.id == model.id).firstOrNull ?? model;
        return InferenceEngineConfigPanel(
          model: liveModel,
          providers: hub.providers,
          controller: widget.controller,
        );
      },
    );
  }

  Widget _metaRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: TextStyle(fontSize: 11.5, color: AnticColors.textMuted),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(fontSize: 11.5, color: AnticColors.textPrimary),
          ),
        ),
      ],
    ),
  );
}

class _DownloadTaskTile extends StatelessWidget {
  const _DownloadTaskTile({
    required this.task,
    required this.onPause,
    required this.onCancel,
    required this.onRetry,
    this.onDismiss,
  });

  final ModelDownloadTask task;
  final VoidCallback onPause;
  final VoidCallback onCancel;
  final VoidCallback onRetry;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final speedMb = task.speedBytesPerSec / (1024 * 1024);
    final eta = task.etaSeconds;
    final pct = task.progress != null ? (task.progress! * 100).round() : null;
    String fmtSz(int b) {
      if (b <= 0) return '';
      if (b >= 1024 * 1024 * 1024) {
        return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
      }
      return '${(b / (1024 * 1024)).toStringAsFixed(0)} MB';
    }

    String fmtEta(int totalSeconds) {
      final secs = totalSeconds < 0 ? 0 : totalSeconds;
      final days = secs ~/ 86400;
      final hours = (secs % 86400) ~/ 3600;
      final minutes = (secs % 3600) ~/ 60;
      final seconds = secs % 60;
      final parts = <String>[
        if (days > 0) '${days}d',
        if (hours > 0 || days > 0) '${hours}h',
        if (minutes > 0 || hours > 0 || days > 0) '${minutes}m',
        '${seconds}s',
      ];
      return parts.join(' ');
    }

    final sizeSummary = task.totalBytes > 0
        ? '${fmtSz(task.downloadedBytes)} / ${fmtSz(task.totalBytes)}'
        : (task.downloadedBytes > 0 ? fmtSz(task.downloadedBytes) : '');

    return Container(
      margin: const EdgeInsets.only(bottom: Gap.sm),
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${task.modelName} (${task.source.label})',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (pct != null &&
                  (task.status.isActive ||
                      task.status == DownloadStatus.paused)) ...[
                Text(
                  '$pct%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.emerald,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                task.status.label,
                style: TextStyle(
                  fontSize: 11.5,
                  color: task.status == DownloadStatus.failed
                      ? AnticColors.danger
                      : task.status == DownloadStatus.completed
                      ? AnticColors.emerald
                      : AnticColors.heritageGold,
                ),
              ),
              if (task.status.isActive) ...[
                const SizedBox(width: 6),
                IconButton(
                  key: ValueKey('download-pause-${task.id}'),
                  tooltip: 'Pause download',
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.all(4),
                  icon: Icon(
                    Icons.pause_circle_outline_rounded,
                    size: 18,
                    color: AnticColors.heritageGold,
                  ),
                  onPressed: onPause,
                ),
                const SizedBox(width: 4),
                IconButton(
                  key: ValueKey('download-cancel-${task.id}'),
                  tooltip: 'Cancel download',
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.all(4),
                  icon: Icon(
                    Icons.cancel_outlined,
                    size: 18,
                    color: AnticColors.danger,
                  ),
                  onPressed: onCancel,
                ),
              ] else if (task.status == DownloadStatus.paused ||
                  task.status == DownloadStatus.failed ||
                  task.status == DownloadStatus.cancelled) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: onRetry,
                  child: Text(
                    task.status == DownloadStatus.paused || task.canResume
                        ? 'Resume'
                        : 'Retry',
                  ),
                ),
                if (onDismiss != null)
                  IconButton(
                    tooltip: 'Dismiss',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: AnticColors.textMuted,
                    ),
                    onPressed: onDismiss,
                  ),
              ],
            ],
          ),
          if (task.status == DownloadStatus.paused) ...[
            if (task.progress != null) ...[
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: task.progress,
                  minHeight: 6,
                ),
              ),
            ],
            if (task.statusDetail.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '${task.statusDetail}${sizeSummary.isEmpty ? '' : ' · $sizeSummary'}',
                style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
              ),
            ],
          ],
          if (task.status.isActive) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: task.progress,
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${task.statusDetail}'
              '${sizeSummary.isEmpty ? '' : ' · $sizeSummary'}'
              '${speedMb > 0.05 ? ' · ${speedMb.toStringAsFixed(1)} MB/s' : ''}'
              '${eta != null ? ' · ETA ${fmtEta(eta)}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (task.errorMessage != null) ...[
            const SizedBox(height: 6),
            InlineMessage.error(task.errorMessage!),
          ],
        ],
      ),
    );
  }
}

class _RegisteredModelTile extends StatelessWidget {
  const _RegisteredModelTile({
    required this.model,
    this.canonicalLabel,
    this.showModelCosts = false,
    required this.onPrompt,
    required this.onConfigureEngine,
    required this.onEdit,
    required this.onInspect,
    required this.onDelete,
  });

  final WorkspaceModel model;
  final String? canonicalLabel;
  final bool showModelCosts;
  final VoidCallback onPrompt;
  final VoidCallback onConfigureEngine;
  final VoidCallback onEdit;
  final VoidCallback onInspect;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final capProfile = ModelCapabilityClassifier.classify(
      repoOrIdentifier:
          model.sourceRepo.isNotEmpty ? model.sourceRepo : model.modelIdentifier,
      architecture: model.architecture,
    );
    final modelSpec = ModelSpecificationResolver.resolve(model);
    final badgeColor = switch (model.category) {
      ModelCategory.remoteApi => AnticColors.heritageGold,
      ModelCategory.localArtifact => AnticColors.emerald,
      ModelCategory.endpointExposed => AnticColors.softEmerald,
    };

    return InkWell(
      onTap: onPrompt,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AnticColors.surfaceInput,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AnticColors.hairline),
        ),
        child: Row(
          children: [
            Icon(
              model.category == ModelCategory.remoteApi
                  ? Icons.cloud_outlined
                  : Icons.memory_rounded,
              size: 18,
              color: badgeColor,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          model.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AnticRadii.pill),
                          border: Border.all(
                            color: badgeColor.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          model.category.label,
                          style: TextStyle(fontSize: 10, color: badgeColor),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InferenceStatusBadge(status: model.inferenceStatus),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${canonicalLabel != null && canonicalLabel!.toLowerCase() != model.name.toLowerCase() ? '$canonicalLabel · ' : ''}'
                    '${capProfile.ioSummary} · ${model.format.label}'
                    '${model.quantization.isEmpty ? '' : ' · ${model.quantization}'}'
                    ' · ${model.source.label}'
                    '${model.sizeBytes != null ? ' · ${model.formattedSize}' : ''}'
                    '${model.localPath.isNotEmpty ? ' · ${model.localPath}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Prompt model in Playground',
              icon: Icon(
                Icons.chat_bubble_outline_rounded,
                size: 16,
                color: AnticColors.emerald,
              ),
              onPressed: onPrompt,
            ),
            IconButton(
              key: ValueKey('configure-engine-${model.id}'),
              tooltip: 'Configure inference engine',
              icon: Icon(
                Icons.tune_rounded,
                size: 16,
                color: model.inferenceStatus == InferenceConfigStatus.ready
                    ? AnticColors.emerald
                    : AnticColors.heritageGold,
              ),
              onPressed: onConfigureEngine,
            ),
            IconButton(
              key: ValueKey('edit-model-${model.id}'),
              tooltip: 'Edit model settings & relocate files',
              icon: Icon(
                Icons.edit_outlined,
                size: 16,
                color: AnticColors.textSecondary,
              ),
              onPressed: onEdit,
            ),
            if (showModelCosts)
              IconButton(
                key: ValueKey('registry-model-usage-${model.id}'),
                tooltip: 'Model costs & provider usage',
                icon: Icon(
                  Icons.bar_chart_rounded,
                  size: 17,
                  color: AnticColors.heritageGold,
                ),
                onPressed: () => showModelUsagePopover(
                  context,
                  workspaceId: model.workspaceId,
                  model: model,
                ),
              ),
            IconButton(
              key: ValueKey('registry-model-info-${model.id}'),
              tooltip: modelSpec.shortHoverSummary,
              icon: Icon(
                Icons.info_outline_rounded,
                size: 17,
                color: AnticColors.emerald,
              ),
              onPressed: () => showModelInfoPanel(context, model: model),
            ),
            IconButton(
              tooltip: 'Inspect provenance & manage files',
              icon: Icon(
                Icons.folder_open_outlined,
                size: 16,
                color: AnticColors.textSecondary,
              ),
              onPressed: onInspect,
            ),
            IconButton(
              tooltip: 'Delete model & disk files',
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 17,
                color: AnticColors.danger,
              ),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
