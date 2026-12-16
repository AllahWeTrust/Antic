import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../domain/media/media_generation.dart';
import '../../domain/model/canonical_model.dart';
import '../../domain/model/inference_compatibility.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_blob_store.dart';
import '../../domain/model/model_capabilities.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_repository.dart';
import '../../domain/model/model_types.dart';
import '../../domain/model/universal_connector.dart';
import '../../domain/platform/native_file_picker.dart';
import '../../domain/playground/playground_tools.dart';
import '../../domain/runtime/managed_runtime.dart';
import '../../domain/runtime/model_compatibility_registry.dart';
import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/workspace.dart';
import '../../infrastructure/media/comfyui_adapter.dart';
import '../../infrastructure/model/attachment_processor.dart';
import '../../infrastructure/model/model_acquisition_service.dart';
import '../../infrastructure/model/model_provider_gateway.dart';
import '../../infrastructure/playground/playground_tool_executor.dart';
import '../providers.dart';

/// Image-generation parameters supplied from Model Playground chat controls
/// when an image-generation model is active.
class PlaygroundImageParams {
  const PlaygroundImageParams({
    this.negativePrompt = '',
    this.width = 1024,
    this.height = 1024,
    this.steps = 8,
    this.cfgScale = 0.0,
    this.seed,
    this.batchSize = 1,
    this.denoiseStrength = 0.75,
    this.supportsNegativePrompt = true,
  });

  final String negativePrompt;
  final int width;
  final int height;
  final int steps;
  final double cfgScale;
  final int? seed;
  final int batchSize;
  final double denoiseStrength;
  final bool supportsNegativePrompt;
}

class ModelHubState {
  const ModelHubState({
    required this.workspaceId,
    this.providers = const [],
    this.models = const [],
    this.downloads = const [],
    this.playgroundConversations = const [],
    this.activePlaygroundConvId,
    this.activePlaygroundMessages = const [],
    this.sendingPlaygroundConvIds = const {},
    this.unreadPlaygroundConvIds = const {},
    this.streamingTextByConv = const {},
    this.streamingReasoningByConv = const {},
    this.liveToolTimelineByConv = const {},
    this.playgroundError,
    this.pendingInferenceConfigModelId,
    this.toolPolicy = const PlaygroundToolPermissionPolicy(),
    this.pendingApproval,
    this.generatedMedia = const [],
    this.mediaProgress,
    this.isGeneratingMedia = false,
    this.mediaError,
    this.isLoading = true,
  });

  final String workspaceId;
  final List<ProviderConnection> providers;
  final List<WorkspaceModel> models;
  final List<ModelDownloadTask> downloads;
  final List<ModelPlaygroundConversation> playgroundConversations;
  final String? activePlaygroundConvId;
  final List<ModelPlaygroundMessage> activePlaygroundMessages;
  final Set<String> sendingPlaygroundConvIds;
  final Set<String> unreadPlaygroundConvIds;
  final Map<String, String> streamingTextByConv;
  final Map<String, String> streamingReasoningByConv;
  final Map<String, List<PlaygroundToolExecutionRecord>> liveToolTimelineByConv;
  final String? playgroundError;
  final String? pendingInferenceConfigModelId;
  final PlaygroundToolPermissionPolicy toolPolicy;
  final ToolApprovalRequest? pendingApproval;
  final List<GeneratedMediaItem> generatedMedia;
  final MediaGenerationProgress? mediaProgress;
  final bool isGeneratingMedia;
  final String? mediaError;
  final bool isLoading;

  bool get isSendingPlayground =>
      activePlaygroundConvId != null &&
      sendingPlaygroundConvIds.contains(activePlaygroundConvId);

  String get streamingPlaygroundText => activePlaygroundConvId == null
      ? ''
      : (streamingTextByConv[activePlaygroundConvId] ?? '');

  String get streamingPlaygroundReasoning => activePlaygroundConvId == null
      ? ''
      : (streamingReasoningByConv[activePlaygroundConvId] ?? '');

  List<PlaygroundToolExecutionRecord> get liveToolTimeline =>
      activePlaygroundConvId == null
          ? const []
          : (liveToolTimelineByConv[activePlaygroundConvId] ?? const []);

  ModelHubState copyWith({
    List<ProviderConnection>? providers,
    List<WorkspaceModel>? models,
    List<ModelDownloadTask>? downloads,
    List<ModelPlaygroundConversation>? playgroundConversations,
    String? Function()? activePlaygroundConvId,
    List<ModelPlaygroundMessage>? activePlaygroundMessages,
    Set<String>? sendingPlaygroundConvIds,
    Set<String>? unreadPlaygroundConvIds,
    Map<String, String>? streamingTextByConv,
    Map<String, String>? streamingReasoningByConv,
    Map<String, List<PlaygroundToolExecutionRecord>>? liveToolTimelineByConv,
    String? Function()? playgroundError,
    String? Function()? pendingInferenceConfigModelId,
    PlaygroundToolPermissionPolicy? toolPolicy,
    ToolApprovalRequest? Function()? pendingApproval,
    List<GeneratedMediaItem>? generatedMedia,
    MediaGenerationProgress? Function()? mediaProgress,
    bool? isGeneratingMedia,
    String? Function()? mediaError,
    bool? isLoading,
  }) => ModelHubState(
    workspaceId: workspaceId,
    providers: providers ?? this.providers,
    models: models ?? this.models,
    downloads: downloads ?? this.downloads,
    playgroundConversations:
        playgroundConversations ?? this.playgroundConversations,
    activePlaygroundConvId: activePlaygroundConvId != null
        ? activePlaygroundConvId()
        : this.activePlaygroundConvId,
    activePlaygroundMessages:
        activePlaygroundMessages ?? this.activePlaygroundMessages,
    sendingPlaygroundConvIds:
        sendingPlaygroundConvIds ?? this.sendingPlaygroundConvIds,
    unreadPlaygroundConvIds:
        unreadPlaygroundConvIds ?? this.unreadPlaygroundConvIds,
    streamingTextByConv: streamingTextByConv ?? this.streamingTextByConv,
    streamingReasoningByConv:
        streamingReasoningByConv ?? this.streamingReasoningByConv,
    liveToolTimelineByConv:
        liveToolTimelineByConv ?? this.liveToolTimelineByConv,
    playgroundError: playgroundError != null
        ? playgroundError()
        : this.playgroundError,
    pendingInferenceConfigModelId: pendingInferenceConfigModelId != null
        ? pendingInferenceConfigModelId()
        : this.pendingInferenceConfigModelId,
    toolPolicy: toolPolicy ?? this.toolPolicy,
    pendingApproval: pendingApproval != null
        ? pendingApproval()
        : this.pendingApproval,
    generatedMedia: generatedMedia ?? this.generatedMedia,
    mediaProgress: mediaProgress != null ? mediaProgress() : this.mediaProgress,
    isGeneratingMedia: isGeneratingMedia ?? this.isGeneratingMedia,
    mediaError: mediaError != null ? mediaError() : this.mediaError,
    isLoading: isLoading ?? this.isLoading,
  );
}

/// Workspace-scoped controller for Model Hub, Provider Connections,
/// Model Downloads, and Model Playground (strictly separate from Agent Studio).
class ModelHubController extends Notifier<ModelHubState> {
  ModelHubController(this.workspaceId);

  final String workspaceId;
  static const _uuid = Uuid();
  static const int _maxConcurrentDownloads = 2;
  final Set<String> _activeDownloadIds = {};
  final List<Future<void> Function()> _downloadQueue = [];
  final Map<String, CancelToken> _playgroundCancels = {};
  CancelToken? _mediaCancel;
  final Map<String, CancelToken> _activeInferenceTests = {};

  void _enqueueDownload(String taskId, Future<void> Function() run) {
    Future<void> wrapped() async {
      _activeDownloadIds.add(taskId);
      try {
        await run();
      } finally {
        _activeDownloadIds.remove(taskId);
        if (_downloadQueue.isNotEmpty &&
            _activeDownloadIds.length < _maxConcurrentDownloads) {
          final next = _downloadQueue.removeAt(0);
          unawaited(next());
        }
      }
    }

    if (_activeDownloadIds.length < _maxConcurrentDownloads) {
      unawaited(wrapped());
    } else {
      _downloadQueue.add(wrapped);
    }
  }

  ModelRepository get _repo => ref.read(modelRepositoryProvider);
  ModelAcquisitionService get _acq => ref.read(modelAcquisitionServiceProvider);
  ModelProviderGateway get _gateway => ref.read(modelProviderGatewayProvider);

  @override
  ModelHubState build() {
    Future.microtask(_load);
    return ModelHubState(workspaceId: workspaceId);
  }

  Future<void> _load() async {
    var providers = await _repo.listProviders(workspaceId);
    var models = await _repo.listModels(workspaceId);

    // Ensure any Ollama-acquired model is linked to its Ollama runtime
    // connection and has accurate metadata (healing models pulled before
    // automatic Ollama engine linking), and heal any stale in-progress
    // testing/loading status left behind by a previous interrupted session.
    var healed = false;
    for (final m in models) {
      if ((m.inferenceStatus == InferenceConfigStatus.testing ||
              m.inferenceStatus == InferenceConfigStatus.loading) &&
          !_activeInferenceTests.containsKey(m.id)) {
        await _repo.saveModel(
          m.copyWith(
            inferenceStatus: InferenceConfigStatus.configurationRequired,
            inferenceNotes:
                'Previous inference test was interrupted. Click Test Inference to retry.',
          ),
        );
        healed = true;
        continue;
      }
      if (m.format == ModelFormat.ollamaBlob &&
          m.source == ModelAcquisitionSource.ollamaLibrary &&
          m.providerConnectionId == null) {
        final ep = _extractOllamaEndpoint(m.localPath);
        final conn = await _ensureOllamaConnection(ep, existing: providers);
        final info = await _acq.fetchOllamaInstalledModelInfo(
          ep,
          m.modelIdentifier,
        );
        final realSize = info.sizeBytes ??
            ((m.sizeBytes != null && m.sizeBytes! >= 100 * 1024)
                ? m.sizeBytes
                : null);
        await _repo.saveModel(
          m.copyWith(
            providerConnectionId: () => conn.id,
            sizeBytes: realSize,
            quantization: info.quantization.isNotEmpty
                ? info.quantization
                : m.quantization,
            architecture: info.architecture.isNotEmpty
                ? info.architecture
                : m.architecture,
            parameterCount: info.parameterCount.isNotEmpty
                ? info.parameterCount
                : m.parameterCount,
            metadataVerified: info.sizeBytes != null || m.metadataVerified,
            inferenceStatus: m.inferenceStatus == InferenceConfigStatus.ready
                ? InferenceConfigStatus.ready
                : InferenceConfigStatus.configurationRequired,
            inferenceNotes:
                'Ollama runtime preselected at $ep. Run Test Inference to verify readiness.',
            validationNotes:
                'Acquired via Ollama Library; linked to Ollama runtime at $ep.',
          ),
        );
        healed = true;
      }
    }
    if (healed) {
      providers = await _repo.listProviders(workspaceId);
      models = await _repo.listModels(workspaceId);
    }

    final convs = await _repo.listPlaygroundConversations(workspaceId);
    final media = await _repo.listGeneratedMedia(workspaceId);
    PlaygroundToolPermissionPolicy policy = state.toolPolicy;
    try {
      final rawPolicy = await ref
          .read(agentRepositoryProvider)
          .readStudioPref(workspaceId, 'playground_tool_policy');
      policy = PlaygroundToolPermissionPolicy.decode(rawPolicy);
    } catch (_) {}
    if (!ref.mounted) return;
    final activeId = state.activePlaygroundConvId ?? convs.firstOrNull?.id;
    final msgs = activeId == null
        ? const <ModelPlaygroundMessage>[]
        : await _repo.listPlaygroundMessages(activeId);
    if (!ref.mounted) return;
    state = state.copyWith(
      providers: providers,
      models: models,
      playgroundConversations: convs,
      activePlaygroundConvId: () => activeId,
      activePlaygroundMessages: msgs,
      generatedMedia: media,
      toolPolicy: policy,
      isLoading: false,
    );
  }

