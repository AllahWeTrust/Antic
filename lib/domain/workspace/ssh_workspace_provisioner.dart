/// Authentication method for fresh-server SSH provisioning.
enum SshAuthMethod {
  privateKey('private_key'),
  sshAgent('ssh_agent');

  const SshAuthMethod(this.wireName);

  final String wireName;
}

/// Seven-stage pipeline for deploying ANTIC onto a fresh server over SSH.
enum SshProvisionStage {
  verifyConnectivity,
  inspectHost,
  installAntic,
  initializeRuntime,
  initializeWorkspace,
  configureApiAccess,
  complete,
}

class SshProvisionRequest {
  const SshProvisionRequest({
    required this.host,
    required this.port,
    required this.username,
    required this.authMethod,
    this.privateKeyPath,
    required this.workspaceName,
    this.description,
  });

  final String host;
  final int port;
  final String username;
  final SshAuthMethod authMethod;
  final String? privateKeyPath;
  final String workspaceName;
  final String? description;
}

/// Separate contract for bootstrapping ANTIC on a fresh server over SSH.
///
/// Kept completely separate from normal API connections.
abstract interface class SshWorkspaceProvisioner {
  Future<SshProvisionResult> provision(
    SshProvisionRequest request, {
    void Function(SshProvisionStage stage)? onStage,
  });
}

class SshProvisionResult {
  const SshProvisionResult({
    required this.serverEndpoint,
    required this.workspaceId,
    required this.workspaceName,
    this.description,
  });

  final Uri serverEndpoint;
  final String workspaceId;
  final String workspaceName;
  final String? description;
}

class SshProvisionException implements Exception {
  const SshProvisionException(this.stage, this.message);

  final SshProvisionStage stage;
  final String message;

  @override
  String toString() => message;
}
