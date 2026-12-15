abstract final class AppRoutes {
  static const String onboarding = '/';
  static const String settings = '/settings';
  static const String workspacePattern = '/workspace/:id';
  static const String agentWorkspacePattern = '/workspace/:id/agent/:agentId';

  static String workspace(String id) => '/workspace/${Uri.encodeComponent(id)}';

  static String agentWorkspace(String workspaceId, String agentId) =>
      '/workspace/${Uri.encodeComponent(workspaceId)}'
      '/agent/${Uri.encodeComponent(agentId)}';
}
