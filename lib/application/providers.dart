import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/agent/agent_repository.dart';
import '../domain/model/model_entities.dart';
import '../domain/model/model_repository.dart';
import '../domain/platform/native_file_picker.dart';
import '../domain/workspace/local_workspace_storage.dart';
import '../domain/workspace/remote_workspace_gateway.dart';
import '../domain/workspace/ssh_workspace_provisioner.dart';
import '../domain/workspace/workspace_repository.dart';
import '../infrastructure/model/model_acquisition_service.dart';
import '../infrastructure/model/model_provider_gateway.dart';
import '../infrastructure/network/http_client.dart';
import '../infrastructure/platform/file_selector_adapter.dart';
import 'workspace/workspace_service.dart';

/// Ports bound by the composition root (`lib/app/bootstrap.dart`).
///
/// The application layer depends only on domain contracts; concrete
/// infrastructure is injected via `ProviderScope.overrides`.
final workspaceRepositoryProvider = Provider<WorkspaceRepository>(
  (_) => throw UnimplementedError('workspaceRepositoryProvider not bound'),
);

final agentRepositoryProvider = Provider<AgentRepository>(
  (_) => throw UnimplementedError('agentRepositoryProvider not bound'),
);

final localWorkspaceStorageProvider = Provider<LocalWorkspaceStorage>(
  (_) => throw UnimplementedError('localWorkspaceStorageProvider not bound'),
);

final remoteWorkspaceGatewayProvider = Provider<RemoteWorkspaceGateway>(
  (_) => throw UnimplementedError('remoteWorkspaceGatewayProvider not bound'),
);

final sshWorkspaceProvisionerProvider = Provider<SshWorkspaceProvisioner>(
  (_) => throw UnimplementedError('sshWorkspaceProvisionerProvider not bound'),
);

final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);

final nativeFilePickerProvider = Provider<NativeFilePicker>(
  (_) => const FileSelectorAdapter(),
);

final modelRepositoryProvider = Provider<ModelRepository>(
  (_) => _InMemoryModelRepository(),
);

final modelAcquisitionServiceProvider = Provider<ModelAcquisitionService>(
  (_) => ModelAcquisitionService(createHttpClient()),
);

final modelProviderGatewayProvider = Provider<ModelProviderGateway>(
  (_) => ModelProviderGateway(createHttpClient()),
);

class _InMemoryModelRepository implements ModelRepository {
  final Map<String, ProviderConnection> _providers = {};
  final Map<String, WorkspaceModel> _models = {};
  final Map<String, ModelPlaygroundConversation> _convs = {};
  final Map<String, List<ModelPlaygroundMessage>> _msgs = {};

  @override
  Future<List<ProviderConnection>> listProviders(String workspaceId) async =>
      _providers.values
          .where((p) => p.workspaceId == workspaceId)
          .toList(growable: false);

  @override
  Future<void> saveProvider(ProviderConnection provider) async =>
      _providers[provider.id] = provider;

  @override
  Future<void> deleteProvider(String providerId) async =>
      _providers.remove(providerId);

  @override
  Future<List<WorkspaceModel>> listModels(String workspaceId) async =>
      _models.values
          .where((m) => m.workspaceId == workspaceId)
          .toList(growable: false);

  @override
  Future<void> saveModel(WorkspaceModel model) async =>
      _models[model.id] = model;

  @override
  Future<void> deleteModel(String modelId) async => _models.remove(modelId);

  @override
  Future<List<ModelPlaygroundConversation>> listPlaygroundConversations(
    String workspaceId,
  ) async => _convs.values
      .where((c) => c.workspaceId == workspaceId)
      .toList(growable: false);

  @override
  Future<void> savePlaygroundConversation(
    ModelPlaygroundConversation conv,
  ) async => _convs[conv.id] = conv;

  @override
  Future<void> deletePlaygroundConversation(String conversationId) async {
    _convs.remove(conversationId);
    _msgs.remove(conversationId);
  }

  @override
  Future<List<ModelPlaygroundMessage>> listPlaygroundMessages(
    String conversationId,
  ) async => List.unmodifiable(_msgs[conversationId] ?? const []);

  @override
  Future<void> addPlaygroundMessage(ModelPlaygroundMessage message) async {
    (_msgs[message.conversationId] ??= []).add(message);
  }
}

final workspaceServiceProvider = Provider<WorkspaceService>(
  (ref) => WorkspaceService(
    repository: ref.watch(workspaceRepositoryProvider),
    localStorage: ref.watch(localWorkspaceStorageProvider),
    remote: ref.watch(remoteWorkspaceGatewayProvider),
    sshProvisioner: ref.watch(sshWorkspaceProvisionerProvider),
    clock: ref.watch(clockProvider),
  ),
);
