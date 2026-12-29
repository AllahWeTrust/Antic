import 'package:antic/app/app.dart';
import 'package:antic/application/app_prefs_provider.dart';
import 'package:antic/application/providers.dart';
import 'package:antic/core/layout/edge_dock_layout.dart';
import 'package:antic/core/theme/antic_theme.dart';
import 'package:antic/domain/agent/agent_types.dart';
import 'package:antic/domain/workspace/deployment.dart';
import 'package:antic/domain/workspace/local_workspace_storage.dart';
import 'package:antic/domain/workspace/remote_workspace_gateway.dart';
import 'package:antic/domain/workspace/workspace.dart';
import 'package:antic/domain/workspace/workspace_manifest.dart';
import 'package:antic/domain/workspace/workspace_query.dart';
import 'package:antic/domain/workspace/workspace_repository.dart';
import 'package:antic/infrastructure/workspace/ssh_workspace_provisioner_stub.dart';
import 'package:antic/presentation/studio/widgets/floating_sidebar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/memory_agent_repository.dart';

class _SingleWsRepo implements WorkspaceRepository {
  _SingleWsRepo(this.ws);

  final Workspace ws;

  @override
  Future<WorkspacePage> fetchPage({
    WorkspaceQuery query = const WorkspaceQuery(),
    String? cursor,
    int limit = 20,
  }) async => WorkspacePage(items: [ws]);
  @override
  Future<Workspace?> findById(String id) async => id == ws.id ? ws : null;
  @override
  Future<Workspace?> findByLocation(DeploymentType d, String l) async => null;
  @override
  Future<void> save(Workspace workspace) async {}
  @override
  Future<void> markUsed(String id, DateTime at) async {}
  @override
  Future<void> updateStatus(String id, ConnectionStatus status) async {}
  @override
  Future<void> delete(String id) async {}
}

class _StubStorage implements LocalWorkspaceStorage {
  @override
  bool get supportsCustomLocation => true;
  @override
  Future<String> suggestLocation(String name) async => '/antic/$name';
  @override
  Future<void> initialize(String location, WorkspaceManifest manifest) async {}
  @override
  Future<WorkspaceManifest?> readManifest(String location) async => null;
  @override
  Future<void> initializeExisting(String location, WorkspaceManifest manifest) async {}
  @override
  Future<bool> exists(String location) async => true;
  @override
  Future<void> updateManifest(String l, WorkspaceManifest m) async {}
  @override
  Future<void> move(String from, String to) async {}
  @override
  Future<bool> isBoilerplateOnly(String location) async => false;
  @override
  Future<void> delete(String location) async {}
}

class _StubGateway implements RemoteWorkspaceGateway {
  @override
  Future<List<RemoteWorkspaceInfo>> listAccessibleWorkspaces(
    Uri e, {
    String? credential,
  }) async => const [];
  @override
  Future<List<RemoteWorkspaceInfo>> resolveInvitation(
    String i, {
    String? accessToken,
  }) async => const [];
  @override
  Future<RemoteWorkspaceInfo> createWorkspace(
    Uri e, {
    required String name,
    String? description,
    required String apiKey,
    String? region,
  }) async => throw const RemoteWorkspaceException(
    RemoteFailureKind.unreachable,
    'offline',
  );
}

