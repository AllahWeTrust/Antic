import 'package:uuid/uuid.dart';

import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/local_workspace_storage.dart';
import '../../domain/workspace/remote_workspace_gateway.dart';
import '../../domain/workspace/server_address.dart';
import '../../domain/workspace/workspace.dart';
import '../../domain/workspace/workspace_manifest.dart';
import '../../domain/workspace/workspace_query.dart';
import '../../domain/workspace/workspace_repository.dart';

/// Workspace management use cases: list, create, join, connect, open.
///
/// Deliberately independent of Flutter so it can be reused by a CLI,
/// a headless runtime or tests.
class WorkspaceService {
  WorkspaceService({
    required this._repository,
    required LocalWorkspaceStorage localStorage,
    required this._remote,
    DateTime Function()? clock,
    this._uuid = const Uuid(),
  }) : _local = localStorage,
       _clock = clock ?? DateTime.now;

  final WorkspaceRepository _repository;
  final LocalWorkspaceStorage _local;
  final RemoteWorkspaceGateway _remote;
  final DateTime Function() _clock;
  final Uuid _uuid;

  static const int maxNameLength = 120;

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

  /// Creates a workspace.
  ///
  /// * local: creates the folder + manifest on this device.
  /// * cloud / custom: provisions it on the given server (real request).
  Future<Workspace> create(CreateWorkspaceRequest request) async {
    final name = _validateName(request.name);
    final description = _normalize(request.description);
    final now = _clock();

    switch (request.deployment) {
      case DeploymentType.local:
        final location = _normalize(request.localLocation) ??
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
      case DeploymentType.custom:
        final endpoint = parseServerAddress(request.serverAddress ?? '');
        final info = await _remote.createWorkspace(
          endpoint,
          name: name,
          description: description,
          accessToken: _normalize(request.accessToken),
        );
        return _registerRemote(info, request.deployment, now);
    }
  }

  /// Joins a workspace through an invitation code or URL.
  Future<Workspace> join(String invitation, {String? accessToken}) async {
    final info = await _remote.acceptInvitation(
      invitation,
      accessToken: _normalize(accessToken),
    );
    return _registerRemote(info, DeploymentType.cloud, _clock());
  }

  /// Verifies a server without registering it.
  Future<RemoteWorkspaceInfo> verifyServer(
    String address, {
    String? accessToken,
  }) => _remote.verify(
    parseServerAddress(address),
    accessToken: _normalize(accessToken),
  );

  /// Verifies and registers a workspace on an existing server.
  Future<Workspace> connect(String address, {String? accessToken}) async {
    final info = await verifyServer(address, accessToken: accessToken);
    return _registerRemote(info, DeploymentType.custom, _clock());
  }

  Future<Workspace> _registerRemote(
    RemoteWorkspaceInfo info,
    DeploymentType deployment,
    DateTime now,
  ) async {
    final location = displayServerAddress(info.endpoint);
    final existing = await _repository.findByLocation(deployment, location);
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
    if (ws.deployment != DeploymentType.local) return ws;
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
    this.serverAddress,
    this.accessToken,
  });

  final String name;
  final DeploymentType deployment;
  final String? description;

  /// Local only. `null` uses the suggested default location.
  final String? localLocation;

  /// Cloud / custom only.
  final String? serverAddress;
  final String? accessToken;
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

