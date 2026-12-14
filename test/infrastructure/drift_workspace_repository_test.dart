import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/domain/workspace/workspace_query.dart';
import 'package:antic/infrastructure/persistence/app_database.dart';
import 'package:antic/infrastructure/workspace/drift_workspace_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late DriftWorkspaceRepository repo;
  final base = DateTime(2026, 12, 1);

  Workspace ws(int i, DeploymentType type, {String? name}) => Workspace(
    id: 'id-${i.toString().padLeft(4, '0')}',
    name: name ?? 'Workspace $i',
    deployment: type,
    location: 'loc-$i',
    status: ConnectionStatus.notVerified,
    createdAt: base,
    // Several rows share a timestamp to exercise the id tie-breaker.
    lastUsedAt: base.add(Duration(minutes: i ~/ 3)),
  );

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = DriftWorkspaceRepository(db);
    for (var i = 0; i < 95; i++) {
      await repo.save(ws(i, DeploymentType.values[i % 3]));
    }
  });

  tearDown(() => db.close());

  test('cursor pagination walks all rows once, most recent first', () async {
    final seen = <String>[];
    String? cursor;
    var pages = 0;
    do {
      final page = await repo.fetchPage(cursor: cursor, limit: 20);
      expect(page.items.length, lessThanOrEqualTo(20));
      seen.addAll(page.items.map((w) => w.id));
      cursor = page.nextCursor;
      pages++;
    } while (cursor != null);

    expect(pages, 5);
    expect(seen.length, 95);
    expect(seen.toSet().length, 95);
    final all = [for (var i = 0; i < 95; i++) ws(i, DeploymentType.local)]
      ..sort((a, b) {
        final t = b.lastUsedAt.compareTo(a.lastUsedAt);
        return t != 0 ? t : b.id.compareTo(a.id);
      });
    expect(seen, all.map((w) => w.id).toList());
  });

  test('filter restricts deployment type', () async {
    final page = await repo.fetchPage(
      query: const WorkspaceQuery(filter: WorkspaceFilter.connected),
      limit: 100,
    );
    expect(page.items, hasLength(31));
    expect(
      page.items.every((w) => w.deployment == DeploymentType.custom),
      isTrue,
    );
    expect(page.hasMore, isFalse);
  });

  test('search matches name or location, escapes LIKE wildcards', () async {
    await repo.save(ws(500, DeploymentType.local, name: 'Research_Lab 100%'));
    final byName = await repo.fetchPage(
      query: const WorkspaceQuery(search: 'research_lab 100%'),
    );
    expect(byName.items.single.id, 'id-0500');

    final byLocation = await repo.fetchPage(
      query: const WorkspaceQuery(search: 'loc-9'),
      limit: 100,
    );
    expect(byLocation.items.map((w) => w.location).toSet(), {
      'loc-9',
      for (var i = 90; i < 95; i++) 'loc-$i',
    });

    final wildcard = await repo.fetchPage(query: const WorkspaceQuery(search: '%'));
    expect(wildcard.items.single.id, 'id-0500');
  });

  test('markUsed moves a workspace to the top and persists fields', () async {
    final now = base.add(const Duration(days: 3));
    await repo.markUsed('id-0001', now);
    final first = (await repo.fetchPage(limit: 1)).items.single;
    expect(first.id, 'id-0001');
    expect(first.lastUsedAt, now);
    expect(first.deployment, DeploymentType.cloud);
  });
}
