import '../workspace/deployment.dart';
import '../workspace/workspace.dart';

/// Identifies the physical storage host for a workspace so model artifacts are
/// deduplicated across workspaces on the SAME host while keeping Local,
/// Self-Hosted Remote, and Cloud workspaces strictly isolated.
class WorkspaceHostId {
  const WorkspaceHostId._();

  static String forWorkspace(Workspace workspace) {
    switch (workspace.deployment) {
      case DeploymentType.local:
        return 'local';
      case DeploymentType.custom:
        final raw = workspace.location.trim();
        final uri = Uri.tryParse(raw);
        final authority = (uri != null && uri.host.isNotEmpty)
            ? '${uri.scheme}://${uri.authority}'.toLowerCase()
            : raw.toLowerCase();
        return 'remote:$authority';
      case DeploymentType.cloud:
        return 'cloud:${workspace.location.trim().toLowerCase()}';
    }
  }

  /// Returns true when two workspaces share the same physical storage host.
  static bool shareSameHost(Workspace a, Workspace b) =>
      forWorkspace(a) == forWorkspace(b);
}
