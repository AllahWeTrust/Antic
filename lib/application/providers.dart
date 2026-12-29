import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/agent/agent_repository.dart';
import '../domain/media/media_generation.dart';
import '../domain/model/model_entities.dart';
import '../domain/model/model_repository.dart';
import '../domain/model/ollama_catalog.dart';
import '../domain/platform/native_file_picker.dart';
import '../domain/platform/tts_service.dart';
import '../domain/runtime/host_runtime_suite.dart';
import '../domain/runtime/managed_runtime.dart';
import '../domain/speech/speech_entities.dart';
import '../domain/speech/speech_repository.dart';
import '../domain/speech/speech_types.dart';
import '../domain/usage/usage_entities.dart';
import '../domain/workspace/local_workspace_storage.dart';
import '../domain/workspace/remote_workspace_gateway.dart';
import '../domain/workspace/server_address.dart';
import '../domain/workspace/ssh_workspace_provisioner.dart';
import '../domain/workspace/workspace_repository.dart';
import '../infrastructure/agent/mcp_client_service.dart';
import '../infrastructure/media/comfyui_adapter.dart';
import '../infrastructure/media/managed_diffusers_adapter.dart';
import '../infrastructure/model/model_acquisition_service.dart';
import '../infrastructure/model/model_provider_gateway.dart';
import '../infrastructure/model/ollama_web_catalog_adapter.dart';
import '../infrastructure/network/http_client.dart';
import '../infrastructure/platform/file_selector_adapter.dart';
import '../infrastructure/platform/platform_tts_service.dart';
import '../infrastructure/playground/conversation_retrieval_service.dart';
import '../infrastructure/runtime/host_runtime_provisioner.dart';
import '../infrastructure/runtime/managed_runtime_manager.dart';
import '../infrastructure/speech/audio_io_services.dart';
import '../infrastructure/speech/speech_gateway.dart';
import 'agent/agent_trigger_engine.dart';
import 'agent/pending_approval_service.dart';
import 'app_prefs_provider.dart';
import 'server/remote_proxy_resolver.dart';
import 'usage/ai_usage_service.dart';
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

final ollamaCatalogAdapterProvider = Provider<OllamaCatalogAdapter>(
  (_) => OllamaWebCatalogAdapter(createHttpClient()),
);

final modelAcquisitionServiceProvider = Provider<ModelAcquisitionService>(
  (ref) => ModelAcquisitionService(
    createHttpClient(),
    ollamaCatalog: ref.watch(ollamaCatalogAdapterProvider),
  ),
);

final modelProviderGatewayProvider = Provider<ModelProviderGateway>(
  (ref) => ModelProviderGateway(
    createHttpClient(),
    proxyResolver: (provider) async {
      final ws = await ref
          .read(workspaceRepositoryProvider)
          .findById(provider.workspaceId);
      var origin = '';
      if (ws != null && ws.location.trim().isNotEmpty) {
        try {
          origin = parseServerAddress(ws.location).origin;
        } catch (_) {}
      }
      final prefsStore = ref.read(appPrefsStoreProvider);
      final isRemoteWs = ws != null && ws.isRemote;
      final preferLocal = await RemoteProxyResolver.preferLocalDeviceRuntime(
        prefsStore: prefsStore,
        workspaceId: provider.workspaceId,
        isRemoteWorkspace: isRemoteWs,
      );
      var customRemoteOrigin = '';
      var token = '';
      if (!isRemoteWs && !preferLocal) {
        final custom = await RemoteProxyResolver.readCustomRemoteHost(
          prefsStore: prefsStore,
          workspaceId: provider.workspaceId,
        );
        customRemoteOrigin = custom.origin;
        token = custom.token.isNotEmpty
            ? custom.token
            : await RemoteProxyResolver.resolveAuthToken(
                prefsStore: prefsStore,
                workspace: ws,
                serverOrigin: customRemoteOrigin,
              );
      } else {
        token = await RemoteProxyResolver.resolveAuthToken(
          prefsStore: prefsStore,
          workspace: ws,
          serverOrigin: origin,
        );
      }
      final resolved = RemoteProxyResolver.resolveProvider(
        provider,
        workspace: ws,
        authToken: token,
        preferLocalDevice: preferLocal,
        customRemoteOrigin: customRemoteOrigin,
      );
      return (
        provider: resolved.provider,
        extraHeaders: resolved.extraHeaders,
      );
    },
  ),
);