  // ── Provider Connections ──────────────────────────────────────────────────

  Future<ProviderConnection> saveProvider({
    String? existingId,
    required ProviderKind kind,
    required String name,
    required String endpointUrl,
    required String apiKey,
    ProviderRequestTemplateKind? requestTemplate,
    String templateConfigJson = '',
  }) async {
    final p = ProviderConnection(
      id: existingId ?? _uuid.v4(),
      workspaceId: workspaceId,
      kind: kind,
      name: name.trim().isEmpty ? kind.label : name.trim(),
      endpointUrl: endpointUrl.trim().isEmpty
          ? kind.defaultEndpoint
          : endpointUrl.trim(),
      apiKey: apiKey.trim(),
      requestTemplate:
          requestTemplate ?? ProviderRequestTemplateKind.defaultForProvider(kind),
      templateConfigJson: templateConfigJson,
    );
    await _repo.saveProvider(p);
    await _load();
    return p;
  }

  Future<ProviderVerifyResult> verifyProvider(ProviderConnection provider) async {
    final res = await _gateway.verifyConnection(provider);
    final updated = provider.copyWith(
      isConnected: res.ok,
      lastVerifiedAt: () => DateTime.now(),
      lastError: () => res.ok ? null : res.message,
    );
    await _repo.saveProvider(updated);
    await _load();
    return res;
  }

  Future<void> deleteProvider(String providerId) async {
    await _repo.deleteProvider(providerId);
    await _load();
  }

  // ── Model Registration ────────────────────────────────────────────────────

  Future<void> registerRemoteModel({
    required ProviderConnection provider,
    required String modelIdentifier,
    String? displayName,
  }) async {
    final id = modelIdentifier.trim();
    if (id.isEmpty) return;
    final category = provider.kind.isHostedApi
        ? ModelCategory.remoteApi
        : ModelCategory.endpointExposed;
    final model = WorkspaceModel(
      id: _uuid.v4(),
      workspaceId: workspaceId,
      name: (displayName == null || displayName.trim().isEmpty)
          ? id
          : displayName.trim(),
      modelIdentifier: id,
      category: category,
      source: provider.kind == ProviderKind.ollama
          ? ModelAcquisitionSource.ollamaLibrary
          : ModelAcquisitionSource.providerApi,
      format: provider.kind == ProviderKind.ollama
          ? ModelFormat.ollamaBlob
          : ModelFormat.remoteApi,
      providerConnectionId: provider.id,
      createdAt: DateTime.now(),
    );
    await _repo.saveModel(model);
    await _load();
  }

  Future<void> registerLocalImport({
    required Workspace workspace,
    required List<PickedFileRef> files,
  }) async {
    if (workspace.deployment != DeploymentType.local) {
      throw Exception(
        'Local file import only applies to Local workspaces. For self-hosted workspaces, register models on the workspace server.',
      );
    }
    for (final f in files) {
      final existing = state.models
          .where((m) => m.localPath.isNotEmpty && m.localPath == f.path)
          .firstOrNull;
      final format = ModelFormat.inferFromFilename(f.name);
      final warnings = <String>[];
      if (format == ModelFormat.other) {
        warnings.add('Unrecognized model file format.');
      }
      final model = WorkspaceModel(
        id: existing?.id ?? _uuid.v4(),
        workspaceId: workspaceId,
        name: existing?.name ?? f.name,
        modelIdentifier: f.name,
        variant: f.name,
        category: ModelCategory.localArtifact,
        source: ModelAcquisitionSource.localImport,
        format: format,
        localPath: f.path,
        manifestJson: jsonEncode([f.name]),
        validationStatus: warnings.isEmpty ? 'verified' : 'warnings',
        validationNotes: warnings.isEmpty
            ? 'Imported local file in-place (original file untouched).'
            : warnings.join(' '),
        inferenceStatus: InferenceConfigStatus.configurationRequired,
        inferenceNotes:
            'Select or connect a compatible local inference engine and run Test Inference.',
        sizeBytes: f.sizeBytes,
        createdAt: existing?.createdAt ?? DateTime.now(),
      );
      await _repo.saveModel(model);
      if (ref.mounted) {
        state = state.copyWith(pendingInferenceConfigModelId: () => model.id);
      }
    }
    await _load();
  }

  /// Inspects and registers a local model directory without moving or deleting
  /// user files. Rejects directories containing no recognizable model weights.
  Future<LocalImportInspection> registerLocalDirectoryImport({
    required Workspace workspace,
    required String dirPath,
  }) async {
    if (workspace.deployment != DeploymentType.local) {
      throw Exception(
        'Local folder import only applies to Local workspaces. For self-hosted workspaces, register models on the workspace server.',
      );
    }
    final info = await _acq.inspectLocalDirectory(dirPath);
    if (info.weightFiles.isEmpty) {
      throw Exception(
        'No recognizable model weights (GGUF, Safetensors, or ONNX) found in "$dirPath".',
      );
    }
    final existing = state.models
        .where((m) => m.localPath.isNotEmpty && m.localPath == dirPath)
        .firstOrNull;
    final manifest = [...info.weightFiles, ...info.companionFiles];
    final model = WorkspaceModel(
      id: existing?.id ?? _uuid.v4(),
      workspaceId: workspaceId,
      name: existing?.name ?? info.name,
      modelIdentifier: info.name,
      variant: '${info.weightFiles.length} weight file(s)',
      category: ModelCategory.localArtifact,
      source: ModelAcquisitionSource.localImport,
      format: info.primaryFormat,
      quantization: info.quantization,
      architecture: info.architecture,
      localPath: dirPath,
      manifestJson: jsonEncode(manifest),
      validationStatus: info.warnings.isEmpty ? 'verified' : 'warnings',
      validationNotes: info.warnings.isEmpty
          ? 'Folder validated in-place (${info.weightFiles.length} weights, ${info.companionFiles.length} companion files).'
          : info.warnings.join(' '),
      inferenceStatus: InferenceConfigStatus.configurationRequired,
      inferenceNotes:
          'Select or connect a compatible local inference engine and run Test Inference.',
      metadataVerified: info.metadataVerified,
      sizeBytes: info.totalBytes,
      createdAt: existing?.createdAt ?? DateTime.now(),
    );
    await _repo.saveModel(model);
    if (ref.mounted) {
      state = state.copyWith(pendingInferenceConfigModelId: () => model.id);
    }
    await _load();
    return info;
  }

  Future<void> renameModel(WorkspaceModel model, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    await _repo.saveModel(model.copyWith(name: trimmed));
    await _load();
  }

  void dismissPendingInferenceConfig() {
    if (!ref.mounted) return;
    state = state.copyWith(pendingInferenceConfigModelId: () => null);
  }

  /// Post-registration inference engine assignment (separate from acquisition).
  /// Never marks a model Ready until [testModelInference] succeeds.
  Future<WorkspaceModel> assignInferenceEngine({
    required WorkspaceModel model,
    required String? providerConnectionId,
    String? modelIdentifier,
  }) async {
    final trimmedId = modelIdentifier?.trim();
    final effectiveModelId = (trimmedId != null && trimmedId.isNotEmpty)
        ? trimmedId
        : model.modelIdentifier;

    if (providerConnectionId == null) {
      final updated = model.copyWith(
        providerConnectionId: () => null,
        modelIdentifier: effectiveModelId,
        inferenceStatus: InferenceConfigStatus.notConfigured,
        inferenceNotes: 'No inference engine assigned.',
      );
      await _repo.saveModel(updated);
      await _load();
      return updated;
    }

    final conn = state.providers
        .where((p) => p.id == providerConnectionId)
        .firstOrNull;
    final report = InferenceCompatibilityAnalyzer.analyze(model);
    final isUniversalConn =
        conn != null &&
        UniversalConnectorDefinition.tryParse(conn.templateConfigJson) != null;
    final isCompat = conn == null ||
        isUniversalConn ||
        model.format == ModelFormat.remoteApi ||
        report.isCompatibleWith(conn.kind);

    final updated = model.copyWith(
      providerConnectionId: () => providerConnectionId,
      modelIdentifier: effectiveModelId,
      inferenceStatus: isCompat
          ? InferenceConfigStatus.configurationRequired
          : InferenceConfigStatus.incompatible,
      inferenceNotes: isCompat
          ? 'Assigned to ${conn?.name ?? 'engine'} (${conn?.endpointUrl ?? ''}). Run Test Inference to verify readiness.'
          : '${conn.kind.label} is incompatible with ${model.format.label} artifacts.',
    );
    await _repo.saveModel(updated);
    await _load();
    return updated;
  }

  /// Creates or reuses a local inference engine connection inline (without
  /// forcing the user into Cloud Providers), links it to [model], and
  /// optionally runs a real inference test.
  Future<WorkspaceModel> configureLocalInferenceEngine({
    required WorkspaceModel model,
    required ProviderKind engineKind,
    required String endpointUrl,
    String? connectionName,
    String apiKey = '',
    String? modelIdentifier,
    bool runTest = true,
  }) async {
    final cleanEndpoint = endpointUrl.trim().isEmpty
        ? engineKind.defaultEndpoint
        : endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    final existing = state.providers
        .where(
          (p) =>
              p.kind == engineKind &&
              p.endpointUrl.trim().replaceAll(RegExp(r'/$'), '') ==
                  cleanEndpoint,
        )
        .firstOrNull;

    final ProviderConnection conn;
    if (existing != null) {
      conn = existing;
    } else {
      final host = Uri.tryParse(cleanEndpoint)?.host ?? 'local';
      final defaultTemplate =
          ProviderRequestTemplateKind.defaultForProvider(engineKind);
      conn = ProviderConnection(
        id: _uuid.v4(),
        workspaceId: workspaceId,
        kind: engineKind,
        name: (connectionName == null || connectionName.trim().isEmpty)
            ? '${engineKind.label} ($host)'
            : connectionName.trim(),
        endpointUrl: cleanEndpoint,
        apiKey: apiKey.trim(),
        requestTemplate: defaultTemplate,
        templateConfigJson: jsonEncode(
          ProviderTemplateConfig.defaultsFor(defaultTemplate).toJson(),
        ),
        isConnected: false,
      );
      await _repo.saveProvider(conn);
      await _load();
    }

    final linked = await assignInferenceEngine(
      model: model,
      providerConnectionId: conn.id,
      modelIdentifier: modelIdentifier,
    );
    if (runTest && linked.inferenceStatus != InferenceConfigStatus.incompatible) {
      return testModelInference(linked);
    }
    return linked;
  }

  /// Cancels an active or stale inference test and resets the model status.
  Future<void> cancelInferenceTest(WorkspaceModel model) async {
    _activeInferenceTests.remove(model.id)?.cancel('Cancelled by user');
    await _repo.saveModel(
      model.copyWith(
        inferenceStatus: InferenceConfigStatus.configurationRequired,
        inferenceNotes: 'Inference test cancelled. Click Test Inference to retry.',
      ),
    );
    await _load();
  }

