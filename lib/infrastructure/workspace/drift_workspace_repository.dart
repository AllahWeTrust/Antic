import 'package:drift/drift.dart';

import '../../domain/workspace/deployment.dart';
import '../../domain/workspace/workspace.dart';
import '../../domain/workspace/workspace_query.dart';
import '../../domain/workspace/workspace_repository.dart';
import '../persistence/app_database.dart';

/// Drift/SQLite implementation of the workspace registry.
///
/// Uses keyset (cursor) pagination over `(last_used_at DESC, id DESC)`, backed
/// by an index, so page cost stays constant regardless of list size.
class DriftWorkspaceRepository implements WorkspaceRepository {
  DriftWorkspaceRepository(this._db);

  final AppDatabase _db;

  @override
  Future<WorkspacePage> fetchPage({
    WorkspaceQuery query = const WorkspaceQuery(),
    String? cursor,
    int limit = 20,
  }) async {
    final t = _db.workspaces;
    final after = _Cursor.tryDecode(cursor);
    final search = query.search.trim();
    final deployment = query.filter.deployment;

    final select = _db.select(t)
      ..where((t) {
        final conditions = <Expression<bool>>[];
        if (deployment != null) {
          conditions.add(t.deployment.equals(deployment.wireName));
        }
        if (search.isNotEmpty) {
          final pattern = '%${_escapeLike(search)}%';
          conditions.add(
            t.name.like(pattern, escapeChar: r'\') |
                t.location.like(pattern, escapeChar: r'\'),
          );
        }
        if (after != null) {
          conditions.add(
            t.lastUsedAt.isSmallerThanValue(after.lastUsedMs) |
                (t.lastUsedAt.equals(after.lastUsedMs) &
                    t.id.isSmallerThanValue(after.id)),
          );
        }
        return conditions.isEmpty
            ? const Constant(true)
            : conditions.reduce((a, b) => a & b);
      })
      ..orderBy([
        (t) => OrderingTerm.desc(t.lastUsedAt),
        (t) => OrderingTerm.desc(t.id),
      ])
      // Fetch one extra row to know whether another page exists.
      ..limit(limit + 1);

    final rows = await select.get();
    final hasMore = rows.length > limit;
    final pageRows = hasMore ? rows.sublist(0, limit) : rows;
    final last = pageRows.isEmpty ? null : pageRows.last;

    return WorkspacePage(
      items: pageRows.map(_toEntity).toList(growable: false),
      nextCursor: hasMore && last != null
          ? _Cursor(last.lastUsedAt, last.id).encode()
          : null,
    );
  }

  @override
  Future<Workspace?> findById(String id) async {
    final row = await (_db.select(
      _db.workspaces,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _toEntity(row);
  }

  @override
  Future<Workspace?> findByLocation(
    DeploymentType deployment,
    String location,
  ) async {
    final row =
        await (_db.select(_db.workspaces)
              ..where(
                (t) =>
                    t.deployment.equals(deployment.wireName) &
                    t.location.equals(location),
              )
              ..limit(1))
            .getSingleOrNull();
    return row == null ? null : _toEntity(row);
  }

  @override
  Future<void> save(Workspace w) => _db
      .into(_db.workspaces)
      .insertOnConflictUpdate(
        WorkspacesCompanion.insert(
          id: w.id,
          name: w.name,
          description: Value(w.description),
          deployment: w.deployment.wireName,
          location: w.location,
          status: w.status.wireName,
          createdAt: w.createdAt.millisecondsSinceEpoch,
          lastUsedAt: w.lastUsedAt.millisecondsSinceEpoch,
          isDemo: Value(w.isDemo),
        ),
      );

  @override
  Future<void> markUsed(String id, DateTime at) =>
      (_db.update(_db.workspaces)..where((t) => t.id.equals(id))).write(
        WorkspacesCompanion(lastUsedAt: Value(at.millisecondsSinceEpoch)),
      );

  @override
  Future<void> updateStatus(String id, ConnectionStatus status) =>
      (_db.update(_db.workspaces)..where((t) => t.id.equals(id))).write(
        WorkspacesCompanion(status: Value(status.wireName)),
      );

  @override
  Future<void> delete(String id) => _db.transaction(() async {
    final agentRows = await (_db.select(_db.agents)
          ..where((t) => t.workspaceId.equals(id)))
        .get();
    final agentIds = [for (final a in agentRows) a.id];
    if (agentIds.isNotEmpty) {
      final convRows = await (_db.select(_db.agentConversations)
            ..where((t) => t.agentId.isIn(agentIds)))
          .get();
      final convIds = [for (final c in convRows) c.id];
      if (convIds.isNotEmpty) {
        await (_db.delete(_db.agentMessages)
              ..where((t) => t.conversationId.isIn(convIds)))
            .go();
      }
      await (_db.delete(_db.agentConversations)
            ..where((t) => t.agentId.isIn(agentIds)))
          .go();
      await (_db.delete(_db.agentSouls)
            ..where((t) => t.agentId.isIn(agentIds)))
          .go();
      await (_db.delete(_db.agentBrains)
            ..where((t) => t.agentId.isIn(agentIds)))
          .go();
      await (_db.delete(_db.agentPermissionsTable)
            ..where((t) => t.agentId.isIn(agentIds)))
          .go();
      await (_db.delete(_db.agentMemories)
            ..where((t) => t.agentId.isIn(agentIds)))
          .go();
      await (_db.delete(_db.agentSkills)
            ..where((t) => t.agentId.isIn(agentIds)))
          .go();
      await (_db.delete(_db.agentTools)
            ..where((t) => t.agentId.isIn(agentIds)))
          .go();
      await (_db.delete(_db.agentMcpServers)
            ..where((t) => t.agentId.isIn(agentIds)))
          .go();
      await (_db.delete(_db.agentKnowledgeFiles)
            ..where((t) => t.agentId.isIn(agentIds)))
          .go();
    }
    await (_db.delete(_db.agentExecutionLogs)
          ..where((t) => t.workspaceId.equals(id)))
        .go();
    await (_db.delete(_db.agentRelationships)
          ..where((t) => t.workspaceId.equals(id)))
        .go();
    await (_db.delete(_db.agents)..where((t) => t.workspaceId.equals(id))).go();

    final pgConvs = await (_db.select(_db.modelPlaygroundConversations)
          ..where((t) => t.workspaceId.equals(id)))
        .get();
    final pgConvIds = [for (final c in pgConvs) c.id];
    if (pgConvIds.isNotEmpty) {
      await (_db.delete(_db.modelPlaygroundMessages)
            ..where((t) => t.conversationId.isIn(pgConvIds)))
          .go();
    }
    await (_db.delete(_db.modelPlaygroundConversations)
          ..where((t) => t.workspaceId.equals(id)))
        .go();
    await (_db.delete(_db.generatedMediaItems)
          ..where((t) => t.workspaceId.equals(id)))
        .go();
    await (_db.delete(_db.workspaceModels)
          ..where((t) => t.workspaceId.equals(id)))
        .go();
    await (_db.delete(_db.providerConnections)
          ..where((t) => t.workspaceId.equals(id)))
        .go();
    await (_db.delete(_db.speechProviderConnections)
          ..where((t) => t.workspaceId.equals(id)))
        .go();
    await (_db.delete(_db.workspaceSpeechSettingsTable)
          ..where((t) => t.workspaceId.equals(id)))
        .go();
    await (_db.delete(_db.studioPrefs)
          ..where((t) => t.workspaceId.equals(id)))
        .go();
    await (_db.delete(_db.workspaces)..where((t) => t.id.equals(id))).go();
  });

  Workspace _toEntity(WorkspaceRow r) => Workspace(
    id: r.id,
    name: r.name,
    description: r.description,
    deployment: DeploymentType.fromWire(r.deployment),
    location: r.location,
    status: ConnectionStatus.fromWire(r.status),
    createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt),
    lastUsedAt: DateTime.fromMillisecondsSinceEpoch(r.lastUsedAt),
    isDemo: r.isDemo,
  );

  static String _escapeLike(String input) => input
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');
}

/// Opaque keyset cursor: `<lastUsedMs>:<id>`.
class _Cursor {
  const _Cursor(this.lastUsedMs, this.id);

  final int lastUsedMs;
  final String id;

  String encode() => '$lastUsedMs:$id';

  static _Cursor? tryDecode(String? raw) {
    if (raw == null) return null;
    final sep = raw.indexOf(':');
    if (sep <= 0) return null;
    final ms = int.tryParse(raw.substring(0, sep));
    if (ms == null) return null;
    return _Cursor(ms, raw.substring(sep + 1));
  }
}

