import 'package:uuid/uuid.dart';

import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/local_workspace_storage.dart';
import '../../domain/workspace/remote_workspace_gateway.dart';
import '../../domain/workspace/server_address.dart';
import '../../domain/workspace/ssh_workspace_provisioner.dart';
import '../../domain/workspace/workspace.dart';
import '../../domain/workspace/workspace_manifest.dart';
import '../../domain/workspace/workspace_query.dart';
import '../../domain/workspace/workspace_repository.dart';
import '../../infrastructure/workspace/http_remote_workspace_gateway.dart'
    show looksLikeInvitationUrl;

/// Workspace management use cases: list, create (Local / ANTIC Cloud /
/// Your Server API or SSH), connect (authenticate + select), edit, delete.
///
/// Deliberately independent of Flutter so it can be reused by a CLI,
/// a headless runtime or tests.
class WorkspaceService {
  WorkspaceService({
    required this._repository,
    required LocalWorkspaceStorage localStorage,
    required this._remote,
    required SshWorkspaceProvisioner sshProvisioner,
    DateTime Function()? clock,
    this._uuid = const Uuid(),
  }) : _local = localStorage,
       _ssh = sshProvisioner,
       _clock = clock ?? DateTime.now;

  final WorkspaceRepository _repository;
  final LocalWorkspaceStorage _local;
  final RemoteWorkspaceGateway _remote;
  final SshWorkspaceProvisioner _ssh;
  final DateTime Function() _clock;
  final Uuid _uuid;

  static const int maxNameLength = 120;

  /// Managed ANTIC Cloud control-plane URL (null until ANTIC Cloud launches).
  static const Uri? anticCloudEndpoint = null;

  bool get supportsCustomLocalPath => _local.supportsCustomLocation;

  Future<String> suggestLocalLocation(String name) =>
      _local.suggestLocation(name);

  /// Lists workspaces and refreshes the availability of local entries on the
  /// page (cheap: one stat per visible local workspace).
  Future<WorkspacePage> fetchPage({
    WorkspaceQuery query = const WorkspaceQuery(),
    String? cursor,
    int limit = 20,
  }) async {
    final page = await _repository.fetchPage(
      query: query,
      cursor: cursor,
      limit: limit,
    );
    final items = await Future.wait(page.items.map(_refreshLocalStatus));
    return WorkspacePage(items: items, nextCursor: page.nextCursor);
  }

  Future<Workspace?> findById(String id) => _repository.findById(id);

  /// Marks a workspace as opened now and returns it.
  Future<Workspace> open(String id) async {
    final ws = await _repository.findById(id);
    if (ws == null) throw const WorkspaceNotFoundException();
    final now = _clock();
    await _repository.markUsed(id, now);
    return _refreshLocalStatus(ws.copyWith(lastUsedAt: now));
  }

  /// Creates a workspace:
  /// * [DeploymentType.local]: initializes local folder + manifest.
  /// * [DeploymentType.cloud]: provisions on ANTIC Cloud (requires account
  ///   auth and hosting configuration).
  /// * [DeploymentType.custom]: creates a new workspace inside an already
  ///   running ANTIC server via API.
  Future<Workspace> create(CreateWorkspaceRequest request) async {
    final name = _validateName(request.name);
    final description = _normalize(request.description);
    final now = _clock();

    switch (request.deployment) {
      case DeploymentType.local:
        final location =
            _normalize(request.localLocation) ??
            await _local.suggestLocation(name);
        if (await _repository.findByLocation(DeploymentType.local, location) !=
            null) {
          throw const WorkspaceValidationException(
            'A workspace is already registered at this location.',
          );
        }
        final id = _uuid.v4();
        await _local.initialize(
          location,
          WorkspaceManifest(
            id: id,
            name: name,
            description: description,
            deployment: DeploymentType.local,
            createdAt: now.toUtc(),
          ),
        );
        final ws = Workspace(
          id: id,
          name: name,
          description: description,
          deployment: DeploymentType.local,
          location: location,
          status: ConnectionStatus.ready,
          createdAt: now,
          lastUsedAt: now,
        );
        await _repository.save(ws);
        return ws;

      case DeploymentType.cloud:
        final apiKey = _normalize(request.apiKey);
        if (apiKey == null) {
          throw const WorkspaceValidationException(
            'Enter your ANTIC Cloud account credential.',
          );
        }
        final cloudUri = anticCloudEndpoint;
        if (cloudUri == null) {
          throw const RemoteWorkspaceException(
            RemoteFailureKind.unavailable,
            'ANTIC Cloud hosting is not yet live. Use Local or Your Server '
            'to create a workspace.',
          );
        }
        final info = await _remote.createWorkspace(
          cloudUri,
          name: name,
          description: description,
          apiKey: apiKey,
          region: _normalize(request.cloudRegion),
        );
        return _registerRemote(info, DeploymentType.cloud, now);

      case DeploymentType.custom:
        final endpoint = parseServerAddress(request.serverAddress ?? '');
        final apiKey = _normalize(request.apiKey);
        if (apiKey == null) {
          throw const WorkspaceValidationException(
            'Enter the server API key or provisioning credential.',
          );
        }
        final info = await _remote.createWorkspace(
          endpoint,
          name: name,
          description: description,
          apiKey: apiKey,
        );
        return _registerRemote(info, DeploymentType.custom, now);
    }
  }