  /// Executes a REAL minimal inference call against the model's linked engine.
  /// Marks the model [InferenceConfigStatus.ready] ONLY if the request succeeds.
  Future<WorkspaceModel> testModelInference(WorkspaceModel model) async {
    _activeInferenceTests.remove(model.id)?.cancel('Superseded by new test');
    final token = CancelToken();
    _activeInferenceTests[model.id] = token;
    try {
      return await _runTestModelInference(model, token);
    } finally {
      if (identical(_activeInferenceTests[model.id], token)) {
        _activeInferenceTests.remove(model.id);
      }
    }
  }

  Future<WorkspaceModel> _runTestModelInference(
    WorkspaceModel model,
    CancelToken cancelToken,
  ) async {
    final freshProviders = await _repo.listProviders(workspaceId);
    final conn = freshProviders
        .where((p) => p.id == model.providerConnectionId)
        .firstOrNull;
    if (conn == null) {
      final updated = model.copyWith(
        inferenceStatus: InferenceConfigStatus.configurationRequired,
        inferenceNotes: 'Select or connect an inference engine first.',
      );
      await _repo.saveModel(updated);
      await _load();
      return updated;
    }

    final report = InferenceCompatibilityAnalyzer.analyze(model);
    final isUniversalConn =
        UniversalConnectorDefinition.tryParse(conn.templateConfigJson) != null;
    if (!isUniversalConn &&
        model.format != ModelFormat.remoteApi &&
        !report.isCompatibleWith(conn.kind)) {
      final updated = model.copyWith(
        inferenceStatus: InferenceConfigStatus.incompatible,
        inferenceNotes:
            '${conn.kind.label} cannot execute ${model.format.label} artifacts.',
      );
      await _repo.saveModel(updated);
      await _load();
      return updated;
    }

    var workingModel = model.copyWith(
      inferenceStatus: InferenceConfigStatus.testing,
      inferenceNotes: 'Checking connectivity to ${conn.name} (${conn.endpointUrl})…',
    );
    await _repo.saveModel(workingModel);
    await _load();

    // ── Stage 1 & 2 (Ollama): verify connectivity & model tag independently ──
    var engineVerifiedReachable = false;
    if (conn.kind == ProviderKind.ollama) {
      final health = await _acq.checkOllamaHealthAndModels(conn.endpointUrl);
      if (!health.reachable) {
        final err = health.error ?? 'Ollama service unreachable.';
        await _repo.saveProvider(
          conn.copyWith(
            isConnected: false,
            lastVerifiedAt: () => DateTime.now(),
            lastError: () => err,
          ),
        );
        final unavail = workingModel.copyWith(
          inferenceStatus: InferenceConfigStatus.unavailable,
          inferenceNotes:
              'Ollama server unreachable at ${conn.endpointUrl}: $err',
        );
        await _repo.saveModel(unavail);
        await _load();
        return unavail;
      }

      engineVerifiedReachable = true;
      await _repo.saveProvider(
        conn.copyWith(
          isConnected: true,
          lastVerifiedAt: () => DateTime.now(),
          lastError: () => null,
        ),
      );

      // Reconcile registered model identifier with the actual installed Ollama tag.
      final target = workingModel.modelIdentifier.trim();
      final matchedTag = health.installedTags
          .where(
            (t) =>
                t == target ||
                t == '$target:latest' ||
                t.split(':').first == target,
          )
          .firstOrNull;
      if (matchedTag == null) {
        final availableHint = health.installedTags.isEmpty
            ? 'No models currently installed in Ollama.'
            : 'Installed tags: ${health.installedTags.take(6).join(', ')}.';
        final missing = workingModel.copyWith(
          inferenceStatus: InferenceConfigStatus.configurationRequired,
          inferenceNotes:
              'Ollama connected (${conn.endpointUrl}), but model tag "$target" is not installed. $availableHint',
        );
        await _repo.saveModel(missing);
        await _load();
        return missing;
      }

      final vLabel = health.version.isNotEmpty ? ' v${health.version}' : '';
      workingModel = workingModel.copyWith(
        modelIdentifier: matchedTag,
        inferenceStatus: InferenceConfigStatus.loading,
        inferenceNotes:
            'Connected (Ollama$vLabel) · "$matchedTag" available · Loading model & running inference probe…',
      );
      await _repo.saveModel(workingModel);
      await _load();
    }

    // ── Stage 3: Live native inference probe (with 5-min cold-load timeout) ──
    final sw = Stopwatch()..start();
    try {
      final req = AnticInteractionRequest(
        modelIdentifier: workingModel.modelIdentifier,
        messages: [AnticInteractionMessage.human('Reply with OK.')],
        temperature: 0.0,
        maxTokens: 16,
        stream: false,
      );
      await _gateway.executeInteraction(
        provider: conn,
        request: req,
        cancelToken: cancelToken,
      );
      sw.stop();

      await _repo.saveProvider(
        conn.copyWith(
          isConnected: true,
          lastVerifiedAt: () => DateTime.now(),
          lastError: () => null,
        ),
      );
      final readyModel = workingModel.copyWith(
        inferenceStatus: InferenceConfigStatus.ready,
        inferenceNotes:
            'Connected · Model available · Verified via ${conn.name} (${conn.endpointUrl}) in ${sw.elapsedMilliseconds} ms.',
      );
      await _repo.saveModel(readyModel);
      await _load();
      return readyModel;
    } catch (e) {
      sw.stop();
      if (cancelToken.isCancelled) {
        final cancelled = workingModel.copyWith(
          inferenceStatus: InferenceConfigStatus.configurationRequired,
          inferenceNotes:
              'Inference test cancelled. Click Test Inference to retry.',
        );
        await _repo.saveModel(cancelled);
        await _load();
        return cancelled;
      }
      final errText = e.toString().replaceFirst('Exception: ', '');
      final isTimeout =
          errText.toLowerCase().contains('timeout') ||
          errText.toLowerCase().contains('receivetimeout');

      if (engineVerifiedReachable && isTimeout) {
        // Do NOT mark the Ollama engine Unavailable solely because a cold
        // generation request timed out while loading weights into RAM/VRAM.
        final timedOutModel = workingModel.copyWith(
          inferenceStatus: InferenceConfigStatus.configurationRequired,
          inferenceNotes:
              'Ollama is connected and "${workingModel.modelIdentifier}" is available, but cold model loading timed out. Click Retry Test to verify once loaded.',
        );
        await _repo.saveModel(timedOutModel);
        await _load();
        return timedOutModel;
      }

      if (!engineVerifiedReachable) {
        await _repo.saveProvider(
          conn.copyWith(
            isConnected: false,
            lastVerifiedAt: () => DateTime.now(),
            lastError: () => errText,
          ),
        );
      }
      final failedModel = workingModel.copyWith(
        inferenceStatus: engineVerifiedReachable
            ? InferenceConfigStatus.configurationRequired
            : InferenceConfigStatus.unavailable,
        inferenceNotes: engineVerifiedReachable
            ? 'Ollama is connected, but inference failed for "${workingModel.modelIdentifier}": $errText'
            : 'Inference test failed (${conn.endpointUrl}): $errText',
      );
      await _repo.saveModel(failedModel);
      await _load();
      return failedModel;
    }
  }

  /// Unregisters a model from the workspace registry without deleting files.
  Future<void> deleteModel(String modelId) async {
    await _repo.deleteModel(modelId);
    await _load();
  }

  Future<List<String>> _sameHostWorkspaceIds(Workspace current) async {
    final ids = <String>{current.id};
    try {
      final wsRepo = ref.read(workspaceRepositoryProvider);
      String? cursor;
      for (var page = 0; page < 10; page++) {
        final res = await wsRepo.fetchPage(cursor: cursor, limit: 100);
        for (final ws in res.items) {
          if (WorkspaceHostId.shareSameHost(ws, current)) {
            ids.add(ws.id);
          }
        }
        if (res.nextCursor == null) break;
        cursor = res.nextCursor;
      }
    } catch (_) {}
    return ids.toList(growable: false);
  }

  /// Deletes the model's local files (or Ollama blob) ONLY when no other
  /// registered model across ANY workspace still references it (ref-count == 0).
  Future<String> deleteModelAndFiles(WorkspaceModel model) async {
    final path = model.localPath.trim();
    if (path.isNotEmpty) {
      final otherRefs = await _repo.countReferencesToLocalPath(
        path,
        excludeModelId: model.id,
      );
      if (otherRefs > 0) {
        await _repo.deleteModel(model.id);
        await _load();
        return 'Model unregistered. Artifact kept on disk because $otherRefs other workspace(s) still reference it.';
      }
      if (path.startsWith('ollama://')) {
        final ep = _extractOllamaEndpoint(path);
        try {
          await Dio().delete<dynamic>(
            '$ep/api/delete',
            data: {'name': model.modelIdentifier},
          );
        } catch (_) {}
        await _repo.deleteModel(model.id);
        await _load();
        return 'Model unregistered and removed from Ollama storage.';
      }
      if (!kIsWeb) {
        final f = File(path);
        final d = Directory(path);
        if (await f.exists()) {
          await f.delete();
        } else if (await d.exists()) {
          await d.delete(recursive: true);
        }
      }
    }
    await _repo.deleteModel(model.id);
    await _load();
    return 'Model unregistered and artifact files deleted (0 remaining references).';
  }

  // ── Model Downloads & Ollama Pulls ────────────────────────────────────────

  void _updateTask(
    String taskId,
    ModelDownloadTask Function(ModelDownloadTask) fn,
  ) {
    if (!ref.mounted) return;
    state = state.copyWith(
      downloads: [
        for (final t in state.downloads)
          if (t.id == taskId) fn(t) else t,
      ],
    );
  }

  Future<void> startArtifactDownload({
    required Workspace workspace,
    required ModelAcquisitionSource source,
    required String repoId,
    required String modelName,
    required String variant,
    required ModelFormat format,
    required String quantization,
    required String downloadUrl,
    required String targetDirectory,
    int totalBytes = 0,
    String expectedSha256 = '',
    String revision = '',
    String architecture = '',
    String parameterCount = '',
    String license = '',
    String pipelineTag = '',
    String pipelineClassName = '',
    bool metadataVerified = false,
    String? authToken,
  }) async {
    final uri = Uri.tryParse(downloadUrl.trim());
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      throw Exception('Invalid download URL: "$downloadUrl".');
    }

