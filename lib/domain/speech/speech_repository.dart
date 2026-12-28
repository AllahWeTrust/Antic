import 'speech_entities.dart';
import 'speech_types.dart';

/// Workspace-scoped persistence contract for Speech providers and defaults.
abstract interface class SpeechRepository {
  Future<List<SpeechProviderConnection>> listConnections(String workspaceId);
  Future<void> saveConnection(SpeechProviderConnection connection);
  Future<void> deleteConnection(String connectionId);

  /// Lists distinct workspace IDs that currently reference a speech provider
  /// [kind] (optionally excluding [excludeWorkspaceId]) for cross-workspace
  /// shared runtime reuse & ref-counted uninstall.
  Future<List<String>> listWorkspaceIdsUsingKind(
    SpeechProviderKind kind, {
    String? excludeWorkspaceId,
  });

  Future<WorkspaceSpeechSettings> getSettings(String workspaceId);
  Future<void> saveSettings(WorkspaceSpeechSettings settings);
}
