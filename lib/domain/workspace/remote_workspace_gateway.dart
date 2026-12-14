/// Contract for talking to remote (cloud / custom) ANTIC workspace servers.
///
/// Implementations must perform real network round-trips. A workspace is
/// only considered connected after a successful response.
abstract interface class RemoteWorkspaceGateway {
  /// Verifies that [endpoint] is a reachable ANTIC workspace server.
  Future<RemoteWorkspaceInfo> verify(Uri endpoint, {String? accessToken});

  /// Redeems an invitation (code or URL) and returns the joined workspace.
  Future<RemoteWorkspaceInfo> acceptInvitation(
    String invitation, {
    String? accessToken,
  });

  /// Provisions a new workspace on the server at [endpoint].
  Future<RemoteWorkspaceInfo> createWorkspace(
    Uri endpoint, {
    required String name,
    String? description,
    String? accessToken,
  });
}

/// Workspace description returned by a remote server.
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
  notFound,
  incompatible,
  unavailable,
}

class RemoteWorkspaceException implements Exception {
  const RemoteWorkspaceException(this.kind, this.message);

  final RemoteFailureKind kind;
  final String message;

  bool get requiresAuthentication => kind == RemoteFailureKind.unauthorized;

  @override
  String toString() => message;
}