    // Content-addressed / source deduplication on the same storage host:
    // If another workspace on the same host already owns this verified artifact,
    // reuse its blob path without re-downloading.
    final sameHostIds = await _sameHostWorkspaceIds(workspace);
    final reusable = await _repo.findReusableModelOnHost(
      hostWorkspaceIds: sameHostIds,
      checksumSha256: expectedSha256,
      sourceRepo: repoId,
      variant: variant,
      modelIdentifier: variant.isNotEmpty ? variant : modelName,
    );
    if (reusable != null && reusable.localPath.isNotEmpty) {
      final existsLocally = workspace.deployment != DeploymentType.local ||
          kIsWeb ||
          File(reusable.localPath).existsSync() ||
          Directory(reusable.localPath).existsSync();
      if (existsLocally) {
        final alreadyHere = state.models
            .where((m) => m.localPath == reusable.localPath)
            .firstOrNull;
        final modelId = alreadyHere?.id ?? _uuid.v4();
        final hostId = WorkspaceHostId.forWorkspace(workspace);
        await _repo.saveModel(
          WorkspaceModel(
            id: modelId,
            workspaceId: workspaceId,
            name: alreadyHere?.name ?? modelName,
            modelIdentifier: variant.isNotEmpty ? variant : modelName,
            variant: variant,
            category: ModelCategory.localArtifact,
            source: source,
            format: format,
            quantization: quantization.isNotEmpty
                ? quantization
                : reusable.quantization,
            sourceRepo: repoId,
            revision: revision.isNotEmpty ? revision : reusable.revision,
            architecture: architecture.isNotEmpty
                ? architecture
                : reusable.architecture,
            parameterCount: parameterCount.isNotEmpty
                ? parameterCount
                : reusable.parameterCount,
            license: license.isNotEmpty ? license : reusable.license,
            localPath: reusable.localPath,
            manifestJson: reusable.manifestJson,
            validationStatus: reusable.validationStatus,
            validationNotes:
                'Deduplicated from existing artifact on host "$hostId" (0 bytes re-downloaded).',
            inferenceStatus: InferenceConfigStatus.configurationRequired,
            inferenceNotes:
                'Artifact linked from host cache. Configure a compatible local inference engine and run Test Inference.',
            metadataVerified: metadataVerified || reusable.metadataVerified,
            sizeBytes: reusable.sizeBytes ?? (totalBytes > 0 ? totalBytes : null),
            checksumSha256: expectedSha256.isNotEmpty
                ? expectedSha256
                : reusable.checksumSha256,
            createdAt: alreadyHere?.createdAt ?? DateTime.now(),
          ),
        );
        if (ref.mounted) {
          state = state.copyWith(pendingInferenceConfigModelId: () => modelId);
        }
        await _load();
        return;
      }
    }

    final taskId = _uuid.v4();
    final task = ModelDownloadTask(
      id: taskId,
      workspaceId: workspaceId,
      source: source,
      repoId: repoId,
      modelName: modelName,
      variant: variant,
      format: format,
      quantization: quantization,
      downloadUrl: downloadUrl.trim(),
      targetDirectory: targetDirectory,
      totalBytes: totalBytes,
      expectedSha256: expectedSha256,
    );
    state = state.copyWith(downloads: [task, ...state.downloads]);

