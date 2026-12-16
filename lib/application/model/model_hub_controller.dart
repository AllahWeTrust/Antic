import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../domain/model/inference_compatibility.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_capabilities.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_repository.dart';
import '../../domain/model/model_types.dart';
import '../../domain/model/universal_connector.dart';
import '../../domain/platform/native_file_picker.dart';
import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/workspace.dart';
import '../../infrastructure/model/attachment_processor.dart';
import '../../infrastructure/model/model_acquisition_service.dart';
import '../../infrastructure/model/model_provider_gateway.dart';
import '../providers.dart';

class ModelHubState {
  const ModelHubState({
    required this.workspaceId,
    this.providers = const [],
    this.models = const [],
    this.downloads = const [],
    this.playgroundConversations = const [],
    this.activePlaygroundConvId,
    this.activePlaygroundMessages = const [],
    this.streamingPlaygroundText = '',
    this.isSendingPlayground = false,
    this.playgroundError,
    this.pendingInferenceConfigModelId,
    this.isLoading = true,
  });

  final String workspaceId;
  final List<ProviderConnection> providers;
  final List<WorkspaceModel> models;
  final List<ModelDownloadTask> downloads;
  final List<ModelPlaygroundConversation> playgroundConversations;
  final String? activePlaygroundConvId;
  final List<ModelPlaygroundMessage> activePlaygroundMessages;
  final String streamingPlaygroundText;
  final bool isSendingPlayground;
  final String? playgroundError;
  final String? pendingInferenceConfigModelId;
  final bool isLoading;

