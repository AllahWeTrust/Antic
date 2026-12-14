import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/workspace/local_workspace_storage.dart';
import '../domain/workspace/remote_workspace_gateway.dart';
import '../domain/workspace/workspace_repository.dart';
import 'workspace/workspace_service.dart';

/// Ports bound by the composition root (`lib/app/bootstrap.dart`).
///
/// The application layer depends only on domain contracts; concrete
/// infrastructure is injected via `ProviderScope.overrides`.
final workspaceRepositoryProvider = Provider<WorkspaceRepository>(
  (_) => throw UnimplementedError('workspaceRepositoryProvider not bound'),
);

final localWorkspaceStorageProvider = Provider<LocalWorkspaceStorage>(
  (_) => throw UnimplementedError('localWorkspaceStorageProvider not bound'),
);

final remoteWorkspaceGatewayProvider = Provider<RemoteWorkspaceGateway>(
  (_) => throw UnimplementedError('remoteWorkspaceGatewayProvider not bound'),
);

final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);

final workspaceServiceProvider = Provider<WorkspaceService>(
  (ref) => WorkspaceService(
    repository: ref.watch(workspaceRepositoryProvider),
    localStorage: ref.watch(localWorkspaceStorageProvider),
    remote: ref.watch(remoteWorkspaceGatewayProvider),
    clock: ref.watch(clockProvider),
  ),
);

