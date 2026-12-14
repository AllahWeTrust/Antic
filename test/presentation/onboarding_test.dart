import 'package:antic/app/app.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/local_workspace_storage.dart';
import 'package:antic/domain/workspace/remote_workspace_gateway.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/domain/workspace/workspace_manifest.dart';
import 'package:antic/domain/workspace/workspace_query.dart';
import 'package:antic/domain/workspace/workspace_repository.dart';
import 'package:antic/presentation/onboarding/widgets/workspace_tile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _MemoryRepository implements WorkspaceRepository {
  _MemoryRepository(this.items);

  final List<Workspace> items;
  int fetchCount = 0;

  List<Workspace> get _sorted => [...items]
    ..sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));

  @override
  Future<WorkspacePage> fetchPage({
    WorkspaceQuery query = const WorkspaceQuery(),
    String? cursor,
    int limit = 20,
  }) async {
    fetchCount++;
    final s = query.search.toLowerCase();
    final filtered = _sorted.where(
      (w) =>
          (query.filter.deployment == null ||
              w.deployment == query.filter.deployment) &&
          (s.isEmpty || w.name.toLowerCase().contains(s)),
    ).toList();
    final start = cursor == null ? 0 : int.parse(cursor);
    final end = (start + limit).clamp(0, filtered.length);
    return WorkspacePage(
      items: filtered.sublist(start, end),
      nextCursor: end < filtered.length ? '$end' : null,
    );
  }

  @override
  Future<Workspace?> findById(String id) async =>
      items.where((w) => w.id == id).firstOrNull;

  @override
  Future<Workspace?> findByLocation(DeploymentType d, String l) async =>
      items.where((w) => w.deployment == d && w.location == l).firstOrNull;

  @override
  Future<void> save(Workspace w) async {
    items
      ..removeWhere((e) => e.id == w.id)
      ..add(w);
  }

  @override
  Future<void> markUsed(String id, DateTime at) async {
    final i = items.indexWhere((w) => w.id == id);
    if (i >= 0) items[i] = items[i].copyWith(lastUsedAt: at);
  }

  @override
  Future<void> updateStatus(String id, ConnectionStatus status) async {}

  @override
  Future<void> delete(String id) async => items.removeWhere((w) => w.id == id);
}

class _FakeStorage implements LocalWorkspaceStorage {
  @override
  bool get supportsCustomLocation => true;

  @override
  Future<String> suggestLocation(String name) async => '/antic/$name';

  @override
  Future<void> initialize(String location, WorkspaceManifest manifest) async {}

  @override
  Future<bool> exists(String location) async => true;
}

class _OfflineGateway implements RemoteWorkspaceGateway {
  static const _error = RemoteWorkspaceException(
    RemoteFailureKind.unreachable,
    'Could not reach the server.',
  );

  @override
  Future<RemoteWorkspaceInfo> verify(Uri e, {String? accessToken}) async =>
      throw _error;

  @override
  Future<RemoteWorkspaceInfo> acceptInvitation(
    String i, {
    String? accessToken,
  }) async => throw _error;

  @override
  Future<RemoteWorkspaceInfo> createWorkspace(
    Uri e, {
    required String name,
    String? description,
    String? accessToken,
  }) async => throw _error;
}

void main() {
  final now = DateTime.now();
  late _MemoryRepository repo;

  setUp(() {
    repo = _MemoryRepository([
      for (var i = 0; i < 60; i++)
        Workspace(
          id: 'w$i',
          name: i == 0 ? 'Nexwise' : 'Workspace $i',
          deployment: DeploymentType.values[i % 3],
          location: '/antic/w$i',
          status: ConnectionStatus.ready,
          createdAt: now,
          lastUsedAt: now.subtract(Duration(hours: i)),
        ),
    ]);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(repo),
          localWorkspaceStorageProvider.overrideWithValue(_FakeStorage()),
          remoteWorkspaceGatewayProvider.overrideWithValue(_OfflineGateway()),
        ],
        child: const AnticApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('list is virtualized and loads further batches on scroll', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.text('Nexwise'), findsOneWidget);
    final built = tester.widgetList(find.byType(WorkspaceTile)).length;
    expect(built, lessThan(20), reason: 'only visible rows + buffer built');
    expect(repo.fetchCount, 1);

    await tester.fling(
      find.byKey(const ValueKey('workspace-list')),
      const Offset(0, -3000),
      3000,
    );
    await tester.pumpAndSettle();
    expect(repo.fetchCount, greaterThan(1));
    expect(find.text('Nexwise'), findsNothing);
  });

  testWidgets('filter and search narrow the list', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('filter-WorkspaceFilter.cloud')));
    await tester.pumpAndSettle();
    expect(find.text('Workspace 1'), findsOneWidget);
    expect(find.text('Nexwise'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filter-WorkspaceFilter.all')));
    await tester.enterText(
      find.byKey(const ValueKey('workspace-search')),
      'nexw',
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.byType(WorkspaceTile), findsOneWidget);
  });

  testWidgets('actions reveal forms in place; toggle returns to list', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('action-create')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('create-name')), findsOneWidget);
    expect(find.byKey(const ValueKey('workspace-list')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('action-join')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('join-invitation')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('action-connect')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('connect-address')), findsOneWidget);

    // Unreachable server: error shown, Connect stays disabled.
    await tester.enterText(
      find.byKey(const ValueKey('connect-address')),
      '10.0.0.9:8080',
    );
    await tester.tap(find.byKey(const ValueKey('connect-verify')));
    await tester.pumpAndSettle();
    expect(find.text('Could not reach the server.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('panel-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('workspace-list')), findsOneWidget);
  });

  testWidgets('creating a local workspace opens the Coming soon screen', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('action-create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('create-name')), 'Atlas');
    await tester.tap(find.byKey(const ValueKey('create-submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('coming-soon')), findsOneWidget);
    expect(find.text('Atlas'), findsOneWidget);
    expect(repo.items.any((w) => w.name == 'Atlas'), isTrue);
  });

  testWidgets('selecting a workspace opens Coming soon; switch returns', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('workspace-tile-w0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('coming-soon')), findsOneWidget);
    expect(find.byKey(const ValueKey('workspace-name')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('switch-workspace')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('workspace-list')), findsOneWidget);
  });
}
