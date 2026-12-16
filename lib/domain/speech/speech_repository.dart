import 'speech_entities.dart';

/// Workspace-scoped persistence contract for Speech providers and defaults.
abstract interface class SpeechRepository {
  Future<List<SpeechProviderConnection>> listConnections(String workspaceId);
  Future<void> saveConnection(SpeechProviderConnection connection);
  Future<void> deleteConnection(String connectionId);

  Future<WorkspaceSpeechSettings> getSettings(String workspaceId);
  Future<void> saveSettings(WorkspaceSpeechSettings settings);
}
