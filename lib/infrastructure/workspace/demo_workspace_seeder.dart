import 'dart:math';

import 'package:uuid/uuid.dart';

import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/workspace.dart';
import '../../domain/workspace/workspace_repository.dart';
import '../persistence/app_database.dart';

/// Seeds sample workspaces (Local, Cloud, Connected) so onboarding search,
/// filtering, editing, deleting, and virtualized infinite scrolling can be
/// exercised immediately.
///
/// Seeded entries are flagged `isDemo`; remote entries remain
/// [ConnectionStatus.notVerified] and are never reported as connected.
class DemoWorkspaceSeeder {
  DemoWorkspaceSeeder(this._db, this._repository, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final WorkspaceRepository _repository;
  final DateTime Function() _clock;

  static const _seedKey = 'demo_seed_v2';
  static const _bulkKey = 'demo_bulk_seed_v1';

  /// Extra bulk seeding for stress-testing virtualization:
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
      (
        'Nexwise',
        'Primary local research & orchestration hub',
        DeploymentType.local,
        r'C:\ANTIC\Workspaces\Nexwise',
        ConnectionStatus.ready,
        const Duration(hours: 2),
      ),
      (
        'Perkox',
        'Remote staging agent cluster',
        DeploymentType.cloud,
        'perkox.antic.example',
        ConnectionStatus.notVerified,
        const Duration(days: 1),
      ),
      (
        'Research Lab',
        'On-prem GPU node running ANTIC server',
        DeploymentType.custom,
        'http://192.168.1.20:8080',
        ConnectionStatus.notVerified,
        const Duration(days: 2),
      ),
      (
        'Personal',
        'Private daily assistant & knowledge base',
        DeploymentType.local,
        r'C:\ANTIC\Workspaces\Personal',
        ConnectionStatus.ready,
        const Duration(days: 3),
      ),
      (
        'Marketing AI',
        'Campaign automation & copy agents',
        DeploymentType.cloud,
        'marketing-ai.antic.example',
        ConnectionStatus.notVerified,
        const Duration(days: 5),
      ),
      (
        'Edge Cluster',
        'LAN inference nodes',
        DeploymentType.custom,
        'http://10.0.0.42:7400',
        ConnectionStatus.unreachable,
        const Duration(days: 6),
      ),
      (
        'Forge Studio',
        'Code review & CI orchestrators',
        DeploymentType.local,
        r'C:\ANTIC\Workspaces\Forge Studio',
        ConnectionStatus.ready,
        const Duration(days: 7),
      ),
      (
        'Atlas Ops',
        'Infrastructure monitoring agents',
        DeploymentType.custom,
        'https://atlas.internal.example',
        ConnectionStatus.notVerified,
        const Duration(days: 8),
      ),
      (
        'Data Foundry',
        'Dataset curation and evaluation pipelines',
        DeploymentType.cloud,
        'foundry.antic.example',
        ConnectionStatus.notVerified,
        const Duration(days: 9),
      ),
      (
        'Helix Bio',
        'Literature synthesis & lab notes',
        DeploymentType.local,
        r'C:\ANTIC\Workspaces\Helix Bio',
        ConnectionStatus.ready,
        const Duration(days: 10),
      ),
      (
        'Cipher Sec',
        'Security audit & triage workspace',
        DeploymentType.custom,
        'https://sec-node.example.net:8443',
        ConnectionStatus.unauthorized,
        const Duration(days: 11),
      ),
      (
        'Aurora Design',
        'Creative direction & visual asset workflows',
        DeploymentType.local,
        r'C:\ANTIC\Workspaces\Aurora Design',
        ConnectionStatus.ready,
        const Duration(days: 12),
      ),
      (
        'Orion Finance',
        'Forecasting & reporting agents',
        DeploymentType.cloud,
        'orion.antic.example',
        ConnectionStatus.notVerified,
        const Duration(days: 13),
      ),
      (
        'Nimbus EU',
        'Frankfurt self-hosted VPS node',
        DeploymentType.custom,
        'https://eu-01.antic-host.example',
        ConnectionStatus.notVerified,
        const Duration(days: 14),
      ),
      (
        'Vega Sandbox',
        'Experimental prompt & tool testing',
        DeploymentType.local,
        r'C:\ANTIC\Workspaces\Vega Sandbox',
        ConnectionStatus.ready,
        const Duration(days: 15),
      ),
      (
        'Delta Support',
        'Customer triage & escalation agents',
        DeploymentType.cloud,
        'delta.antic.example',
        ConnectionStatus.notVerified,
        const Duration(days: 16),
      ),
      (
        'Quartz Legal',
        'Contract review & compliance memory',
        DeploymentType.custom,
        'https://quartz.corp.example',
        ConnectionStatus.notVerified,
        const Duration(days: 18),
      ),
      (
        'Lyra Docs',
        'Technical documentation writers',
        DeploymentType.local,
        r'C:\ANTIC\Workspaces\Lyra Docs',
        ConnectionStatus.ready,
        const Duration(days: 20),
      ),
      (
        'Sigma Analytics',
        'SQL & BI autonomous analysts',
        DeploymentType.cloud,
        'sigma.antic.example',
        ConnectionStatus.notVerified,
        const Duration(days: 22),
      ),
      (
        'Echo Voice',
        'Realtime audio & call agents',
        DeploymentType.custom,
        'http://192.168.1.55:9000',
        ConnectionStatus.notVerified,
        const Duration(days: 24),
      ),
      (
        'Halo Archive',
        'Long-term knowledge vault',
        DeploymentType.local,
        r'C:\ANTIC\Workspaces\Halo Archive',
        ConnectionStatus.ready,
        const Duration(days: 27),
      ),
      (
        'Zenith Core',
        'Multi-agent hierarchy benchmark',
        DeploymentType.custom,
        'https://zenith.lab.example',
        ConnectionStatus.notVerified,
        const Duration(days: 30),
      ),
      (
        'Nova Commerce',
        'Catalog & storefront optimization',
        DeploymentType.cloud,
        'nova.antic.example',
        ConnectionStatus.notVerified,
        const Duration(days: 33),
      ),
      (
        'Obsidian Notes',
        'Local markdown knowledge graph',
        DeploymentType.local,
        r'C:\ANTIC\Workspaces\Obsidian Notes',
        ConnectionStatus.ready,
        const Duration(days: 36),
      ),
      (
        'Patina Core',
        'Internal orchestration playground',
        DeploymentType.custom,
        'http://10.0.1.14:8080',
        ConnectionStatus.notVerified,
        const Duration(days: 40),
      ),
    ];

    await _db.transaction(() async {
      for (final (name, desc, type, location, status, ago) in samples) {
        if (await _repository.findByLocation(type, location) != null) continue;
        final used = now.subtract(ago);
        await _repository.save(
          Workspace(
            id: uuid.v4(),
            name: name,
            description: desc,
            deployment: type,
            location: location,
            status: status,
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
        final type =
            rnd.nextBool() ? DeploymentType.cloud : DeploymentType.custom;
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