  /// Registers and opens an existing local directory as a workspace.
  ///
  /// - If a workspace is already registered at [location], returns it cleanly.
  /// - If `antic-workspace.json` already exists in [location], imports its
  ///   metadata without overwriting anything.
  /// - Otherwise, initializes `antic-workspace.json` inside the existing
  ///   (possibly non-empty) folder using the folder name.
  Future<Workspace> openExistingLocalFolder({
    required String location,
    String? name,
    String? description,
  }) async {
    final cleanPath = location.trim();
    if (cleanPath.isEmpty) {
      throw const WorkspaceValidationException('Select a valid folder path.');
    }
    final existing = await _repository.findByLocation(
      DeploymentType.local,
      cleanPath,
    );
    final now = _clock();
    if (existing != null) {
      final touched = existing.copyWith(
        status: ConnectionStatus.ready,
        lastUsedAt: now,
      );
      await _repository.save(touched);
      return touched;
    }

    final manifest = await _local.readManifest(cleanPath);
    final folderName = _folderBasename(cleanPath);
    final resolvedName = _validateName(
      _normalize(name) ?? manifest?.name ?? folderName,
    );
    final resolvedDesc = _normalize(description) ?? manifest?.description;
    final id = (manifest?.id.trim().isNotEmpty == true)
        ? manifest!.id
        : _uuid.v4();
    final createdAt = manifest?.createdAt ?? now;

    await _local.initializeExisting(
      cleanPath,
      WorkspaceManifest(
        id: id,
        name: resolvedName,
        description: resolvedDesc,
        deployment: DeploymentType.local,
        createdAt: createdAt.toUtc(),
      ),
    );

    final ws = Workspace(
      id: id,
      name: resolvedName,
      description: resolvedDesc,
      deployment: DeploymentType.local,
      location: cleanPath,
      status: ConnectionStatus.ready,
      createdAt: createdAt,
      lastUsedAt: now,
    );
    await _repository.save(ws);
    return ws;
  }

