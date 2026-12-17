import 'package:drift/drift.dart';

import '../../domain/media/media_generation.dart';
import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_repository.dart';
import '../../domain/model/model_types.dart';
import '../../domain/playground/playground_tools.dart';
import '../persistence/app_database.dart';

/// SQLite / Drift v4 implementation of [ModelRepository].
/// Strictly workspace-scoped and isolated from Agent conversation tables.
class DriftModelRepository implements ModelRepository {
  DriftModelRepository(this._db);

  final AppDatabase _db;

  @override
  Future<List<ProviderConnection>> listProviders(String workspaceId) async {
    final rows =
        await (_db.select(_db.providerConnections)
              ..where((t) => t.workspaceId.equals(workspaceId))
              ..orderBy([(t) => OrderingTerm.asc(t.name)]))
            .get();
    return rows.map(_mapProvider).toList(growable: false);
  }

  @override
  Future<void> saveProvider(ProviderConnection p) =>
      _db.into(_db.providerConnections).insertOnConflictUpdate(
        ProviderConnectionsCompanion.insert(
          id: p.id,
          workspaceId: p.workspaceId,
          kind: p.kind.wireName,
          name: p.name,
          endpointUrl: p.endpointUrl,
          apiKey: Value(p.apiKey),
          requestTemplate: Value(p.requestTemplate?.wireName),
          templateConfigJson: Value(p.templateConfigJson),
          isConnected: Value(p.isConnected),
          lastVerifiedAt: Value(p.lastVerifiedAt?.millisecondsSinceEpoch),
          lastError: Value(p.lastError),
        ),
      );

  @override
  Future<void> deleteProvider(String providerId) => (_db.delete(
    _db.providerConnections,
  )..where((t) => t.id.equals(providerId))).go();

