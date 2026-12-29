import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../application/agent/studio_controller.dart';
import '../../application/app_prefs_provider.dart';
import '../../application/model/model_hub_controller.dart';
import '../../application/providers.dart';
import '../../application/workspace/opened_workspace.dart';
import '../../application/workspace/workspace_service.dart';
import '../../core/layout/edge_dock_layout.dart';
import '../../core/layout/responsive_scale.dart';
import '../../core/theme/antic_colors.dart';
import '../../core/theme/antic_theme.dart';
import '../../core/widgets/antic_brand.dart';
import '../../core/widgets/antic_button.dart';
import '../../core/widgets/antic_confirm_dialog.dart';
import '../../core/widgets/antic_keyboard_scroll.dart';
import '../../core/widgets/antic_panel.dart';
import '../../core/widgets/antic_segmented.dart';
import '../../core/widgets/deployment_style.dart';
import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_types.dart';
import '../../domain/model/model_types.dart';
import '../../domain/workspace/server_address.dart';
import '../../domain/workspace/workspace.dart';
import 'widgets/agent_editor_dialog.dart';
import 'widgets/contextual_action_menu.dart';
import 'widgets/floating_sidebar.dart';
import 'widgets/hierarchy_canvas.dart';
import 'widgets/models_hub_view.dart';
import 'widgets/studio_settings_view.dart';
import 'widgets/unified_agent_panel.dart';
import 'widgets/workspace_section_view.dart';