  static String _folderBasename(String path) {
    final trimmed = path.replaceAll(RegExp(r'[/\\]+$'), '');
    final parts = trimmed.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).toList();
    return parts.isNotEmpty ? parts.last : 'Workspace';
  }

  /// Bootstraps ANTIC on a fresh server via SSH and initializes a workspace.
  /// Kept separate from normal API connections.
  Future<Workspace> provisionViaSsh(
    SshProvisionRequest request, {
    void Function(SshProvisionStage stage)? onStage,
  }) async {
    final name = _validateName(request.workspaceName);
    final result = await _ssh.provision(
      SshProvisionRequest(
        host: request.host.trim(),
        port: request.port,
        username: request.username.trim(),
        authMethod: request.authMethod,
        privateKeyPath: _normalize(request.privateKeyPath),
        workspaceName: name,
        description: _normalize(request.description),
      ),
      onStage: onStage,
    );
    return _registerRemote(
      RemoteWorkspaceInfo(
        id: result.workspaceId,
        name: result.workspaceName,
        description: result.description,
        endpoint: result.serverEndpoint,
      ),
      DeploymentType.custom,
      _clock(),
    );
  }

  /// Authenticates against an existing ANTIC server (via Server URL + API
  /// access token or an invitation URL/code) and returns the workspaces the
  /// user has permission to access.
  Future<List<RemoteWorkspaceInfo>> discoverRemoteWorkspaces({
    required String serverOrInvitation,
    String? credential,
  }) async {
    final input = serverOrInvitation.trim();
    final token = _normalize(credential);
    if (input.isEmpty) {
      throw const RemoteWorkspaceException(
        RemoteFailureKind.invalidAddress,
        'Enter a server URL or invitation URL.',
      );
    }
    if (looksLikeInvitationUrl(input)) {
      return _remote.resolveInvitation(input, accessToken: token);
    }
    final endpoint = parseServerAddress(input);
    if (token == null) {
      throw const RemoteWorkspaceException(
        RemoteFailureKind.unauthorized,
        'Enter an API access token or invitation credential.',
      );
    }
    return _remote.listAccessibleWorkspaces(endpoint, credential: token);
  }

  /// Connects to a workspace selected from [discoverRemoteWorkspaces] and
  /// saves its connection metadata.
  Future<Workspace> connectSelectedWorkspace(RemoteWorkspaceInfo info) =>
      _registerRemote(info, DeploymentType.custom, _clock());

  /// Updates a workspace's name, description, deployment, and location/address.
  Future<Workspace> update(UpdateWorkspaceRequest request) async {
    final existing = await _repository.findById(request.id);
    if (existing == null) throw const WorkspaceNotFoundException();

    final name = _validateName(request.name);
    final description = _normalize(request.description);
    final deployment = request.deployment ?? existing.deployment;

    var location = existing.location;
    var status = existing.status;

    if (deployment == DeploymentType.local) {
      final candidate = _normalize(request.localLocation) ?? existing.location;
      if (candidate != existing.location || deployment != existing.deployment) {
        final conflict = await _repository.findByLocation(
          DeploymentType.local,
          candidate,
        );
        if (conflict != null && conflict.id != existing.id) {
          throw const WorkspaceValidationException(
            'Another workspace is already registered at this folder.',
          );
        }
        if (existing.deployment == DeploymentType.local &&
            !existing.isDemo &&
            candidate != existing.location) {
          await _local.move(existing.location, candidate);
        }
        location = candidate;
        status = existing.isDemo
            ? ConnectionStatus.ready
            : (await _local.exists(location)
                  ? ConnectionStatus.ready
                  : ConnectionStatus.missing);
      }
    } else if (request.serverAddress != null) {
      final parsed = parseServerAddress(request.serverAddress!);
      final formatted = displayServerAddress(parsed);
      if (formatted != existing.location || deployment != existing.deployment) {
        final conflict = await _repository.findByLocation(
          deployment,
          formatted,
        );
        if (conflict != null && conflict.id != existing.id) {
          throw const WorkspaceValidationException(
            'Another workspace is already registered at this address.',
          );
        }
        location = formatted;
        status = ConnectionStatus.notVerified;
      }
    }

    final updated = existing.copyWith(
      name: name,
      description: description,
      deployment: deployment,
      location: location,
      status: status,
    );

    if (updated.deployment == DeploymentType.local) {
      await _local.updateManifest(
        updated.location,
        WorkspaceManifest(
          id: updated.id,
          name: updated.name,
          description: updated.description,
          deployment: updated.deployment,
          createdAt: updated.createdAt.toUtc(),
        ),
      );
    }

    await _repository.save(updated);
    return updated;
  }

  /// Removes a workspace from the registry.
  ///
  /// Deletes the local folder if [deleteLocalFiles] is true OR if the folder
  /// contains only ANTIC boilerplate (`antic-workspace.json` and empty
  /// `media/`/`models/` folders) with no user files or downloaded models.
  Future<void> delete(String id, {bool deleteLocalFiles = false}) async {
    final existing = await _repository.findById(id);
    if (existing == null) return;
    if (existing.deployment == DeploymentType.local && !existing.isDemo) {
      final shouldDeleteFolder =
          deleteLocalFiles || await _local.isBoilerplateOnly(existing.location);
      if (shouldDeleteFolder) {
        await _local.delete(existing.location);
      }
    }
    await _repository.delete(id);
  }

  Future<Workspace> _registerRemote(
    RemoteWorkspaceInfo info,
    DeploymentType deployment,
    DateTime now,
  ) async {
    final location = displayServerAddress(info.endpoint);
    final existing = await _repository.findById(info.id) ??
        await _repository.findByLocation(deployment, location);
    final ws = Workspace(
      id: existing?.id ?? info.id,
      name: info.name,
      description: info.description,
      deployment: deployment,
      location: location,
      status: ConnectionStatus.online,
      createdAt: existing?.createdAt ?? now,
      lastUsedAt: now,
    );
    await _repository.save(ws);
    return ws;
  }

  Future<Workspace> _refreshLocalStatus(Workspace ws) async {
    if (ws.deployment != DeploymentType.local || ws.isDemo) return ws;
    final status = await _local.exists(ws.location)
        ? ConnectionStatus.ready
        : ConnectionStatus.missing;
    if (status == ws.status) return ws;
    await _repository.updateStatus(ws.id, status);
    return ws.copyWith(status: status);
  }

  String _validateName(String raw) {
    final name = raw.trim();
    if (name.isEmpty) {
      throw const WorkspaceValidationException('Enter a workspace name.');
    }
    if (name.length > maxNameLength) {
      throw const WorkspaceValidationException(
        'Workspace names are limited to $maxNameLength characters.',
      );
    }
    return name;
  }

  static String? _normalize(String? v) {
    final t = v?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }
}

class CreateWorkspaceRequest {
  const CreateWorkspaceRequest({
    required this.name,
    required this.deployment,
    this.description,
    this.localLocation,
    this.cloudRegion,
    this.serverAddress,
    this.apiKey,
  });

  final String name;
  final DeploymentType deployment;
  final String? description;

  /// Local only. `null` uses the suggested default location.
  final String? localLocation;

  /// ANTIC Cloud only.
  final String? cloudRegion;

  /// Your Server (API) only.
  final String? serverAddress;

  /// ANTIC Cloud account credential or Your Server provisioning API key.
  final String? apiKey;
}

class UpdateWorkspaceRequest {
  const UpdateWorkspaceRequest({
    required this.id,
    required this.name,
    this.description,
    this.deployment,
    this.localLocation,
    this.serverAddress,
  });

  final String id;
  final String name;
  final String? description;
  final DeploymentType? deployment;

  /// Local only.
  final String? localLocation;

  /// Remote (Your Server) only.
  final String? serverAddress;
}

class WorkspaceValidationException implements Exception {
  const WorkspaceValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class WorkspaceNotFoundException implements Exception {
  const WorkspaceNotFoundException();

  @override
  String toString() => 'This workspace no longer exists.';
}