final mcpClientServiceProvider = Provider<McpClientService>(
  (_) => McpClientService(createHttpClient()),
);

final comfyUiMediaAdapterProvider = Provider<ComfyUiMediaAdapter>(
  (_) => ComfyUiMediaAdapter(createHttpClient()),
);

/// Shared installation-level ANTIC Managed Local Inference Runtime Manager
/// (PyTorch + Hugging Face Diffusers). Shared across all workspaces on this host.
final managedRuntimeManagerProvider = Provider<ManagedRuntimeManager>((ref) {
  final manager = ManagedRuntimeManager(
    dio: createHttpClient(),
    prefsStore: ref.read(appPrefsStoreProvider),
  );
  ref.onDispose(() {
    manager.dispose();
  });
  return manager;
});

final managedRuntimeStateProvider = StreamProvider<ManagedRuntimeState>((ref) {
  final mgr = ref.watch(managedRuntimeManagerProvider);
  Future.microtask(() {
    if (mgr.state.hardwareProfile == null) {
      mgr.initialize();
    }
  });
  return () async* {
    yield mgr.state;
    yield* mgr.stream;
  }();
});

/// Shared host-level zero-external-setup runtime provisioner (Ollama,
/// Diffusers, ComfyUI, Local Whisper STT, Local Piper TTS, FFmpeg, Cloudflared).
final hostRuntimeProvisionerProvider = Provider<HostRuntimeProvisioner>((ref) {
  final prov = HostRuntimeProvisioner(
    resolveBaseDirectory: () async {
      if (kIsWeb) return '';
      final support = await getApplicationSupportDirectory();
      return p.join(support.path, 'ANTIC');
    },
  );
  ref.onDispose(() {
    prov.dispose();
  });
  return prov;
});

final hostRuntimeSuiteProvider = StreamProvider<HostRuntimeSuiteSnapshot>((ref) {
  final prov = ref.watch(hostRuntimeProvisionerProvider);
  if (!kIsWeb) {
    Future.microtask(() => prov.refreshAll());
  }
  return () async* {
    yield prov.snapshot;
    yield* prov.stream;
  }();
});

final managedDiffusersMediaAdapterProvider =
    Provider<ManagedDiffusersMediaAdapter>(
      (ref) => ManagedDiffusersMediaAdapter(
        createHttpClient(),
        ref.watch(managedRuntimeManagerProvider),
      ),
    );

final conversationRetrievalServiceProvider =
    Provider<ConversationRetrievalService>(
      (ref) => ConversationRetrievalService(ref.watch(modelRepositoryProvider)),
    );

/// Reusable platform TTS service decoupled from LLM text-generation providers.
final ttsServiceProvider = Provider<TtsService>((ref) {
  final svc = PlatformTtsService();
  ref.onDispose(svc.dispose);
  return svc;
});

final speechRepositoryProvider = Provider<SpeechRepository>(
  (_) => _InMemorySpeechRepository(),
);

final workspaceSpeechGatewayProvider = Provider<WorkspaceSpeechGateway>(
  (ref) => WorkspaceSpeechGateway(
    createHttpClient(),
    ref.read(ttsServiceProvider),
  ),
);

final speechAudioPlayerProvider = Provider<SpeechAudioPlayer>((ref) {
  final player = SpeechAudioPlayer();
  ref.onDispose(player.dispose);
  return player;
});

final microphoneRecorderProvider = Provider<MicrophoneRecorderService>((ref) {
  final rec = MicrophoneRecorderService();
  ref.onDispose(rec.dispose);
  return rec;
});

