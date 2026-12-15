/// Contract for talking to remote (ANTIC Cloud / Your Server) ANTIC APIs.
///
/// Implementations must perform real network round-trips. A workspace is
/// never marked connected or created without a successful server response.
abstract interface class RemoteWorkspaceGateway {
  /// Authenticates against an existing ANTIC server (using an API token or
  /// invitation credential) and returns the workspaces the caller may access.
  Future<List<RemoteWorkspaceInfo>> listAccessibleWorkspaces(
    Uri endpoint, {
    String? credential,
  });

  /// Redeems an invitation URL or code and returns accessible workspaces.
  Future<List<RemoteWorkspaceInfo>> resolveInvitation(
    String invitation, {
    String? accessToken,
  });

  /// Verifies that the caller is authorized to provision a new workspace on
  /// an existing ANTIC server, then creates it and returns its metadata.
  Future<RemoteWorkspaceInfo> createWorkspace(
    Uri endpoint, {
    required String name,
    String? description,
    required String apiKey,
    String? region,
  });
}

/// Workspace description returned by a remote ANTIC server.
class RemoteWorkspaceInfo {
  const RemoteWorkspaceInfo({
    required this.id,
    required this.name,
    required this.endpoint,
    this.description,
    this.apiVersion = 1,
  });

  final String id;
  final String name;
  final Uri endpoint;
  final String? description;
  final int apiVersion;
}

enum RemoteFailureKind {
  invalidAddress,
  unreachable,
  unauthorized,
  forbidden,
  notFound,
  incompatible,
  unavailable,
}

class RemoteWorkspaceException implements Exception {
  const RemoteWorkspaceException(this.kind, this.message);

  final RemoteFailureKind kind;
  final String message;

  bool get requiresAuthentication =>
      kind == RemoteFailureKind.unauthorized ||
      kind == RemoteFailureKind.forbidden;

  @override
  String toString() => message;
}