void main() {
  late _SingleWsRepo wsRepo;
  late MemoryAgentRepository agentRepo;

  setUp(() {
    final now = DateTime.now();
    wsRepo = _SingleWsRepo(
      Workspace(
        id: 'ws-main',
        name: 'My Intelligence',
        deployment: DeploymentType.local,
        location: '/antic/my-intelligence',
        status: ConnectionStatus.ready,
        createdAt: now,
        lastUsedAt: now,
        isDemo: true,
      ),
    );
    agentRepo = MemoryAgentRepository();
  });

  Future<void> pumpAtSize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          workspaceRepositoryProvider.overrideWithValue(wsRepo),
          agentRepositoryProvider.overrideWithValue(agentRepo),
          localWorkspaceStorageProvider.overrideWithValue(_StubStorage()),
          remoteWorkspaceGatewayProvider.overrideWithValue(_StubGateway()),
          sshWorkspaceProvisionerProvider.overrideWithValue(
            const UnimplementedSshWorkspaceProvisioner(),
          ),
        ],
        child: const AnticApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Agent Studio supports Radial, Tree, Graph views, contextual menu, create agent, and Agent Workspace',
    (tester) async {
      await pumpAtSize(tester, const Size(1440, 900));

      await tester.tap(find.byKey(const ValueKey('workspace-tile-ws-main')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('floating-sidebar')), findsOneWidget);
      expect(find.text('Radial View'), findsOneWidget);
      expect(find.byKey(const ValueKey('contextual-action-menu')), findsOneWidget);
      // Unified Agent Panel starts closed until opened
      expect(find.byKey(const ValueKey('unified-agent-panel')), findsNothing);

      // Single unified button opens the Chat & Configure panel (no separate Open or Configure buttons)
      expect(find.byKey(const ValueKey('ctx-open')), findsNothing);
      expect(find.byKey(const ValueKey('ctx-configure')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('ctx-chat')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('unified-agent-panel')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('panel-tab-configure')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cfg-tab-soul')), findsOneWidget);
      expect(find.byKey(const ValueKey('cfg-tab-brain')), findsOneWidget);
      expect(find.byKey(const ValueKey('cfg-tab-memory')), findsOneWidget);
      expect(find.byKey(const ValueKey('cfg-tab-models')), findsOneWidget);
      expect(find.byKey(const ValueKey('cfg-tab-permissions')), findsOneWidget);
      expect(find.byKey(const ValueKey('cfg-tab-activity')), findsNothing);

      // Switch to Chat tab inside the same Unified Agent Panel
      await tester.tap(find.byKey(const ValueKey('panel-tab-chat')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('chat-filter-mixed')), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-filter-human')), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-filter-agent')), findsOneWidget);
      // Verify New Chat button sits beside Search chats and history sidebar is resizable
      final searchFinder = find.byKey(const ValueKey('agent-chats-search'));
      final newBtnFinder = find.byKey(const ValueKey('agent-history-new-chat'));
      final resizerFinder = find.byKey(const ValueKey('agent-chat-history-resizer'));
      expect(searchFinder, findsOneWidget);
      expect(newBtnFinder, findsOneWidget);
      expect(resizerFinder, findsOneWidget);
      expect(
        tester.getTopLeft(newBtnFinder).dx,
        greaterThan(tester.getTopLeft(searchFinder).dx),
      );
      final beforeWidth = tester.getSize(searchFinder).width;
      await tester.drag(resizerFinder, const Offset(60, 0));
      await tester.pumpAndSettle();
      expect(tester.getSize(searchFinder).width, greaterThan(beforeWidth + 30));
      await tester.tap(newBtnFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-filter-agent')));
      await tester.pumpAndSettle();

      // Spawns floating by default (no dock buttons); drag header to left edge to auto-dock
      expect(find.byKey(const ValueKey('panel-dock-left')), findsNothing);
      await tester.drag(
        find.byKey(const ValueKey('panel-drag-header')),
        const Offset(-400, 0),
      );
      await tester.pumpAndSettle();
      // Drag header away from left edge to undock back to floating
      await tester.drag(
        find.byKey(const ValueKey('panel-drag-header')),
        const Offset(300, 80),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('panel-maximize')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('panel-maximize')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('panel-collapse')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('panel-minimized-squircle')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('panel-minimized-squircle')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('panel-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('unified-agent-panel')), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('studio-view-HierarchyViewMode.tree')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tree View'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('tree-orientation-toggle')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('studio-view-HierarchyViewMode.graph')),
      );
      await tester.pumpAndSettle();
      expect(find.text('3D Graph View'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('studio-add-agent')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('agent-editor-name')),
        'Synthesis Agent',
      );
      await tester.tap(find.byKey(const ValueKey('agent-editor-submit')));
      await tester.pumpAndSettle();
      expect(find.text('Synthesis Agent'), findsWidgets);

      // Open Models sidebar destination and verify Local & Cloud tabs (Playground opens on-demand per model)
      await tester.tap(find.byKey(const ValueKey('nav-models')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('hf-search-input')), findsOneWidget);
      expect(find.text('Playground'), findsNothing);
      await tester.tap(find.text('Cloud'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cloud-connector-url')), findsOneWidget);
      expect(find.byKey(const ValueKey('cloud-connector-key')), findsOneWidget);
      expect(find.byKey(const ValueKey('cloud-connector-model')), findsOneWidget);
      expect(find.byKey(const ValueKey('cloud-connector-test')), findsOneWidget);
      expect(find.byKey(const ValueKey('cloud-connector-save')), findsOneWidget);
    },
  );

  // Responsive sweep across all 5 worst-case aspect-ratio tiers from responsive_check.py
  final worstCaseViewports = <(String, Size)>[
    ('Tier 1 phone 250x388', const Size(250, 388)),
    ('Tier 1 phone 360x584', const Size(360, 584)),
    ('Tier 2 tilted phone 444x206', const Size(444, 206)),
    ('Tier 2 portrait tablet 444x754', const Size(444, 754)),
    ('Tier 3 landscape 666x213', const Size(666, 213)),
    ('Tier 3 portrait tablet 768x1024', const Size(768, 1024)),
    ('Tier 4 desktop 21:9 1024x367', const Size(1024, 367)),
    ('Tier 4 desktop 1440x900', const Size(1440, 900)),
    ('Tier 5 ultrawide 32:9 2000x491', const Size(2000, 491)),
    ('Tier 5 super-ultrawide 3000x772', const Size(3000, 772)),
  ];

  testWidgets(
    'Zero layout overflow across all 5 responsive tiers (Onboarding + Studio)',
    (tester) async {
      for (final (label, size) in worstCaseViewports) {
        await pumpAtSize(tester, size);
        expect(
          tester.takeException(),
          isNull,
          reason: 'Onboarding overflow at $label',
        );

        await tester.tap(find.byKey(const ValueKey('workspace-tile-ws-main')));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Agent Studio overflow at $label',
        );
      }
    },
  );

  test(
    'EdgeDockResolver adapts floating sidebar position per screen without touching any other component',
    () {
      const bounds = Size(1440, 900);
      Size barSize(bool horiz) => horiz ? const Size(188, 48) : const Size(184, 186);

      // 1. Agent Overview: bottom-right sidebar clears the bottom-right "1 Agents · 0 Links" pill
      final studioOcc = EdgeDockResolver.occupiedRectsForSection(
        StudioSection.agentStudio,
        bounds,
      );
      expect(studioOcc.length, 3);
      final bottomRight = EdgeDockResolver.resolveSidebarSlot(
        preferredSide: SidebarDockSide.bottom,
        bounds: bounds,
        sizeForOrientation: barSize,
        edgeOffset: 1.0,
        occupied: studioOcc,
      );
      for (final r in studioOcc) {
        expect(bottomRight.rect.overlaps(r), isFalse);
      }

      // 2. Model Playground: top-left collapsed bar nudges right into the open top-header gap
      //    next to Back to Models / Model Title, never covering header buttons or Model Chats
      final pgOcc = EdgeDockResolver.occupiedRectsForSection(
        StudioSection.models,
        bounds,
        isPlaygroundOpen: true,
      );
      final pgTopLeft = EdgeDockResolver.resolveSidebarSlot(
        preferredSide: SidebarDockSide.top,
        bounds: bounds,
        sizeForOrientation: barSize,
        edgeOffset: 0.0,
        occupied: pgOcc,
      );
      expect(pgTopLeft.side, SidebarDockSide.top);
      expect(pgTopLeft.rect.left, greaterThanOrEqualTo(340));
      for (final r in pgOcc) {
        expect(pgTopLeft.rect.overlaps(r), isFalse);
      }

      // 3. Model Playground: left-docked sidebar (collapsed OR expanded) docks cleanly
      //    in the open empty channel directly to the right of Model Chats instead of
      //    jumping across the viewport to the far right edge!
      final pgLeft = EdgeDockResolver.resolveSidebarSlot(
        preferredSide: SidebarDockSide.left,
        bounds: bounds,
        sizeForOrientation: barSize,
        edgeOffset: 0.45,
        occupied: pgOcc,
      );
      expect(pgLeft.side, SidebarDockSide.left);
      expect(pgLeft.rect.left, greaterThanOrEqualTo(240));
      expect(pgLeft.rect.right, lessThan(bounds.width * 0.5));
      for (final r in pgOcc) {
        expect(pgLeft.rect.overlaps(r), isFalse);
      }

      // 4. Models Hub & Workspace: sidebar stays clear of the centered content columns
      for (final sec in [StudioSection.models, StudioSection.workspace]) {
        final occ = EdgeDockResolver.occupiedRectsForSection(sec, bounds);
        final res = EdgeDockResolver.resolveSidebarSlot(
          preferredSide: SidebarDockSide.left,
          bounds: bounds,
          sizeForOrientation: barSize,
          edgeOffset: 0.0,
          occupied: occ,
        );
        for (final r in occ) {
          expect(res.rect.overlaps(r), isFalse);
        }
      }
    },
  );

  testWidgets(
    'FloatingStudioSidebar keeps clean grip handle with descriptive expand/collapse tooltip across all 4 edges',
    (tester) async {
      for (final side in SidebarDockSide.values) {
        for (final expanded in [true, false]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: AnticTheme.fromPalette(const AppPrefsState().darkPalette),
              home: Scaffold(
                body: SizedBox(
                  width: 1200,
                  height: 800,
                  child: Stack(
                    children: [
                      FloatingStudioSidebar(
                        activeSection: StudioSection.agentStudio,
                        dockSide: side,
                        expanded: expanded,
                        containerSize: const Size(1200, 800),
                        occupiedRects: const [],
                        onSectionSelected: (_) {},
                        onToggleExpanded: () {},
                        onDockChanged: (_, {double? edgeOffset}) {},
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(
            find.byKey(const ValueKey('sidebar-toggle-expand')),
            findsOneWidget,
          );
          expect(
            find.byTooltip(
              expanded
                  ? 'Click to collapse · Drag to dock to any edge'
                  : 'Click to expand · Drag to dock to any edge',
            ),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
      }
    },
  );
}
