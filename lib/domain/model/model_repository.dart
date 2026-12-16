import '../media/media_generation.dart';
import 'model_entities.dart';

/// Workspace-scoped persistence contract for Model Hub, Provider Connections,
/// Model Playground conversations, and Generated Media assets.
abstract interface class ModelRepository {
  Future<List<ProviderConnection>> listProviders(String workspaceId);
  Future<void> saveProvider(ProviderConnection provider);
  Future<void> deleteProvider(String providerId);

  Future<List<WorkspaceModel>> listModels(String workspaceId);
  Future<void> saveModel(WorkspaceModel model);
  Future<void> deleteModel(String modelId);

  /// Searches workspaces on the same physical host for an already-acquired
  /// model matching [checksumSha256], ([sourceRepo] + [variant]), or [localPath]
  /// so ANTIC can deduplicate without re-downloading.
  Future<WorkspaceModel?> findReusableModelOnHost({
    required List<String> hostWorkspaceIds,
    String checksumSha256 = '',
    String sourceRepo = '',
    String variant = '',
    String modelIdentifier = '',
  });

  /// Counts how many registered models across ALL workspaces currently
  /// reference [localPath] (excluding [excludeModelId]). Used for safe
  /// reference-counted deletion.
  Future<int> countReferencesToLocalPath(
    String localPath, {
    String? excludeModelId,
  });

  Future<List<ModelPlaygroundConversation>> listPlaygroundConversations(
    String workspaceId,
  );
  Future<void> savePlaygroundConversation(ModelPlaygroundConversation conv);
  Future<void> deletePlaygroundConversation(String conversationId);

  Future<List<ModelPlaygroundMessage>> listPlaygroundMessages(
    String conversationId,
  );
  Future<void> addPlaygroundMessage(ModelPlaygroundMessage message);

  Future<List<GeneratedMediaItem>> listGeneratedMedia(String workspaceId);
  Future<void> saveGeneratedMedia(GeneratedMediaItem item);
  Future<void> deleteGeneratedMedia(String mediaId);
}
