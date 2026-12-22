import 'package:antic/app/app.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/local_workspace_storage.dart';
import 'package:antic/domain/workspace/remote_workspace_gateway.dart';
import 'package:antic/domain/workspace/ssh_workspace_provisioner.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/domain/workspace/workspace_manifest.dart';
import 'package:antic/domain/workspace/workspace_query.dart';
import 'package:antic/domain/workspace/workspace_repository.dart';
import 'package:antic/presentation/onboarding/widgets/workspace_tile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/memory_agent_repository.dart';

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
  Future<WorkspaceManifest?> readManifest(String location) async => null;

  @override
  Future<void> initializeExisting(
    String location,
    WorkspaceManifest manifest,
  ) async {}

  @override
  Future<bool> exists(String location) async => true;

  @override
  Future<void> updateManifest(
    String location,
    WorkspaceManifest manifest,
  ) async {}

  @override
  Future<void> move(String from, String to) async {}

  @override
  Future<bool> isBoilerplateOnly(String location) async => false;

  @override
  Future<void> delete(String location) async {}
}

class _FakeGateway implements RemoteWorkspaceGateway {
  _FakeGateway({this.fail = false});

  final bool fail;

  static const _error = RemoteWorkspaceException(
    RemoteFailureKind.unreachable,
    'Could not reach the server.',
  );

  @override
  Future<List<RemoteWorkspaceInfo>> listAccessibleWorkspaces(
    Uri endpoint, {
    String? credential,
  }) async {
    if (fail) throw _error;
    return [
      RemoteWorkspaceInfo(
        id: 'remote-1',
        name: 'Server Alpha',
        description: 'Main agent cluster',
        endpoint: endpoint,
      ),
      RemoteWorkspaceInfo(
        id: 'remote-2',
        name: 'Server Beta',
        endpoint: endpoint,
      ),
    ];
  }

  @override
  Future<List<RemoteWorkspaceInfo>> resolveInvitation(
    String invitation, {
    String? accessToken,
  }) async => listAccessibleWorkspaces(
    Uri.parse('https://antic.example.com'),
    credential: accessToken,
  );

  @override
  Future<RemoteWorkspaceInfo> createWorkspace(
    Uri endpoint, {
    required String name,
    String? description,
    required String apiKey,
    String? region,
  }) async {
    if (fail) throw _error;
    return RemoteWorkspaceInfo(
      id: 'created-remote',
      name: name,
      description: description,
      endpoint: endpoint,
    );
  }
}

class _FakeSshProvisioner implements SshWorkspaceProvisioner {
  @override
  Future<SshProvisionResult> provision(
    SshProvisionRequest request, {
    void Function(SshProvisionStage stage)? onStage,
  }) async => throw const SshProvisionException(
    SshProvisionStage.verifyConnectivity,
    'SSH provisioning unavailable in test.',
  );
}

void main() {
  final now = DateTime.now();
  late _MemoryRepository repo;
  late MemoryAgentRepository agentRepo;

  setUp(() {
    agentRepo = MemoryAgentRepository();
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

  Future<void> pumpApp(WidgetTester tester, {bool remoteOffline = true}) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(repo),
          agentRepositoryProvider.overrideWithValue(agentRepo),
          localWorkspaceStorageProvider.overrideWithValue(_FakeStorage()),
          remoteWorkspaceGatewayProvider.overrideWithValue(
            _FakeGateway(fail: remoteOffline),
          ),
          sshWorkspaceProvisionerProvider.overrideWithValue(
            _FakeSshProvisioner(),
          ),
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

  testWidgets('only Create and Connect actions exist; Your Server separates API and SSH', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.byKey(const ValueKey('action-create')), findsOneWidget);
    expect(find.byKey(const ValueKey('action-connect')), findsOneWidget);
    expect(find.byKey(const ValueKey('action-join')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('action-create')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('create-name')), findsOneWidget);

    // Switch to Your Server -> API mode by default (no SSH fields)
    await tester.tap(
      find.byKey(const ValueKey('create-deployment-DeploymentType.custom')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('create-server-url')), findsOneWidget);
    expect(find.byKey(const ValueKey('create-server-api-key')), findsOneWidget);
    expect(find.byKey(const ValueKey('create-ssh-host')), findsNothing);

    // Switch to SSH mode -> shows SSH fields, hides API fields
    await tester.tap(find.text('SSH — Fresh Server'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('create-ssh-host')), findsOneWidget);
    expect(find.byKey(const ValueKey('create-server-url')), findsNothing);
    expect(find.byKey(const ValueKey('create-server-api-key')), findsNothing);

    // Switch to Connect overlay and verify unreachable error
    await tester.tap(find.byKey(const ValueKey('action-connect')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('connect-address')),
      '10.0.0.9:8080',
    );
    await tester.enterText(
      find.byKey(const ValueKey('connect-token')),
      'tok-123',
    );
    await tester.tap(find.byKey(const ValueKey('connect-verify')));
    await tester.pumpAndSettle();
    expect(find.text('Could not reach the server.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('overlay-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('connect-address')), findsNothing);
    expect(find.byKey(const ValueKey('workspace-list')), findsOneWidget);
  });

  testWidgets('Connect authenticates, lists accessible workspaces, and connects selected', (
    tester,
  ) async {
    await pumpApp(tester, remoteOffline: false);

    await tester.tap(find.byKey(const ValueKey('action-connect')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('connect-address')),
      'https://antic.example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('connect-token')),
      'valid-token',
    );
    await tester.tap(find.byKey(const ValueKey('connect-verify')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('connect-option-remote-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('connect-option-remote-2')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('connect-option-remote-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('connect-submit')));
    await tester.pumpAndSettle();

    // Remote workspace enters Agent Studio; since TestWidgetsFlutterBinding
    // blocks live HTTP sync to https://antic.example.com, the sync lock screen
    // correctly hides editing controls (`studio-add-agent`) until synced.
    expect(find.text('Server Beta'), findsOneWidget);
    expect(find.byKey(const ValueKey('studio-add-agent')), findsNothing);
    expect(find.text('Workspace Locked — Remote Sync Unavailable'), findsOneWidget);
    expect(repo.items.any((w) => w.id == 'remote-2'), isTrue);
  });

  testWidgets('creating a local workspace opens Agent Studio', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('action-create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('create-name')), 'Atlas');
    await tester.tap(find.byKey(const ValueKey('create-submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('studio-add-agent')), findsOneWidget);
    expect(find.text('Atlas'), findsOneWidget);
    expect(repo.items.any((w) => w.name == 'Atlas'), isTrue);
  });

  testWidgets('selecting a workspace opens Agent Studio; switch returns', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('workspace-tile-w0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('studio-add-agent')), findsOneWidget);
    expect(find.byKey(const ValueKey('workspace-name')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('switch-workspace')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('workspace-list')), findsOneWidget);
  });

  testWidgets('edit and delete workspaces from the list', (tester) async {
    await pumpApp(tester);

    // Edit Nexwise -> Nexwise Lab
    await tester.tap(find.byKey(const ValueKey('workspace-edit-w0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('edit-name')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('edit-name')),
      'Nexwise Lab',
    );
    await tester.tap(find.byKey(const ValueKey('edit-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Nexwise Lab'), findsOneWidget);

    // Delete Nexwise Lab
    await tester.tap(find.byKey(const ValueKey('workspace-delete-w0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('delete-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Nexwise Lab'), findsNothing);
    expect(repo.items.any((w) => w.id == 'w0'), isFalse);
  });
}
