import 'package:antic/infrastructure/agent/drift_agent_repository.dart';
import 'package:antic/infrastructure/agent/sample_agent_seeder.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late DriftAgentRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = DriftAgentRepository(db);
  });

  tearDown(() => db.close());

  test('seeds sample hierarchy and persists agent resources & relationships', () async {
    await SampleAgentSeeder(repo).seedIfEmpty('ws-1');
    final agents = await repo.listByWorkspace('ws-1');
    final rels = await repo.listRelationships('ws-1');

    expect(agents.length, 21);
    expect(agents.every((a) => a.isSample), isTrue);
    expect(rels.length, 6);

    final research = agents.firstWhere((a) => a.name == 'Research Agent');
    final resources = await repo.loadResources(research.id);
    expect(resources.tools.length, 3);
    expect(resources.mcpServers.length, 2);
    expect(resources.skills.length, 3);
    expect(resources.memories.length, 1);
    expect(resources.conversations.length, 2);

    // Update position & studio preference
    await repo.updatePosition(research.id, 125.5, -80.25);
    final reloaded = await repo.findById(research.id);
    expect(reloaded?.posX, 125.5);
    expect(reloaded?.posY, -80.25);

    await repo.writeStudioPref('ws-1', 'sidebar_dock', 'right');
    expect(await repo.readStudioPref('ws-1', 'sidebar_dock'), 'right');

    // Delete reparents children rather than orphaning them
    await repo.deleteAgent(research.id);
    final after = await repo.listByWorkspace('ws-1');
    expect(after.length, 20);
    expect(after.any((a) => a.id == research.id), isFalse);
  });
}