final pendingApprovalServiceProvider = Provider<PendingApprovalService>((ref) {
  final svc = PendingApprovalService(ref.watch(appPrefsStoreProvider));
  ref.onDispose(svc.dispose);
  return svc;
});

class _InMemoryModelRepository implements ModelRepository {
  final Map<String, ProviderConnection> _providers = {};
  final Map<String, WorkspaceModel> _models = {};
  final Map<String, ModelPlaygroundConversation> _convs = {};
  final Map<String, List<ModelPlaygroundMessage>> _msgs = {};
  final Map<String, GeneratedMediaItem> _media = {};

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
  Future<WorkspaceModel?> findReusableModelOnHost({
    required List<String> hostWorkspaceIds,
    String checksumSha256 = '',
    String sourceRepo = '',
    String variant = '',
    String modelIdentifier = '',
  }) async {
    final allowed = hostWorkspaceIds.toSet();
    final sha = checksumSha256.trim().toLowerCase();
    final repo = sourceRepo.trim().toLowerCase();
    final v = variant.trim().toLowerCase();
    final mid = modelIdentifier.trim().toLowerCase();
    for (final m in _models.values) {
      if (!allowed.contains(m.workspaceId) || m.localPath.trim().isEmpty) {
        continue;
      }
      if (sha.isNotEmpty && m.checksumSha256.trim().toLowerCase() == sha) {
        return m;
      }
      if (repo.isNotEmpty &&
          m.sourceRepo.trim().toLowerCase() == repo &&
          ((v.isNotEmpty && m.variant.trim().toLowerCase() == v) ||
              (mid.isNotEmpty &&
                  m.modelIdentifier.trim().toLowerCase() == mid))) {
        return m;
      }
    }
    return null;
  }

  @override
  Future<int> countReferencesToLocalPath(
    String localPath, {
    String? excludeModelId,
  }) async {
    final target = localPath.trim();
    if (target.isEmpty) return 0;
    return _models.values
        .where((m) => m.id != excludeModelId && m.localPath.trim() == target)
        .length;
  }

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

  @override
  Future<List<GeneratedMediaItem>> listGeneratedMedia(
    String workspaceId,
  ) async => _media.values
      .where((m) => m.workspaceId == workspaceId)
      .toList(growable: false);

  @override
  Future<void> saveGeneratedMedia(GeneratedMediaItem item) async =>
      _media[item.id] = item;

  @override
  Future<void> deleteGeneratedMedia(String mediaId) async =>
      _media.remove(mediaId);
}

class _InMemorySpeechRepository implements SpeechRepository {
  final Map<String, SpeechProviderConnection> _conns = {};
  final Map<String, WorkspaceSpeechSettings> _settings = {};

  @override
  Future<List<SpeechProviderConnection>> listConnections(
    String workspaceId,
  ) async => _conns.values
      .where((c) => c.workspaceId == workspaceId)
      .toList(growable: false);

  @override
  Future<void> saveConnection(SpeechProviderConnection connection) async =>
      _conns[connection.id] = connection;

  @override
  Future<void> deleteConnection(String connectionId) async =>
      _conns.remove(connectionId);

  @override
  Future<List<String>> listWorkspaceIdsUsingKind(
    SpeechProviderKind kind, {
    String? excludeWorkspaceId,
  }) async => _conns.values
      .where(
        (c) =>
            c.kind == kind &&
            (excludeWorkspaceId == null || c.workspaceId != excludeWorkspaceId),
      )
      .map((c) => c.workspaceId)
      .toSet()
      .toList(growable: false);

  @override
  Future<WorkspaceSpeechSettings> getSettings(String workspaceId) async =>
      _settings[workspaceId] ??
      WorkspaceSpeechSettings(workspaceId: workspaceId);

  @override
  Future<void> saveSettings(WorkspaceSpeechSettings settings) async =>
      _settings[settings.workspaceId] = settings;
}

final agentTriggerStoreProvider = Provider<AgentTriggerStore>(
  (ref) => AgentTriggerStore(ref.watch(agentRepositoryProvider)),
);