  @override
  Future<List<WorkspaceModel>> listModels(String workspaceId) async {
    final rows =
        await (_db.select(_db.workspaceModels)
              ..where((t) => t.workspaceId.equals(workspaceId))
              ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
            .get();
    return rows.map(_mapModel).toList(growable: false);
  }

  @override
  Future<void> saveModel(WorkspaceModel m) =>
      _db.into(_db.workspaceModels).insertOnConflictUpdate(
        WorkspaceModelsCompanion.insert(
          id: m.id,
          workspaceId: m.workspaceId,
          name: m.name,
          modelIdentifier: m.modelIdentifier,
          variant: Value(m.variant),
          category: m.category.wireName,
          source: m.source.wireName,
          format: m.format.wireName,
          quantization: Value(m.quantization),
          providerConnectionId: Value(m.providerConnectionId),
          sourceRepo: Value(m.sourceRepo),
          revision: Value(m.revision),
          architecture: Value(m.architecture),
          parameterCount: Value(m.parameterCount),
          license: Value(m.license),
          localPath: Value(m.localPath),
          manifestJson: Value(m.manifestJson),
          validationStatus: Value(m.validationStatus),
          validationNotes: Value(m.validationNotes),
          inferenceStatus: Value(m.inferenceStatus.wireName),
          inferenceNotes: Value(m.inferenceNotes),
          capabilitiesJson: Value(m.capabilitiesJson),
          metadataVerified: Value(m.metadataVerified),
          sizeBytes: Value(m.sizeBytes),
          checksumSha256: Value(m.checksumSha256),
          createdAt: m.createdAt.millisecondsSinceEpoch,
        ),
      );

  @override
  Future<void> deleteModel(String modelId) =>
      (_db.delete(_db.workspaceModels)..where((t) => t.id.equals(modelId))).go();

  @override
  Future<WorkspaceModel?> findReusableModelOnHost({
    required List<String> hostWorkspaceIds,
    String checksumSha256 = '',
    String sourceRepo = '',
    String variant = '',
    String modelIdentifier = '',
  }) async {
    if (hostWorkspaceIds.isEmpty) return null;
    final rows =
        await (_db.select(_db.workspaceModels)
              ..where((t) => t.workspaceId.isIn(hostWorkspaceIds)))
            .get();
    final sha = checksumSha256.trim().toLowerCase();
    final repo = sourceRepo.trim().toLowerCase();
    final v = variant.trim().toLowerCase();
    final mid = modelIdentifier.trim().toLowerCase();

    for (final r in rows) {
      if (r.localPath.trim().isEmpty) continue;
      if (sha.isNotEmpty && r.checksumSha256.trim().toLowerCase() == sha) {
        return _mapModel(r);
      }
      if (repo.isNotEmpty &&
          r.sourceRepo.trim().toLowerCase() == repo &&
          ((v.isNotEmpty && r.variant.trim().toLowerCase() == v) ||
              (mid.isNotEmpty &&
                  r.modelIdentifier.trim().toLowerCase() == mid))) {
        return _mapModel(r);
      }
    }
    return null;
  }

  @override
  Future<int> countReferencesToLocalPath(
    String localPath, {
    String? excludeModelId,
  }) async {
    final target = localPath.trim();
    if (target.isEmpty) return 0;
    final rows = await (_db.select(_db.workspaceModels)
          ..where((t) => t.localPath.equals(target)))
        .get();
    final wsRows = await _db.select(_db.workspaces).get();
    if (wsRows.isEmpty) {
      return rows.where((r) => r.id != excludeModelId).length;
    }
    final activeWorkspaceIds = {for (final w in wsRows) w.id};
    // Clean up orphaned model rows left over from deleted workspaces so they
    // never falsely block physical artifact or Ollama deletion.
    final orphanIds = [
      for (final r in rows)
        if (!activeWorkspaceIds.contains(r.workspaceId)) r.id,
    ];
    if (orphanIds.isNotEmpty) {
      await (_db.delete(_db.workspaceModels)
            ..where((t) => t.id.isIn(orphanIds)))
          .go();
    }
    return rows
        .where(
          (r) =>
              r.id != excludeModelId &&
              activeWorkspaceIds.contains(r.workspaceId),
        )
        .length;
  }

  @override
  Future<List<ModelPlaygroundConversation>> listPlaygroundConversations(
    String workspaceId,
  ) async {
    final rows =
        await (_db.select(_db.modelPlaygroundConversations)
              ..where((t) => t.workspaceId.equals(workspaceId))
              ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
            .get();
    return rows
        .map(
          (r) => ModelPlaygroundConversation(
            id: r.id,
            workspaceId: r.workspaceId,
            modelId: r.modelId,
            title: r.title,
            systemPrompt: r.systemPrompt,
            temperature: r.temperature,
            topP: r.topP,
            maxTokens: r.maxTokens,
            reasoningEffort: r.reasoningEffort,
            mode: PlaygroundMode.fromWire(r.mode),
            updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> savePlaygroundConversation(ModelPlaygroundConversation c) =>
      _db.into(_db.modelPlaygroundConversations).insertOnConflictUpdate(
        ModelPlaygroundConversationsCompanion.insert(
          id: c.id,
          workspaceId: c.workspaceId,
          modelId: c.modelId,
          title: c.title,
          systemPrompt: Value(c.systemPrompt),
          temperature: Value(c.temperature),
          topP: Value(c.topP),
          maxTokens: Value(c.maxTokens),
          reasoningEffort: Value(c.reasoningEffort),
          mode: Value(c.mode.wireName),
          updatedAt: c.updatedAt.millisecondsSinceEpoch,
        ),
      );

  @override
  Future<void> deletePlaygroundConversation(String conversationId) async {
    await (_db.delete(
      _db.modelPlaygroundMessages,
    )..where((t) => t.conversationId.equals(conversationId))).go();
    await (_db.delete(
      _db.modelPlaygroundConversations,
    )..where((t) => t.id.equals(conversationId))).go();
  }

  @override
  Future<List<ModelPlaygroundMessage>> listPlaygroundMessages(
    String conversationId,
  ) async {
    final rows =
        await (_db.select(_db.modelPlaygroundMessages)
              ..where((t) => t.conversationId.equals(conversationId))
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();
    return rows
        .map(
          (r) => ModelPlaygroundMessage(
            id: r.id,
            conversationId: r.conversationId,
            role: r.role,
            content: r.content,
            modelRef: r.modelRef,
            attachments: PlaygroundAttachment.decodeList(r.attachmentsJson),
            reasoningText: r.reasoningText,
            toolEvents: PlaygroundToolExecutionRecord.decodeList(
              r.toolEventsJson,
            ),
            createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> addPlaygroundMessage(ModelPlaygroundMessage m) =>
      _db.into(_db.modelPlaygroundMessages).insertOnConflictUpdate(
        ModelPlaygroundMessagesCompanion.insert(
          id: m.id,
          conversationId: m.conversationId,
          role: m.role,
          content: m.content,
          modelRef: Value(m.modelRef),
          attachmentsJson: Value(
            PlaygroundAttachment.encodeList(m.attachments),
          ),
          reasoningText: Value(m.reasoningText),
          toolEventsJson: Value(
            PlaygroundToolExecutionRecord.encodeList(m.toolEvents),
          ),
          createdAt: m.createdAt.millisecondsSinceEpoch,
        ),
      );

  @override
  Future<List<GeneratedMediaItem>> listGeneratedMedia(
    String workspaceId,
  ) async {
    final rows =
        await (_db.select(_db.generatedMediaItems)
              ..where((t) => t.workspaceId.equals(workspaceId))
              ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
            .get();
    return rows
        .map(
          (r) => GeneratedMediaItem(
            id: r.id,
            workspaceId: r.workspaceId,
            modelId: r.modelId,
            runtimeEndpoint: r.runtimeEndpoint,
            task: MediaGenerationTask.fromWire(r.task),
            prompt: r.prompt,
            negativePrompt: r.negativePrompt,
            filePath: r.filePath,
            mimeType: r.mimeType,
            width: r.width,
            height: r.height,
            durationSeconds: r.durationSeconds,
            fps: r.fps,
            paramsJson: r.paramsJson,
            createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> saveGeneratedMedia(GeneratedMediaItem item) =>
      _db.into(_db.generatedMediaItems).insertOnConflictUpdate(
        GeneratedMediaItemsCompanion.insert(
          id: item.id,
          workspaceId: item.workspaceId,
          modelId: item.modelId,
          runtimeEndpoint: item.runtimeEndpoint,
          task: item.task.wireName,
          prompt: item.prompt,
          negativePrompt: Value(item.negativePrompt),
          filePath: item.filePath,
          mimeType: item.mimeType,
          width: Value(item.width),
          height: Value(item.height),
          durationSeconds: Value(item.durationSeconds),
          fps: Value(item.fps),
          paramsJson: Value(item.paramsJson),
          createdAt: item.createdAt.millisecondsSinceEpoch,
        ),
      );

  @override
  Future<void> deleteGeneratedMedia(String mediaId) => (_db.delete(
    _db.generatedMediaItems,
  )..where((t) => t.id.equals(mediaId))).go();

  ProviderConnection _mapProvider(ProviderConnectionRow r) =>
      ProviderConnection(
        id: r.id,
        workspaceId: r.workspaceId,
        kind: ProviderKind.fromWire(r.kind),
        name: r.name,
        endpointUrl: r.endpointUrl,
        apiKey: r.apiKey,
        requestTemplate: r.requestTemplate == null
            ? null
            : ProviderRequestTemplateKind.fromWire(r.requestTemplate),
        templateConfigJson: r.templateConfigJson,
        isConnected: r.isConnected,
        lastVerifiedAt: r.lastVerifiedAt == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(r.lastVerifiedAt!),
        lastError: r.lastError,
      );

  WorkspaceModel _mapModel(WorkspaceModelRow r) => WorkspaceModel(
    id: r.id,
    workspaceId: r.workspaceId,
    name: r.name,
    modelIdentifier: r.modelIdentifier,
    variant: r.variant,
    category: ModelCategory.fromWire(r.category),
    source: ModelAcquisitionSource.fromWire(r.source),
    format: ModelFormat.fromWire(r.format),
    quantization: r.quantization,
    providerConnectionId: r.providerConnectionId,
    sourceRepo: r.sourceRepo,
    revision: r.revision,
    architecture: r.architecture,
    parameterCount: r.parameterCount,
    license: r.license,
    localPath: r.localPath,
    manifestJson: r.manifestJson,
    validationStatus: r.validationStatus,
    validationNotes: r.validationNotes,
    inferenceStatus: InferenceConfigStatus.fromWire(r.inferenceStatus),
    inferenceNotes: r.inferenceNotes,
    capabilitiesJson: r.capabilitiesJson,
    metadataVerified: r.metadataVerified,
    sizeBytes: r.sizeBytes,
    checksumSha256: r.checksumSha256,
    createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
  );
}