/// Main ANTIC Agent Studio interface:
/// - Compact top bar (ANTIC identity, workspace switcher, Radial/Tree/Graph
///   view switcher, + Add Agent).
/// - Floating draggable edge-snapping sidebar (Agent Studio / Workspace / Settings).
/// - Centerpiece interactive hierarchy canvas.
/// - Collapsible right-side Agent Inspector.
class AgentStudioScreen extends ConsumerWidget {
  const AgentStudioScreen({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaceAsync = ref.watch(openedWorkspaceProvider(workspaceId));
    final studio = ref.watch(studioControllerProvider(workspaceId));
    final controller = ref.read(studioControllerProvider(workspaceId).notifier);
    final appPrefs = ref.watch(appPrefsProvider);
    final rs = ResponsiveScale.of(context);

    bool isEditingText() {
      final ctx = FocusManager.instance.primaryFocus?.context;
      return ctx != null &&
          ctx.findAncestorStateOfType<EditableTextState>() != null;
    }

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.escape) {
          if (isEditingText() ||
              studio.activeSection != StudioSection.agentStudio) {
            return KeyEventResult.ignored;
          }
          if (studio.connectingFromId != null) {
            controller.cancelConnecting();
            return KeyEventResult.handled;
          }
          if (studio.selectedAgentId != null) {
            controller.selectAgent(null);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        }
        if (studio.activeSection != StudioSection.agentStudio ||
            isEditingText() ||
            HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed ||
            HardwareKeyboard.instance.isAltPressed) {
          return KeyEventResult.ignored;
        }
        if (key == LogicalKeyboardKey.digit1) {
          controller.setViewMode(HierarchyViewMode.radial);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.digit2) {
          controller.setViewMode(HierarchyViewMode.tree);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.digit3) {
          controller.setViewMode(HierarchyViewMode.graph);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
          body: AnticBackdrop(
            child: SafeArea(
              child: workspaceAsync.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                error: (e, _) => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$e'),
                      const SizedBox(height: Gap.md),
                      AnticButton(
                        label: 'Back to workspaces',
                        variant: AnticButtonVariant.outline,
                        onPressed: () => context.go(AppRoutes.onboarding),
                      ),
                    ],
                  ),
                ),
                data: (ws) => Column(
                  children: [
                    _StudioTopBar(
                      workspace: ws,
                      studio: studio,
                      rs: rs,
                      onSwitchWorkspace: () => context.go(AppRoutes.onboarding),
                      onViewChanged: controller.setViewMode,
                      onAddAgent: () =>
                          _openCreateAgent(context, ref, studio, controller),
                      themeMode: appPrefs.themeMode,
                      onToggleTheme: () => ref
                          .read(appPrefsProvider.notifier)
                          .setThemeMode(
                            appPrefs.themeMode == ThemeMode.dark
                                ? ThemeMode.light
                                : ThemeMode.dark,
                          ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: studio.isRemoteSyncing
                          ? Center(
                              key: const ValueKey('remote-sync-loading'),
                              child: Container(
                                constraints: const BoxConstraints(maxWidth: 380),
                                padding: const EdgeInsets.all(24),
                                decoration: BoxDecoration(
                                  color: AnticColors.obsidian,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AnticColors.hairline),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 28,
                                      height: 28,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: AnticColors.emerald,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      'Connecting & syncing workspace…',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: AnticColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      ws.location,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AnticColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : (studio.remoteSyncError != null &&
                                  studio.remoteSyncError!.isNotEmpty)
                          ? _RemoteSyncBlockedView(
                              workspace: ws,
                              errorMessage: studio.remoteSyncError!,
                              onRetry: controller.retryRemoteSync,
                              onSwitchWorkspace: () =>
                                  context.go(AppRoutes.onboarding),
                            )
                          : _StudioBody(
                              workspace: ws,
                              studio: studio,
                              controller: controller,
                              rs: rs,
                              onCreateAgent: (parentId) => _openCreateAgent(
                                context,
                                ref,
                                studio,
                                controller,
                                initialParentId: parentId,
                              ),
                              onEditAgent: (agent) => _openEditAgent(
                                context,
                                ref,
                                studio,
                                controller,
                                agent,
                              ),
                              onOpenAgent: (agent) =>
                                  controller.openAgentPanel(agent.id),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
  }

  List<WorkspaceModelEntry> _registeredModelEntries(
    WidgetRef ref,
    String workspaceId,
  ) {
    final hub = ref.read(modelHubControllerProvider(workspaceId));
    return [
      for (final m in hub.models)
        WorkspaceModelEntry(
          id: m.id,
          name: m.modelIdentifier,
          source: hub.providers
                  .where((p) => p.id == m.providerConnectionId)
                  .firstOrNull
                  ?.name ??
              m.source.label,
          isLocal: m.category == ModelCategory.localArtifact,
        ),
    ];
  }

  Future<void> _openCreateAgent(
    BuildContext context,
    WidgetRef ref,
    StudioState studio,
    StudioController controller, {
    String? initialParentId,
  }) async {
    final result = await showAgentEditorDialog(
      context,
      allAgents: studio.agents,
      workspaceModels: _registeredModelEntries(ref, studio.workspaceId),
      initialParentId: initialParentId,
      wouldCreateCycle: controller.wouldCreateCycle,
    );
    if (result == null) return;
    await controller.createAgent(result.input);
  }

  Future<void> _openEditAgent(
    BuildContext context,
    WidgetRef ref,
    StudioState studio,
    StudioController controller,
    AgentEntity agent,
  ) async {
    final result = await showAgentEditorDialog(
      context,
      allAgents: studio.agents,
      workspaceModels: _registeredModelEntries(ref, studio.workspaceId),
      editing: agent,
      wouldCreateCycle: controller.wouldCreateCycle,
    );
    if (result == null) return;
    await controller.updateAgent(
      agent.copyWith(
        name: result.input.name,
        description: () => result.input.description,
        iconKey: result.input.iconKey,
        type: result.input.type,
        parentId: () => result.input.parentId,
      ),
    );
  }
}

class _StudioTopBar extends StatelessWidget {
  const _StudioTopBar({
    required this.workspace,
    required this.studio,
    required this.rs,
    required this.onSwitchWorkspace,
    required this.onViewChanged,
    required this.onAddAgent,
    required this.themeMode,
    required this.onToggleTheme,
  });

  final Workspace workspace;
  final StudioState studio;
  final ResponsiveScale rs;
  final VoidCallback onSwitchWorkspace;
  final ValueChanged<HierarchyViewMode> onViewChanged;
  final VoidCallback onAddAgent;
  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;

  @override
  Widget build(BuildContext context) {
    final compact = rs.size.width < 760;
    final veryNarrow = rs.size.width < 480;
    final barHeight = rs.sp(54).clamp(44.0, 56.0);

    return Container(
      height: barHeight,
      padding: EdgeInsets.symmetric(horizontal: rs.gap(10)),
      color: AnticColors.obsidian.withValues(alpha: 0.85),
      child: Row(
        children: [
          if (!veryNarrow) ...[
            AnticBrand(scale: (0.34 * rs.scale).clamp(0.24, 0.38)),
            SizedBox(width: rs.gap(8)),
          ],
          // Workspace switcher pill
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                key: const ValueKey('switch-workspace'),
                onTap: onSwitchWorkspace,
                borderRadius: BorderRadius.circular(AnticRadii.pill),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: rs.gap(8),
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AnticColors.canvasBlack.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(AnticRadii.pill),
                    border: Border.all(color: AnticColors.hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        workspace.deployment.icon,
                        size: 13,
                        color: workspace.deployment.accent,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          workspace.name,
                          key: const ValueKey('workspace-name'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: rs.sp(12).clamp(10.5, 13.5),
                            fontWeight: FontWeight.w600,
                            color: AnticColors.marble,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.swap_horiz_rounded,
                        size: 13,
                        color: AnticColors.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (studio.activeSection == StudioSection.agentStudio &&
              (studio.remoteSyncError == null ||
                  studio.remoteSyncError!.isEmpty)) ...[
            const SizedBox(width: 6),
            AnticSegmented<HierarchyViewMode>(
              keyPrefix: 'studio-view',
              semanticLabel: 'Hierarchy visualization mode',
              selected: studio.viewMode,
              onChanged: onViewChanged,
              segments: [
                AnticSegment(
                  value: HierarchyViewMode.radial,
                  label: veryNarrow ? 'R' : (compact ? 'Rad' : 'Radial'),
                  icon: compact ? null : Icons.track_changes_rounded,
                ),
                AnticSegment(
                  value: HierarchyViewMode.tree,
                  label: veryNarrow ? 'T' : 'Tree',
                  icon: compact ? null : Icons.account_tree_outlined,
                ),
                AnticSegment(
                  value: HierarchyViewMode.graph,
                  label: veryNarrow ? 'G' : 'Graph',
                  icon: compact ? null : Icons.hub_outlined,
                ),
              ],
            ),
            SizedBox(width: rs.gap(8)),
            if (veryNarrow)
              IconButton(
                key: const ValueKey('studio-add-agent'),
                tooltip: 'Add Agent',
                onPressed: onAddAgent,
                icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                color: AnticColors.gold,
                visualDensity: VisualDensity.compact,
              )
            else
              SizedBox(
                height: 34,
                child: AnticButton(
                  key: const ValueKey('studio-add-agent'),
                  label: compact ? 'Add' : 'Add Agent',
                  icon: Icons.add_rounded,
                  onPressed: onAddAgent,
                ),
              ),
          ],
          if (!veryNarrow) ...[
            const SizedBox(width: 4),
            IconButton(
              key: const ValueKey('studio-toggle-theme'),
              tooltip: Theme.of(context).brightness == Brightness.dark
                  ? 'Switch to Light theme'
                  : 'Switch to Dark theme',
              onPressed: onToggleTheme,
              icon: Icon(
                Theme.of(context).brightness == Brightness.dark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
                size: 19,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            IconButton(
              key: const ValueKey('studio-app-settings'),
              tooltip: 'App Settings',
              onPressed: () => context.push(AppRoutes.settings),
              icon: Icon(
                Icons.settings_outlined,
                size: 19,
                color: AnticColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StudioBody extends StatefulWidget {
  const _StudioBody({
    required this.workspace,
    required this.studio,
    required this.controller,
    required this.rs,
    required this.onCreateAgent,
    required this.onEditAgent,
    required this.onOpenAgent,
  });

  final Workspace workspace;
  final StudioState studio;
  final StudioController controller;
  final ResponsiveScale rs;
  final ValueChanged<String?> onCreateAgent;
  final ValueChanged<AgentEntity> onEditAgent;
  final ValueChanged<AgentEntity> onOpenAgent;

  @override
  State<_StudioBody> createState() => _StudioBodyState();
}

class _StudioBodyState extends State<_StudioBody> {
  AgentPanelDock? _snapPreview;
  final GlobalKey _bodyKey = GlobalKey();
  final GlobalKey _canvasKey = GlobalKey();
  final GlobalKey _panelKey = GlobalKey();
  double? _draggingDockWidth;
  double? _draggingDockHeight;
  bool _isPlaygroundOpen = false;

  @override
  void didUpdateWidget(covariant _StudioBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.studio.activeSection == StudioSection.models &&
        widget.studio.activeSection != StudioSection.models &&
        _isPlaygroundOpen) {
      _isPlaygroundOpen = false;
    }
  }

  Workspace get workspace => widget.workspace;
  StudioState get studio => widget.studio;
  StudioController get controller => widget.controller;
  ResponsiveScale get rs => widget.rs;
  ValueChanged<String?> get onCreateAgent => widget.onCreateAgent;
  ValueChanged<AgentEntity> get onEditAgent => widget.onEditAgent;
  ValueChanged<AgentEntity> get onOpenAgent => widget.onOpenAgent;

  @override
  Widget build(BuildContext context) {
    final panel = studio.agentPanel;
    final panelAgent = studio.panelAgent;
    final showPanel =
        studio.activeSection == StudioSection.agentStudio &&
        panel.isOpen &&
        panelAgent != null;

    return LayoutBuilder(
      builder: (context, box) {
        // Canvas + floating sidebar measure their own remaining box so the
        // sidebar stays strictly inside the canvas (NEVER on top of docked
        // chat), tracks 1:1 with the cursor via `_canvasKey`, and avoids the
        // canvas zoom/pill HUD cleanly on all 4 edges.
        final canvasArea = LayoutBuilder(
          builder: (context, canvasBox) => Stack(
            key: _canvasKey,
            children: [
              Positioned.fill(child: _buildMainContent(context)),
              FloatingStudioSidebar(
                dockSide: studio.sidebarDock,
                edgeOffset: studio.sidebarEdgeOffset,
                expanded: studio.sidebarExpanded,
                activeSection: studio.activeSection,
                containerSize: canvasBox.biggest,
                boundsKey: _canvasKey,
                occupiedRects: EdgeDockResolver.occupiedRectsForSection(
                  studio.activeSection,
                  canvasBox.biggest,
                  isPlaygroundOpen:
                      studio.activeSection == StudioSection.models &&
                      _isPlaygroundOpen,
                ),
                onDockChanged: controller.setSidebarDock,
                onToggleExpanded: controller.toggleSidebarExpanded,
                onSectionSelected: controller.setSection,
              ),
            ],
          ),
        );

        final fixedChrome = EdgeDockResolver.fixedCanvasChromeRects(
          box.biggest,
        );
        final isHorizSidebar = studio.sidebarDock.isHorizontal;
        final sidebarMargin = rs.gap(12);
        final sidebarW = isHorizSidebar
            ? (box.maxWidth - sidebarMargin * 2).clamp(
                44.0,
                studio.sidebarExpanded ? 320.0 : 142.0,
              )
            : (studio.sidebarExpanded
                ? rs.sp(210).clamp(180.0, 240.0)
                : rs.sp(52).clamp(44.0, 56.0));
        final sidebarH = isHorizSidebar
            ? rs.sp(48).clamp(42.0, 52.0)
            : 140.0;
        final sidebarOccupiedRect = EdgeDockResolver.sidebarRect(
          side: studio.sidebarDock,
          bounds: box.biggest,
          barW: sidebarW,
          barH: sidebarH,
          edgeOffset: studio.sidebarEdgeOffset,
          margin: sidebarMargin,
          occupied: fixedChrome,
        );
        final panelOccupiedEdges = <Rect>[...fixedChrome, sidebarOccupiedRect];

        Widget buildUnifiedPanel(Size available) => UnifiedAgentPanel(
          key: _panelKey,
          workspaceId: workspace.id,
          agent: panelAgent!,
          allAgents: studio.agents,
          workspaceModels: studio.workspaceModels,
          panelState: panel,
          canvasSize: available,
          occupiedEdgeRects: panelOccupiedEdges,
          isThinking: studio.thinkingAgentIds.contains(panelAgent.id),
          onTabChanged: controller.setAgentPanelTab,
          onClose: controller.closeAgentPanel,
          onToggleCollapsed: controller.toggleAgentPanelCollapsed,
          onToggleMaximized: controller.toggleAgentPanelMaximized,
          onUpdateGeometry: controller.updateAgentPanelGeometry,
          wouldCreateCycle: controller.wouldCreateCycle,
          onFocusAgentTab: controller.focusAgentTab,
          onCloseAgentTab: controller.closeAgentTab,
          onOpenModelsHub: () => controller.setSection(StudioSection.models),
          onSnapPreviewChanged: (dock) {
            if (_snapPreview != dock) setState(() => _snapPreview = dock);
          },
          onSaveAgent: controller.updateAgent,
          onDelegateToChild: ({
            required fromAgentId,
            required toAgentId,
            required prompt,
            resumeConversationId,
          }) => controller.delegatePrompt(
            fromAgentId: fromAgentId,
            toAgentId: toAgentId,
            prompt: prompt,
            resumeConversationId: resumeConversationId,
          ),
          onExecutionStatusChanged: (agentId, status) =>
              controller.setAgentExecutionStatus(agentId, status),
          thinkingAgentIds: studio.thinkingAgentIds,
        );

        // Maximized, Minimized (edge squircle), or Floating mode overlays the canvas cleanly.
        if (!showPanel ||
            panel.maximized ||
            panel.collapsed ||
            panel.dock == AgentPanelDock.floating) {
          return Stack(
            children: [
              Positioned.fill(child: canvasArea),
              if (showPanel && !panel.collapsed && _snapPreview != null)
                _buildSnapZoneOverlay(_snapPreview!, box.biggest, panel),
              if (showPanel) buildUnifiedPanel(box.biggest),
            ],
          );
        }

        // Docked Left / Right / Bottom resizes the hierarchy canvas cleanly.
        if (panel.dock == AgentPanelDock.left ||
            panel.dock == AgentPanelDock.right) {
          final isLeft = panel.dock == AgentPanelDock.left;
          final minDockW = 260.0;
          final maxDockW = (box.maxWidth - 220.0).clamp(
            minDockW,
            (box.maxWidth * 0.85).clamp(minDockW, 2400.0),
          );
          final rawDockW = _draggingDockWidth ?? panel.dockWidth;
          final dockW = panel.collapsed
              ? (box.maxWidth < 360 ? 180.0 : 240.0)
              : rawDockW.clamp(minDockW, maxDockW);
          // Wrap in Stack so reparenting UnifiedAgentPanel (with its GlobalKey)
          // between Floating (Positioned) and Docked never attaches a
          // StackParentData widget to a non-Stack parent.
          final dockedPanel = SizedBox(
            width: dockW,
            height: box.maxHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [buildUnifiedPanel(box.biggest)],
            ),
          );
          final splitter = _DockSplitter(
            axis: Axis.vertical,
            onGlobalPosition: (globalPos) {
              if (panel.collapsed) return;
              final rb =
                  _bodyKey.currentContext?.findRenderObject() as RenderBox?;
              if (rb == null) return;
              final local = rb.globalToLocal(globalPos);
              final targetW = isLeft ? local.dx : (box.maxWidth - local.dx);
              final clamped = targetW.clamp(minDockW, maxDockW);
              if (_draggingDockWidth != clamped) {
                setState(() => _draggingDockWidth = clamped);
              }
            },
            onEnd: () {
              final finalW = _draggingDockWidth;
              if (finalW != null) {
                setState(() => _draggingDockWidth = null);
                controller.updateAgentPanelGeometry(
                  dockWidth: finalW,
                  persist: true,
                );
              }
            },
          );
          return SizedBox.expand(
            key: _bodyKey,
            child: Row(
              children: isLeft
                  ? [dockedPanel, splitter, Expanded(child: canvasArea)]
                  : [Expanded(child: canvasArea), splitter, dockedPanel],
            ),
          );
        }

        // Docked Bottom
        final minDockH = 180.0;
        final maxDockH = (box.maxHeight - 140.0).clamp(
          minDockH,
          (box.maxHeight * 0.85).clamp(minDockH, 1600.0),
        );
        final rawDockH = _draggingDockHeight ?? panel.dockHeight;
        final dockH = panel.collapsed
            ? 48.0
            : rawDockH.clamp(minDockH, maxDockH);
        final dockedPanel = SizedBox(
          width: box.maxWidth,
          height: dockH,
          child: Stack(
            fit: StackFit.expand,
            children: [buildUnifiedPanel(box.biggest)],
          ),
        );
        final splitter = _DockSplitter(
          axis: Axis.horizontal,
          onGlobalPosition: (globalPos) {
            if (panel.collapsed) return;
            final rb =
                _bodyKey.currentContext?.findRenderObject() as RenderBox?;
            if (rb == null) return;
            final local = rb.globalToLocal(globalPos);
            final clamped = (box.maxHeight - local.dy).clamp(
              minDockH,
              maxDockH,
            );
            if (_draggingDockHeight != clamped) {
              setState(() => _draggingDockHeight = clamped);
            }
          },
          onEnd: () {
            final finalH = _draggingDockHeight;
            if (finalH != null) {
              setState(() => _draggingDockHeight = null);
              controller.updateAgentPanelGeometry(
                dockHeight: finalH,
                persist: true,
              );
            }
          },
        );
        return SizedBox.expand(
          key: _bodyKey,
          child: Column(
            children: [Expanded(child: canvasArea), splitter, dockedPanel],
          ),
        );
      },
    );
  }

  Widget _buildSnapZoneOverlay(
    AgentPanelDock dock,
    Size containerSize,
    AgentPanelState panel,
  ) {
    final maxW = (containerSize.width - 220.0).clamp(
      260.0,
      (containerSize.width * 0.85).clamp(260.0, 2400.0),
    );
    final maxH = (containerSize.height - 140.0).clamp(
      180.0,
      (containerSize.height * 0.85).clamp(180.0, 1600.0),
    );
    final previewW = panel.dockWidth.clamp(240.0, maxW);
    final previewH = panel.dockHeight.clamp(180.0, maxH);

    final (left, top, width, height) = switch (dock) {
      AgentPanelDock.left => (8.0, 8.0, previewW - 8, containerSize.height - 16),
      AgentPanelDock.right => (
        containerSize.width - previewW,
        8.0,
        previewW - 8,
        containerSize.height - 16,
      ),
      AgentPanelDock.bottom => (
        8.0,
        containerSize.height - previewH,
        containerSize.width - 16,
        previewH - 8,
      ),
      AgentPanelDock.floating => (0.0, 0.0, 0.0, 0.0),
    };

    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: IgnorePointer(
        child: Container(
          decoration: BoxDecoration(
            color: AnticColors.emerald.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AnticColors.emerald.withValues(alpha: 0.65),
              width: 1.5,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMainContent(BuildContext context) {
    if (studio.activeSection == StudioSection.models) {
      return ModelsHubView(
        workspace: workspace,
        onPlaygroundOpenChanged: (open) {
          if (_isPlaygroundOpen != open && mounted) {
            setState(() => _isPlaygroundOpen = open);
          }
        },
      );
    }
    if (studio.activeSection == StudioSection.workspace) {
      return WorkspaceSectionView(
        workspace: workspace,
        studio: studio,
        controller: controller,
      );
    }
    if (studio.activeSection == StudioSection.settings) {
      return StudioSettingsView(workspace: workspace);
    }
    if (studio.isLoading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (studio.error != null) {
      return Center(child: InlineMessage.error('${studio.error}'));
    }
    if (studio.agents.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: AnticPanel(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.hub_outlined,
                    size: 32,
                    color: AnticColors.gold,
                  ),
                  const SizedBox(height: Gap.md),
                  Text(
                    'Empty Workspace',
                    style: TextStyle(
                      fontFamily: AnticTheme.displayFont,
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                      color: AnticColors.marble,
                    ),
                  ),
                  const SizedBox(height: Gap.xs),
                  Text(
                    'Start fresh by creating your first Root Orchestrator.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: AnticColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: Gap.lg),
                  AnticButton(
                    key: const ValueKey('empty-create-agent'),
                    label: 'Create First Agent',
                    icon: Icons.add_rounded,
                    onPressed: () => onCreateAgent(null),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return HierarchyCanvas(
      agents: studio.agents,
      agentModelLabels: studio.agentModelLabels,
      relationships: studio.relationships,
      viewMode: studio.viewMode,
      treeOrientation: studio.treeOrientation,
      selectedAgentId: studio.selectedAgentId,
      selectedAgentIds: studio.selectedAgentIds,
      connectingFromId: studio.connectingFromId,
      collapsedIds: studio.collapsedIds,
      savedPositions: studio.customPositions[studio.viewMode] ?? const {},
      initialZoom: studio.canvasZoom,
      initialPan: studio.canvasPan,
      onCameraChanged: controller.saveCanvasCamera,
      thinkingAgentIds: studio.thinkingAgentIds,
      activeDelegations: studio.activeDelegations,
      onSelectAgent: (id) => controller.selectAgent(id),
      onToggleSelectAgent: controller.toggleSelectAgent,
      onOpenAgent: onOpenAgent,
      onToggleCollapse: controller.toggleBranchCollapse,
      onNodeMoved: (id, x, y) =>
          controller.updateNodePosition(studio.viewMode, id, x, y),
      onNodesMoved: (updates) =>
          controller.updateMultipleNodePositions(studio.viewMode, updates),
      onBulkAction: (ids, action) => _handleBulkAction(context, ids, action),
      onToggleTreeOrientation: controller.toggleTreeOrientation,
      onResetLayout: () => controller.resetPositionsForMode(studio.viewMode),
      inspectorPopoverBuilder: null,
      onCancelConnection: controller.cancelConnecting,
      onCompleteConnection: (srcId, dstId) async {
        final src = studio.agents.where((a) => a.id == srcId).firstOrNull;
        final dst = studio.agents.where((a) => a.id == dstId).firstOrNull;
        if (src == null || dst == null) return;
        final choice = await showRelationshipDialog(
          context,
          sourceName: src.name,
          targetName: dst.name,
        );
        if (choice != null) {
          await controller.createRelationship(
            sourceId: srcId,
            targetId: dstId,
            type: choice.$1,
            label: choice.$2,
          );
        } else {
          controller.cancelConnecting();
        }
      },
      onContextualAction: (agent, action) async {
        switch (action) {
          case ContextualAgentAction.chat:
            controller.openAgentPanel(agent.id, tab: AgentPanelTab.chat);
          case ContextualAgentAction.addChild:
            onCreateAgent(agent.id);
          case ContextualAgentAction.addSibling:
            onCreateAgent(agent.parentId);
          case ContextualAgentAction.edit:
            controller.openAgentPanel(agent.id, tab: AgentPanelTab.configure);
          case ContextualAgentAction.connect:
            await controller.setViewMode(HierarchyViewMode.graph);
            controller.startConnecting(agent.id);
          case ContextualAgentAction.duplicate:
            await controller.duplicateAgent(agent.id);
          case ContextualAgentAction.delete:
            final ok = await confirmAnticDelete(
              context,
              title: 'Delete Agent?',
              message:
                  'Permanently delete "${agent.name}" and its conversations, memory, and configuration?',
            );
            if (ok) {
              await controller.deleteAgent(agent.id);
            }
        }
      },
    );
  }

  Future<void> _handleBulkAction(
    BuildContext context,
    Set<String> ids,
    BulkAgentAction action,
  ) async {
    if (ids.isEmpty) return;
    switch (action) {
      case BulkAgentAction.duplicate:
        await controller.duplicateAgents(ids);
      case BulkAgentAction.pause:
        await controller.setAgentsStatus(ids, AgentStatus.paused);
      case BulkAgentAction.resume:
        await controller.setAgentsStatus(ids, AgentStatus.idle);
      case BulkAgentAction.moveToParent:
        final candidates = studio.agents
            .where((a) => !ids.contains(a.id))
            .toList(growable: false);
        final picked = await showDialog<String?>(
          context: context,
          barrierColor: AnticColors.barrier,
          builder: (ctx) => AlertDialog(
            backgroundColor: AnticColors.obsidian,
            title: Text(
              'Move ${ids.length} Agents Under…',
              style: const TextStyle(fontSize: 15),
            ),
            content: SizedBox(
              width: 320,
              height: ((candidates.length + 1) * 48.0).clamp(56.0, 320.0),
              child: AnticInfiniteScrollList(
                pageSize: 25,
                cacheExtent: 160,
                itemCount: candidates.length + 1,
                itemBuilder: (ctx, i) {
                  if (i == 0) {
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        Icons.hub_outlined,
                        size: 16,
                        color: AnticColors.gold,
                      ),
                      title: const Text('Top level (Root)'),
                      onTap: () => Navigator.of(ctx).pop('__root__'),
                    );
                  }
                  final c = candidates[i - 1];
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.account_tree_outlined,
                      size: 16,
                      color: AnticColors.emerald,
                    ),
                    title: Text(c.name),
                    onTap: () => Navigator.of(ctx).pop(c.id),
                  );
                },
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(null),
                child: const Text('Cancel'),
              ),
            ],
          ),
        );
        if (picked != null) {
          await controller.reparentAgents(
            ids,
            picked == '__root__' ? null : picked,
          );
        }
      case BulkAgentAction.delete:
        final ok = await confirmAnticDelete(
          context,
          title: 'Delete ${ids.length} Agents?',
          message:
              'Permanently delete ${ids.length} selected agents and their conversations, memory, and configuration?',
        );
        if (ok) {
          await controller.deleteAgents(ids);
        }
    }
  }
}

/// Interactive resize divider placed between a docked [UnifiedAgentPanel] and
/// the hierarchy canvas so dragging resizes both smoothly.
class _DockSplitter extends StatefulWidget {
  const _DockSplitter({
    required this.axis,
    required this.onGlobalPosition,
    required this.onEnd,
  });

  final Axis axis;
  final ValueChanged<Offset> onGlobalPosition;
  final VoidCallback onEnd;

  @override
  State<_DockSplitter> createState() => _DockSplitterState();
}

class _DockSplitterState extends State<_DockSplitter> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final isVert = widget.axis == Axis.vertical;
    final active = _hovered || _dragging;
    return MouseRegion(
      cursor: isVert
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.resizeRow,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: ValueKey('dock-splitter-${isVert ? 'vertical' : 'horizontal'}'),
        behavior: HitTestBehavior.opaque,
        onPanStart: (d) {
          setState(() => _dragging = true);
          widget.onGlobalPosition(d.globalPosition);
        },
        onPanUpdate: (d) => widget.onGlobalPosition(d.globalPosition),
        onPanEnd: (_) {
          setState(() => _dragging = false);
          widget.onEnd();
        },
        onPanCancel: () {
          setState(() => _dragging = false);
          widget.onEnd();
        },
        child: Container(
          width: isVert ? 7 : double.infinity,
          height: isVert ? double.infinity : 7,
          alignment: Alignment.center,
          color: Colors.transparent,
          child: Container(
            width: isVert ? (active ? 3 : 1) : double.infinity,
            height: isVert ? double.infinity : (active ? 3 : 1),
            color: active
                ? AnticColors.emerald.withValues(alpha: 0.75)
                : AnticColors.hairline,
          ),
        ),
      ),
    );
  }
}

/// Full-workspace blocking screen shown whenever a remote workspace cannot
/// authenticate or reach its host server. Prevents any offline/stale edits
/// that would cause split-brain or data corruption.
class _RemoteSyncBlockedView extends ConsumerStatefulWidget {
  const _RemoteSyncBlockedView({
    required this.workspace,
    required this.errorMessage,
    required this.onRetry,
    required this.onSwitchWorkspace,
  });

  final Workspace workspace;
  final String errorMessage;
  final Future<void> Function() onRetry;
  final VoidCallback onSwitchWorkspace;

  @override
  ConsumerState<_RemoteSyncBlockedView> createState() =>
      _RemoteSyncBlockedViewState();
}

class _RemoteSyncBlockedViewState
    extends ConsumerState<_RemoteSyncBlockedView> {
  late final TextEditingController _urlCtrl;
  final TextEditingController _tokenCtrl = TextEditingController();
  bool _obscureToken = true;
  bool _busy = false;
  String? _localError;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.workspace.location);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAndReconnect() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _localError = null;
    });
    try {
      final rawUrl = _urlCtrl.text.trim();
      final rawToken = _tokenCtrl.text.trim();
      if (rawUrl.isNotEmpty) {
        final updated = await ref
            .read(workspaceServiceProvider)
            .update(
              UpdateWorkspaceRequest(
                id: widget.workspace.id,
                name: widget.workspace.name,
                description: widget.workspace.description,
                serverAddress: rawUrl,
              ),
            );
        if (rawToken.isNotEmpty) {
          final prefs = ref.read(appPrefsStoreProvider);
          await prefs.write('remote_token_ws_${updated.id}', rawToken);
          final origin = parseServerAddress(updated.location).origin;
          await prefs.write('remote_token_$origin', rawToken);
        }
        ref.invalidate(openedWorkspaceProvider(widget.workspace.id));
      } else if (rawToken.isNotEmpty) {
        final prefs = ref.read(appPrefsStoreProvider);
        await prefs.write('remote_token_ws_${widget.workspace.id}', rawToken);
        final origin = parseServerAddress(widget.workspace.location).origin;
        await prefs.write('remote_token_$origin', rawToken);
      }
      await widget.onRetry();
    } catch (e) {
      if (mounted) {
        setState(() => _localError = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: (constraints.maxWidth - 48).clamp(0, double.infinity),
            minHeight: (constraints.maxHeight - 48).clamp(0, double.infinity),
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: AnticPanel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.cloud_off_rounded,
                      size: 24,
                      color: AnticColors.danger,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Workspace Locked — Remote Sync Unavailable',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AnticColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Editing is blocked while disconnected to prevent conflicting or corrupted data.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AnticColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AnticColors.danger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AnticColors.danger.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    _localError ?? widget.errorMessage,
                    style: TextStyle(fontSize: 12, color: AnticColors.danger),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('sync-blocked-url-input'),
                  controller: _urlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Server / Tunnel URL',
                    hintText: 'https://your-tunnel.trycloudflare.com',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('sync-blocked-token-input'),
                  controller: _tokenCtrl,
                  obscureText: _obscureToken,
                  onSubmitted: (_) => _saveAndReconnect(),
                  decoration: InputDecoration(
                    labelText: 'Access Token',
                    hintText: 'Paste Access Token from Desktop App Settings',
                    suffixIcon: IconButton(
                      tooltip: _obscureToken
                          ? 'Show access token'
                          : 'Hide access token',
                      icon: Icon(
                        _obscureToken
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                      onPressed: () =>
                          setState(() => _obscureToken = !_obscureToken),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AnticButton(
                      key: const ValueKey('sync-blocked-reconnect-btn'),
                      label: 'Save & Reconnect',
                      icon: Icons.link_rounded,
                      busy: _busy,
                      onPressed: _saveAndReconnect,
                    ),
                    AnticButton(
                      label: 'Retry Sync',
                      icon: Icons.refresh_rounded,
                      variant: AnticButtonVariant.outline,
                      onPressed: _busy ? null : () => widget.onRetry(),
                    ),
                    AnticButton(
                      label: 'Switch Workspace',
                      icon: Icons.arrow_back_rounded,
                      variant: AnticButtonVariant.outline,
                      onPressed: widget.onSwitchWorkspace,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
        ),
      ),
    );
  }
}