final workspaceServiceProvider = Provider<WorkspaceService>(
  (ref) => WorkspaceService(
    repository: ref.watch(workspaceRepositoryProvider),
    localStorage: ref.watch(localWorkspaceStorageProvider),
    remote: ref.watch(remoteWorkspaceGatewayProvider),
    sshProvisioner: ref.watch(sshWorkspaceProvisionerProvider),
    clock: ref.watch(clockProvider),
  ),
);

final usageRepositoryProvider = Provider<UsageRepository>(
  (_) => _InMemoryUsageRepository(),
);

class UsageRefreshNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final usageRefreshTickProvider = NotifierProvider<UsageRefreshNotifier, int>(
  UsageRefreshNotifier.new,
);

final aiUsageServiceProvider = Provider<AiUsageService>(
  (ref) => AiUsageService(
    usageRepo: ref.watch(usageRepositoryProvider),
    modelRepo: ref.watch(modelRepositoryProvider),
    clock: ref.watch(clockProvider),
  ),
);

class _InMemoryUsageRepository implements UsageRepository {
  final Map<String, AiUsageRecord> _records = {};
  final Map<String, ModelPricingRate> _rates = {};
  final Map<String, UsageBudgetRule> _budgets = {};

  @override
  Future<void> saveUsageRecord(AiUsageRecord record) async =>
      _records[record.id] = record;

  @override
  Future<void> linkRecordsToMessage({
    required List<String> recordIds,
    required String messageId,
    String? taskTitle,
  }) async {
    for (final id in recordIds) {
      final ex = _records[id];
      if (ex != null) {
        _records[id] = ex.copyWith(messageId: messageId, taskTitle: taskTitle);
      }
    }
  }

  @override
  Future<List<AiUsageRecord>> listUsageRecords({
    String? workspaceId,
    String? taskId,
    String? messageId,
    String? modelId,
    String? agentId,
    bool? isLocal,
    DateTime? from,
    DateTime? to,
    int? limit,
    int offset = 0,
  }) async {
    var items = _records.values.where((r) {
      if (workspaceId != null && workspaceId.isNotEmpty && r.workspaceId != workspaceId) {
        return false;
      }
      if (taskId != null && taskId.isNotEmpty && r.taskId != taskId) return false;
      if (messageId != null && messageId.isNotEmpty && r.messageId != messageId) {
        return false;
      }
      if (modelId != null && modelId.isNotEmpty && r.modelId != modelId) return false;
      if (agentId != null && agentId.isNotEmpty && r.agentId != agentId) return false;
      if (isLocal != null && r.isLocal != isLocal) return false;
      if (from != null && r.createdAt.isBefore(from)) return false;
      if (to != null && r.createdAt.isAfter(to)) return false;
      return true;
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (offset > 0) {
      items = offset >= items.length ? const [] : items.sublist(offset);
    }
    if (limit != null && limit > 0 && items.length > limit) {
      items = items.sublist(0, limit);
    }
    return items;
  }

  @override
  Future<void> deleteUsageRecordsForWorkspace(String workspaceId) async {
    _records.removeWhere((_, v) => v.workspaceId == workspaceId);
  }

  @override
  Future<List<ModelPricingRate>> listPricingRates() async =>
      _rates.values.toList()..sort((a, b) => b.effectiveFrom.compareTo(a.effectiveFrom));

  @override
  Future<void> savePricingRate(ModelPricingRate rate) async =>
      _rates[rate.id] = rate;

  @override
  Future<void> deletePricingRate(String id) async => _rates.remove(id);

  @override
  Future<List<UsageBudgetRule>> listBudgetRules({String? workspaceId}) async =>
      _budgets.values
          .where(
            (b) =>
                workspaceId == null ||
                workspaceId.isEmpty ||
                b.workspaceId == workspaceId ||
                b.workspaceId == '*',
          )
          .toList();

  @override
  Future<void> saveBudgetRule(UsageBudgetRule rule) async =>
      _budgets[rule.id] = rule;

  @override
  Future<void> deleteBudgetRule(String id) async => _budgets.remove(id);
}
