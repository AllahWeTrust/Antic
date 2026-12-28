import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../application/app_prefs_provider.dart';
import '../application/providers.dart';
import '../application/server/workspace_sync_bus.dart';
import '../infrastructure/agent/drift_agent_repository.dart';
import '../infrastructure/model/drift_model_repository.dart';
import '../infrastructure/network/http_client.dart';
import '../infrastructure/persistence/app_database.dart';
import '../infrastructure/persistence/drift_app_prefs_store.dart';
import '../infrastructure/speech/drift_speech_repository.dart';
import '../infrastructure/usage/drift_usage_repository.dart';
import '../infrastructure/workspace/demo_workspace_seeder.dart';
import '../infrastructure/workspace/drift_workspace_repository.dart';
import '../infrastructure/workspace/http_remote_workspace_gateway.dart';
import '../infrastructure/workspace/local_workspace_storage.dart';
import '../infrastructure/workspace/ssh_workspace_provisioner_stub.dart';

/// Composition root: binds domain ports to infrastructure adapters.
///
/// This is the only place that knows about Drift, Dio or platform storage.
Future<List<Override>> bootstrap() async {
  final db = AppDatabase.open();
  final repository = SyncingWorkspaceRepository(DriftWorkspaceRepository(db));
  final agentRepository = SyncingAgentRepository(DriftAgentRepository(db));
  final modelRepository = SyncingModelRepository(DriftModelRepository(db));
  final speechRepository = SyncingSpeechRepository(DriftSpeechRepository(db));
  final usageRepository = SyncingUsageRepository(DriftUsageRepository(db));

  // Never seed mock workspaces by default. Only seed when explicitly opted-in
  // for development/virtualization testing via --dart-define.
  const seedDemo = bool.fromEnvironment('ANTIC_SEED_DEMO');
  if (seedDemo || DemoWorkspaceSeeder.bulkCount > 0) {
    try {
      await DemoWorkspaceSeeder(db, repository).run();
    } catch (e, st) {
      debugPrint('Demo seeding failed: $e\n$st');
    }
  }

  return [
    appPrefsStoreProvider.overrideWithValue(DriftAppPrefsStore(db)),
    workspaceRepositoryProvider.overrideWithValue(repository),
    agentRepositoryProvider.overrideWithValue(agentRepository),
    modelRepositoryProvider.overrideWithValue(modelRepository),
    speechRepositoryProvider.overrideWithValue(speechRepository),
    usageRepositoryProvider.overrideWithValue(usageRepository),
    localWorkspaceStorageProvider.overrideWithValue(
      createLocalWorkspaceStorage(),
    ),
    remoteWorkspaceGatewayProvider.overrideWithValue(
      HttpRemoteWorkspaceGateway(createHttpClient()),
    ),
    sshWorkspaceProvisionerProvider.overrideWithValue(
      const UnimplementedSshWorkspaceProvisioner(),
    ),
  ];
}
