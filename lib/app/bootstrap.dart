import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../application/providers.dart';
import '../infrastructure/network/http_client.dart';
import '../infrastructure/persistence/app_database.dart';
import '../infrastructure/workspace/demo_workspace_seeder.dart';
import '../infrastructure/workspace/drift_workspace_repository.dart';
import '../infrastructure/workspace/http_remote_workspace_gateway.dart';
import '../infrastructure/workspace/local_workspace_storage.dart';

/// Composition root: binds domain ports to infrastructure adapters.
///
/// This is the only place that knows about Drift, Dio or platform storage.
Future<List<Override>> bootstrap() async {
  final db = AppDatabase.open();
  final repository = DriftWorkspaceRepository(db);

  try {
    await DemoWorkspaceSeeder(db, repository).run();
  } catch (e, st) {
    // Non-fatal: the list will surface persistence errors on its own.
    debugPrint('Demo seeding failed: $e\n$st');
  }

  return [
    workspaceRepositoryProvider.overrideWithValue(repository),
    localWorkspaceStorageProvider.overrideWithValue(
      createLocalWorkspaceStorage(),
    ),
    remoteWorkspaceGatewayProvider.overrideWithValue(
      HttpRemoteWorkspaceGateway(createHttpClient()),
    ),
  ];
}
