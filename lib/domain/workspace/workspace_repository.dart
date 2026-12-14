import 'deployment.dart';
import 'workspace.dart';
import 'workspace_query.dart';

/// Registry of workspaces known to this installation.
///
/// Implementations may be backed by SQLite, a remote directory service or
/// anything else; callers only see domain entities and opaque cursors.
abstract interface class WorkspaceRepository {
  /// Returns workspaces ordered by most recently used first.
  ///
  /// Pass the previous page's `nextCursor` to continue.
  Future<WorkspacePage> fetchPage({
    WorkspaceQuery query = const WorkspaceQuery(),
    String? cursor,
    int limit = 20,
  });

  Future<Workspace?> findById(String id);

  Future<Workspace?> findByLocation(DeploymentType deployment, String location);

  /// Inserts or replaces a workspace.
  Future<void> save(Workspace workspace);

  Future<void> markUsed(String id, DateTime at);

  Future<void> updateStatus(String id, ConnectionStatus status);

  Future<void> delete(String id);
}

