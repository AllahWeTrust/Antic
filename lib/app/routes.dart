abstract final class AppRoutes {
  static const String onboarding = '/';
  static const String workspacePattern = '/workspace/:id';

  static String workspace(String id) => '/workspace/${Uri.encodeComponent(id)}';
}
