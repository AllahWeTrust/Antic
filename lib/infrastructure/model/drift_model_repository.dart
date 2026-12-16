import 'package:drift/drift.dart';

import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';
import '../../domain/model/model_repository.dart';
import '../../domain/model/model_types.dart';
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
          createdAt: m.createdAt.millisecondsSinceEpoch,
        ),
      );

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
    metadataVerified: r.metadataVerified,
    sizeBytes: r.sizeBytes,
    checksumSha256: r.checksumSha256,
    createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
  );
}