  ModelHubState copyWith({
    List<ProviderConnection>? providers,
    List<WorkspaceModel>? models,
    List<ModelDownloadTask>? downloads,
    List<ModelPlaygroundConversation>? playgroundConversations,
    String? Function()? activePlaygroundConvId,
    List<ModelPlaygroundMessage>? activePlaygroundMessages,
    String? streamingPlaygroundText,
    bool? isSendingPlayground,
    String? Function()? playgroundError,
    String? Function()? pendingInferenceConfigModelId,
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
    streamingPlaygroundText:
        streamingPlaygroundText ?? this.streamingPlaygroundText,
    isSendingPlayground: isSendingPlayground ?? this.isSendingPlayground,
    playgroundError: playgroundError != null
        ? playgroundError()
        : this.playgroundError,
    pendingInferenceConfigModelId: pendingInferenceConfigModelId != null
        ? pendingInferenceConfigModelId()
        : this.pendingInferenceConfigModelId,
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
  CancelToken? _playgroundCancel;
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

  /// Deletes the model's local files on disk (only when unshared by other
  /// registered models in this workspace) and unregisters it.
  Future<String> deleteModelAndFiles(WorkspaceModel model) async {
    final path = model.localPath.trim();
    if (path.isNotEmpty && !kIsWeb) {
      final sharedElsewhere = state.models.any(
        (m) => m.id != model.id && m.localPath == path,
      );
      if (sharedElsewhere) {
        await _repo.deleteModel(model.id);
        await _load();
        return 'Model unregistered. Files were kept because another registered model references "$path".';
      }
      final f = File(path);
      final d = Directory(path);
      if (await f.exists()) {
        await f.delete();
      } else if (await d.exists()) {
        await d.delete(recursive: true);
      }
    }
    await _repo.deleteModel(model.id);
    await _load();
    return 'Model unregistered and local artifact files deleted.';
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
    bool metadataVerified = false,
    String? authToken,
  }) async {
    final uri = Uri.tryParse(downloadUrl.trim());
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      throw Exception('Invalid download URL: "$downloadUrl".');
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
            validationStatus: checksumOk ? 'verified' : 'registered',
            validationNotes: checksumOk
                ? 'SHA-256 checksum verified on disk. Configure an inference engine below.'
                : 'Artifact downloaded and registered (no remote SHA-256 provided).',
            inferenceStatus: InferenceConfigStatus.configurationRequired,
            inferenceNotes:
                'Configure a compatible local inference engine and run Test Inference.',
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
    state = state.copyWith(
      activePlaygroundConvId: () => convId,
      activePlaygroundMessages: msgs,
      playgroundError: () => null,
    );
  }

  Future<String> createPlaygroundConversation({
    required String modelId,
    String title = 'New Model Chat',
    String systemPrompt = '',
    double temperature = 0.7,
    double topP = 0.95,
    int maxTokens = 2048,
    String reasoningEffort = '',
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
    final current = state.playgroundConversations
        .where((c) => c.id == convId)
        .firstOrNull;
    if (current == null) return;
    await _repo.savePlaygroundConversation(
      current.copyWith(title: trimmed, updatedAt: DateTime.now()),
    );
    await _load();
  }

  static String _deriveChatTitle(
    String text,
    List<PlaygroundAttachment> attachments,
  ) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final seed = clean.isNotEmpty
        ? clean
        : (attachments.isNotEmpty ? attachments.first.name : 'New Chat');
    return seed.length > 36 ? '${seed.substring(0, 36)}…' : seed;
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

  void cancelPlaygroundStream() {
    _playgroundCancel?.cancel('Stopped by user');
    _playgroundCancel = null;
    if (ref.mounted) {
      state = state.copyWith(
        isSendingPlayground: false,
        streamingPlaygroundText: '',
      );
    }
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
  }) async {
    final text = prompt.trim();
    if (text.isEmpty && attachments.isEmpty) return;

    var convId = state.activePlaygroundConvId;
    if (convId == null) {
      convId = await createPlaygroundConversation(
        modelId: model.id,
        title: _deriveChatTitle(text, attachments),
        systemPrompt: systemPrompt,
        temperature: temperature,
        topP: topP,
        maxTokens: maxTokens,
        reasoningEffort: reasoningEffort,
      );
    } else {
      final existingConv = state.playgroundConversations
          .where((c) => c.id == convId)
          .firstOrNull;
      final existingMsgs = await _repo.listPlaygroundMessages(convId);
      if (existingConv != null &&
          (existingMsgs.isEmpty || _isDefaultChatTitle(existingConv.title))) {
        await _repo.savePlaygroundConversation(
          existingConv.copyWith(
            title: _deriveChatTitle(text, attachments),
            modelId: model.id,
            systemPrompt: systemPrompt,
            temperature: temperature,
            topP: topP,
            maxTokens: maxTokens,
            reasoningEffort: reasoningEffort,
            updatedAt: DateTime.now(),
          ),
        );
        await _load();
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
      if (!ref.mounted) return;
      state = state.copyWith(
        activePlaygroundMessages: afterErr,
        isSendingPlayground: false,
        streamingPlaygroundText: '',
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
    _playgroundCancel?.cancel();
    final cancelToken = CancelToken();
    _playgroundCancel = cancelToken;

    state = state.copyWith(
      activePlaygroundMessages: updatedHistory,
      isSendingPlayground: true,
      streamingPlaygroundText: '',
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
          if (ev.type == AnticStreamEventType.textDelta && ev.text.isNotEmpty) {
            streamBuf.write(ev.text);
            if (ref.mounted) {
              state = state.copyWith(
                streamingPlaygroundText: streamBuf.toString(),
              );
            }
          } else if (ev.type == AnticStreamEventType.reasoningDelta &&
              ev.text.isNotEmpty) {
            reasoningBuf.write(ev.text);
          }
        },
      );
      final finalText = response.text.isNotEmpty
          ? response.text
          : streamBuf.toString().trim();
      final finalReasoning = response.reasoningText.isNotEmpty
          ? response.reasoningText
          : reasoningBuf.toString().trim();
      if (finalText.isNotEmpty) {
        await _repo.addPlaygroundMessage(
          ModelPlaygroundMessage(
            id: _uuid.v4(),
            conversationId: convId,
            role: 'assistant',
            content: finalText,
            modelRef: model.name,
            reasoningText: finalReasoning,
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
      if (!ref.mounted) return;
      state = state.copyWith(
        activePlaygroundMessages: after,
        isSendingPlayground: false,
        streamingPlaygroundText: '',
      );
    } catch (e) {
      if (!ref.mounted) return;
      final isCancelled = cancelToken.isCancelled;
      if (isCancelled) {
        state = state.copyWith(
          isSendingPlayground: false,
          streamingPlaygroundText: '',
          playgroundError: () => null,
        );
      } else {
        await recordErrorReply(e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (_playgroundCancel == cancelToken) _playgroundCancel = null;
    }
  }
}

final modelHubControllerProvider =
    NotifierProvider.family<ModelHubController, ModelHubState, String>(
      ModelHubController.new,
    );
