import 'dart:math';

import 'package:uuid/uuid.dart';

import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/workspace.dart';
import '../../domain/workspace/workspace_repository.dart';
import '../persistence/app_database.dart';

/// Seeds sample cloud / connected workspaces so the onboarding list can be
/// exercised before any remote service exists.
///
/// Seeded entries are flagged `isDemo`, marked [ConnectionStatus.notVerified]
/// and are never reported as connected.
class DemoWorkspaceSeeder {
  DemoWorkspaceSeeder(this._db, this._repository, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final WorkspaceRepository _repository;
  final DateTime Function() _clock;

  static const _seedKey = 'demo_seed_v1';
  static const _bulkKey = 'demo_bulk_seed_v1';

  /// Bulk seeding for exercising virtualization:
  /// `--dart-define=ANTIC_DEMO_BULK=500`.
  static const int bulkCount = int.fromEnvironment('ANTIC_DEMO_BULK');

  Future<void> run() async {
    if (await _db.readMeta(_seedKey) == null) {
      await _seedSamples();
      await _db.writeMeta(_seedKey, _clock().toIso8601String());
    }
    if (bulkCount > 0 && await _db.readMeta(_bulkKey) == null) {
      await _seedBulk(bulkCount);
      await _db.writeMeta(_bulkKey, '$bulkCount');
    }
  }

  Future<void> _seedSamples() async {
    final now = _clock();
    const uuid = Uuid();
    final samples = [
      ('Perkox', DeploymentType.cloud, 'perkox.antic.example', 1),
      ('Research Lab', DeploymentType.custom, 'http://192.168.1.20:8080', 3),
      ('Marketing AI', DeploymentType.cloud, 'marketing-ai.antic.example', 7),
      ('Edge Cluster', DeploymentType.custom, 'http://10.0.0.42:7400', 12),
    ];
    await _db.transaction(() async {
      for (final (name, type, location, daysAgo) in samples) {
        final used = now.subtract(Duration(days: daysAgo));
        await _repository.save(
          Workspace(
            id: uuid.v4(),
            name: name,
            deployment: type,
            location: location,
            status: ConnectionStatus.notVerified,
            createdAt: used,
            lastUsedAt: used,
            isDemo: true,
          ),
        );
      }
    });
  }

  Future<void> _seedBulk(int count) async {
    final now = _clock();
    final rnd = Random(7);
    const uuid = Uuid();
    const words = [
      'Atlas', 'Helix', 'Nova', 'Orion', 'Lyra', 'Vega', 'Aurora', 'Cipher',
      'Delta', 'Echo', 'Forge', 'Halo', 'Nimbus', 'Quartz', 'Sigma', 'Zenith',
    ];
    await _db.transaction(() async {
      for (var i = 0; i < count; i++) {
        final type = rnd.nextBool() ? DeploymentType.cloud : DeploymentType.custom;
        final name = '${words[rnd.nextInt(words.length)]} '
            '${words[rnd.nextInt(words.length)]} ${i + 1}';
        final used = now.subtract(Duration(minutes: 60 * 24 * 14 + i * 37));
        await _repository.save(
          Workspace(
            id: uuid.v4(),
            name: name,
            deployment: type,
            location: type == DeploymentType.cloud
                ? 'ws-${i + 1}.antic.example'
                : 'http://10.1.${i ~/ 250}.${i % 250 + 1}:8080',
            status: ConnectionStatus.notVerified,
            createdAt: used,
            lastUsedAt: used,
            isDemo: true,
          ),
        );
      }
    });
  }
}