    _enqueueDownload(taskId, () async {
      final savedPath = await _acq.downloadArtifact(
        workspace: workspace,
        task: task,
        authToken: authToken,
        onUpdate: (fn) => _updateTask(taskId, fn),
      );
      if (savedPath != null && ref.mounted) {
        final finalTask = state.downloads
            .where((t) => t.id == taskId)
            .firstOrNull;
        final existing = state.models
            .where((m) => m.localPath.isNotEmpty && m.localPath == savedPath)
            .firstOrNull;
        final checksumOk = finalTask?.verifiedChecksum ?? false;
        final modelId = existing?.id ?? _uuid.v4();
        final capProfile = ModelCapabilityClassifier.classify(
          repoOrIdentifier: repoId.isNotEmpty ? repoId : modelName,
          pipelineTag: pipelineTag,
          pipelineClassName: pipelineClassName,
          architecture: architecture,
          filePaths: [variant.isNotEmpty ? variant : modelName],
        );
        final modalityCaps = capProfile.toModalityCapabilities();
        final isImageGen =
            modalityCaps.contains(ModelModalityCapability.imageGeneration);
        final linkedEngine =
            isImageGen ? await _ensureManagedRuntimeConnection() : null;
        await _repo.saveModel(
          WorkspaceModel(
            id: modelId,
            workspaceId: workspaceId,
            name: existing?.name ?? modelName,
            modelIdentifier: variant.isNotEmpty ? variant : modelName,
            variant: variant,
            category: ModelCategory.localArtifact,
            source: source,
            format: format,
            quantization: quantization,
            sourceRepo: repoId,
            revision: revision,
            architecture: architecture,
            parameterCount: parameterCount,
            license: license,
            localPath: savedPath,
            manifestJson: jsonEncode([variant.isNotEmpty ? variant : modelName]),
            capabilitiesJson: ModelModalityCapability.encodeSet(modalityCaps),
            providerConnectionId: linkedEngine?.id,
            validationStatus: checksumOk ? 'verified' : 'registered',
            validationNotes: checksumOk
                ? 'SHA-256 checksum verified on disk.'
                : 'Artifact downloaded and registered (no remote SHA-256 provided).',
            inferenceStatus: InferenceConfigStatus.configurationRequired,
            inferenceNotes: isImageGen
                ? 'Associated with ANTIC Managed Runtime. Load or prompt to verify readiness.'
                : 'Configure a compatible local inference engine and run Test Inference.',
            metadataVerified: metadataVerified || checksumOk,
            sizeBytes: finalTask?.downloadedBytes ?? totalBytes,
            checksumSha256: expectedSha256,
            createdAt: existing?.createdAt ?? DateTime.now(),
          ),
        );
        if (ref.mounted) {
          state = state.copyWith(pendingInferenceConfigModelId: () => modelId);
        }
        await _load();
      }
    });
  }

  Future<void> startOllamaPull({
    required Workspace workspace,
    required String endpointUrl,
    required String modelIdentifier,
    String architecture = '',
    String parameterCount = '',
    String quantization = '',
    int expectedBytes = 0,
  }) async {
    final taskId = _uuid.v4();
    final task = ModelDownloadTask(
      id: taskId,
      workspaceId: workspaceId,
      source: ModelAcquisitionSource.ollamaLibrary,
      repoId: 'ollama/$modelIdentifier',
      modelName: modelIdentifier,
      variant: modelIdentifier,
      format: ModelFormat.ollamaBlob,
      quantization: quantization,
      downloadUrl: '$endpointUrl/api/pull',
      targetDirectory: endpointUrl,
      totalBytes: expectedBytes,
    );
    state = state.copyWith(downloads: [task, ...state.downloads]);

    await _acq.pullOllamaModel(
      workspace: workspace,
      endpointUrl: endpointUrl,
      modelIdentifier: modelIdentifier,
      taskId: taskId,
      onUpdate: (fn) => _updateTask(taskId, fn),
    );
    final done = state.downloads.where((t) => t.id == taskId).firstOrNull;
    if (done?.status == DownloadStatus.completed && ref.mounted) {
      final cleanBase = endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
      final storageRef = 'ollama://$cleanBase/$modelIdentifier';
      final ollamaConn = await _ensureOllamaConnection(cleanBase);
      final liveInfo = await _acq.fetchOllamaInstalledModelInfo(
        cleanBase,
        modelIdentifier,
      );
      final resolvedSize = liveInfo.sizeBytes ??
          (expectedBytes >= 100 * 1024 ? expectedBytes : null);
      final existing = state.models
          .where(
            (m) =>
                m.localPath == storageRef ||
                (m.format == ModelFormat.ollamaBlob &&
                    m.modelIdentifier == modelIdentifier),
          )
          .firstOrNull;
      final modelId = existing?.id ?? _uuid.v4();
      await _repo.saveModel(
        WorkspaceModel(
          id: modelId,
          workspaceId: workspaceId,
          name: existing?.name ?? modelIdentifier,
          modelIdentifier: modelIdentifier,
          variant: modelIdentifier,
          category: ModelCategory.endpointExposed,
          source: ModelAcquisitionSource.ollamaLibrary,
          format: ModelFormat.ollamaBlob,
          quantization: liveInfo.quantization.isNotEmpty
              ? liveInfo.quantization
              : quantization,
          providerConnectionId: ollamaConn.id,
          sourceRepo: 'ollama.com/library/$modelIdentifier',
          architecture: liveInfo.architecture.isNotEmpty
              ? liveInfo.architecture
              : architecture,
          parameterCount: liveInfo.parameterCount.isNotEmpty
              ? liveInfo.parameterCount
              : parameterCount,
          localPath: storageRef,
          validationStatus: 'verified',
          validationNotes:
              'Acquired via Ollama Library; Ollama runtime linked at $cleanBase (storage managed internally by Ollama).',
          inferenceStatus: InferenceConfigStatus.configurationRequired,
          inferenceNotes:
              'Ollama preselected at $cleanBase. Run Test Inference to mark Ready.',
          metadataVerified: liveInfo.sizeBytes != null,
          sizeBytes: resolvedSize,
          createdAt: existing?.createdAt ?? DateTime.now(),
        ),
      );
      if (ref.mounted) {
        state = state.copyWith(pendingInferenceConfigModelId: () => modelId);
      }
      await _load();
    }
  }

  String _extractOllamaEndpoint(String localPath) {
    if (localPath.startsWith('ollama://http')) {
      final rest = localPath.substring('ollama://'.length);
      final uri = Uri.tryParse(rest);
      if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
        final port = uri.hasPort ? ':${uri.port}' : '';
        return '${uri.scheme}://${uri.host}$port';
      }
    }
    return ProviderKind.ollama.defaultEndpoint;
  }

  Future<ProviderConnection> _ensureManagedRuntimeConnection({
    List<ProviderConnection>? existing,
  }) async {
    final mgr = ref.read(managedRuntimeManagerProvider);
    final list = existing ?? await _repo.listProviders(workspaceId);
    final match = list
        .where((p) => p.kind == ProviderKind.anticManagedRuntime)
        .firstOrNull;
    if (match != null) return match;

    final created = ProviderConnection(
      id: _uuid.v4(),
      workspaceId: workspaceId,
      kind: ProviderKind.anticManagedRuntime,
      name: 'ANTIC Managed Runtime',
      endpointUrl: mgr.state.endpointUrl,
      isConnected: mgr.state.status == ManagedRuntimeStatus.runningHealthy,
      lastVerifiedAt: DateTime.now(),
    );
    await _repo.saveProvider(created);
    return created;
  }

  /// Acquires a multi-file Hugging Face repository (e.g. a Diffusers image
  /// model like Z-Image-Turbo or FLUX.2 Klein) preserving its exact relative
  /// folder layout (`model_index.json`, `transformer/*.safetensors`, `vae/*`,
  /// `tokenizer/*`), and registers it as ONE unified model in the Workspace
  /// Model Registry with verified modality capabilities and automatic
  /// under-the-hood runtime association.
  Future<WorkspaceModel?> acquireHuggingFaceRepository({
    required Workspace workspace,
    required String repoId,
    required List<RemoteModelArtifact> files,
    required String targetDirectory,
    HfRepoMetadata? metadata,
    String revision = 'main',
    String? authToken,
  }) async {
    final cleanRepo = repoId.trim();
    if (cleanRepo.isEmpty || files.isEmpty) return null;

    final resolvedTargetDir = targetDirectory.trim().isNotEmpty
        ? targetDirectory.trim()
        : await _acq.defaultModelsDirectory(workspace);
    final safeDirName = cleanRepo.replaceAll(RegExp(r'[^a-zA-Z0-9._\-]'), '__');
    final repoDir = p.join(resolvedTargetDir, safeDirName);
    final displayName = cleanRepo.contains('/') ? cleanRepo.split('/').last : cleanRepo;
    final totalBytes = files.fold<int>(0, (acc, f) => acc + f.sizeBytes);

    final taskId = _uuid.v4();
    final task = ModelDownloadTask(
      id: taskId,
      workspaceId: workspaceId,
      source: ModelAcquisitionSource.huggingFace,
      repoId: cleanRepo,
      modelName: displayName,
      variant: '${files.length} repository file(s)',
      format: ModelFormat.safetensors,
      quantization: metadata?.precision ?? '',
      downloadUrl: files.first.downloadUrl,
      targetDirectory: repoDir,
      totalBytes: totalBytes,
      statusDetail: 'Downloading 0/${files.length} files…',
    );
    state = state.copyWith(downloads: [task, ...state.downloads]);

    final completer = Completer<WorkspaceModel?>();
    _enqueueDownload(taskId, () async {
      try {
        var cumulativeBytes = 0;
        final savedManifest = <String>[];
        for (var idx = 0; idx < files.length; idx++) {
          final f = files[idx];
          final fileTask = ModelDownloadTask(
            id: '$taskId-$idx',
            workspaceId: workspaceId,
            source: ModelAcquisitionSource.huggingFace,
            repoId: cleanRepo,
            modelName: displayName,
            variant: f.path,
            format: f.format,
            quantization: f.quantization,
            downloadUrl: f.downloadUrl,
            targetDirectory: repoDir,
            totalBytes: f.sizeBytes,
            expectedSha256: f.sha256,
          );
          final saved = await _acq.downloadArtifact(
            workspace: workspace,
            task: fileTask,
            authToken: authToken,
            onUpdate: (fn) {
              final updated = fn(fileTask);
              _updateTask(
                taskId,
                (t) => t.copyWith(
                  status: DownloadStatus.downloading,
                  downloadedBytes: cumulativeBytes + updated.downloadedBytes,
                  speedBytesPerSec: updated.speedBytesPerSec,
                  statusDetail:
                      'Downloading ${idx + 1}/${files.length}: ${f.name}',
                ),
              );
            },
          );
          if (saved == null) {
            throw Exception('Failed to download ${f.path} from $cleanRepo.');
          }
          cumulativeBytes += f.sizeBytes > 0 ? f.sizeBytes : (File(saved).existsSync() ? File(saved).lengthSync() : 0);
          savedManifest.add(f.path);
        }

        _updateTask(
          taskId,
          (t) => t.copyWith(
            status: DownloadStatus.completed,
            downloadedBytes: totalBytes > 0 ? totalBytes : cumulativeBytes,
            statusDetail: 'Acquired ${files.length} file(s).',
          ),
        );

        final capProfile = metadata?.capabilityProfile ??
            ModelCapabilityClassifier.classify(
              repoOrIdentifier: cleanRepo,
              pipelineTag: metadata?.pipelineTag ?? '',
              pipelineClassName: metadata?.pipelineClassName ?? '',
              architecture: metadata?.architecture ?? '',
              tags: metadata?.tags ?? const [],
              filePaths: savedManifest,
            );
        final modalityCaps = capProfile.toModalityCapabilities();
        final isImageGen =
            modalityCaps.contains(ModelModalityCapability.imageGeneration);
        final linkedEngine =
            isImageGen ? await _ensureManagedRuntimeConnection() : null;

        final existing = state.models
            .where(
              (m) =>
                  m.localPath == repoDir ||
                  (m.sourceRepo.toLowerCase() == cleanRepo.toLowerCase() &&
                      m.format == ModelFormat.safetensors),
            )
            .firstOrNull;
        final modelId = existing?.id ?? _uuid.v4();
        final registered = WorkspaceModel(
          id: modelId,
          workspaceId: workspaceId,
          name: existing?.name ?? displayName,
          modelIdentifier: cleanRepo,
          variant: '${files.length} repository file(s)',
          category: ModelCategory.localArtifact,
          source: ModelAcquisitionSource.huggingFace,
          format: ModelFormat.safetensors,
          quantization: metadata?.precision ?? '',
          sourceRepo: cleanRepo,
          revision: metadata?.commitSha.isNotEmpty == true
              ? metadata!.commitSha
              : revision,
          architecture: metadata?.pipelineClassName.isNotEmpty == true
              ? metadata!.pipelineClassName
              : (metadata?.architecture ?? ''),
          parameterCount: metadata?.parameterCount ?? '',
          license: metadata?.license ?? '',
          localPath: repoDir,
          manifestJson: jsonEncode(savedManifest),
          capabilitiesJson: ModelModalityCapability.encodeSet(modalityCaps),
          providerConnectionId: linkedEngine?.id,
          validationStatus: 'verified',
          validationNotes:
              'Acquired complete repository (${files.length} file(s)) into $repoDir.',
          inferenceStatus: InferenceConfigStatus.configurationRequired,
          inferenceNotes: isImageGen
              ? 'Associated with ANTIC Managed Runtime under the hood. Load or generate in Playground to mark Ready.'
              : 'Repository acquired. Configure a compatible runtime to mark Ready.',
          metadataVerified: metadata?.verified ?? false,
          sizeBytes: cumulativeBytes > 0 ? cumulativeBytes : totalBytes,
          createdAt: existing?.createdAt ?? DateTime.now(),
        );
        await _repo.saveModel(registered);
        await _load();
        completer.complete(registered);
      } catch (e) {
        _updateTask(
          taskId,
          (t) => t.copyWith(
            status: DownloadStatus.failed,
            errorMessage: () => '$e',
          ),
        );
        completer.complete(null);
      }
    });
    return completer.future;
  }

  /// Loads and validates an image-generation model in ANTIC's managed runtime
  /// under the hood, updating its status honestly (Loading -> Ready / Error).
  Future<WorkspaceModel> loadAndValidateImageModel(WorkspaceModel model) async {
    final mgr = ref.read(managedRuntimeManagerProvider);
    final conn = await _ensureManagedRuntimeConnection();
    await _repo.saveModel(
      model.copyWith(
        providerConnectionId: () => conn.id,
        inferenceStatus: InferenceConfigStatus.loading,
        inferenceNotes: 'Loading model into ANTIC Managed Runtime…',
      ),
    );
    await _load();
    try {
      await mgr.installOrReuse();
      await mgr.start();
      final targetPath =
          model.localPath.isNotEmpty ? model.localPath : model.modelIdentifier;
      await mgr.loadAndValidateModel(modelPath: targetPath);
      final readyModel = model.copyWith(
        providerConnectionId: () => conn.id,
        inferenceStatus: InferenceConfigStatus.ready,
        inferenceNotes:
            'Loaded and verified on ANTIC Managed Runtime (${mgr.state.backend.label}).',
      );
      await _repo.saveModel(readyModel);
      await _load();
      return readyModel;
    } catch (e) {
      final errModel = model.copyWith(
        providerConnectionId: () => conn.id,
        inferenceStatus: InferenceConfigStatus.unavailable,
        inferenceNotes: 'Failed to load model: ${e.toString().replaceFirst('Exception: ', '')}',
      );
      await _repo.saveModel(errModel);
      await _load();
      return errModel;
    }
  }

  Future<void> unloadManagedRuntimeModel() async {
    await ref.read(managedRuntimeManagerProvider).stop();
  }

  Future<ProviderConnection> _ensureOllamaConnection(
    String endpointUrl, {
    List<ProviderConnection>? existing,
  }) async {
    final base = endpointUrl.trim().replaceAll(RegExp(r'/$'), '');
    final list = existing ?? await _repo.listProviders(workspaceId);
    final match = list
        .where(
          (p) =>
              p.kind == ProviderKind.ollama &&
              p.endpointUrl.trim().replaceAll(RegExp(r'/$'), '') == base,
        )
        .firstOrNull;
    if (match != null) return match;

    final host = Uri.tryParse(base)?.host ?? 'local';
    final created = ProviderConnection(
      id: _uuid.v4(),
      workspaceId: workspaceId,
      kind: ProviderKind.ollama,
      name: 'Ollama ($host)',
      endpointUrl: base,
      requestTemplate: ProviderRequestTemplateKind.ollamaChat,
      templateConfigJson: jsonEncode(
        ProviderTemplateConfig.defaultsFor(
          ProviderRequestTemplateKind.ollamaChat,
        ).toJson(),
      ),
      isConnected: true,
      lastVerifiedAt: DateTime.now(),
    );
    await _repo.saveProvider(created);
    return created;
  }

  void cancelDownload(String taskId) => _acq.cancelDownload(taskId);

  void dismissFailedDownloads() {
    state = state.copyWith(
      downloads: state.downloads
          .where((t) => t.status != DownloadStatus.failed)
          .toList(growable: false),
    );
  }

  Future<void> retryDownload(Workspace workspace, ModelDownloadTask task) {
    if (task.source == ModelAcquisitionSource.ollamaLibrary) {
      return startOllamaPull(
        workspace: workspace,
        endpointUrl: task.targetDirectory,
        modelIdentifier: task.modelName,
      );
    }
    return startArtifactDownload(
      workspace: workspace,
      source: task.source,
      repoId: task.repoId,
      modelName: task.modelName,
      variant: task.variant,
      format: task.format,
      quantization: task.quantization,
      downloadUrl: task.downloadUrl,
      targetDirectory: task.targetDirectory,
      totalBytes: task.totalBytes,
      expectedSha256: task.expectedSha256,
    );
  }

  // ── Model Playground (strictly separate from Agent Conversations) ─────────

  Future<void> selectPlaygroundConversation(String convId) async {
    final msgs = await _repo.listPlaygroundMessages(convId);
    if (!ref.mounted) return;
    final nextUnread = {...state.unreadPlaygroundConvIds}..remove(convId);
    state = state.copyWith(
      activePlaygroundConvId: () => convId,
      activePlaygroundMessages: msgs,
      unreadPlaygroundConvIds: nextUnread,
      playgroundError: () => null,
    );
  }

  Future<void> updateToolPolicy(PlaygroundToolPermissionPolicy policy) async {
    state = state.copyWith(toolPolicy: policy);
    try {
      await ref
          .read(agentRepositoryProvider)
          .writeStudioPref(
            workspaceId,
            'playground_tool_policy',
            policy.encode(),
          );
    } catch (_) {}
  }

  Future<void> setConversationMode(String convId, PlaygroundMode mode) async {
    final current = state.playgroundConversations
        .where((c) => c.id == convId)
        .firstOrNull;
    if (current == null || current.mode == mode) return;
    await _repo.savePlaygroundConversation(
      current.copyWith(mode: mode, updatedAt: DateTime.now()),
    );
    await _load();
  }

  Future<String> createPlaygroundConversation({
    required String modelId,
    String title = 'New Model Chat',
    String systemPrompt = '',
    double temperature = 0.7,
    double topP = 0.95,
    int maxTokens = 2048,
    String reasoningEffort = '',
    PlaygroundMode mode = PlaygroundMode.rawModel,
  }) async {
    final id = _uuid.v4();
    await _repo.savePlaygroundConversation(
      ModelPlaygroundConversation(
        id: id,
        workspaceId: workspaceId,
        modelId: modelId,
        title: title,
        systemPrompt: systemPrompt,
        temperature: temperature,
        topP: topP,
        maxTokens: maxTokens,
        reasoningEffort: reasoningEffort,
        mode: mode,
        updatedAt: DateTime.now(),
      ),
    );
    await _load();
    await selectPlaygroundConversation(id);
    return id;
  }

  /// Persists per-conversation model & generation settings (and supports
  /// switching models mid-conversation without losing message history).
  Future<void> updatePlaygroundConversationSettings({
    required String convId,
    String? modelId,
    String? systemPrompt,
    double? temperature,
    double? topP,
    int? maxTokens,
    String? reasoningEffort,
  }) async {
    final current = state.playgroundConversations
        .where((c) => c.id == convId)
        .firstOrNull;
    if (current == null) return;
    await _repo.savePlaygroundConversation(
      current.copyWith(
        modelId: modelId ?? current.modelId,
        systemPrompt: systemPrompt ?? current.systemPrompt,
        temperature: temperature ?? current.temperature,
        topP: topP ?? current.topP,
        maxTokens: maxTokens ?? current.maxTokens,
        reasoningEffort: reasoningEffort ?? current.reasoningEffort,
        updatedAt: DateTime.now(),
      ),
    );
    await _load();
  }

  Future<void> renamePlaygroundConversation(
    String convId,
    String newTitle,
  ) async {
    final trimmed = newTitle.trim();
    if (trimmed.isEmpty) return;
    var current = state.playgroundConversations
        .where((c) => c.id == convId)
        .firstOrNull;
    if (current == null) {
      final all = await _repo.listPlaygroundConversations(workspaceId);
      current = all.where((c) => c.id == convId).firstOrNull;
    }
    if (current == null) return;
    final updated = current.copyWith(title: trimmed, updatedAt: DateTime.now());
    await _repo.savePlaygroundConversation(updated);
    if (ref.mounted) {
      final nextList = [
        for (final c in state.playgroundConversations)
          if (c.id == convId) updated else c,
      ];
      state = state.copyWith(playgroundConversations: nextList);
    }
    await _load();
  }

  static bool _isDefaultChatTitle(String title) {
    final t = title.trim().toLowerCase();
    return t.isEmpty ||
        t == 'new model chat' ||
        t == 'new chat' ||
        t == 'untitled';
  }

  Future<void> deletePlaygroundConversation(String convId) async {
    await _repo.deletePlaygroundConversation(convId);
    if (state.activePlaygroundConvId == convId) {
      state = state.copyWith(
        activePlaygroundConvId: () => null,
        activePlaygroundMessages: const [],
      );
    }
    await _load();
  }

  void _setConvStreamState(
    String convId, {
    String? text,
    String? reasoning,
    List<PlaygroundToolExecutionRecord>? tools,
  }) {
    if (!ref.mounted) return;
    state = state.copyWith(
      streamingTextByConv: text != null
          ? {...state.streamingTextByConv, convId: text}
          : null,
      streamingReasoningByConv: reasoning != null
          ? {...state.streamingReasoningByConv, convId: reasoning}
          : null,
      liveToolTimelineByConv: tools != null
          ? {...state.liveToolTimelineByConv, convId: tools}
          : null,
    );
  }

  void _clearConvStreamState(
    String convId, {
    bool markUnreadIfNotActive = false,
    List<ModelPlaygroundMessage>? refreshedMessages,
    String? Function()? playgroundError,
  }) {
    if (!ref.mounted) return;
    final nextSending = {...state.sendingPlaygroundConvIds}..remove(convId);
    final nextText = {...state.streamingTextByConv}..remove(convId);
    final nextReason = {...state.streamingReasoningByConv}..remove(convId);
    final nextTools = {...state.liveToolTimelineByConv}..remove(convId);
    final isViewing = state.activePlaygroundConvId == convId;
    final nextUnread = {...state.unreadPlaygroundConvIds};
    if (markUnreadIfNotActive && !isViewing) {
      nextUnread.add(convId);
    }
    state = state.copyWith(
      activePlaygroundMessages: isViewing ? refreshedMessages : null,
      sendingPlaygroundConvIds: nextSending,
      unreadPlaygroundConvIds: nextUnread,
      streamingTextByConv: nextText,
      streamingReasoningByConv: nextReason,
      liveToolTimelineByConv: nextTools,
      pendingApproval: () => null,
      playgroundError: playgroundError,
    );
  }

  void cancelPlaygroundStream([String? convId]) {
    final target = convId ?? state.activePlaygroundConvId;
    if (target == null) return;
    _playgroundCancels.remove(target)?.cancel('Stopped by user');
    _clearConvStreamState(target);
  }

  Future<void> sendPlaygroundPrompt({
    required WorkspaceModel model,
    required String prompt,
    required String systemPrompt,
    required double temperature,
    double topP = 0.95,
    int maxTokens = 2048,
    String reasoningEffort = '',
    List<PlaygroundAttachment> attachments = const [],
    PlaygroundMode mode = PlaygroundMode.rawModel,
    String? workspaceRootPath,
    PlaygroundImageParams? imageParams,
  }) async {
    final text = prompt.trim();
    if (text.isEmpty && attachments.isEmpty) return;

    var convId = state.activePlaygroundConvId;
    if (convId == null) {
      convId = await createPlaygroundConversation(
        modelId: model.id,
        title: 'New Chat',
        systemPrompt: systemPrompt,
        temperature: temperature,
        topP: topP,
        maxTokens: maxTokens,
        reasoningEffort: reasoningEffort,
        mode: mode,
      );
    } else {
      await updatePlaygroundConversationSettings(
        convId: convId,
        modelId: model.id,
        systemPrompt: systemPrompt,
        temperature: temperature,
        topP: topP,
        maxTokens: maxTokens,
        reasoningEffort: reasoningEffort,
      );
    }

    final userMsg = ModelPlaygroundMessage(
      id: _uuid.v4(),
      conversationId: convId,
      role: 'user',
      content: text,
      modelRef: model.modelIdentifier,
      attachments: attachments,
      createdAt: DateTime.now(),
    );
    await _repo.addPlaygroundMessage(userMsg);

    Future<void> recordErrorReply(String errMsg) async {
      await _repo.addPlaygroundMessage(
        ModelPlaygroundMessage(
          id: _uuid.v4(),
          conversationId: convId!,
          role: 'error',
          content: errMsg,
          modelRef: model.name,
          createdAt: DateTime.now(),
        ),
      );
      final afterErr = await _repo.listPlaygroundMessages(convId!);
      _clearConvStreamState(
        convId!,
        markUnreadIfNotActive: true,
        refreshedMessages: afterErr,
        playgroundError: () => errMsg,
      );
    }

    var provider = model.providerConnectionId == null
        ? null
        : state.providers
            .where((p) => p.id == model.providerConnectionId)
            .firstOrNull;
    if (provider == null && model.format == ModelFormat.ollamaBlob) {
      final ep = _extractOllamaEndpoint(model.localPath);
      provider = await _ensureOllamaConnection(ep);
      await _repo.saveModel(
        model.copyWith(providerConnectionId: () => provider!.id),
      );
      await _load();
    }

    // ── Image-Generation Chat Branch (Integrated directly in Model Playground) ──
    final preCaps = ModelCapabilitiesResolver.resolve(
      model,
      connection: provider,
    );
    final isImageGenModel =
        preCaps.supports(ModelModalityCapability.imageGeneration);
    if (isImageGenModel) {
      final updatedHistory = await _repo.listPlaygroundMessages(convId);
      _playgroundCancels[convId]?.cancel('Superseded');
      final cancelToken = CancelToken();
      _playgroundCancels[convId] = cancelToken;

      state = state.copyWith(
        activePlaygroundMessages:
            state.activePlaygroundConvId == convId ? updatedHistory : null,
        sendingPlaygroundConvIds: {...state.sendingPlaygroundConvIds, convId},
        unreadPlaygroundConvIds: {...state.unreadPlaygroundConvIds}
          ..remove(convId),
        streamingTextByConv: {
          ...state.streamingTextByConv,
          convId: 'Preparing image generation…',
        },
        streamingReasoningByConv: {...state.streamingReasoningByConv, convId: ''},
        playgroundError: () => null,
      );

      try {
        final params = imageParams ?? const PlaygroundImageParams();
        final refImg = attachments
            .where((a) => a.kind == PlaygroundAttachmentKind.image)
            .firstOrNull;
        final task = refImg != null
            ? MediaGenerationTask.imageToImage
            : MediaGenerationTask.textToImage;
        final useComfy = provider?.kind == ProviderKind.comfyUi;
        final rootPath = (workspaceRootPath != null &&
                workspaceRootPath.trim().isNotEmpty)
            ? workspaceRootPath.trim()
            : Directory.systemTemp.path;

        if (!useComfy) {
          provider ??= await _ensureManagedRuntimeConnection();
          final mgr = ref.read(managedRuntimeManagerProvider);
          if (!mgr.state.status.isInstalled) {
            _setConvStreamState(
              convId,
              text: 'Installing ANTIC Managed Runtime under the hood…',
            );
            await mgr.installOrReuse(cancelToken: cancelToken);
          }
        }

        final targetModel =
            model.localPath.isNotEmpty ? model.localPath : model.modelIdentifier;
        final req = MediaGenerationRequest(
          task: task,
          backend: useComfy
              ? MediaGenerationBackendKind.comfyUi
              : MediaGenerationBackendKind.anticManagedDiffusers,
          endpointUrl: provider?.endpointUrl ?? 'http://127.0.0.1:18420',
          checkpointName: targetModel,
          prompt: text,
          negativePrompt: params.negativePrompt,
          inputImagePath: refImg?.path,
          width: params.width,
          height: params.height,
          steps: params.steps,
          cfgScale: params.cfgScale,
          seed: params.seed,
          batchSize: params.batchSize,
          denoiseStrength: params.denoiseStrength,
          supportsNegativePrompt: params.supportsNegativePrompt,
        );

        final List<GeneratedMediaItem> outputs;
        if (useComfy) {
          final single = await ref.read(comfyUiMediaAdapterProvider).generate(
                workspaceId: workspaceId,
                workspaceRootPath: rootPath,
                modelId: model.id,
                request: req,
                cancelToken: cancelToken,
                onProgress: (prog) => _setConvStreamState(
                  convId!,
                  text: '${prog.stage} (${(prog.progress * 100).round()}%)',
                ),
              );
          outputs = [single];
        } else {
          outputs = await ref.read(managedDiffusersMediaAdapterProvider).generate(
                workspaceId: workspaceId,
                workspaceRootPath: rootPath,
                modelId: model.id,
                request: req,
                cancelToken: cancelToken,
                onProgress: (prog) => _setConvStreamState(
                  convId!,
                  text: '${prog.stage} (${(prog.progress * 100).round()}%)',
                ),
              );
        }

        final genAttachments = <PlaygroundAttachment>[];
        for (final item in outputs) {
          await _repo.saveGeneratedMedia(item);
          final f = File(item.filePath);
          genAttachments.add(
            PlaygroundAttachment(
              id: item.id,
              name: p.basename(item.filePath),
              path: item.filePath,
              kind: PlaygroundAttachmentKind.image,
              mimeType: item.mimeType,
              sizeBytes: await f.exists() ? await f.length() : 0,
            ),
          );
        }

        await _repo.addPlaygroundMessage(
          ModelPlaygroundMessage(
            id: _uuid.v4(),
            conversationId: convId,
            role: 'assistant',
            content:
                'Generated ${outputs.length} image${outputs.length == 1 ? '' : 's'} '
                '(${params.width}×${params.height}, ${params.steps} steps'
                '${params.seed != null ? ', seed ${params.seed}' : ''}).',
            modelRef: model.name,
            attachments: genAttachments,
            createdAt: DateTime.now(),
          ),
        );

        if (model.inferenceStatus != InferenceConfigStatus.ready) {
          await _repo.saveModel(
            model.copyWith(
              providerConnectionId: () => provider?.id,
              inferenceStatus: InferenceConfigStatus.ready,
              inferenceNotes:
                  'Verified via real image generation (${params.width}×${params.height}).',
            ),
          );
          await _load();
        }

        final after = await _repo.listPlaygroundMessages(convId);
        _clearConvStreamState(
          convId,
          markUnreadIfNotActive: true,
          refreshedMessages: after,
        );
      } catch (e) {
        if (cancelToken.isCancelled) {
          _clearConvStreamState(convId, playgroundError: () => null);
        } else {
          await recordErrorReply(e.toString().replaceFirst('Exception: ', ''));
        }
      } finally {
        if (_playgroundCancels[convId] == cancelToken) {
          _playgroundCancels.remove(convId);
        }
      }
      return;
    }

    if (provider == null) {
      await recordErrorReply(
        'No inference engine linked to "${model.name}". Configure a compatible engine from the Workspace Model Registry or Model Details.',
      );
      return;
    }

    // Validate outgoing attachment compatibility against the model's real capabilities.
    final attachIssues = ModelCapabilitiesResolver.checkAttachmentCompatibility(
      model: model,
      attachments: attachments,
      connection: provider,
    );
    if (attachIssues.isNotEmpty) {
      await recordErrorReply(attachIssues.join(' '));
      return;
    }

    final updatedHistory = await _repo.listPlaygroundMessages(convId);
    _playgroundCancels[convId]?.cancel('Superseded');
    final cancelToken = CancelToken();
    _playgroundCancels[convId] = cancelToken;

    state = state.copyWith(
      activePlaygroundMessages:
          state.activePlaygroundConvId == convId ? updatedHistory : null,
      sendingPlaygroundConvIds: {...state.sendingPlaygroundConvIds, convId},
      unreadPlaygroundConvIds: {...state.unreadPlaygroundConvIds}..remove(convId),
      streamingTextByConv: {...state.streamingTextByConv, convId: ''},
      streamingReasoningByConv: {...state.streamingReasoningByConv, convId: ''},
      liveToolTimelineByConv: {...state.liveToolTimelineByConv, convId: const []},
      playgroundError: () => null,
    );

    final caps = ModelCapabilitiesResolver.resolve(
      model,
      connection: provider,
    );
    final reasoningCfg =
        caps.supportsReasoning &&
            reasoningEffort.isNotEmpty &&
            reasoningEffort.toLowerCase() != 'off'
        ? AnticReasoningConfig(
            enabled: true,
            effort: reasoningEffort.toLowerCase(),
          )
        : const AnticReasoningConfig(enabled: false);

    try {
      // Build actual multimodal + extracted-document messages from history
      // (skip error bubbles from prior failed turns).
      final outgoingMessages = <AnticInteractionMessage>[];
      for (final m in updatedHistory) {
        if (m.role == 'error') continue;
        if (m.role == 'assistant') {
          outgoingMessages.add(AnticInteractionMessage.agent(m.content));
        } else {
          // Only attach image parts if the active model supports vision;
          // document text is always extracted and included.
          final safeAtts = m.attachments
              .where(
                (a) =>
                    a.kind == PlaygroundAttachmentKind.document ||
                    (a.kind == PlaygroundAttachmentKind.image &&
                        caps.supportsVision),
              )
              .toList(growable: false);
          final parts = await AttachmentProcessor.buildContentParts(
            promptText: m.content,
            attachments: safeAtts,
          );
          outgoingMessages.add(
            AnticInteractionMessage(
              role: AnticMessageRole.human,
              parts: parts.isEmpty ? [AnticContentPart.text(m.content)] : parts,
            ),
          );
        }
      }

      String finalText = '';
      String finalReasoning = '';
      List<PlaygroundToolExecutionRecord> executedTools = const [];

      if (mode == PlaygroundMode.agentic) {
        _setConvStreamState(convId, tools: const []);
        final rootPath = (workspaceRootPath != null &&
                workspaceRootPath.trim().isNotEmpty)
            ? workspaceRootPath.trim()
            : Directory.current.path;
        final executor = PlaygroundToolExecutor(
          workspaceId: workspaceId,
          workspaceRootPath: rootPath,
          retrievalService: ref.read(conversationRetrievalServiceProvider),
          onSetConversationTitle: (newTitle) =>
              renamePlaygroundConversation(convId!, newTitle),
        );
        final runner = PlaygroundAgenticRunner(
          gateway: _gateway,
          executor: executor,
        );
        final osContext = Platform.isWindows
            ? 'Host OS: Windows (Shell: PowerShell 5.1 — use PowerShell cmdlets like Get-ChildItem, \$env:USERPROFILE\\Desktop; NEVER use Linux bash flags like ls -l or /home/user).'
            : Platform.isMacOS
            ? 'Host OS: macOS (Shell: /bin/sh).'
            : 'Host OS: Linux (Shell: /bin/sh).';
        final agenticFormatPrompt =
            'You are running inside ANTIC Agentic Mode with REAL local tool execution (terminal, workspace filesystem, conversation recall). '
            'Even if earlier turns in this conversation were answered in Raw Mode without tools, tools ARE NOW ACTIVE for this turn—use them immediately when asked. '
            'Never claim you are a cloud-only model without terminal or file access. '
            '$osContext '
            'Workspace root: $rootPath. '
            'When the user asks about previous conversations or past messages, ALWAYS call search_conversations or search_messages (never run_command). '
            'When the user asks to inspect files outside the workspace (such as Desktop) or run commands, use run_command with valid native shell syntax. '
            'Always briefly show your step-by-step thinking inside <think>...</think> tags before your final answer. '
            'Format responses in rich Markdown (headings, bullet lists, tables, fenced code blocks with language tags, '
            'and > [!NOTE] / > [!WARNING] callouts). When presenting structured summaries or metrics, you may also emit '
            '```antic-card\n{"title":"...","body":"...","items":[{"label":"...","value":"..."}]}\n``` or '
            '```antic-chart\n{"title":"...","data":[{"label":"...","value":10}]}\n``` blocks.';
        final composedAgenticSys = systemPrompt.trim().isEmpty
            ? agenticFormatPrompt
            : '${systemPrompt.trim()}\n\n$agenticFormatPrompt';
        try {
          final runResult = await runner.run(
            provider: provider,
            baseRequest: AnticInteractionRequest(
              modelIdentifier: model.modelIdentifier,
              systemInstructions: composedAgenticSys,
              temperature: temperature,
              topP: caps.supportsTopP ? topP : null,
              maxTokens: maxTokens,
              reasoning: reasoningCfg,
              stream: true,
              messages: outgoingMessages,
            ),
            supportsNativeTools: caps.supportsNativeTools,
            policy: state.toolPolicy,
            cancelToken: cancelToken,
            onTimelineUpdate: (records) {
              _setConvStreamState(convId!, tools: records);
            },
            onReasoningDelta: (reasoning) {
              _setConvStreamState(convId!, reasoning: reasoning);
            },
            onTextDelta: (delta) {
              _setConvStreamState(convId!, text: delta);
            },
            onApprovalRequired: (approvalReq) async {
              if (!ref.mounted) return false;
              state = state.copyWith(pendingApproval: () => approvalReq);
              try {
                return await approvalReq.decision;
              } finally {
                if (ref.mounted) {
                  state = state.copyWith(pendingApproval: () => null);
                }
              }
            },
          );
          final split = _extractThinkTags(runResult.finalText);
          finalText = split.body;
          finalReasoning = [
            if (runResult.reasoningText.isNotEmpty) runResult.reasoningText,
            if (split.thinking.isNotEmpty) split.thinking,
          ].join('\n\n').trim();
          executedTools = runResult.toolRecords;
        } finally {
          executor.disposeAllProcesses();
        }
      } else {
        final streamBuf = StringBuffer();
        final reasoningBuf = StringBuffer();
        final response = await _gateway.executeInteraction(
          provider: provider,
          cancelToken: cancelToken,
          request: AnticInteractionRequest(
            modelIdentifier: model.modelIdentifier,
            systemInstructions: systemPrompt,
            temperature: temperature,
            topP: caps.supportsTopP ? topP : null,
            maxTokens: maxTokens,
            reasoning: reasoningCfg,
            stream: true,
            messages: outgoingMessages,
          ),
          onStreamEvent: (ev) {
            if (ev.type == AnticStreamEventType.textDelta &&
                ev.text.isNotEmpty) {
              streamBuf.write(ev.text);
              if (ref.mounted) {
                final liveSplit = _extractThinkTags(streamBuf.toString());
                final combinedThink = [
                  if (reasoningBuf.isNotEmpty) reasoningBuf.toString(),
                  if (liveSplit.thinking.isNotEmpty) liveSplit.thinking,
                ].join('\n').trim();
                _setConvStreamState(
                  convId!,
                  text: liveSplit.body,
                  reasoning: combinedThink,
                );
              }
            } else if (ev.type == AnticStreamEventType.reasoningDelta &&
                ev.text.isNotEmpty) {
              reasoningBuf.write(ev.text);
              _setConvStreamState(convId!, reasoning: reasoningBuf.toString());
            }
          },
        );
        final rawText = response.text.isNotEmpty
            ? response.text
            : streamBuf.toString().trim();
        final split = _extractThinkTags(rawText);
        finalText = split.body;
        final rawReason = response.reasoningText.isNotEmpty
            ? response.reasoningText
            : reasoningBuf.toString().trim();
        finalReasoning = [
          if (rawReason.isNotEmpty) rawReason,
          if (split.thinking.isNotEmpty) split.thinking,
        ].join('\n\n').trim();
      }
      if (finalText.isNotEmpty || executedTools.isNotEmpty) {
        await _repo.addPlaygroundMessage(
          ModelPlaygroundMessage(
            id: _uuid.v4(),
            conversationId: convId,
            role: 'assistant',
            content: finalText.isNotEmpty
                ? finalText
                : 'Completed ${executedTools.length} tool operation(s).',
            modelRef: model.name,
            reasoningText: finalReasoning,
            toolEvents: executedTools,
            createdAt: DateTime.now(),
          ),
        );
      }
      if (model.inferenceStatus != InferenceConfigStatus.ready) {
        final verifiedProvider = provider;
        await _repo.saveModel(
          model.copyWith(
            providerConnectionId: () => verifiedProvider.id,
            inferenceStatus: InferenceConfigStatus.ready,
            inferenceNotes:
                'Verified via live inference on ${verifiedProvider.name} (${verifiedProvider.endpointUrl}).',
          ),
        );
        await _load();
      }
      final after = await _repo.listPlaygroundMessages(convId);
      _clearConvStreamState(
        convId,
        markUnreadIfNotActive: true,
        refreshedMessages: after,
      );

      // Generate the conversation title ONCE after the first meaningful user
      // message and assistant response, then keep it stable unless the user
      // manually renames it.
      final convNow = state.playgroundConversations
          .where((c) => c.id == convId)
          .firstOrNull;
      final shouldGenerateTitle =
          convNow != null &&
          _isDefaultChatTitle(convNow.title) &&
          text.length >= 3 &&
          finalText.isNotEmpty;
      if (shouldGenerateTitle) {
        unawaited(
          _generateTitleWithModel(
            convId: convId,
            provider: provider,
            model: model,
            recentMessages: after,
          ),
        );
      }
    } catch (e) {
      if (!ref.mounted) return;
      final isCancelled = cancelToken.isCancelled;
      if (isCancelled) {
        _clearConvStreamState(convId, playgroundError: () => null);
      } else {
        await recordErrorReply(e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (_playgroundCancels[convId] == cancelToken) {
        _playgroundCancels.remove(convId);
      }
    }
  }

  Future<void> _generateTitleWithModel({
    required String convId,
    required ProviderConnection provider,
    required WorkspaceModel model,
    required List<ModelPlaygroundMessage> recentMessages,
  }) async {
    try {
      final snippet = recentMessages
          .where((m) => m.role == 'user' || m.role == 'assistant')
          .take(6)
          .map(
            (m) =>
                '${m.role == 'user' ? 'User' : 'Assistant'}: ${m.content.length > 220 ? '${m.content.substring(0, 220)}…' : m.content}',
          )
          .join('\n');
      if (snippet.trim().isEmpty) return;
      final res = await _gateway.executeInteraction(
        provider: provider,
        request: AnticInteractionRequest(
          modelIdentifier: model.modelIdentifier,
          systemInstructions:
              'Generate a concise 2 to 5 word title for this conversation. '
              'If the user explicitly asked for a specific title, output that exact title. '
              'Reply with ONLY the title text — no quotes, no markdown, no prefixes, no trailing period.',
          messages: [AnticInteractionMessage.human(snippet)],
          reasoning: const AnticReasoningConfig(
            enabled: false,
            effort: 'Off',
          ),
          temperature: 0.2,
          maxTokens: 48,
          stream: false,
        ),
      );
      final rawBody = _extractThinkTags(res.text).body.trim();
      final firstLine = rawBody
          .split(RegExp(r'\r?\n'))
          .map((l) => l.trim())
          .firstWhere((l) => l.isNotEmpty, orElse: () => '');
      var cleaned = firstLine
          .replaceFirst(RegExp(r'^(title|chat title)\s*:\s*', caseSensitive: false), '')
          .replaceAll(RegExp(r'^["\x27*#\-\s]+|["\x27*#.\s]+$'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (cleaned.length > 60) {
        cleaned = '${cleaned.substring(0, 57).trimRight()}…';
      }
      if (cleaned.isNotEmpty && ref.mounted) {
        await renamePlaygroundConversation(convId, cleaned);
      }
    } catch (_) {
      // Non-fatal: keep existing title if background title generation fails.
    }
  }

  static ({String thinking, String body}) _extractThinkTags(String raw) {
    final matches = RegExp(
      r'<think>([\s\S]*?)</think>',
      caseSensitive: false,
    ).allMatches(raw);
    if (matches.isEmpty) {
      final openIdx = raw.toLowerCase().indexOf('<think>');
      if (openIdx != -1) {
        return (
          thinking: raw.substring(openIdx + 7).trim(),
          body: raw.substring(0, openIdx).trim(),
        );
      }
      return (thinking: '', body: raw);
    }
    final thinkBuf = StringBuffer();
    for (final m in matches) {
      final t = m.group(1)?.trim() ?? '';
      if (t.isNotEmpty) {
        if (thinkBuf.isNotEmpty) thinkBuf.writeln('\n');
        thinkBuf.write(t);
      }
    }
    final body = raw
        .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '')
        .trim();
    return (thinking: thinkBuf.toString(), body: body);
  }

  // ── Unified Media Generation (ComfyUI Image & Video) ──────────────────────

  Future<ComfyUiHealthResult> checkComfyUiHealth(String endpointUrl) =>
      ref.read(comfyUiMediaAdapterProvider).checkHealthAndCheckpoints(endpointUrl);

  Future<GeneratedMediaItem?> generateMedia({
    required Workspace workspace,
    required MediaGenerationRequest request,
    required String modelId,
  }) async {
    _mediaCancel?.cancel('Superseded');
    final token = CancelToken();
    _mediaCancel = token;
    state = state.copyWith(
      isGeneratingMedia: true,
      mediaError: () => null,
      mediaProgress: () =>
          const MediaGenerationProgress(stage: 'Starting…', progress: 0.05),
    );
    try {
      final root = workspace.location.trim().isNotEmpty &&
              workspace.deployment == DeploymentType.local
          ? workspace.location.trim()
          : Directory.systemTemp.path;
      final List<GeneratedMediaItem> items;
      if (request.backend == MediaGenerationBackendKind.anticManagedDiffusers) {
        items = await ref.read(managedDiffusersMediaAdapterProvider).generate(
              workspaceId: workspaceId,
              workspaceRootPath: root,
              modelId: modelId,
              request: request,
              cancelToken: token,
              onProgress: (p) {
                if (ref.mounted) {
                  state = state.copyWith(mediaProgress: () => p);
                }
              },
            );
      } else {
        final single = await ref.read(comfyUiMediaAdapterProvider).generate(
              workspaceId: workspaceId,
              workspaceRootPath: root,
              modelId: modelId,
              request: request,
              cancelToken: token,
              onProgress: (p) {
                if (ref.mounted) {
                  state = state.copyWith(mediaProgress: () => p);
                }
              },
            );
        items = [single];
      }
      for (final item in items) {
        await _repo.saveGeneratedMedia(item);
      }
      await _load();
      if (ref.mounted) {
        state = state.copyWith(
          isGeneratingMedia: false,
          mediaProgress: () => null,
        );
      }
      return items.isNotEmpty ? items.first : null;
    } catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          isGeneratingMedia: false,
          mediaProgress: () => null,
          mediaError: () => token.isCancelled
              ? null
              : e.toString().replaceFirst('Exception: ', ''),
        );
      }
      return null;
    } finally {
      if (_mediaCancel == token) _mediaCancel = null;
    }
  }

  void cancelMediaGeneration() {
    _mediaCancel?.cancel('Cancelled by user');
    _mediaCancel = null;
    if (ref.mounted) {
      state = state.copyWith(
        isGeneratingMedia: false,
        mediaProgress: () => null,
      );
    }
  }

  Future<void> deleteGeneratedMedia(GeneratedMediaItem item) async {
    await _repo.deleteGeneratedMedia(item.id);
    if (!kIsWeb && item.filePath.isNotEmpty) {
      try {
        final f = File(item.filePath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    await _load();
  }

  /// Automatic end-to-end provisioning for a locally registered Diffusers
  /// image-generation model using ANTIC's shared installation-level runtime:
  /// 1. Validate capabilities, architecture & pipeline against compatibility registry
  /// 2. Check local hardware, VRAM & disk requirements
  /// 3. Install or reuse shared ANTIC Managed Runtime (never duplicates across workspaces)
  /// 4. Link workspace model to ANTIC Managed Runtime connection
  /// 5. Load model & execute real minimal inference health test
  /// 6. Mark model Ready ONLY after health test succeeds
  Future<ModelCompatibilityEvaluation> provisionManagedMediaModel({
    required WorkspaceModel model,
    void Function(ModelProvisioningUpdate update)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final mgr = ref.read(managedRuntimeManagerProvider);
    onProgress?.call(
      const ModelProvisioningUpdate(
        stepIndex: 1,
        totalSteps: 6,
        stage: 'Detecting hardware and checking compatibility…',
        fraction: 0.1,
      ),
    );
    final runtimeState = mgr.state.hardwareProfile == null
        ? await mgr.initialize()
        : mgr.state;
    final assessment = runtimeState.assessment!;

    final repoKey =
        model.sourceRepo.isNotEmpty ? model.sourceRepo : model.modelIdentifier;
    final eval = ModelCompatibilityRegistry.evaluateForManagedRuntime(
      repoId: repoKey,
      hardware: assessment,
      pipelineClassName: model.architecture,
      repoFiles: model.localPath.isNotEmpty && Directory(model.localPath).existsSync()
          ? Directory(model.localPath)
              .listSync()
              .map((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last)
              .toList(growable: false)
          : const [],
    );

    if (!eval.executableNow) {
      final reason = eval.blockingIssues.isNotEmpty
          ? eval.blockingIssues.join(' ')
          : eval.summary;
      await _repo.saveModel(
        model.copyWith(
          inferenceStatus: InferenceConfigStatus.incompatible,
          inferenceNotes: reason,
        ),
      );
      await _load();
      return eval;
    }

    onProgress?.call(
      const ModelProvisioningUpdate(
        stepIndex: 2,
        totalSteps: 6,
        stage: 'Preparing ANTIC Managed Runtime…',
        fraction: 0.25,
      ),
    );
    final reused = await mgr.installOrReuse(
      cancelToken: cancelToken,
      onProgress: (p) {
        onProgress?.call(
          ModelProvisioningUpdate(
            stepIndex: 3,
            totalSteps: 6,
            stage: p.stage,
            fraction: 0.25 + (p.fraction * 0.45),
            detail: p.detail,
          ),
        );
      },
    );

    onProgress?.call(
      ModelProvisioningUpdate(
        stepIndex: 4,
        totalSteps: 6,
        stage: reused
            ? 'Reused installed ANTIC Managed Runtime — starting worker…'
            : 'Starting ANTIC Managed Runtime worker…',
        fraction: 0.75,
        reusedExistingRuntime: reused,
      ),
    );
    await mgr.start();

    // Ensure a workspace provider connection points to the shared managed runtime.
    final providers = await _repo.listProviders(workspaceId);
    final existingConn = providers
        .where((p) => p.kind == ProviderKind.anticManagedRuntime)
        .firstOrNull;
    final ProviderConnection conn;
    if (existingConn != null) {
      conn = existingConn;
    } else {
      conn = ProviderConnection(
        id: _uuid.v4(),
        workspaceId: workspaceId,
        name: 'ANTIC Managed Runtime',
        kind: ProviderKind.anticManagedRuntime,
        endpointUrl: mgr.state.endpointUrl,
        isConnected: true,
        lastVerifiedAt: DateTime.now(),
      );
      await _repo.saveProvider(conn);
    }

    final targetPath =
        model.localPath.isNotEmpty ? model.localPath : model.modelIdentifier;
    await _repo.saveModel(
      model.copyWith(
        providerConnectionId: () => conn.id,
        inferenceStatus: InferenceConfigStatus.loading,
        inferenceNotes: 'Loading model and running inference health test…',
      ),
    );
    await _load();

    onProgress?.call(
      ModelProvisioningUpdate(
        stepIndex: 5,
        totalSteps: 6,
        stage: 'Loading model and running inference health test…',
        fraction: 0.88,
        reusedExistingRuntime: reused,
      ),
    );
    try {
      await mgr.loadAndValidateModel(
        modelPath: targetPath,
        cpuOffload: eval.requiresCpuOffload,
      );
      final specCaps = eval.spec?.supportedTasks ??
          const {ModelModalityCapability.imageGeneration};
      await _repo.saveModel(
        model.copyWith(
          providerConnectionId: () => conn.id,
          capabilitiesJson: ModelModalityCapability.encodeSet(specCaps),
          inferenceStatus: InferenceConfigStatus.ready,
          inferenceNotes:
              'Validated on ANTIC Managed Runtime (${mgr.state.backend.label}).',
        ),
      );
      await _load();
      onProgress?.call(
        ModelProvisioningUpdate(
          stepIndex: 6,
          totalSteps: 6,
          stage: 'Model is Ready for local image generation.',
          fraction: 1.0,
          reusedExistingRuntime: reused,
        ),
      );
      return eval;
    } catch (e) {
      await _repo.saveModel(
        model.copyWith(
          providerConnectionId: () => conn.id,
          inferenceStatus: InferenceConfigStatus.unavailable,
          inferenceNotes: 'Validation failed: $e',
        ),
      );
      await _load();
      rethrow;
    }
  }
}

final modelHubControllerProvider =
    NotifierProvider.family<ModelHubController, ModelHubState, String>(
      ModelHubController.new,
    );
