import '../../domain/workspace/ssh_workspace_provisioner.dart';

/// Honest SSH provisioning adapter until the remote SSH bootstrapper runtime
/// is integrated. Validates request parameters and never fakes connectivity or
/// installation.
class UnimplementedSshWorkspaceProvisioner implements SshWorkspaceProvisioner {
  const UnimplementedSshWorkspaceProvisioner();

  @override
  Future<SshProvisionResult> provision(
    SshProvisionRequest request, {
    void Function(SshProvisionStage stage)? onStage,
  }) async {
    onStage?.call(SshProvisionStage.verifyConnectivity);

    if (request.host.trim().isEmpty) {
      throw const SshProvisionException(
        SshProvisionStage.verifyConnectivity,
        'Enter the server IP address or hostname.',
      );
    }
    if (request.port < 1 || request.port > 65535) {
      throw const SshProvisionException(
        SshProvisionStage.verifyConnectivity,
        'Enter a valid SSH port (1–65535).',
      );
    }
    if (request.username.trim().isEmpty) {
      throw const SshProvisionException(
        SshProvisionStage.verifyConnectivity,
        'Enter an SSH username.',
      );
    }
    if (request.authMethod == SshAuthMethod.privateKey &&
        (request.privateKeyPath == null ||
            request.privateKeyPath!.trim().isEmpty)) {
      throw const SshProvisionException(
        SshProvisionStage.verifyConnectivity,
        'Provide the path to your SSH private key.',
      );
    }

    throw const SshProvisionException(
      SshProvisionStage.verifyConnectivity,
      'Automated SSH server provisioning is not bundled in this build yet. '
      'Once ANTIC is installed on your server, use Your Server → API to '
      'create a workspace.',
    );
  }
}
