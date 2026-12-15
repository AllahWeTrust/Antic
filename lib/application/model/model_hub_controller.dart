import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../domain/model/model_entities.dart';
import '../../domain/model/model_repository.dart';
import '../../domain/model/model_types.dart';
import '../../domain/platform/native_file_picker.dart';
import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/workspace.dart';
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
    this.isSendingPlayground = false,
    this.playgroundError,
    this.isLoading = true,
  });

  final String workspaceId;
  final List<ProviderConnection> providers;
  final List<WorkspaceModel> models;
  final List<ModelDownloadTask> downloads;
  final List<ModelPlaygroundConversation> playgroundConversations;
  final String? activePlaygroundConvId;
  final List<ModelPlaygroundMessage> activePlaygroundMessages;
  final bool isSendingPlayground;
  final String? playgroundError;
  final bool isLoading;

  ModelHubState copyWith({
    List<ProviderConnection>? providers,
    List<WorkspaceModel>? models,
    List<ModelDownloadTask>? downloads,
    List<ModelPlaygroundConversation>? playgroundConversations,
    String? Function()? activePlaygroundConvId,
    List<ModelPlaygroundMessage>? activePlaygroundMessages,
    bool? isSendingPlayground,
    String? Function()? playgroundError,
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
    isSendingPlayground: isSendingPlayground ?? this.isSendingPlayground,
    playgroundError: playgroundError != null
        ? playgroundError()
        : this.playgroundError,
    isLoading: isLoading ?? this.isLoading,
  );
}

/// Workspace-scoped controller for Model Hub, Provider Connections,
/// Model Downloads, and Model Playground (strictly separate from Agent Studio).
class ModelHubController extends Notifier<ModelHubState> {
  ModelHubController(this.workspaceId);

  final String workspaceId;
  static const _uuid = Uuid();

  ModelRepository get _repo => ref.read(modelRepositoryProvider);
  ModelAcquisitionService get _acq => ref.read(modelAcquisitionServiceProvider);
  ModelProviderGateway get _gateway => ref.read(modelProviderGatewayProvider);

  @override
  ModelHubState build() {
    Future.microtask(_load);
    return ModelHubState(workspaceId: workspaceId);
  }

  Future<void> _load() async {
    final providers = await _repo.listProviders(workspaceId);
    final models = await _repo.listModels(workspaceId);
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
      final format = ModelFormat.inferFromFilename(f.name);
      final model = WorkspaceModel(
        id: _uuid.v4(),
        workspaceId: workspaceId,
        name: f.name,
        modelIdentifier: f.name,
        variant: f.name,
        category: ModelCategory.localArtifact,
        source: ModelAcquisitionSource.localImport,
        format: format,
        localPath: f.path,
        sizeBytes: f.sizeBytes,
        createdAt: DateTime.now(),
      );
      await _repo.saveModel(model);
    }
    await _load();
  }

  Future<void> deleteModel(String modelId) async {
    await _repo.deleteModel(modelId);
    await _load();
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
    String? authToken,
  }) async {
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
      downloadUrl: downloadUrl,
      targetDirectory: targetDirectory,
      totalBytes: totalBytes,
      expectedSha256: expectedSha256,
    );
    state = state.copyWith(downloads: [task, ...state.downloads]);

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
      await _repo.saveModel(
        WorkspaceModel(
          id: _uuid.v4(),
          workspaceId: workspaceId,
          name: modelName,
          modelIdentifier: variant.isNotEmpty ? variant : modelName,
          variant: variant,
          category: ModelCategory.localArtifact,
          source: source,
          format: format,
          quantization: quantization,
          sourceRepo: repoId,
          localPath: savedPath,
          sizeBytes: finalTask?.downloadedBytes ?? totalBytes,
          checksumSha256: expectedSha256,
          createdAt: DateTime.now(),
        ),
      );
      await _load();
    }
  }

  Future<void> startOllamaPull({
    required Workspace workspace,
    required String endpointUrl,
    required String modelIdentifier,
    String? providerConnectionId,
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
      downloadUrl: '$endpointUrl/api/pull',
      targetDirectory: endpointUrl,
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
      await _repo.saveModel(
        WorkspaceModel(
          id: _uuid.v4(),
          workspaceId: workspaceId,
          name: modelIdentifier,
          modelIdentifier: modelIdentifier,
          category: ModelCategory.endpointExposed,
          source: ModelAcquisitionSource.ollamaLibrary,
          format: ModelFormat.ollamaBlob,
          providerConnectionId: providerConnectionId,
          sourceRepo: 'ollama.com/library/$modelIdentifier',
          sizeBytes: done?.totalBytes,
          createdAt: DateTime.now(),
        ),
      );
      await _load();
    }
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
        updatedAt: DateTime.now(),
      ),
    );
    await _load();
    await selectPlaygroundConversation(id);
    return id;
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

  Future<void> sendPlaygroundPrompt({
    required WorkspaceModel model,
    required String prompt,
    required String systemPrompt,
    required double temperature,
  }) async {
    final text = prompt.trim();
    if (text.isEmpty) return;

    var convId = state.activePlaygroundConvId;
    convId ??= await createPlaygroundConversation(
      modelId: model.id,
      title: text.length > 34 ? '${text.substring(0, 34)}…' : text,
      systemPrompt: systemPrompt,
      temperature: temperature,
    );

    final userMsg = ModelPlaygroundMessage(
      id: _uuid.v4(),
      conversationId: convId,
      role: 'user',
      content: text,
      modelRef: model.modelIdentifier,
      createdAt: DateTime.now(),
    );
    await _repo.addPlaygroundMessage(userMsg);
    final updatedHistory = await _repo.listPlaygroundMessages(convId);
    state = state.copyWith(
      activePlaygroundMessages: updatedHistory,
      isSendingPlayground: true,
      playgroundError: () => null,
    );

    final provider = model.providerConnectionId == null
        ? null
        : state.providers
            .where((p) => p.id == model.providerConnectionId)
            .firstOrNull;

    try {
      final reply = await _gateway.sendPlaygroundCompletion(
        model: model,
        provider: provider,
        history: updatedHistory,
        systemPrompt: systemPrompt,
        temperature: temperature,
      );
      if (reply.isNotEmpty) {
        await _repo.addPlaygroundMessage(
          ModelPlaygroundMessage(
            id: _uuid.v4(),
            conversationId: convId,
            role: 'assistant',
            content: reply,
            modelRef: model.modelIdentifier,
            createdAt: DateTime.now(),
          ),
        );
      }
      final after = await _repo.listPlaygroundMessages(convId);
      if (!ref.mounted) return;
      state = state.copyWith(
        activePlaygroundMessages: after,
        isSendingPlayground: false,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isSendingPlayground: false,
        playgroundError: () => '$e',
      );
    }
  }
}

final modelHubControllerProvider =
    NotifierProvider.family<ModelHubController, ModelHubState, String>(
      ModelHubController.new,
    );
