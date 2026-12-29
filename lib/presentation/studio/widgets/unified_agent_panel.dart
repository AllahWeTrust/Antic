import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../application/agent/agent_execution_layer.dart';
import '../../../application/agent/studio_controller.dart';
import '../../../application/app_prefs_provider.dart';
import '../../../application/chat/antic_platform_tools.dart';
import '../../../application/chat/chat_draft_persistence.dart';
import '../../../application/chat/chat_title_generator.dart';
import '../../../application/chat/slash_command_expander.dart';
import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../application/server/host_execution_client.dart';
import '../../../application/server/host_panel_sync_controller.dart';
import '../../../application/server/local_host_controller.dart';
import '../../../application/server/remote_proxy_resolver.dart';
import '../../../application/server/workspace_sync_bus.dart';
import '../../../application/speech/workspace_speech_controller.dart';
import '../../../application/workspace/opened_workspace.dart';
import '../../../application/workspace/workspace_list_controller.dart';
import '../../../core/layout/edge_dock_layout.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/agent_icons.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../core/widgets/antic_rich_text_editor.dart';
import '../../../core/widgets/antic_toast.dart';
import '../../../domain/agent/agent.dart';
import '../../../domain/agent/agent_repository.dart';
import '../../../domain/agent/agent_types.dart';
import '../../../domain/media/media_generation.dart';
import '../../../domain/model/interaction_contract.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_specification.dart';
import '../../../domain/playground/playground_tools.dart';
import '../../../domain/runtime/host_runtime_suite.dart';
import '../../../domain/speech/speech_routing.dart';
import '../../../domain/speech/speech_types.dart';
import '../../../domain/usage/usage_entities.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/workspace.dart';
import '../../../infrastructure/agent/knowledge_indexer.dart';
import '../../../infrastructure/agent/mcp_client_service.dart';
import '../../../infrastructure/model/attachment_processor.dart';
import '../../../infrastructure/model/model_provider_gateway.dart';
import '../../../infrastructure/platform/clipboard_image_service.dart';
import '../../../infrastructure/playground/playground_tool_executor.dart';
import 'agent_capability_sections.dart';
import 'agent_config_sections.dart';
import 'agent_triggers_section.dart';
import 'antic_activity_and_diff_viewer.dart';
import 'antic_media_widgets.dart';
import 'icon_picker_dialog.dart';
import 'live_voice_bar.dart';
import 'model_info_panel.dart';
import 'rich_message_renderer.dart';
import 'shared_chat_widgets.dart';
import 'usage_widgets.dart';

/// Unified, IDE-inspector-grade Agent Panel combining:
/// - **Chat** tab (history, Mixed/Human/Agent filters, streaming indicator,
///   attachments, child delegation, per-agent retention).
/// - **Configure** tab (compact internal navigation across Overview, Soul,
///   Brain, Memory, Models, Skills, Tools, MCP Servers, Knowledge, Permissions).
///
/// Supports Floating (with 8-way resize + drag + edge-snapping), Left/Right/Bottom
/// docking (resizing the hierarchy canvas), Collapse, Maximize, and Close.
class UnifiedAgentPanel extends ConsumerStatefulWidget {
  const UnifiedAgentPanel({
    super.key,
    required this.workspaceId,
    required this.agent,
    required this.allAgents,
    required this.workspaceModels,
    required this.panelState,
    required this.canvasSize,
    required this.isThinking,
    required this.onTabChanged,
    required this.onClose,
    required this.onToggleCollapsed,
    required this.onToggleMaximized,
    required this.onUpdateGeometry,
    required this.onSaveAgent,
    required this.onDelegateToChild,
    required this.onExecutionStatusChanged,
    this.wouldCreateCycle,
    this.onFocusAgentTab,
    this.onCloseAgentTab,
    this.onOpenModelsHub,
    this.onSnapPreviewChanged,
    this.occupiedEdgeRects = const [],
    this.thinkingAgentIds = const {},
  });

  final String workspaceId;
  final AgentEntity agent;
  final List<AgentEntity> allAgents;
  final List<WorkspaceModelEntry> workspaceModels;
  final AgentPanelState panelState;
  final Size canvasSize;
  final bool isThinking;
  final ValueChanged<AgentPanelTab> onTabChanged;
  final VoidCallback onClose;
  final VoidCallback onToggleCollapsed;
  final VoidCallback onToggleMaximized;
  final void Function({
    Offset? floatingOffset,
    Size? floatingSize,
    AgentPanelDock? dock,
    double? dockWidth,
    double? dockHeight,
    bool persist,
  }) onUpdateGeometry;
  final Future<void> Function(AgentEntity updated) onSaveAgent;
  final Future<String> Function({
    required String fromAgentId,
    required String toAgentId,
    required String prompt,
    String? resumeConversationId,
  }) onDelegateToChild;
  final void Function(String agentId, AgentStatus status)
      onExecutionStatusChanged;
  final Set<String> thinkingAgentIds;
  final bool Function(String agentId, String? parentId)? wouldCreateCycle;
  final ValueChanged<String>? onFocusAgentTab;
  final ValueChanged<String>? onCloseAgentTab;
  final VoidCallback? onOpenModelsHub;
  final ValueChanged<AgentPanelDock?>? onSnapPreviewChanged;
  final List<Rect> occupiedEdgeRects;

  @override
  ConsumerState<UnifiedAgentPanel> createState() => _UnifiedAgentPanelState();
}

class _UnifiedAgentPanelState extends ConsumerState<UnifiedAgentPanel> {
  static const double _minW = 340;
  static const double _minH = 280;
  static const double _snapMargin = 48;

  Offset? _liveFloatOffset;
  Size? _liveFloatSize;
  AgentPanelDock? _currentSnapPreview;
  Offset? _minimizedDragPos;
  SidebarDockSide? _minimizedEdge;
  final ScrollController _tabScrollCtrl = ScrollController();

  @override
  void dispose() {
    _tabScrollCtrl.dispose();
    super.dispose();
  }

  AgentPanelDock? _detectSnapEdge(Offset offset, Size size) {
    if (offset.dx <= _snapMargin) return AgentPanelDock.left;
    if (offset.dx + size.width >= widget.canvasSize.width - _snapMargin) {
      return AgentPanelDock.right;
    }
    if (offset.dy + size.height >= widget.canvasSize.height - _snapMargin) {
      return AgentPanelDock.bottom;
    }
    return null;
  }

  void _setSnapPreview(AgentPanelDock? next) {
    if (_currentSnapPreview == next) return;
    _currentSnapPreview = next;
    widget.onSnapPreviewChanged?.call(next);
  }

  @override
  void didUpdateWidget(covariant UnifiedAgentPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.panelState.dock != widget.panelState.dock &&
        widget.panelState.dock != AgentPanelDock.floating) {
      _liveFloatOffset = null;
      _liveFloatSize = null;
    }
  }

  Rect _computeFloatingRect() {
    final maxW = (widget.canvasSize.width - 24).clamp(_minW, 2400.0);
    final maxH = (widget.canvasSize.height - 24).clamp(_minH, 1600.0);
    final baseSize = _liveFloatSize ?? widget.panelState.floatingSize;
    final baseOff = _liveFloatOffset ?? widget.panelState.floatingOffset;
    final w = baseSize.width.clamp(_minW, maxW);
    final h = widget.panelState.collapsed
        ? 48.0
        : baseSize.height.clamp(_minH, maxH);
    final x = baseOff.dx.clamp(
      0.0,
      (widget.canvasSize.width - w).clamp(0.0, double.infinity),
    );
    final y = baseOff.dy.clamp(
      0.0,
      (widget.canvasSize.height - h).clamp(0.0, double.infinity),
    );
    return Rect.fromLTWH(x, y, w, h);
  }

  void _onFloatingDragUpdate(DragUpdateDetails d) {
    if (widget.panelState.maximized) return;
    if (widget.panelState.dock != AgentPanelDock.floating) {
      // Seamlessly undock into floating mode right from the current docked edge.
      final curSize = _computeFloatingRect().size;
      final startOrigin = switch (widget.panelState.dock) {
        AgentPanelDock.left => const Offset(18, 24),
        AgentPanelDock.right => Offset(
          (widget.canvasSize.width - curSize.width - 18).clamp(
            18.0,
            double.infinity,
          ),
          24,
        ),
        AgentPanelDock.bottom => Offset(
          ((widget.canvasSize.width - curSize.width) / 2).clamp(
            18.0,
            double.infinity,
          ),
          (widget.canvasSize.height - curSize.height - 18).clamp(
            18.0,
            double.infinity,
          ),
        ),
        AgentPanelDock.floating => _computeFloatingRect().topLeft,
      };
      final next = Offset(
        (startOrigin.dx + d.delta.dx).clamp(
          0.0,
          (widget.canvasSize.width - curSize.width).clamp(0.0, double.infinity),
        ),
        (startOrigin.dy + d.delta.dy).clamp(
          0.0,
          (widget.canvasSize.height - curSize.height).clamp(
            0.0,
            double.infinity,
          ),
        ),
      );
      setState(() => _liveFloatOffset = next);
      widget.onUpdateGeometry(
        dock: AgentPanelDock.floating,
        floatingOffset: next,
        persist: false,
      );
      return;
    }
    final rect = _computeFloatingRect();
    final next = Offset(
      (rect.left + d.delta.dx).clamp(
        0.0,
        (widget.canvasSize.width - rect.width).clamp(0.0, double.infinity),
      ),
      (rect.top + d.delta.dy).clamp(
        0.0,
        (widget.canvasSize.height - rect.height).clamp(0.0, double.infinity),
      ),
    );
    setState(() => _liveFloatOffset = next);
    _setSnapPreview(_detectSnapEdge(next, rect.size));
  }

  void _onFloatingDragEnd(DragEndDetails _) {
    final off = _liveFloatOffset;
    final snap = _currentSnapPreview;
    _setSnapPreview(null);
    if (off == null) return;
    setState(() => _liveFloatOffset = null);

    // Automatic drag-and-drop docking when released near left, right, or bottom edge.
    if (snap != null) {
      widget.onUpdateGeometry(dock: snap, persist: true);
    } else {
      widget.onUpdateGeometry(floatingOffset: off, persist: true);
    }
  }

  void _resizeFloating({
    double dLeft = 0,
    double dTop = 0,
    double dRight = 0,
    double dBottom = 0,
  }) {
    final rect = _computeFloatingRect();
    var left = rect.left;
    var top = rect.top;
    var right = rect.right;
    var bottom = rect.bottom;

    if (dLeft != 0) {
      final maxL = right - _minW;
      left = maxL <= 12.0 ? 12.0 : (left + dLeft).clamp(12.0, maxL);
    }
    if (dRight != 0) {
      final minR = left + _minW;
      final maxR = widget.canvasSize.width - 12;
      right = maxR <= minR ? maxR : (right + dRight).clamp(minR, maxR);
    }
    if (dTop != 0) {
      final maxT = bottom - _minH;
      top = maxT <= 12.0 ? 12.0 : (top + dTop).clamp(12.0, maxT);
    }
    if (dBottom != 0) {
      final minB = top + _minH;
      final maxB = widget.canvasSize.height - 12;
      bottom = maxB <= minB ? maxB : (bottom + dBottom).clamp(minB, maxB);
    }
    setState(() {
      _liveFloatOffset = Offset(left, top);
      _liveFloatSize = Size(right - left, bottom - top);
    });
  }

  void _commitFloatingResize() {
    if (_liveFloatOffset == null && _liveFloatSize == null) return;
    final off = _liveFloatOffset ?? widget.panelState.floatingOffset;
    final sz = _liveFloatSize ?? widget.panelState.floatingSize;
    setState(() {
      _liveFloatOffset = null;
      _liveFloatSize = null;
    });
    widget.onUpdateGeometry(
      floatingOffset: off,
      floatingSize: sz,
      persist: true,
    );
  }

  SidebarDockSide _resolveMinimizedEdge() {
    if (_minimizedEdge != null) return _minimizedEdge!;
    final ps = widget.panelState;
    if (ps.dock == AgentPanelDock.left) return SidebarDockSide.left;
    if (ps.dock == AgentPanelDock.right) return SidebarDockSide.right;
    if (ps.dock == AgentPanelDock.bottom) return SidebarDockSide.bottom;
    final rect = _computeFloatingRect();
    final cx = rect.center.dx;
    final cy = rect.center.dy;
    final w = widget.canvasSize.width;
    final h = widget.canvasSize.height;
    final dLeft = cx;
    final dRight = w - cx;
    final dTop = cy;
    final dBottom = h - cy;
    final minD = [dLeft, dRight, dTop, dBottom].reduce((a, b) => a < b ? a : b);
    if (minD == dTop) return SidebarDockSide.top;
    if (minD == dBottom) return SidebarDockSide.bottom;
    if (minD == dRight) return SidebarDockSide.right;
    return SidebarDockSide.left;
  }

  Widget _buildMinimizedSquircle() {
    const double sz = 50;
    const double pad = 12;
    final w = widget.canvasSize.width;
    final h = widget.canvasSize.height;
    final maxX = (w - sz - pad).clamp(pad, double.infinity);
    final maxY = (h - sz - pad).clamp(pad, double.infinity);
    final rect = _computeFloatingRect();
    final edge = _resolveMinimizedEdge();

    final rawSnapped = switch (edge) {
      SidebarDockSide.left => Offset(
        pad,
        (rect.center.dy - sz / 2).clamp(pad, maxY),
      ),
      SidebarDockSide.right => Offset(
        maxX,
        (rect.center.dy - sz / 2).clamp(pad, maxY),
      ),
      SidebarDockSide.top => Offset(
        (rect.center.dx - sz / 2).clamp(pad, maxX),
        pad,
      ),
      SidebarDockSide.bottom => Offset(
        (rect.center.dx - sz / 2).clamp(pad, maxX),
        maxY,
      ),
    };
    final resolvedRect = EdgeDockResolver.resolveSlot(
      desired: Rect.fromLTWH(rawSnapped.dx, rawSnapped.dy, sz, sz),
      edge: edge,
      bounds: widget.canvasSize,
      occupied: widget.occupiedEdgeRects,
      margin: pad,
      gap: 10,
    );
    final snapped = resolvedRect.topLeft;
    final pos = _minimizedDragPos ?? snapped;
    final openCount = widget.panelState.openAgentIds.length;

    void commitMinimizedDrag() {
      final cur = _minimizedDragPos;
      if (cur == null) return;
      final cx = cur.dx + sz / 2;
      final cy = cur.dy + sz / 2;
      final dLeft = cx;
      final dRight = w - cx;
      final dTop = cy;
      final dBottom = h - cy;
      final minD = [dLeft, dRight, dTop, dBottom].reduce((a, b) => a < b ? a : b);
      final nextEdge = minD == dTop
          ? SidebarDockSide.top
          : minD == dBottom
          ? SidebarDockSide.bottom
          : minD == dRight
          ? SidebarDockSide.right
          : SidebarDockSide.left;
      setState(() {
        _minimizedEdge = nextEdge;
        _minimizedDragPos = null;
      });
    }

    return AnimatedPositioned(
      duration: _minimizedDragPos == null ? AnticMotion.medium : Duration.zero,
      curve: AnticMotion.curve,
      left: pos.dx,
      top: pos.dy,
      width: sz,
      height: sz,
      child: Tooltip(
        message: 'Restore ${widget.agent.name} (drag to snap to any edge)',
        child: GestureDetector(
          key: const ValueKey('panel-minimized-squircle'),
          onTap: widget.onToggleCollapsed,
          onPanStart: (_) => setState(() => _minimizedDragPos = snapped),
          onPanUpdate: (d) {
            final next = (_minimizedDragPos ?? snapped) + d.delta;
            setState(() {
              _minimizedDragPos = Offset(
                next.dx.clamp(pad, maxX),
                next.dy.clamp(pad, maxY),
              );
            });
          },
          onPanEnd: (_) => commitMinimizedDrag(),
          onPanCancel: commitMinimizedDrag,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Material(
                  key: const ValueKey('unified-agent-panel'),
                  color: AnticColors.obsidian,
                  elevation: 14,
                  shadowColor: AnticColors.shadow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: AnticColors.emeraldLine, width: 1.4),
                  ),
                  child: Center(
                    child: Icon(
                      AgentIconCatalog.resolve(widget.agent.iconKey),
                      size: 22,
                      color: AnticColors.emerald,
                    ),
                  ),
                ),
                if (openCount > 1)
                  Positioned(
                    right: -3,
                    top: -3,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: AnticColors.emerald,
                        borderRadius: BorderRadius.circular(AnticRadii.pill),
                      ),
                      child: Text(
                        formatCompactCount(openCount),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: AnticColors.onPrimary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final ps = widget.panelState;
    if (ps.collapsed) {
      return _buildMinimizedSquircle();
    }
    final isFloating = ps.dock == AgentPanelDock.floating && !ps.maximized;

    final panelBody = _buildPanelSurface(isFloating: isFloating);

    if (ps.maximized) {
      return Positioned.fill(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: panelBody,
        ),
      );
    }

    if (!isFloating) {
      // Docked mode: fills the docked Stack inside Studio's Row/Column so
      // GlobalKey reparenting between Floating (Positioned) and Docked is
      // always Stack -> Stack with zero ParentDataWidget mismatch.
      return Positioned.fill(child: panelBody);
    }

    final rect = _computeFloatingRect();
    return Positioned(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: panelBody),
          if (!ps.collapsed) ..._buildFloatingResizeHandles(),
        ],
      ),
    );
  }

  Widget _buildPanelSurface({required bool isFloating}) {
    final ps = widget.panelState;
    final borderRadius = isFloating || ps.maximized
        ? BorderRadius.circular(14)
        : BorderRadius.zero;

    final byId = {for (final a in widget.allAgents) a.id: a};
    final openAgents = [
      for (final id in ps.openAgentIds)
        if (byId[id] != null) byId[id]!,
    ];
    if (openAgents.isEmpty) openAgents.add(widget.agent);
    final activeIdx = openAgents
        .indexWhere((a) => a.id == widget.agent.id)
        .clamp(0, openAgents.length - 1);

    return Material(
      key: const ValueKey('unified-agent-panel'),
      color: Colors.transparent,
      elevation: isFloating ? 16 : 0,
      shadowColor: AnticColors.shadow,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(
          color: isFloating ? AnticColors.emeraldLine : AnticColors.hairline,
          width: isFloating ? 1.1 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: AnticBackdrop.decoration(context),
        child: Column(
          children: [
            if (openAgents.length > 1) _buildAgentTabStrip(openAgents),
            _buildHeader(),
            if (!ps.collapsed) ...[
              const Divider(height: 1),
              Expanded(
                child: IndexedStack(
                  index: activeIdx,
                  children: [
                  for (final openAgent in openAgents)
                    IndexedStack(
                      key: ValueKey('agent-tab-body-${openAgent.id}'),
                      index: ps.activeTab == AgentPanelTab.chat ? 0 : 1,
                      children: [
                        _AgentPanelChatTab(
                          key: ValueKey('panel-chat-${openAgent.id}'),
                          workspaceId: widget.workspaceId,
                          agent: openAgent,
                          allAgents: widget.allAgents,
                          isThinking:
                              widget.thinkingAgentIds.contains(openAgent.id) ||
                              (openAgent.id == widget.agent.id &&
                                  widget.isThinking),
                          onDelegateToChild: ({
                            required toAgentId,
                            required prompt,
                            resumeConversationId,
                          }) => widget.onDelegateToChild(
                            fromAgentId: openAgent.id,
                            toAgentId: toAgentId,
                            prompt: prompt,
                            resumeConversationId: resumeConversationId,
                          ),
                          onExecutionStatusChanged: (status) => widget
                              .onExecutionStatusChanged(openAgent.id, status),
                          onOpenConfigure: () =>
                              widget.onTabChanged(AgentPanelTab.configure),
                        ),
                        _AgentPanelConfigureTab(
                          key: ValueKey('panel-configure-${openAgent.id}'),
                          workspaceId: widget.workspaceId,
                          agent: openAgent,
                          allAgents: widget.allAgents,
                          workspaceModels: widget.workspaceModels,
                          wouldCreateCycle: widget.wouldCreateCycle,
                          onSaveAgent: widget.onSaveAgent,
                          onOpenModelsHub: widget.onOpenModelsHub,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
      ),
    );
  }

  Widget _buildAgentTabStrip(List<AgentEntity> openAgents) {
    void scrollTabsBy(double delta) {
      if (!_tabScrollCtrl.hasClients) return;
      final pos = _tabScrollCtrl.position;
      final target = (pos.pixels + delta).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      );
      _tabScrollCtrl.animateTo(
        target,
        duration: AnticMotion.fast,
        curve: AnticMotion.curve,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: _onFloatingDragUpdate,
      onPanEnd: _onFloatingDragEnd,
      onDoubleTap: widget.onToggleMaximized,
      child: MouseRegion(
        cursor: widget.panelState.maximized
            ? SystemMouseCursors.basic
            : SystemMouseCursors.grab,
        child: Container(
          height: 34,
          color: AnticColors.surfaceInput,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            children: [
              Icon(
                Icons.drag_indicator_rounded,
                size: 14,
                color: AnticColors.textMuted,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Listener(
                  onPointerSignal: (event) {
                    if (event is PointerScrollEvent &&
                        event.scrollDelta.dy != 0 &&
                        _tabScrollCtrl.hasClients) {
                      GestureBinding.instance.pointerSignalResolver.register(
                        event,
                        (ev) {
                          if (ev is! PointerScrollEvent ||
                              !_tabScrollCtrl.hasClients) {
                            return;
                          }
                          final pos = _tabScrollCtrl.position;
                          _tabScrollCtrl.jumpTo(
                            (pos.pixels + ev.scrollDelta.dy).clamp(
                              pos.minScrollExtent,
                              pos.maxScrollExtent,
                            ),
                          );
                        },
                      );
                    }
                  },
                  child: ListView.separated(
                    controller: _tabScrollCtrl,
                    scrollDirection: Axis.horizontal,
                    scrollCacheExtent: const ScrollCacheExtent.pixels(120),
                    itemCount: openAgents.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 4),
                    itemBuilder: (context, i) {
                      final a = openAgents[i];
                      final active = a.id == widget.agent.id;
                      return InkWell(
                        key: ValueKey('panel-agent-tab-${a.id}'),
                        onTap: () => widget.onFocusAgentTab?.call(a.id),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            color: active
                                ? AnticColors.emerald.withValues(alpha: 0.16)
                                : Colors.transparent,
                            border: Border.all(
                              color: active
                                  ? AnticColors.emeraldLine
                                  : AnticColors.hairline,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                AgentIconCatalog.resolve(a.iconKey),
                                size: 12,
                                color: active
                                    ? AnticColors.emerald
                                    : AnticColors.textSecondary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                a.name,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: active
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: active
                                      ? AnticColors.textPrimary
                                      : AnticColors.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Tooltip(
                                message: 'Close ${a.name} tab',
                                child: InkWell(
                                  key: ValueKey('panel-agent-tab-close-${a.id}'),
                                  onTap: () => widget.onCloseAgentTab?.call(a.id),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 12,
                                    color: AnticColors.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Tooltip(
                message: 'Scroll tabs left',
                child: InkWell(
                  onTap: () => scrollTabsBy(-140),
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.chevron_left_rounded,
                      size: 15,
                      color: AnticColors.textSecondary,
                    ),
                  ),
                ),
              ),
              Tooltip(
                message: 'Scroll tabs right',
                child: InkWell(
                  onTap: () => scrollTabsBy(140),
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 15,
                      color: AnticColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final ps = widget.panelState;
    final a = widget.agent;
    final statusColor = switch (a.status) {
      AgentStatus.active => AnticColors.heritageGold,
      AgentStatus.idle => AnticColors.textSecondary,
      AgentStatus.paused => AnticColors.warning,
      AgentStatus.error => AnticColors.danger,
    };

    return Container(
      color: AnticColors.surfaceRaised,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  key: const ValueKey('panel-drag-header'),
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: _onFloatingDragUpdate,
                  onPanEnd: _onFloatingDragEnd,
                  onDoubleTap: widget.onToggleMaximized,
                  child: MouseRegion(
                    cursor: ps.maximized
                        ? SystemMouseCursors.basic
                        : SystemMouseCursors.grab,
                    child: Row(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AnticColors.emerald.withValues(alpha: 0.14),
                            border: Border.all(
                              color: AnticColors.emerald.withValues(
                                alpha: 0.45,
                              ),
                            ),
                          ),
                          child: Icon(
                            AgentIconCatalog.resolve(a.iconKey),
                            size: 14,
                            color: AnticColors.emerald,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                a.name,
                                key: const ValueKey('panel-agent-name'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AnticColors.textPrimary,
                                ),
                              ),
                              Row(
                                children: [
                                  Text(
                                    a.type.label,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: AnticColors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Container(
                                    width: 5,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: statusColor,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    a.status.label,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: statusColor,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Standard window controls: Minimize, Maximize/Restore, Close
              _HeaderIconBtn(
                key: const ValueKey('panel-collapse'),
                tooltip: ps.collapsed ? 'Restore Window' : 'Minimize Window',
                icon: ps.collapsed
                    ? Icons.expand_more_rounded
                    : Icons.remove_rounded,
                onTap: widget.onToggleCollapsed,
              ),
              _HeaderIconBtn(
                key: const ValueKey('panel-maximize'),
                tooltip: ps.maximized ? 'Restore Window' : 'Maximize Window',
                icon: ps.maximized
                    ? Icons.filter_none_rounded
                    : Icons.crop_square_rounded,
                active: ps.maximized,
                onTap: widget.onToggleMaximized,
              ),
              _HeaderIconBtn(
                key: const ValueKey('panel-close'),
                tooltip: 'Close Window',
                icon: Icons.close_rounded,
                onTap: widget.onClose,
              ),
            ],
          ),
          if (!ps.collapsed) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                _PrimaryTabPill(
                  key: const ValueKey('panel-tab-chat'),
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Chat',
                  active: ps.activeTab == AgentPanelTab.chat,
                  onTap: () => widget.onTabChanged(AgentPanelTab.chat),
                ),
                const SizedBox(width: 6),
                _PrimaryTabPill(
                  key: const ValueKey('panel-tab-configure'),
                  icon: Icons.edit_outlined,
                  label: 'Edit',
                  active: ps.activeTab == AgentPanelTab.configure,
                  onTap: () => widget.onTabChanged(AgentPanelTab.configure),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildFloatingResizeHandles() {
    const edge = 6.0;
    const corner = 10.0;
    const out = -3.0;
    Widget h({
      double? l,
      double? t,
      double? r,
      double? b,
      double? w,
      double? hgt,
      required MouseCursor cursor,
      required GestureDragUpdateCallback onDrag,
      Widget? child,
    }) => Positioned(
      left: l,
      top: t,
      right: r,
      bottom: b,
      width: w,
      height: hgt,
      child: MouseRegion(
        cursor: cursor,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onPanUpdate: onDrag,
          onPanEnd: (_) => _commitFloatingResize(),
          child: child ?? const SizedBox.expand(),
        ),
      ),
    );

    return [
      h(
        l: out,
        t: corner,
        b: corner,
        w: edge,
        cursor: SystemMouseCursors.resizeLeftRight,
        onDrag: (d) => _resizeFloating(dLeft: d.delta.dx),
      ),
      h(
        r: out,
        t: corner,
        b: corner,
        w: edge,
        cursor: SystemMouseCursors.resizeLeftRight,
        onDrag: (d) => _resizeFloating(dRight: d.delta.dx),
      ),
      h(
        l: corner,
        r: corner,
        t: out,
        hgt: edge,
        cursor: SystemMouseCursors.resizeUpDown,
        onDrag: (d) => _resizeFloating(dTop: d.delta.dy),
      ),
      h(
        l: corner,
        r: corner,
        b: out,
        hgt: edge,
        cursor: SystemMouseCursors.resizeUpDown,
        onDrag: (d) => _resizeFloating(dBottom: d.delta.dy),
      ),
      h(
        l: out,
        t: out,
        w: corner,
        hgt: corner,
        cursor: SystemMouseCursors.resizeUpLeftDownRight,
        onDrag: (d) => _resizeFloating(dLeft: d.delta.dx, dTop: d.delta.dy),
      ),
      h(
        r: out,
        t: out,
        w: corner,
        hgt: corner,
        cursor: SystemMouseCursors.resizeUpRightDownLeft,
        onDrag: (d) => _resizeFloating(dRight: d.delta.dx, dTop: d.delta.dy),
      ),
      h(
        l: out,
        b: out,
        w: corner,
        hgt: corner,
        cursor: SystemMouseCursors.resizeUpRightDownLeft,
        onDrag: (d) => _resizeFloating(dLeft: d.delta.dx, dBottom: d.delta.dy),
      ),
      h(
        r: out,
        b: out,
        w: corner + 2,
        hgt: corner + 2,
        cursor: SystemMouseCursors.resizeUpLeftDownRight,
        onDrag: (d) => _resizeFloating(dRight: d.delta.dx, dBottom: d.delta.dy),
        child: Align(
          alignment: Alignment.bottomRight,
          child: Icon(
            Icons.drag_handle_rounded,
            size: 11,
            color: AnticColors.textMuted,
          ),
        ),
      ),
    ];
  }
}

class _HeaderIconBtn extends StatelessWidget {
  const _HeaderIconBtn({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            icon,
            size: 15,
            color: active ? AnticColors.emerald : AnticColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _PrimaryTabPill extends StatelessWidget {
  const _PrimaryTabPill({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          color: active
              ? AnticColors.emerald.withValues(alpha: 0.16)
              : Colors.transparent,
          border: Border.all(
            color: active ? AnticColors.emeraldLine : AnticColors.hairline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13.5,
              color: active ? AnticColors.emerald : AnticColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color: active
                    ? AnticColors.textPrimary
                    : AnticColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 1: CHAT INTERFACE (strictly isolated per agent)
// ─────────────────────────────────────────────────────────────────────────────

class _AgentPanelChatTab extends ConsumerStatefulWidget {
  const _AgentPanelChatTab({
    super.key,
    required this.workspaceId,
    required this.agent,
    required this.allAgents,
    required this.isThinking,
    required this.onDelegateToChild,
    required this.onExecutionStatusChanged,
    this.onOpenConfigure,
  });

  final String workspaceId;
  final AgentEntity agent;
  final List<AgentEntity> allAgents;
  final bool isThinking;
  final Future<String> Function({
    required String toAgentId,
    required String prompt,
    String? resumeConversationId,
  }) onDelegateToChild;
  final ValueChanged<AgentStatus> onExecutionStatusChanged;
  final VoidCallback? onOpenConfigure;

  @override
  ConsumerState<_AgentPanelChatTab> createState() => _AgentPanelChatTabState();
}

class _AgentPanelChatTabState extends ConsumerState<_AgentPanelChatTab> {
  static const _uuid = Uuid();
  ConversationFilter _filter = ConversationFilter.mixed;
  bool _showHistory = true;
  bool _narrowHistoryOpen = false;
  bool _showSettingsPopup = false;
  static const double _defaultHistoryWidth = 200.0;
  double _historyWidth = _defaultHistoryWidth;
  String? _activeConvId;
  List<AgentMessage> _messages = const [];
  final ScrollController _messagesScrollCtrl = ScrollController();
  bool _queueExpanded = true;
  // Static across panel navigation so switching to Models & back NEVER kills
  // an in-flight agent chat turn, drops queued messages, or resets its timer.
  static final Map<String, List<({String id, String prompt})>> _queuedByConv = {};
  static final Map<String, String> _streamingTextByConv = {};
  static final Map<String, String> _streamingReasoningByConv = {};
  static final Map<String, String> _streamingMediaStatusByConv = {};
  static final Map<String, String> _streamingMediaPartialByConv = {};
  static final Map<String, DateTime> _thinkingStartedAtByConv = {};
  static final Map<String, CancelToken> _cancelTokensByConv = {};
  static final Map<String, Set<String>> _activeConvsByAgent = {};
  static final Set<String> _drainingConvs = {};
  static final StreamController<String> _streamUpdates =
      StreamController<String>.broadcast();

  bool get _isSending =>
      _activeConvId != null && _cancelTokensByConv.containsKey(_activeConvId);
  bool get _isRemoteConvThinking {
    if (_isSending || _activeConvId == null) return false;
    if (_remoteActiveConvId != _activeConvId) return false;
    if (_streamingText.isNotEmpty || _streamingReasoning.isNotEmpty) {
      return true;
    }
    return _messages.isNotEmpty &&
        _messages.last.role == 'user' &&
        (widget.isThinking || widget.agent.status == AgentStatus.active);
  }
  String get _streamingText =>
      _activeConvId != null ? (_streamingTextByConv[_activeConvId] ?? '') : '';
  String get _streamingReasoning => _activeConvId != null
      ? (_streamingReasoningByConv[_activeConvId] ?? '')
      : '';
  String? get _streamingMediaStatus => _activeConvId != null
      ? _streamingMediaStatusByConv[_activeConvId]
      : null;
  String? get _streamingMediaPartial => _activeConvId != null
      ? _streamingMediaPartialByConv[_activeConvId]
      : null;
  List<({String id, String prompt})> _queueFor(String convId) =>
      _queuedByConv.putIfAbsent(convId, () => <({String id, String prompt})>[]);
  List<({String id, String prompt})> get _queuedMessages =>
      _activeConvId == null ? const [] : (_queuedByConv[_activeConvId!] ?? const []);
  static final Map<String, List<PlaygroundToolExecutionRecord>>
      _liveToolsByConv = {};
  static final Map<String, List<String>> _pendingSteersByConv = {};
  static final Map<String, String> _localTransportErrorByConv = {};
  Map<String, List<PlaygroundToolExecutionRecord>> _turnActivityByMsgId = {};
  final List<PlaygroundAttachment> _stagedAttachments = [];
  Map<String, List<PlaygroundAttachment>> _msgAttachmentsByMsgId = {};
  List<AnticChangeDiff>? _openDiffs;
  String? _focusedDiffId;

  Future<Map<String, List<PlaygroundAttachment>>> _loadMsgAttachments(
    String convId,
  ) async {
    try {
      final raw = await _repo.readStudioPref(
        widget.workspaceId,
        'agent_msg_attachments_$convId',
      );
      if (raw == null || raw.trim().isEmpty) return const {};
      final dec = jsonDecode(raw);
      if (dec is! Map) return const {};
      final out = <String, List<PlaygroundAttachment>>{};
      for (final e in dec.entries) {
        if (e.value is List) {
          out[e.key.toString()] = [
            for (final item in (e.value as List).whereType<Map>())
              PlaygroundAttachment.fromJson(Map<String, dynamic>.from(item)),
          ];
        }
      }
      return out;
    } catch (_) {
      return const {};
    }
  }

  Future<void> _saveMsgAttachments(
    String targetWsId,
    String convId,
    String msgId,
    List<PlaygroundAttachment> attachments,
  ) async {
    if (attachments.isEmpty) return;
    try {
      final raw = await _repo.readStudioPref(
        targetWsId,
        'agent_msg_attachments_$convId',
      );
      final map = <String, dynamic>{};
      if (raw != null && raw.trim().isNotEmpty) {
        final dec = jsonDecode(raw);
        if (dec is Map) {
          map.addAll(Map<String, dynamic>.from(dec));
        }
      }
      map[msgId] = [for (final a in attachments) a.toJson()];
      await _repo.writeStudioPref(
        targetWsId,
        'agent_msg_attachments_$convId',
        jsonEncode(map),
      );
    } catch (_) {}
  }

  void _openDiffViewer(
    List<AnticChangeDiff> diffs, {
    String? focusedDiffId,
  }) {
    if (!mounted || diffs.isEmpty) return;
    setState(() {
      _openDiffs = diffs;
      _focusedDiffId = focusedDiffId;
    });
  }

  Future<Map<String, List<PlaygroundToolExecutionRecord>>> _loadTurnActivity(
    String convId,
  ) async {
    try {
      final raw = await _repo.readStudioPref(
        widget.workspaceId,
        'agent_turn_activity_$convId',
      );
      if (raw == null || raw.trim().isEmpty) return const {};
      final dec = jsonDecode(raw);
      if (dec is! Map) return const {};
      final out = <String, List<PlaygroundToolExecutionRecord>>{};
      for (final e in dec.entries) {
        if (e.value is List) {
          out[e.key.toString()] = [
            for (final item in (e.value as List).whereType<Map>())
              PlaygroundToolExecutionRecord.fromJson(
                Map<String, dynamic>.from(item),
              ),
          ];
        }
      }
      return out;
    } catch (_) {
      return const {};
    }
  }

  Future<void> _saveTurnActivity(
    String targetWsId,
    String convId,
    String msgId,
    List<PlaygroundToolExecutionRecord> records,
  ) async {
    if (records.isEmpty) return;
    try {
      final raw = await _repo.readStudioPref(
        targetWsId,
        'agent_turn_activity_$convId',
      );
      final map = <String, dynamic>{};
      if (raw != null && raw.trim().isNotEmpty) {
        final dec = jsonDecode(raw);
        if (dec is Map) {
          map.addAll(Map<String, dynamic>.from(dec));
        }
      }
      map[msgId] = [for (final r in records) r.toJson()];
      await _repo.writeStudioPref(
        targetWsId,
        'agent_turn_activity_$convId',
        jsonEncode(map),
      );
    } catch (_) {}
  }

  final _draftCtrl = AnticSlashTextEditingController();
  late final FocusNode _draftFocusNode = FocusNode(
    onKeyEvent: (node, event) {
      if (event is KeyDownEvent) {
        if ((event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
            !HardwareKeyboard.instance.isShiftPressed) {
          _sendMessage();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.keyV &&
            (HardwareKeyboard.instance.isControlPressed ||
                HardwareKeyboard.instance.isMetaPressed)) {
          _tryAttachClipboardImage();
          return KeyEventResult.ignored;
        }
      }
      return KeyEventResult.ignored;
    },
  );
  final _searchCtrl = TextEditingController();
  late final AgentRepository _repo;
  late final ChatDraftPersistence _draftStore;
  bool _restoringDraft = false;
  StreamSubscription<String>? _remoteSyncSub;
  StreamSubscription<String>? _streamUpdateSub;
  StreamSubscription<LiveAgentStreamSnapshot>? _remoteStreamDeltaSub;
  Timer? _streamUiThrottle;
  String? _remoteActiveConvId;

  String get _draftScopeKey =>
      'agent_${widget.workspaceId}_${widget.agent.id}_${_activeConvId ?? 'new'}';

  void _onDraftChanged() {
    if (_restoringDraft) return;
    _draftStore.saveDraftDebounced(_draftScopeKey, _draftCtrl.text);
  }

  Future<void> _restoreDraftAndSteersFor(String? convId) async {
    final scopeKey =
        'agent_${widget.workspaceId}_${widget.agent.id}_${convId ?? 'new'}';
    final savedDraft = await _draftStore.loadDraft(scopeKey);
    final savedAtts = await _draftStore.loadAttachments(scopeKey);
    final savedSteers = convId != null
        ? await _draftStore.loadSteers('agent_conv_$convId')
        : const <String>[];
    if (!mounted || _activeConvId != convId) return;
    if (savedDraft.isNotEmpty && _draftCtrl.text.isEmpty) {
      _restoringDraft = true;
      _draftCtrl.text = savedDraft;
      _draftCtrl.selection = TextSelection.collapsed(offset: savedDraft.length);
      _restoringDraft = false;
    }
    if (savedAtts.isNotEmpty && _stagedAttachments.isEmpty) {
      setState(() => _stagedAttachments.addAll(savedAtts));
    }
    if (convId != null && savedSteers.isNotEmpty) {
      final qList = _queuedByConv.putIfAbsent(convId, () => []);
      var added = false;
      for (final s in savedSteers) {
        if (!qList.any((q) => q.prompt == s)) {
          qList.add((id: _uuid.v4(), prompt: s));
          added = true;
        }
      }
      if (added && mounted) setState(() {});
    }
  }

  Future<void> _restoreLastActiveConversation() async {
    if (_activeConvId != null) return;
    final savedConvId = await _draftStore.loadActiveConvId(
      'agent_${widget.workspaceId}_${widget.agent.id}',
    );
    if (!mounted || savedConvId == null || _activeConvId != null) return;
    final res = await _repo.loadResources(widget.agent.id);
    if (!mounted || _activeConvId != null) return;
    if (res.conversations.any((c) => c.id == savedConvId)) {
      await _selectConversation(savedConvId);
    }
  }

  Future<void> _restoreHistoryWidth() async {
    try {
      final raw = await ref
          .read(appPrefsStoreProvider)
          .read('agent_chat_history_width');
      final parsed = double.tryParse((raw ?? '').trim());
      if (mounted && parsed != null && parsed >= 156.0 && parsed <= 420.0) {
        setState(() => _historyWidth = parsed);
      }
    } catch (_) {}
  }

  void _persistHistoryWidth() {
    unawaited(
      ref
          .read(appPrefsStoreProvider)
          .write('agent_chat_history_width', _historyWidth.toStringAsFixed(1)),
    );
  }

  void _persistQueuedAndSteers(String convId) {
    final combined = <String>[
      ...?_pendingSteersByConv[convId],
      ...(_queuedByConv[convId]?.map((q) => q.prompt) ?? const <String>[]),
    ];
    unawaited(_draftStore.saveSteers('agent_conv_$convId', combined));
  }

  List<AgentEntity> get _children => widget.allAgents
      .where((a) => a.parentId == widget.agent.id)
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _repo = ref.read(agentRepositoryProvider);
    _draftStore = ChatDraftPersistence(ref.read(appPrefsStoreProvider));
    _draftCtrl.addListener(_onDraftChanged);
    unawaited(_restoreDraftAndSteersFor(_activeConvId));
    unawaited(_restoreLastActiveConversation());
    unawaited(_restoreHistoryWidth());
    unawaited(_refreshRemoteActiveConv());
    _remoteSyncSub = WorkspaceSyncBus.instance.remoteAppliedStream.listen((wsId) {
      if (!mounted || wsId != widget.workspaceId) return;
      if (_activeConvId != null) {
        _localTransportErrorByConv.remove(_activeConvId);
      }
      unawaited(_reloadActiveConversationLive());
    });
    _streamUpdateSub = _streamUpdates.stream.listen((cid) {
      if (!mounted || cid != _activeConvId) return;
      if (!_cancelTokensByConv.containsKey(cid)) {
        _streamUiThrottle?.cancel();
        _streamUiThrottle = null;
        setState(() {});
        unawaited(_reloadActiveConversationLive());
        _drainNextQueuedFor(cid);
        return;
      }
      // Throttle live-token repaints to ~22 FPS (45ms) so streaming never
      // chokes the 5,300-line panel on Windows Desktop.
      _streamUiThrottle ??= Timer(const Duration(milliseconds: 45), () {
        _streamUiThrottle = null;
        if (mounted) setState(() {});
      });
    });
    _remoteStreamDeltaSub =
        WorkspaceSyncBus.instance.remoteStreamDeltaStream.listen((snap) {
      if (snap.workspaceId != widget.workspaceId ||
          snap.agentId != widget.agent.id) {
        return;
      }
      // Never overwrite local sender's own authoritative streaming buffers.
      if (_cancelTokensByConv.containsKey(snap.conversationId)) return;
      if (snap.done) {
        _streamingReasoningByConv.remove(snap.conversationId);
        _streamingTextByConv.remove(snap.conversationId);
        _liveToolsByConv.remove(snap.conversationId);
        _thinkingStartedAtByConv.remove(snap.conversationId);
        _localTransportErrorByConv.remove(snap.conversationId);
        if (_remoteActiveConvId == snap.conversationId) {
          _remoteActiveConvId = null;
        }
        if (mounted && _activeConvId == snap.conversationId) {
          setState(() {});
          unawaited(_reloadActiveConversationLive());
          _drainNextQueuedFor(snap.conversationId);
        }
      } else {
        _streamingReasoningByConv[snap.conversationId] = snap.reasoning;
        _streamingTextByConv[snap.conversationId] = snap.text;
        if (snap.tools != null) {
          _liveToolsByConv[snap.conversationId] = [
            for (final t in snap.tools!)
              PlaygroundToolExecutionRecord.fromJson(t),
          ];
        }
        _localTransportErrorByConv.remove(snap.conversationId);
        _thinkingStartedAtByConv[snap.conversationId] =
            DateTime.fromMillisecondsSinceEpoch(snap.startedAtMs);
        _remoteActiveConvId = snap.conversationId;
        if (mounted && _activeConvId == snap.conversationId) {
          setState(() {});
        }
      }
    });
  }

  void _drainNextQueuedFor(String convId) {
    final qList = _queuedByConv[convId];
    if (qList == null || qList.isEmpty) return;
    if (_cancelTokensByConv.containsKey(convId)) return;
    if (!_drainingConvs.add(convId)) return;
    final next = qList.removeAt(0);
    _persistQueuedAndSteers(convId);
    if (mounted) setState(() {});
    unawaited(
      Future.microtask(() async {
        try {
          await _sendMessage(
            overridePrompt: next.prompt,
            targetConvId: convId,
          );
        } finally {
          _drainingConvs.remove(convId);
        }
      }),
    );
  }

  Future<void> _refreshRemoteActiveConv() async {
    try {
      final raw = await _repo.readStudioPref(
        widget.workspaceId,
        'agent_active_conv_${widget.agent.id}',
      );
      if (!mounted) return;
      final trimmed = (raw ?? '').trim();
      String? next;
      if (trimmed.isNotEmpty) {
        final sep = trimmed.indexOf('|');
        if (sep > 0) {
          next = trimmed.substring(0, sep);
          final ms = int.tryParse(trimmed.substring(sep + 1));
          if (ms != null && ms > 0) {
            _thinkingStartedAtByConv[next] =
                DateTime.fromMillisecondsSinceEpoch(ms);
          }
        } else {
          next = trimmed;
          _thinkingStartedAtByConv.putIfAbsent(next, DateTime.now);
        }
      }
      if (next != _remoteActiveConvId) {
        setState(() => _remoteActiveConvId = next);
      }
    } catch (_) {}
  }

  Future<void> _reloadActiveConversationLive() async {
    await _refreshRemoteActiveConv();
    if (!mounted) return;
    final convId = _activeConvId;
    if (convId == null) return;
    try {
      final msgs = await _repo.listMessages(convId);
      final activity = await _loadTurnActivity(convId);
      final msgAtts = await _loadMsgAttachments(convId);
      if (!mounted || _activeConvId != convId) return;
      setState(() {
        _messages = msgs;
        _turnActivityByMsgId = activity;
        _msgAttachmentsByMsgId = msgAtts;
      });
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant _AgentPanelChatTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.agent.id != widget.agent.id) {
      // Strict conversation isolation when switching agents (keep background
      // runs and queued messages alive in static maps instead of cancelling them).
      setState(() {
        _activeConvId = null;
        _remoteActiveConvId = null;
        _messages = const [];
        _turnActivityByMsgId = const {};
        _msgAttachmentsByMsgId = const {};
        _stagedAttachments.clear();
        _openDiffs = null;
        _focusedDiffId = null;
        _showSettingsPopup = false;
        _restoringDraft = true;
        _draftCtrl.clear();
        _restoringDraft = false;
      });
      unawaited(_restoreDraftAndSteersFor(null));
      unawaited(_restoreLastActiveConversation());
      unawaited(_refreshRemoteActiveConv());
    } else if (oldWidget.agent.status != widget.agent.status ||
        oldWidget.isThinking != widget.isThinking) {
      unawaited(_reloadActiveConversationLive());
    }
  }

  @override
  void dispose() {
    _streamUiThrottle?.cancel();
    unawaited(_remoteSyncSub?.cancel());
    unawaited(_streamUpdateSub?.cancel());
    unawaited(_remoteStreamDeltaSub?.cancel());
    _draftCtrl.removeListener(_onDraftChanged);
    _draftStore.dispose();
    _messagesScrollCtrl.dispose();
    _draftFocusNode.dispose();
    _draftCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _selectConversation(String id) async {
    final msgs = await _repo.listMessages(id);
    final activity = await _loadTurnActivity(id);
    final msgAtts = await _loadMsgAttachments(id);
    if (!mounted) return;
    setState(() {
      _activeConvId = id;
      _messages = msgs;
      _turnActivityByMsgId = activity;
      _msgAttachmentsByMsgId = msgAtts;
    });
    unawaited(
      _draftStore.saveActiveConvId(
        'agent_${widget.workspaceId}_${widget.agent.id}',
        id,
      ),
    );
    unawaited(_restoreDraftAndSteersFor(id));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _messagesScrollCtrl.hasClients) {
        unawaited(
          AnticKeyboardScrollScope.jumpToTrueEdge(
            _messagesScrollCtrl,
            bottom: true,
          ),
        );
      }
      if (mounted &&
          _activeConvId == id &&
          !_isSending &&
          !_isRemoteConvThinking) {
        _drainNextQueuedFor(id);
      }
    });
  }

  Future<void> _renameAgentConversationDialog(AgentConversation conv) async {
    final ctrl = TextEditingController(text: conv.title);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AnticColors.obsidian,
        title: const Text('Rename Chat', style: TextStyle(fontSize: 15)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
          decoration: const InputDecoration(labelText: 'Chat title'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          AnticButton(
            label: 'Save',
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null && result.trim().isNotEmpty) {
      await _repo.saveConversation(
        AgentConversation(
          id: conv.id,
          agentId: conv.agentId,
          title: result.trim(),
          channel: conv.channel,
          updatedAt: DateTime.now(),
        ),
      );
      ref.invalidate(agentResourcesProvider(widget.agent.id));
    }
  }

  Future<void> _newConversation() async {
    final id = _uuid.v4();
    await _repo.saveConversation(
      AgentConversation(
        id: id,
        agentId: widget.agent.id,
        title: 'New Chat',
        channel: ConversationChannel.human,
        updatedAt: DateTime.now(),
      ),
    );
    ref.invalidate(agentResourcesProvider(widget.agent.id));
    await _selectConversation(id);
  }

  Future<void> _editQueuedAgentMessage(({String id, String prompt}) item) async {
    final ctrl = TextEditingController(text: item.prompt);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AnticColors.obsidian,
        title: const Text('Edit Queued Message', style: TextStyle(fontSize: 15)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          minLines: 1,
          maxLines: 4,
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
          decoration: const InputDecoration(labelText: 'Prompt'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          AnticButton(
            label: 'Save',
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null &&
        result.trim().isNotEmpty &&
        mounted &&
        _activeConvId != null) {
      setState(() {
        final qList = _queueFor(_activeConvId!);
        final idx = qList.indexWhere((q) => q.id == item.id);
        if (idx >= 0) {
          qList[idx] = (id: item.id, prompt: result.trim());
          _persistQueuedAndSteers(_activeConvId!);
        }
      });
    }
  }

  Future<void> _renameConversationById(String convId, String newTitle) async {
    final clean = newTitle.trim();
    if (clean.isEmpty) return;
    final res = await _repo.loadResources(widget.agent.id);
    final existing = res.conversations.where((c) => c.id == convId).firstOrNull;
    if (existing == null) return;
    await _repo.saveConversation(
      AgentConversation(
        id: existing.id,
        agentId: existing.agentId,
        title: clean,
        channel: existing.channel,
        updatedAt: DateTime.now(),
      ),
    );
    ref.invalidate(agentResourcesProvider(widget.agent.id));
  }

  void _stopStreaming() {
    final activeId = _activeConvId;
    if (activeId == null) return;
    final token = _cancelTokensByConv[activeId];
    if (token != null) {
      token.cancel('Stopped by user');
      return;
    }
    if (kIsWeb) {
      unawaited(() async {
        final ws = await ref
            .read(workspaceRepositoryProvider)
            .findById(widget.workspaceId);
        await HostExecutionClient.cancelExecution(
          prefsStore: ref.read(appPrefsStoreProvider),
          workspace: ws,
          workspaceId: widget.workspaceId,
          kind: 'agent',
          conversationId: activeId,
        );
      }());
    }
    // Clear remote/stale thinking indicator when cancelled from another device.
    setState(() => _remoteActiveConvId = null);
    unawaited(
      _repo
          .writeStudioPref(
            widget.workspaceId,
            'agent_active_conv_${widget.agent.id}',
            '',
          )
          .catchError((_) {}),
    );
    widget.onExecutionStatusChanged(AgentStatus.idle);
  }

  Future<void> _sendMessage({
    String? overridePrompt,
    String? targetConvId,
  }) async {
    final text = (overridePrompt ?? _draftCtrl.text).trim();
    final stagedSnapshot = overridePrompt == null
        ? List<PlaygroundAttachment>.from(_stagedAttachments)
        : const <PlaygroundAttachment>[];
    if (text.isEmpty && stagedSnapshot.isEmpty) return;
    final activeUserNameEarly = ref.read(appPrefsProvider).displayName;
    final openingGreeting = _messages.isEmpty
        ? AnticChatWelcomeView.cachedGreetingText(
            cacheKey:
                'ag:${widget.workspaceId}:${widget.agent.id}:${_activeConvId ?? 'new'}',
            userName: activeUserNameEarly,
            subjectName: widget.agent.name,
          )
        : null;
    AnticChatWelcomeView.invalidateCachePrefix(
      'ag:${widget.workspaceId}:${widget.agent.id}:',
    );
    if (overridePrompt == null) {
      _restoringDraft = true;
      _draftCtrl.clear();
      _restoringDraft = false;
      unawaited(_draftStore.clearDraft(_draftScopeKey));
      unawaited(_draftStore.saveAttachments(_draftScopeKey, const []));
      if (_stagedAttachments.isNotEmpty) {
        setState(() => _stagedAttachments.clear());
      }
    }
    // Capture immutable turn context + Riverpod dependencies BEFORE any await
    // so tab switches or unmounting never mutate the wrong agent or throw StateError.
    final targetAgent = widget.agent;
    final targetWsId = widget.workspaceId;
    final allAgentsSnapshot = List<AgentEntity>.from(widget.allAgents);
    final childrenSnapshot = List<AgentEntity>.from(_children);
    final hubSnapshot = ref.read(modelHubControllerProvider(targetWsId));
    final wsRepo = ref.read(workspaceRepositoryProvider);
    final activeUserName = ref.read(appPrefsProvider).displayName;
    final retrievalService = ref.read(conversationRetrievalServiceProvider);
    final gateway = ref.read(modelProviderGatewayProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final prefsStore = ref.read(appPrefsStoreProvider);
    final modelRepo = ref.read(modelRepositoryProvider);
    final modelAcq = ref.read(modelAcquisitionServiceProvider);
    final modelHubCtrl = ref.read(
      modelHubControllerProvider(targetWsId).notifier,
    );
    final speechRepo = ref.read(speechRepositoryProvider);
    final triggerStore = ref.read(agentTriggerStoreProvider);
    final runtimeManager = ref.read(managedRuntimeManagerProvider);
    final workspaceService = ref.read(workspaceServiceProvider);
    final hostPanelSync = ref.read(hostPanelSyncProvider);
    final localHostCtrl = ref.read(localHostControllerProvider.notifier);
    final speechCtrl = ref.read(
      workspaceSpeechControllerProvider(targetWsId).notifier,
    );
    final studioCtrl = ref.read(studioControllerProvider(targetWsId).notifier);
    final usageRepo = ref.read(usageRepositoryProvider);
    final usageService = ref.read(aiUsageServiceProvider);
    final usageRefresh = ref.read(usageRefreshTickProvider.notifier);
    final onStatusCb = widget.onExecutionStatusChanged;
    final onDelegateCb = widget.onDelegateToChild;

    var convId = targetConvId ?? _activeConvId;
    if (convId != null &&
        (_cancelTokensByConv.containsKey(convId) ||
            (_remoteActiveConvId == convId && _isRemoteConvThinking))) {
      // Queue follow-up ONLY for this specific busy conversation.
      setState(() {
        _queueFor(convId!).add((id: _uuid.v4(), prompt: text));
        _persistQueuedAndSteers(convId);
      });
      return;
    }
    // On Flutter Web connected to a Desktop Host (`hostExecution: true`),
    // delegate execution to the Host so agent reasoning & tools run 100%
    // locally on Desktop without ever stopping on browser network drops.
    if (kIsWeb && stagedSnapshot.isEmpty) {
      final ws = await wsRepo.findById(targetWsId).catchError((_) => null);
      if (await HostExecutionClient.supportsHostExecution(
        prefsStore: prefsStore,
        workspace: ws,
      )) {
        try {
          if (convId != null) _localTransportErrorByConv.remove(convId);
          final res = await HostExecutionClient.submitAgentTurn(
            prefsStore: prefsStore,
            workspace: ws,
            workspaceId: targetWsId,
            payload: {
              'agentId': targetAgent.id,
              'conversationId': ?convId,
              'prompt': text,
              'userName': activeUserName,
            },
          );
          final hostConvId = (res['conversationId']?.toString() ?? '').trim();
          final effectiveId = hostConvId.isNotEmpty ? hostConvId : convId;
          if (effectiveId != null) {
            _remoteActiveConvId = effectiveId;
            _thinkingStartedAtByConv[effectiveId] = DateTime.now();
            if (mounted && widget.agent.id == targetAgent.id) {
              setState(() => _activeConvId = effectiveId);
              unawaited(_reloadActiveConversationLive());
            }
          }
          return;
        } catch (e) {
          if (ModelProviderGateway.isTransientClientTransportError(e)) {
            if (convId != null) {
              _localTransportErrorByConv[convId] =
                  'Connection to host interrupted — waiting to reconnect…';
            }
            if (mounted) setState(() {});
            return;
          }
        }
      }
    }

    if (convId == null) {
      convId = _uuid.v4();
      await _repo.saveConversation(
        AgentConversation(
          id: convId,
          agentId: targetAgent.id,
          title: 'New Chat',
          channel: ConversationChannel.human,
          updatedAt: DateTime.now(),
        ),
      );
      if (mounted && widget.agent.id == targetAgent.id) {
        _activeConvId = convId;
      }
    }
    final userMsgId = _uuid.v4();
    await _repo.addMessage(
      AgentMessage(
        id: userMsgId,
        conversationId: convId,
        role: 'user',
        content: text,
        createdAt: DateTime.now(),
      ),
    );
    if (stagedSnapshot.isNotEmpty) {
      await _saveMsgAttachments(targetWsId, convId, userMsgId, stagedSnapshot);
    }
    if (mounted) {
      ref.invalidate(agentResourcesProvider(targetAgent.id));
      if (_activeConvId == convId && widget.agent.id == targetAgent.id) {
        await _selectConversation(convId);
      }
    }

    final cancelToken = CancelToken();
    _cancelTokensByConv[convId] = cancelToken;
    _activeConvsByAgent.putIfAbsent(targetAgent.id, () => <String>{}).add(convId);
    final startedAt = DateTime.now();
    _localTransportErrorByConv.remove(convId);
    _streamingTextByConv[convId] = '';
    _streamingReasoningByConv[convId] = '';
    _liveToolsByConv[convId] = const [];
    _thinkingStartedAtByConv[convId] = startedAt;
    if (mounted) {
      setState(() => _showSettingsPopup = false);
    }
    final startedAtMs = startedAt.millisecondsSinceEpoch;
    var lastRelayAt = DateTime.fromMillisecondsSinceEpoch(0);
    void relayLiveStream({bool done = false, bool force = false}) {
      final now = DateTime.now();
      if (!done &&
          !force &&
          now.difference(lastRelayAt).inMilliseconds < 120) {
        return;
      }
      lastRelayAt = now;
      final liveTools = _liveToolsByConv[convId];
      WorkspaceSyncBus.instance.emitLocalStreamDelta(
        LiveAgentStreamSnapshot(
          workspaceId: targetWsId,
          agentId: targetAgent.id,
          conversationId: convId!,
          reasoning: _streamingReasoningByConv[convId] ?? '',
          text: _streamingTextByConv[convId] ?? '',
          startedAtMs: startedAtMs,
          done: done,
          tools: liveTools == null || liveTools.isEmpty
              ? null
              : [for (final r in liveTools) r.toJson()],
        ),
      );
    }

    relayLiveStream(force: true);
    unawaited(
      _repo
          .writeStudioPref(
            targetWsId,
            'agent_active_conv_${targetAgent.id}',
            '$convId|$startedAtMs',
          )
          .catchError((_) {}),
    );
    onStatusCb(AgentStatus.active);
    var failed = false;
    final events = <String>['Received manual chat prompt'];
    String? usedModelRef;
    var execStatus = ExecutionStatus.completed;
    String? execError;
    PlaygroundToolExecutor? computerExecutor;

    try {
      final res = await _repo.loadResources(targetAgent.id);
      if (!res.permissions.allowManualExecution) {
        execStatus = ExecutionStatus.blocked;
        events.add('Blocked: Manual execution disabled in Permissions');
        throw Exception(
          'Execution blocked by Permissions: "Manual execution (Chat)" is disabled for ${targetAgent.name}.',
        );
      }

      final hub = mounted
          ? ref.read(modelHubControllerProvider(targetWsId))
          : hubSnapshot;
      final matchedModel = (res.brain.primaryModelId != null
              ? hub.models
                  .where((m) => m.id == res.brain.primaryModelId)
                  .firstOrNull
              : null) ??
          hub.models
              .where(
                (m) =>
                    m.modelIdentifier == res.brain.modelName ||
                    m.name == res.brain.modelName,
              )
              .firstOrNull;
      final provider = matchedModel?.providerConnectionId == null
          ? null
          : hub.providers
              .where((p) => p.id == matchedModel!.providerConnectionId)
              .firstOrNull;

      if (matchedModel == null || provider == null) {
        execStatus = ExecutionStatus.failed;
        events.add('No connected workspace provider for "${res.brain.modelName}"');
        throw Exception(
          'Unable to process message: no connected provider found for '
          '"${res.brain.modelName}". Add a provider in Models → Providers and '
          'assign a registered model in Edit → Models.',
        );
      }

      usedModelRef = matchedModel.modelIdentifier;
      // Immediately name default-titled ("New Chat") conversations from the
      // user's first prompt BEFORE starting a potentially long multi-step turn
      // so the sidebar reflects the real topic right away.
      final initialConv = res.conversations
          .where((c) => c.id == convId)
          .firstOrNull;
      if (initialConv != null &&
          ChatTitleGenerator.isDefaultTitle(initialConv.title) &&
          text.length >= 3) {
        try {
          final earlyTitle = await ChatTitleGenerator.generate(
            gateway: gateway,
            provider: provider,
            model: matchedModel,
            recentMessages: [(role: 'user', content: text)],
          ).timeout(const Duration(seconds: 15), onTimeout: () => null);
          if (earlyTitle != null && earlyTitle.trim().isNotEmpty) {
            if (mounted) {
              await _renameConversationById(convId, earlyTitle);
            } else {
              await _repo.saveConversation(
                AgentConversation(
                  id: initialConv.id,
                  agentId: initialConv.agentId,
                  title: earlyTitle.trim(),
                  channel: initialConv.channel,
                  updatedAt: DateTime.now(),
                ),
              );
            }
          }
        } catch (_) {}
      }
      final reasoningOpts = _reasoningOptionsForModel(
        matchedModel.modelIdentifier,
      );
      final reasoningEffort = reasoningOpts.contains(res.brain.reasoningMode)
          ? res.brain.reasoningMode
          : (reasoningOpts.contains('Medium')
              ? 'Medium'
              : (reasoningOpts.contains('Standard')
                  ? 'Standard'
                  : (reasoningOpts.isNotEmpty ? reasoningOpts.first : '')));
      final reasoningCfg = AnticReasoningConfig(
        enabled: reasoningEffort.isNotEmpty && reasoningEffort != 'Off',
        effort: reasoningEffort,
      );

      final convMessages = await _repo.listMessages(convId);
      final convAttachments = await _loadMsgAttachments(convId);
      final mentionRefs = <AnticChatMentionRef>[
        for (final a in allAgentsSnapshot)
          AnticChatMentionRef(
            slug: AnticSlashCommandExpander.slugify(a.name),
            kind: 'Agent',
            label: a.name,
            summary:
                'id=${a.id}, type=${a.type.name}${a.description?.isNotEmpty == true ? ', ${a.description}' : ''}',
          ),
        for (final m in hub.models)
          AnticChatMentionRef(
            slug: AnticSlashCommandExpander.slugify(m.name),
            kind: 'Model',
            label: m.name,
            summary: '${m.modelIdentifier} (${m.category.wireName})',
          ),
        for (final k in res.knowledgeFiles)
          AnticChatMentionRef(
            slug: AnticSlashCommandExpander.slugify(k.name),
            kind: 'Knowledge',
            label: k.name,
            summary: k.contentExcerpt.length > 400
                ? '${k.contentExcerpt.substring(0, 400)}…'
                : k.contentExcerpt,
          ),
        for (final mcp in res.mcpServers)
          AnticChatMentionRef(
            slug: AnticSlashCommandExpander.slugify(mcp.name),
            kind: 'MCP',
            label: mcp.name,
            summary: '${mcp.endpoint} (${mcp.transport}, enabled=${mcp.enabled})',
          ),
      ];
      final nonErrorMsgs = convMessages.where((m) => m.role != 'error').toList();
      final interactionMessages = <AnticInteractionMessage>[
        if (nonErrorMsgs.length == 1 &&
            openingGreeting != null &&
            openingGreeting.trim().isNotEmpty)
          AnticInteractionMessage.agent(openingGreeting.trim()),
      ];
      for (final m in nonErrorMsgs) {
        if (m.role == 'assistant') {
          interactionMessages.add(AnticInteractionMessage.agent(m.content));
          continue;
        }
        final expanded = AnticSlashCommandExpander.expandForModel(
          m.content,
          skills: res.skills,
          mentions: mentionRefs,
        );
        final atts = convAttachments[m.id] ?? const <PlaygroundAttachment>[];
        if (atts.isEmpty) {
          interactionMessages.add(AnticInteractionMessage.human(expanded));
          continue;
        }
        final parts = await AttachmentProcessor.buildContentParts(
          promptText: expanded.trim().isNotEmpty
              ? expanded
              : 'Inspect the attached file(s).',
          attachments: atts,
        );
        interactionMessages.add(
          AnticInteractionMessage(role: AnticMessageRole.human, parts: parts),
        );
      }

      final fallbackModel = (res.brain.fallbackModelId != null
              ? hub.models
                  .where((m) => m.id == res.brain.fallbackModelId)
                  .firstOrNull
              : null) ??
          (res.brain.fallbackModel.isNotEmpty
              ? hub.models
                  .where(
                    (m) =>
                        m.modelIdentifier == res.brain.fallbackModel ||
                        m.name == res.brain.fallbackModel,
                  )
                  .firstOrNull
              : null);
      final fallbackProvider = fallbackModel?.providerConnectionId == null
          ? null
          : hub.providers
              .where((p) => p.id == fallbackModel!.providerConnectionId)
              .firstOrNull;

      String wsRoot = !kIsWeb ? Directory.current.path : '';
      String wsName = '';
      final ws = await wsRepo.findById(targetWsId).catchError((_) => null);
      if (ws != null) {
        wsName = ws.name.trim();
        if (ws.deployment == DeploymentType.local &&
            ws.location.trim().isNotEmpty) {
          wsRoot = ws.location.trim();
        }
      }

      computerExecutor = PlaygroundToolExecutor(
        workspaceId: targetWsId,
        workspaceRootPath: wsRoot,
        retrievalService: retrievalService,
        onSetConversationTitle: (newTitle) =>
            _renameConversationById(convId!, newTitle),
        remoteHostResolver: kIsWeb
            ? () async {
                final origin = hostPanelSync.isActive
                    ? hostPanelSync.serverRoot
                    : (ws != null && ws.location.trim().isNotEmpty
                        ? (Uri.tryParse(ws.location.trim())?.origin ?? '')
                        : '');
                if (origin.isEmpty) return null;
                final tok = await RemoteProxyResolver.resolveAuthToken(
                  prefsStore: prefsStore,
                  workspace: ws,
                  serverOrigin: origin,
                );
                return (origin: origin, token: tok);
              }
            : null,
      );

      Future<void> approvalQueue = Future<void>.value();
      Future<bool> promptApproval(ToolApprovalRequest req) {
        final completer = Completer<bool>();
        approvalQueue = approvalQueue.catchError((_) {}).then((_) async {
          if (!mounted) {
            if (!completer.isCompleted) completer.complete(false);
            return;
          }
          try {
            // Clear active SelectionArea / TextField focus before opening the
            // modal route so Flutter Web never hits a null RenderBox during
            // pointer hit-testing over the dialog barrier.
            FocusManager.instance.primaryFocus?.unfocus();
            final approved = await showDialog<bool>(
              context: context,
              useRootNavigator: true,
              barrierDismissible: false,
              builder: (ctx) => AlertDialog(
                backgroundColor: AnticColors.obsidian,
                title: Text(
                  req.summary,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.textPrimary,
                  ),
                ),
                content: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: SingleChildScrollView(
                    child: Text(
                      '${targetAgent.name} wants to run "${req.toolName}":\n\n${req.detail}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AnticColors.textSecondary,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () =>
                        Navigator.of(ctx, rootNavigator: true).pop(false),
                    child: const Text('Deny'),
                  ),
                  AnticButton(
                    label: 'Approve',
                    onPressed: () =>
                        Navigator.of(ctx, rootNavigator: true).pop(true),
                  ),
                ],
              ),
            );
            if (!completer.isCompleted) completer.complete(approved ?? false);
          } catch (_) {
            if (!completer.isCompleted) completer.complete(false);
          }
        });
        return completer.future;
      }

      final mcpClient = McpClientService(
        Dio(),
        targetResolver: (rawUrl) async {
          final origin = ws != null && ws.location.trim().isNotEmpty
              ? (Uri.tryParse(ws.location.trim())?.origin ?? '')
              : '';
          final isRemoteWs = ws != null && ws.isRemote;
          final preferLocal = await RemoteProxyResolver.preferLocalDeviceRuntime(
            prefsStore: prefsStore,
            workspaceId: targetWsId,
            isRemoteWorkspace: isRemoteWs,
          );
          final customRemote = (!isRemoteWs && !preferLocal)
              ? await RemoteProxyResolver.readCustomRemoteHost(
                  prefsStore: prefsStore,
                  workspaceId: targetWsId,
                )
              : (origin: '', token: '');
          final tok = customRemote.token.isNotEmpty
              ? customRemote.token
              : await RemoteProxyResolver.resolveAuthToken(
                  prefsStore: prefsStore,
                  workspace: ws,
                  serverOrigin:
                      customRemote.origin.isNotEmpty ? customRemote.origin : origin,
                );
          final resolved = RemoteProxyResolver.resolveUrl(
            rawUrl,
            workspace: ws,
            authToken: tok,
            preferLocalDevice: preferLocal,
            customRemoteOrigin: customRemote.origin,
          );
          return (url: resolved.endpointUrl, headers: resolved.headers);
        },
      );
      final platformBridge = AnticPlatformToolBridge(
        workspaceId: targetWsId,
        activeAgentId: targetAgent.id,
        agentRepo: _repo,
        modelRepo: modelRepo,
        speechRepo: speechRepo,
        workspaceRepo: wsRepo,
        prefsStore: prefsStore,
        triggerStore: triggerStore,
        runtimeManager: runtimeManager,
        runtimeProvisioner: ref.read(hostRuntimeProvisionerProvider),
        modelGateway: gateway,
        modelAcquisition: modelAcq,
        mcpClient: mcpClient,
        workspaceService: workspaceService,
        hostPanelSync: hostPanelSync,
        localHostController: localHostCtrl,
        speechController: speechCtrl,
        usageRepo: usageRepo,
        usageService: usageService,
        onGenerateMedia: ws == null
            ? null
            : ({
                required modelId,
                required prompt,
                negativePrompt,
                width,
                height,
                task = MediaGenerationTask.textToImage,
                steps,
                cfgScale,
                seed,
                batchSize,
                denoiseStrength,
                durationSeconds,
                fps,
                inputImagePath,
                backend,
                endpointUrl,
                checkpointName,
              }) {
                final targetM = hub.models
                    .where((m) => m.id == modelId)
                    .firstOrNull;
                final resolvedEndpoint =
                    (endpointUrl != null && endpointUrl.trim().isNotEmpty)
                        ? endpointUrl.trim()
                        : (targetM?.providerConnectionId != null
                              ? (hub.providers
                                        .where(
                                          (p) =>
                                              p.id ==
                                              targetM!.providerConnectionId,
                                        )
                                        .firstOrNull
                                        ?.endpointUrl ??
                                    'http://127.0.0.1:18420')
                              : 'http://127.0.0.1:18420');
                return modelHubCtrl.generateMedia(
                  workspace: ws,
                  modelId: modelId,
                  request: MediaGenerationRequest(
                    endpointUrl: resolvedEndpoint,
                    checkpointName:
                        (checkpointName != null &&
                            checkpointName.trim().isNotEmpty)
                        ? checkpointName.trim()
                        : (targetM?.localPath.isNotEmpty == true
                              ? targetM!.localPath
                              : (targetM?.modelIdentifier ?? modelId)),
                    prompt: prompt,
                    negativePrompt: negativePrompt ?? '',
                    task: task,
                    backend:
                        backend ??
                        MediaGenerationBackendKind.anticManagedDiffusers,
                    width: width ?? 1024,
                    height: height ?? 1024,
                    steps: steps ?? 20,
                    cfgScale: cfgScale ?? 7.0,
                    seed: seed,
                    batchSize: batchSize ?? 1,
                    denoiseStrength: denoiseStrength ?? 0.75,
                    durationSeconds: durationSeconds ?? 2,
                    fps: fps ?? 8,
                    inputImagePath: inputImagePath,
                  ),
                );
              },
        onMutated: (area, {agentId}) {
          // Never gate sync/reload on widget `mounted` — docking/undocking or
          // switching views mid-turn must still propagate live edits everywhere.
          if (area == 'agents' || area == 'agent_resources') {
            unawaited(studioCtrl.reloadLocal());
            try {
              if (agentId != null) {
                container.invalidate(agentResourcesProvider(agentId));
              }
              container.invalidate(agentResourcesProvider(targetAgent.id));
            } catch (_) {}
          } else if (area == 'models' || area == 'playground_policy') {
            WorkspaceSyncBus.instance.notifyRemoteApplied(targetWsId);
          } else if (area == 'speech') {
            WorkspaceSyncBus.instance.notifyRemoteApplied(targetWsId);
          } else if (area == 'usage') {
            usageRefresh.bump();
            WorkspaceSyncBus.instance.notifyRemoteApplied(targetWsId);
          } else if (area == 'app_prefs') {
            WorkspaceSyncBus.instance.emitHostPrefsChanged();
            WorkspaceSyncBus.instance.notifyRemoteHostPrefsApplied();
          } else if (area == 'workspace') {
            try {
              container.invalidate(openedWorkspaceProvider(targetWsId));
              container.invalidate(workspaceListControllerProvider);
            } catch (_) {}
            WorkspaceSyncBus.instance.emitHostWorkspacesChanged();
          }
        },
      );
      final execLayer = AgentExecutionLayer(
        gateway: gateway,
        toolExecutor: BuiltinAgentToolExecutor(_repo),
        repo: _repo,
      );
      final currentConvTitle = res.conversations
              .where((c) => c.id == convId)
              .firstOrNull
              ?.title ??
          '${targetAgent.name} Chat';
      final turn = await execLayer.runTurn(
        agent: targetAgent,
        model: matchedModel,
        provider: provider,
        fallbackModel: fallbackModel,
        fallbackProvider: fallbackProvider,
        resources: res,
        initialMessages: interactionMessages,
        reasoning: reasoningCfg,
        stream: true,
        mcpClient: mcpClient,
        cancelToken: cancelToken,
        platformBridge: platformBridge,
        usageService: usageService,
        taskId: convId,
        taskTitle: currentConvTitle,
        taskCategory: 'agent_chat',
        availableModels: hub.models,
        availableProviders: hub.providers,
        onStreamEvent: (ev) {
          if (cancelToken.isCancelled) return;
          if (ev.type == AnticStreamEventType.reasoningReset) {
            _streamingReasoningByConv[convId!] = '';
            _thinkingStartedAtByConv[convId] = DateTime.now();
            _streamUpdates.add(convId);
            relayLiveStream();
            return;
          }
          if (ev.type == AnticStreamEventType.mediaGenerating) {
            _streamingMediaStatusByConv[convId!] =
                ev.text.isNotEmpty ? ev.text : 'Generating image…';
            if (ev.mediaImage?.base64Data != null &&
                ev.mediaImage!.base64Data!.isNotEmpty) {
              _streamingMediaPartialByConv[convId] = ev.mediaImage!.base64Data!;
            }
            _streamUpdates.add(convId);
            return;
          }
          if (ev.type == AnticStreamEventType.mediaGenerated) {
            _streamingMediaStatusByConv.remove(convId);
            _streamingMediaPartialByConv.remove(convId);
            _streamUpdates.add(convId!);
            return;
          }
          if (ev.text.isEmpty) return;
          if (ev.type == AnticStreamEventType.reasoningDelta) {
            _streamingReasoningByConv[convId!] =
                (_streamingReasoningByConv[convId] ?? '') + ev.text;
            _streamUpdates.add(convId);
            relayLiveStream();
          } else if (ev.type == AnticStreamEventType.textDelta) {
            _streamingTextByConv[convId!] =
                (_streamingTextByConv[convId] ?? '') + ev.text;
            _streamUpdates.add(convId);
            relayLiveStream();
          }
        },
        onToolTimelineUpdate: (records) {
          if (cancelToken.isCancelled) return;
          _liveToolsByConv[convId!] = records;
          // Clear intermediate tool-turn chatter so narration never piles up
          // across multi-step tool rounds into broken markdown fences.
          _streamingTextByConv[convId] = '';
          _streamUpdates.add(convId);
        },
        drainSteeredMessages: () async {
          final pending = _pendingSteersByConv.remove(convId);
          if (pending == null || pending.isEmpty) return const <String>[];
          _streamingTextByConv[convId!] = '';
          _streamUpdates.add(convId);
          return pending
              .map(
                (raw) => AnticSlashCommandExpander.expandForModel(
                  raw,
                  skills: res.skills,
                  mentions: mentionRefs,
                ),
              )
              .toList(growable: false);
        },
        computerExecutor: computerExecutor,
        onComputerApprovalRequired: promptApproval,
        approvalService: ref.read(pendingApprovalServiceProvider),
        workspaceRootPath: wsRoot,
        userName: activeUserName,
        workspaceName: wsName,
        childAgents: childrenSnapshot,
        workspaceAgents: allAgentsSnapshot,
        onDelegateToChild: ({required toAgentId, required prompt}) =>
            onDelegateCb(toAgentId: toAgentId, prompt: prompt),
      );
      events.addAll(turn.timelineEvents);

      final rawReply = turn.finalResponse.text;
      final reasoning = turn.finalResponse.reasoningText.trim();
      final reply = reasoning.isNotEmpty && !rawReply.contains('<think>')
          ? '<think>$reasoning</think>\n$rawReply'
          : rawReply;
      if (reply.isEmpty) {
        execStatus = ExecutionStatus.failed;
        events.add('Model returned an empty response');
        throw Exception(
          'Model "${matchedModel.name}" returned an empty response.',
        );
      }

      final assistantMsgId = _uuid.v4();
      await _repo.addMessage(
        AgentMessage(
          id: assistantMsgId,
          conversationId: convId,
          role: 'assistant',
          content: reply,
          createdAt: DateTime.now(),
        ),
      );
      if (turn.recordedUsageIds.isNotEmpty) {
        await usageService.linkRecordsToMessage(
          recordIds: turn.recordedUsageIds,
          messageId: assistantMsgId,
          taskTitle: currentConvTitle,
        );
        try {
          usageRefresh.bump();
        } catch (_) {}
      }
      unawaited(
        speechCtrl.notifyVoiceAssistantTurnComplete(
          targetKey: 'agent:${targetAgent.id}',
          messageId: assistantMsgId,
          text: reply,
          agentId: targetAgent.id,
        ),
      );
      if (turn.toolRecords.isNotEmpty) {
        await _saveTurnActivity(targetWsId, convId, assistantMsgId, turn.toolRecords);
      }
      _liveToolsByConv.remove(convId);
      if (mounted) {
        ref.invalidate(agentResourcesProvider(targetAgent.id));
        ref.invalidate(
          agentTriggersProvider((
            workspaceId: targetWsId,
            agentId: targetAgent.id,
          )),
        );
      }
      if (mounted &&
          widget.agent.id == targetAgent.id &&
          _activeConvId == convId) {
        await _selectConversation(convId);
      }

      // Generate concise 2–5 word AI title once after the first reply,
      // identically to Model Playground (shared ChatTitleGenerator).
      // Runs even if the user switched to Edit tab / another agent mid-turn
      // so the conversation is NEVER stuck on "New Chat".
      final freshRes = await _repo.loadResources(targetAgent.id);
      final currentConv = freshRes.conversations
          .where((c) => c.id == convId)
          .firstOrNull;
      if (currentConv != null &&
          ChatTitleGenerator.isDefaultTitle(currentConv.title) &&
          text.length >= 3 &&
          reply.isNotEmpty) {
        final targetConvId = convId;
        final recentSnapshot = <({String role, String content})>[
          (role: 'user', content: text),
          (role: 'assistant', content: reply),
        ];
        try {
          final generated = await ChatTitleGenerator.generate(
            gateway: gateway,
            provider: provider,
            model: matchedModel,
            recentMessages: recentSnapshot,
          ).timeout(const Duration(seconds: 30), onTimeout: () => null);
          if (generated != null && generated.trim().isNotEmpty) {
            if (mounted) {
              await _renameConversationById(targetConvId, generated);
            } else {
              await _repo.saveConversation(
                AgentConversation(
                  id: currentConv.id,
                  agentId: currentConv.agentId,
                  title: generated.trim(),
                  channel: currentConv.channel,
                  updatedAt: DateTime.now(),
                ),
              );
            }
          }
        } catch (_) {}
      }
    } catch (e) {
      final partialText = (_streamingTextByConv[convId] ?? '').trim();
      final partialReason = (_streamingReasoningByConv[convId] ?? '').trim();
      final partialCombined = partialReason.isNotEmpty
          ? (partialText.isNotEmpty
                ? '<think>$partialReason</think>\n$partialText'
                : '<think>$partialReason</think>')
          : partialText;
      if (partialCombined.isNotEmpty) {
        await _repo.addMessage(
          AgentMessage(
            id: _uuid.v4(),
            conversationId: convId,
            role: 'assistant',
            content: partialCombined,
            createdAt: DateTime.now(),
          ),
        );
        if (mounted) {
          ref.invalidate(agentResourcesProvider(targetAgent.id));
          if (widget.agent.id == targetAgent.id && _activeConvId == convId) {
            await _selectConversation(convId);
          }
        }
      }
      if (cancelToken.isCancelled) {
        events.add('Cancelled by user');
      } else if (kIsWeb &&
          ModelProviderGateway.isTransientClientTransportError(e)) {
        // Transient browser/Cloudflare drop MUST NEVER write `role: 'error'`
        // into the shared DB or put Desktop's agent into Error status.
        final errText = e.toString().replaceFirst('Exception: ', '');
        events.add('Transient browser connection drop: $errText');
        _localTransportErrorByConv[convId] =
            'Browser connection interrupted ($errText) — waiting to reconnect without affecting local Host.';
        if (mounted) setState(() {});
      } else {
        failed = true;
        if (execStatus == ExecutionStatus.completed) {
          execStatus = ExecutionStatus.failed;
        }
        final errText = e.toString().replaceFirst('Exception: ', '');
        execError = errText;
        events.add('Error: $errText');
        await _repo.addMessage(
          AgentMessage(
            id: _uuid.v4(),
            conversationId: convId,
            role: 'error',
            content: errText,
            createdAt: DateTime.now().add(const Duration(milliseconds: 1)),
          ),
        );
        if (mounted) {
          ref.invalidate(agentResourcesProvider(targetAgent.id));
          if (widget.agent.id == targetAgent.id && _activeConvId == convId) {
            await _selectConversation(convId);
          }
        }
      }
    } finally {
      computerExecutor?.disposeAllProcesses();
      if (_cancelTokensByConv[convId] == cancelToken) {
        _cancelTokensByConv.remove(convId);
      }
      final agentConvs = _activeConvsByAgent[targetAgent.id];
      agentConvs?.remove(convId);
      final agentIdleNow = agentConvs == null || agentConvs.isEmpty;
      if (agentIdleNow) {
        _activeConvsByAgent.remove(targetAgent.id);
      }
      _streamingTextByConv.remove(convId);
      _streamingReasoningByConv.remove(convId);
      _streamingMediaStatusByConv.remove(convId);
      _streamingMediaPartialByConv.remove(convId);
      _liveToolsByConv.remove(convId);
      _thinkingStartedAtByConv.remove(convId);
      relayLiveStream(done: true);
      if (mounted) {
        setState(() {});
      }
      final finishedAt = DateTime.now();
      try {
        await _repo.saveExecutionLog(
          AgentExecutionLog(
            id: _uuid.v4(),
            agentId: targetAgent.id,
            workspaceId: targetWsId,
            executionType: ExecutionType.humanChat,
            status: execStatus,
            summary: text.length > 64 ? '${text.substring(0, 64)}…' : text,
            startedAt: startedAt,
            completedAt: finishedAt,
            durationMs: finishedAt.difference(startedAt).inMilliseconds,
            modelRef: usedModelRef,
            errorDetail: execError,
            eventsJson: jsonEncode(events),
          ),
        );
      } catch (_) {}
      if (agentIdleNow) {
        try {
          await _repo.writeStudioPref(
            targetWsId,
            'agent_active_conv_${targetAgent.id}',
            '',
          );
        } catch (_) {}
      }
      if (mounted) {
        ref.invalidate(agentResourcesProvider(targetAgent.id));
        ref.invalidate(
          agentTriggersProvider((
            workspaceId: targetWsId,
            agentId: targetAgent.id,
          )),
        );
      }
      if (agentIdleNow) {
        final finalStatus = failed ? AgentStatus.error : AgentStatus.idle;
        try {
          onStatusCb(finalStatus);
        } catch (_) {
          try {
            final fresh = await _repo.findById(targetAgent.id);
            if (fresh != null) {
              await _repo.saveAgent(fresh.copyWith(status: finalStatus));
            }
          } catch (_) {}
        }
      }
      // Emit once AFTER cleanup so mounted or newly-mounted listeners reload
      // and drain at most one queued message (guarded by _drainingConvs).
      _streamUpdates.add(convId);
      if (mounted && widget.agent.id == targetAgent.id) {
        _drainNextQueuedFor(convId);
      }
    }
  }

  Future<void> _tryAttachClipboardImage() async {
    if (kIsWeb) return;
    final path = await ClipboardImageService.readImageToTempFile();
    if (path == null || !mounted) return;
    try {
      final att = await AttachmentProcessor.processFile(filePath: path);
      if (!mounted) return;
      setState(() => _stagedAttachments.add(att));
      unawaited(_draftStore.saveAttachments(_draftScopeKey, _stagedAttachments));
    } catch (e) {
      if (mounted) AnticToast.showError(context, '$e', title: 'Attachment');
    }
  }

  Future<void> _attachFolderReference() async {
    final ws = await ref
        .read(workspaceRepositoryProvider)
        .findById(widget.workspaceId)
        .catchError((_) => null);
    final hostSync = ref.read(hostPanelSyncProvider);
    final prefsStore = ref.read(appPrefsStoreProvider);
    final origin = hostSync.isActive
        ? hostSync.serverRoot
        : (ws != null ? (Uri.tryParse(ws.location.trim())?.origin ?? '') : '');
    final tok = await RemoteProxyResolver.resolveAuthToken(
      prefsStore: prefsStore,
      workspace: ws,
      serverOrigin: origin,
    );
    if (!mounted) return;
    final picked = await showAnticFolderContextPicker(
      context: context,
      filePicker: ref.read(nativeFilePickerProvider),
      hostOrigin: origin,
      authToken: tok,
    );
    if (picked == null || !mounted) return;
    await _repo.saveKnowledgeFile(
      AgentKnowledgeFile(
        id: _uuid.v4(),
        agentId: widget.agent.id,
        name: '${picked.name}/',
        sourceType: 'Folder',
        sizeLabel: '${picked.summary.length} chars',
        indexed: true,
        filePath: picked.path,
        contentExcerpt: picked.summary,
      ),
    );
    if (!mounted) return;
    ref.invalidate(agentResourcesProvider(widget.agent.id));
    final prefix = _draftCtrl.text.trim();
    final tag = '[Folder: ${picked.name}]';
    _draftCtrl.text = prefix.isEmpty ? '$tag ' : '$prefix $tag ';
  }

  Future<void> _attachWebReference() async {
    final ws = await ref
        .read(workspaceRepositoryProvider)
        .findById(widget.workspaceId)
        .catchError((_) => null);
    final hostSync = ref.read(hostPanelSyncProvider);
    final prefsStore = ref.read(appPrefsStoreProvider);
    final origin = hostSync.isActive
        ? hostSync.serverRoot
        : (ws != null ? (Uri.tryParse(ws.location.trim())?.origin ?? '') : '');
    final tok = await RemoteProxyResolver.resolveAuthToken(
      prefsStore: prefsStore,
      workspace: ws,
      serverOrigin: origin,
    );
    if (!mounted) return;
    final res = await showAnticWebContextDialog(
      context: context,
      hostOrigin: origin,
      authToken: tok,
    );
    if (res == null || !mounted) return;
    if (res.insertWebCommand) {
      final cur = _draftCtrl.text;
      final sep = cur.isNotEmpty && !cur.endsWith(' ') ? ' ' : '';
      final next = '$cur$sep/web ';
      _draftCtrl.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
      _draftFocusNode.requestFocus();
      return;
    }
    await _repo.saveKnowledgeFile(
      AgentKnowledgeFile(
        id: _uuid.v4(),
        agentId: widget.agent.id,
        name: res.title.isNotEmpty ? res.title : res.url,
        sourceType: 'Web',
        sizeLabel: '${res.text.length} chars',
        indexed: true,
        filePath: res.url,
        contentExcerpt: 'URL: ${res.url}\n\n${res.text}',
      ),
    );
    if (!mounted) return;
    ref.invalidate(agentResourcesProvider(widget.agent.id));
    final prefix = _draftCtrl.text.trim();
    final tag = '[Web: ${res.title.isNotEmpty ? res.title : res.url}]';
    _draftCtrl.text = prefix.isEmpty ? '$tag ' : '$prefix $tag ';
  }

  Future<void> _attachReference() async {
    final files = await ref
        .read(nativeFilePickerProvider)
        .pickFiles(allowMultiple: true);
    if (files.isEmpty || !mounted) return;
    final agentId = widget.agent.id;
    final added = <PlaygroundAttachment>[];
    for (final f in files) {
      PlaygroundAttachment? att;
      try {
        att = await AttachmentProcessor.processFile(
          filePath: f.path,
          bytes: f.bytes,
          fileName: f.name,
        );
        added.add(att);
      } catch (_) {}
      if (att == null || att.kind != PlaygroundAttachmentKind.image) {
        final result = await KnowledgeIndexer.indexFile(
          f.path,
          bytes: f.bytes,
          fileName: f.name,
        );
        if (!mounted) return;
        await _repo.saveKnowledgeFile(
          AgentKnowledgeFile(
            id: _uuid.v4(),
            agentId: agentId,
            name: f.name,
            sourceType: f.extension,
            sizeLabel: f.formattedSize,
            indexed: result.indexed,
            filePath: f.path,
            contentExcerpt: result.excerpt,
            indexError: result.error,
          ),
        );
      }
    }
    if (!mounted) return;
    ref.invalidate(agentResourcesProvider(agentId));
    if (added.isNotEmpty) {
      setState(() => _stagedAttachments.addAll(added));
      unawaited(_draftStore.saveAttachments(_draftScopeKey, _stagedAttachments));
    }
  }

  List<AgentConversation> _filterConversations(List<AgentConversation> all) {
    final q = _searchCtrl.text.trim().toLowerCase();
    return all.where((c) {
      if (_filter == ConversationFilter.human &&
          c.channel != ConversationChannel.human) {
        return false;
      }
      if (_filter == ConversationFilter.agent &&
          c.channel != ConversationChannel.agent) {
        return false;
      }
      if (q.isNotEmpty && !c.title.toLowerCase().contains(q)) return false;
      return true;
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final resAsync = ref.watch(agentResourcesProvider(widget.agent.id));
    final profileName = ref.watch(appPrefsProvider).displayName;
    ref.listen<String?>(
      workspaceSpeechControllerProvider(widget.agent.workspaceId)
          .select((s) => s.lastError),
      (prev, next) {
        if (next != null && next.trim().isNotEmpty && next != prev && mounted) {
          final spCtrl = ref.read(
            workspaceSpeechControllerProvider(widget.agent.workspaceId).notifier,
          );
          AnticToast.showError(
            context,
            next,
            title: 'Voice & Speech',
            onDismiss: spCtrl.clearError,
          );
        }
      },
    );

    return resAsync.when(
      loading: () =>
          const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      error: (e, _) => Center(child: InlineMessage.error('$e')),
      data: (res) {
        final filtered = _filterConversations(res.conversations);
        if (_activeConvId == null && filtered.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _activeConvId == null) {
              _selectConversation(filtered.first.id);
            }
          });
        }
        return LayoutBuilder(
          builder: (context, box) {
            final narrow = box.maxWidth < 460;
            final showSidebar = _showHistory && !narrow;
            final transportBanner = _activeConvId != null
                ? _localTransportErrorByConv[_activeConvId]
                : null;
            final activeWs = ref
                .watch(openedWorkspaceProvider(widget.workspaceId))
                .asData
                ?.value;
            final hubModelsForThinking = ref.watch(
              modelHubControllerProvider(widget.workspaceId).select(
                (h) => h.models,
              ),
            );
            final matchedThinkingModel = (res.brain.primaryModelId != null
                    ? hubModelsForThinking
                        .where((m) => m.id == res.brain.primaryModelId)
                        .firstOrNull
                    : null) ??
                hubModelsForThinking
                    .where(
                      (m) =>
                          m.modelIdentifier == res.brain.modelName ||
                          m.name == res.brain.modelName,
                    )
                    .firstOrNull;
            final thinkingModelId =
                matchedThinkingModel?.modelIdentifier ?? res.brain.modelName;
            final thinkingOpts = _reasoningOptionsForModel(thinkingModelId);
            final activeThinkingOpt =
                thinkingOpts.contains(res.brain.reasoningMode)
                    ? res.brain.reasoningMode
                    : (thinkingOpts.contains('Medium')
                        ? 'Medium'
                        : (thinkingOpts.contains('Standard')
                            ? 'Standard'
                            : (thinkingOpts.isNotEmpty
                                ? thinkingOpts.first
                                : '')));
            final chatColumn = Stack(
              children: [
                Column(
                  children: [
                    _buildChatToolbar(narrow, res),
                    const Divider(height: 1),
                    if (_activeConvId != null)
                      AnticTaskUsageHeader(
                        taskId: _activeConvId!,
                        fallbackTitle: res.conversations
                                .where((c) => c.id == _activeConvId)
                                .firstOrNull
                                ?.title ??
                            '${widget.agent.name} Chat',
                      ),
                    if (transportBanner != null && transportBanner.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.fromLTRB(10, 6, 10, 2),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AnticColors.heritageGold.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AnticColors.heritageGold.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.wifi_off_rounded,
                              size: 14,
                              color: AnticColors.heritageGold,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                transportBanner,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AnticColors.textPrimary,
                                ),
                              ),
                            ),
                            Tooltip(
                              message: 'Dismiss warning',
                              child: InkWell(
                                onTap: () => setState(
                                  () => _localTransportErrorByConv.remove(
                                    _activeConvId,
                                  ),
                                ),
                                borderRadius: BorderRadius.circular(4),
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 14,
                                    color: AnticColors.textMuted,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned.fill(child: _buildMessagesPane(profileName)),
                          if (narrow && _narrowHistoryOpen)
                            Positioned.fill(
                              child: Row(
                                children: [
                                  Container(
                                    width: (box.maxWidth * 0.68).clamp(180.0, 260.0),
                                    decoration: BoxDecoration(
                                      color: AnticColors.surfaceInput,
                                      border: Border(
                                        right: BorderSide(
                                          color: AnticColors.emeraldLine,
                                        ),
                                      ),
                                    ),
                                    child: _buildHistoryPane(
                                      filtered,
                                      profileName,
                                      onPicked: () => setState(
                                        () => _narrowHistoryOpen = false,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => setState(
                                        () => _narrowHistoryOpen = false,
                                      ),
                                      child: ColoredBox(
                                        color: AnticColors.barrier,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    _buildComposer(
                      res,
                      workspace: activeWs,
                      reasoningOpts: thinkingOpts,
                      activeReasoning: activeThinkingOpt,
                    ),
                  ],
                ),
                if (_showSettingsPopup && thinkingOpts.isNotEmpty) ...[
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _showSettingsPopup = false),
                      child: const ColoredBox(color: Colors.transparent),
                    ),
                  ),
                  Positioned(
                    left: 44,
                    bottom: 72,
                    child: AnticThinkingEffortMenu(
                      options: thinkingOpts,
                      selectedOption: activeThinkingOpt,
                      tooltipMessage:
                          'Controls how deeply ${matchedThinkingModel?.name ?? (res.brain.modelName.isNotEmpty ? res.brain.modelName : widget.agent.name)} reasons before answering.',
                      itemKeyBuilder: (opt) => ValueKey('agent-reasoning-$opt'),
                      onSelected: (opt) async {
                        setState(() => _showSettingsPopup = false);
                        await _repo.saveBrain(
                          res.brain.copyWith(reasoningMode: opt),
                        );
                        if (mounted) {
                          ref.invalidate(
                            agentResourcesProvider(widget.agent.id),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ],
            );

            final maxHistoryW = (box.maxWidth * 0.50).clamp(156.0, 420.0);
            final clampedHistoryW = _historyWidth.clamp(156.0, maxHistoryW);
            return Row(
              children: [
                if (showSidebar) ...[
                  SizedBox(
                    width: clampedHistoryW,
                    child: _buildHistoryPane(filtered, profileName),
                  ),
                  AnticResizablePaneDivider(
                    key: const ValueKey('agent-chat-history-resizer'),
                    onDelta: (dx) => setState(() {
                      _historyWidth = (_historyWidth + dx).clamp(
                        156.0,
                        maxHistoryW,
                      );
                    }),
                    onDragEnd: _persistHistoryWidth,
                    onReset: () {
                      setState(() => _historyWidth = _defaultHistoryWidth);
                      _persistHistoryWidth();
                    },
                  ),
                ],
                Expanded(
                  child: AnticChatWithDockableDiff(
                    activeDiffs: _openDiffs,
                    focusedDiffId: _focusedDiffId,
                    onCloseDiffs: () => setState(() {
                      _openDiffs = null;
                      _focusedDiffId = null;
                    }),
                    child: chatColumn,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildChatToolbar(bool narrow, AgentResourcesBundle res) {
    final historyVisible = narrow ? _narrowHistoryOpen : _showHistory;
    final hub = ref.watch(
      modelHubControllerProvider(widget.workspaceId).select(
        (h) => (models: h.models, providers: h.providers),
      ),
    );
    final boundModel = (res.brain.primaryModelId != null
            ? hub.models
                .where((m) => m.id == res.brain.primaryModelId)
                .firstOrNull
            : null) ??
        hub.models
            .where(
              (m) =>
                  m.modelIdentifier == res.brain.modelName ||
                  m.name == res.brain.modelName,
            )
            .firstOrNull;
    final boundConn = boundModel?.providerConnectionId == null
        ? null
        : hub.providers
            .where((p) => p.id == boundModel!.providerConnectionId)
            .firstOrNull;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      color: AnticColors.surfaceInput,
      child: Row(
        children: [
          _HeaderIconBtn(
            key: const ValueKey('chat-history-toggle'),
            tooltip: historyVisible ? 'Hide chat history' : 'Browse chats',
            icon: Icons.view_sidebar_outlined,
            active: historyVisible,
            onTap: () => setState(() {
              if (narrow) {
                _narrowHistoryOpen = !_narrowHistoryOpen;
              } else {
                _showHistory = !_showHistory;
              }
            }),
          ),
          if (narrow) ...[
            const SizedBox(width: 4),
            for (final f in ConversationFilter.values)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: _TinyFilterChip(
                  key: ValueKey('chat-filter-${f.name}'),
                  label: f.label,
                  selected: _filter == f,
                  onTap: () => setState(() => _filter = f),
                ),
              ),
          ],
          const Spacer(),
          AnticCopyChatButton(
            enabled: _messages.isNotEmpty,
            compact: narrow,
            buildTranscript: () => _messages
                .where((m) => m.role != 'error')
                .map((m) {
                  final text = splitThinkTags(m.content).body.trim();
                  if (text.isEmpty) return '';
                  return '${m.role.toUpperCase()}:\n$text';
                })
                .where((s) => s.isNotEmpty)
                .join('\n\n'),
          ),
          const SizedBox(width: 6),
          if (boundModel != null) ...[
            _HeaderIconBtn(
              key: const ValueKey('agent-chat-model-info'),
              tooltip: ModelSpecificationResolver.resolve(
                boundModel,
                connection: boundConn,
              ).shortHoverSummary,
              icon: Icons.info_outline_rounded,
              onTap: () => showModelInfoPanel(
                context,
                model: boundModel,
                connection: boundConn,
              ),
            ),
            const SizedBox(width: 4),
          ],
          InkWell(
            key: const ValueKey('panel-new-chat'),
            onTap: _newConversation,
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AnticColors.emeraldLine),
                color: AnticColors.emerald.withValues(alpha: 0.1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, size: 13, color: AnticColors.emerald),
                  const SizedBox(width: 3),
                  Text(
                    'New',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AnticColors.emerald,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryPane(
    List<AgentConversation> conversations,
    String profileName, {
    VoidCallback? onPicked,
  }) {
    return Container(
      color: AnticColors.surfaceInput,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
            child: Row(
              children: [
                for (final f in ConversationFilter.values)
                  Expanded(
                    child: _TinyFilterChip(
                      key: ValueKey('chat-filter-${f.name}'),
                      label: f.label,
                      selected: _filter == f,
                      onTap: () => setState(() => _filter = f),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: AnticChatSearchAndNewRow(
              searchKey: const ValueKey('agent-chats-search'),
              newChatKey: const ValueKey('agent-history-new-chat'),
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              onNewChat: () {
                unawaited(_newConversation());
                onPicked?.call();
              },
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: conversations.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        'No conversations',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AnticColors.textMuted,
                        ),
                      ),
                    ),
                  )
                : AnticInfiniteScrollList(
                    key: const ValueKey('agent-previous-chats-list'),
                    itemCount: conversations.length,
                    pageSize: 25,
                    cacheExtent: 160,
                    resetKey: '${widget.agent.id}|${_filter.name}|${_searchCtrl.text}',
                    itemBuilder: (context, i) {
                      final c = conversations[i];
                      final active = c.id == _activeConvId;
                      final isAgent = c.channel == ConversationChannel.agent;
                      return InkWell(
                        onTap: () {
                          _selectConversation(c.id);
                          onPicked?.call();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
                          color: active
                              ? AnticColors.emerald.withValues(alpha: 0.14)
                              : Colors.transparent,
                          child: Row(
                            children: [
                              if (_cancelTokensByConv.containsKey(c.id) ||
                                  (_remoteActiveConvId == c.id &&
                                      (c.id == _activeConvId
                                          ? _isRemoteConvThinking
                                          : (widget.isThinking ||
                                              widget.agent.status ==
                                                  AgentStatus.active)))) ...[
                                SizedBox(
                                  width: 11,
                                  height: 11,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                    color: AnticColors.emerald,
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: active
                                            ? AnticColors.textPrimary
                                            : AnticColors.textSecondary,
                                        fontWeight: active
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isAgent ? 'Agent' : profileName,
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        color: isAgent
                                            ? AnticColors.heritageGold
                                            : AnticColors.softEmerald,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Tooltip(
                                message: 'Rename conversation',
                                child: InkWell(
                                  onTap: () => _renameAgentConversationDialog(c),
                                  borderRadius: BorderRadius.circular(4),
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: Icon(
                                      Icons.edit_outlined,
                                      size: 13,
                                      color: AnticColors.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                              Tooltip(
                                message: 'Delete conversation',
                                child: InkWell(
                                  onTap: () async {
                                    final ok = await confirmAnticDelete(
                                      context,
                                      title: 'Delete Chat?',
                                      message:
                                          'Delete "${c.title}" and all its messages?',
                                      confirmLabel: 'Delete',
                                    );
                                    if (ok) {
                                      _cancelTokensByConv
                                          .remove(c.id)
                                          ?.cancel('Conversation deleted');
                                      _queuedByConv.remove(c.id);
                                      await _repo.deleteConversation(c.id);
                                      if (_activeConvId == c.id && mounted) {
                                        setState(() {
                                          _activeConvId = null;
                                          _messages = const [];
                                        });
                                      }
                                      ref.invalidate(
                                        agentResourcesProvider(widget.agent.id),
                                      );
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(4),
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 13,
                                      color: AnticColors.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessagesPane(String profileName) {
    final showThinking = _isSending || _isRemoteConvThinking;
    final sp = ref.watch(
      workspaceSpeechControllerProvider(widget.workspaceId),
    );
    final spCtrl = ref.read(
      workspaceSpeechControllerProvider(widget.workspaceId).notifier,
    );
    final agentRes = ref
        .watch(agentResourcesProvider(widget.agent.id))
        .asData
        ?.value;
    final modelLabel = (agentRes?.brain.modelName ?? '').trim();
    final taskUsage = _activeConvId == null
        ? null
        : ref
            .watch(
              taskUsageSummaryProvider((
                taskId: _activeConvId!,
                fallbackTitle: '${widget.agent.name} Chat',
              )),
            )
            .asData
            ?.value;
    final usageByMsgId = <String, List<AiUsageRecord>>{};
    if (taskUsage != null) {
      for (final rec in taskUsage.records) {
        final mid = rec.messageId;
        if (mid != null && mid.isNotEmpty) {
          (usageByMsgId[mid] ??= []).add(rec);
        }
      }
    }

    final activeWs = ref
        .watch(openedWorkspaceProvider(widget.workspaceId))
        .asData
        ?.value;
    final items = <AnticChatMessageItem>[
      for (final m in _messages)
        () {
          final turnTools = _turnActivityByMsgId[m.id] ?? const [];
          final msgUsage = usageByMsgId[m.id] ?? const <AiUsageRecord>[];
          final msgAtts = _msgAttachmentsByMsgId[m.id] ?? const [];
          return AnticChatMessageItem(
            id: m.id,
            role: m.role,
            content: m.content,
            modelLabel: modelLabel,
            userTopWidget: m.role == 'user' && msgAtts.isNotEmpty
                ? AnticMessageAttachmentsStrip(
                    attachments: msgAtts,
                    workspace: activeWs,
                  )
                : null,
            isSpeaking: sp.activeSpeakingMessageId == m.id && sp.isSpeaking,
            isSynthesizing:
                sp.activeSpeakingMessageId == m.id && sp.isSynthesizing,
            playbackDebugMeta:
                sp.routingConfig.showPlaybackDebugTag &&
                        sp.activePlaybackMeta?.messageId == m.id
                    ? sp.activePlaybackMeta
                    : null,
            ttsTooltip:
                'Read aloud (${sp.defaultTtsConnection?.name ?? 'Adaptive TTS'})',
            onSpeak: sp.isVoiceEnabled
                ? () => spCtrl.speakMessage(
                      messageId: m.id,
                      text: m.content,
                      agentId: widget.agent.id,
                    )
                : null,
            onStopSpeaking: spCtrl.stopSpeaking,
            usageWidget: msgUsage.isNotEmpty
                ? AnticMessageUsageBadge(records: msgUsage)
                : null,
            assistantTopWidget: turnTools.isNotEmpty
                ? AnticTurnActivityBlock(
                    records: turnTools,
                    onOpenDiff: _openDiffViewer,
                    showPlanCard: false,
                    showChangesCard: false,
                  )
                : null,
            assistantBottomWidget: () {
              final turnDiffs = AnticChangeDiffEngine.extractDiffs(turnTools);
              if (turnDiffs.isEmpty) return null;
              return AnticModifiedChangesCard(
                diffs: turnDiffs,
                onOpenDiff: _openDiffViewer,
              );
            }(),
          );
        }(),
    ];

    final hubModels = ref.watch(
      modelHubControllerProvider(widget.workspaceId).select((h) => h.models),
    );
    final hasAvailableModels = hubModels.isNotEmpty;
    final agentBoundModel = (agentRes?.brain.primaryModelId != null
            ? hubModels
                .where((m) => m.id == agentRes!.brain.primaryModelId)
                .firstOrNull
            : null) ??
        hubModels
            .where(
              (m) =>
                  m.modelIdentifier == agentRes?.brain.modelName ||
                  m.name == agentRes?.brain.modelName,
            )
            .firstOrNull;
    final activeSkillSlugs = {
      for (final s in (agentRes?.skills ?? const <AgentSkill>[]).where((s) => s.enabled))
        AnticSlashCommandExpander.slugify(s.name),
    }..remove('');
    return AnticChatConversationView(
      scrollController: _messagesScrollCtrl,
      messages: items,
      knownSkillSlugs: activeSkillSlugs,
      emptyText:
          'Start a conversation with ${widget.agent.name} or delegate a task below.',
      emptyWidget: AnticChatWelcomeView(
        cacheKey:
            'ag:${widget.workspaceId}:${widget.agent.id}:${_activeConvId ?? 'new'}',
        userName: ref.watch(appPrefsProvider).displayName,
        subjectName: widget.agent.name,
        modelLabel: modelLabel,
        recentConversationTitles: [
          for (final c in agentRes?.conversations ?? const []) c.title,
        ],
        onGenerateGreeting: hasAvailableModels
            ? (cancel, onUpdate) => ref
                .read(modelHubControllerProvider(widget.workspaceId).notifier)
                .generateWelcomeGreeting(
                  preferredModel: agentBoundModel,
                  userName: ref.read(appPrefsProvider).displayName,
                  subjectName: widget.agent.name,
                  recentTitles: [
                    for (final c in agentRes?.conversations ?? const [])
                      c.title,
                  ],
                  cancelToken: cancel,
                  onStreamUpdate: onUpdate,
                )
            : null,
      ),
      isStreaming: showThinking,
      streamingModelLabel: modelLabel,
      streamingText: _streamingText,
      streamingThinking: _streamingReasoning,
      streamingStartedAt: _activeConvId != null
          ? _thinkingStartedAtByConv[_activeConvId]
          : null,
      customStreamingBody:
          (_activeConvId != null &&
                  ((_liveToolsByConv[_activeConvId] ?? const []).isNotEmpty ||
                      _streamingMediaStatus != null))
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if ((_liveToolsByConv[_activeConvId] ?? const [])
                        .isNotEmpty) ...[
                      AnticTurnActivityBlock(
                        records: _liveToolsByConv[_activeConvId]!,
                        isLive: true,
                        onOpenDiff: _openDiffViewer,
                        showPlanCard: true,
                        showChangesCard: false,
                        liveTailWidget: _streamingText.trim().isEmpty &&
                                _streamingMediaStatus == null &&
                                !(_liveToolsByConv[_activeConvId] ?? const [])
                                    .any(
                                      (r) =>
                                          r.status ==
                                          ToolExecutionStatus.running,
                                    )
                            ? AnticThinkingAccordion(
                                thinkingText: _streamingReasoning,
                                isStreaming: true,
                                startedAt:
                                    _thinkingStartedAtByConv[_activeConvId],
                              )
                            : null,
                      ),
                    ],
                    if (_streamingMediaStatus != null) ...[
                      const SizedBox(height: 8),
                      AnticMediaGenerationCard(
                        statusText: _streamingMediaStatus!,
                        partialBase64: _streamingMediaPartial,
                      ),
                    ],
                    if (_streamingReasoning.isNotEmpty &&
                        _streamingText.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 6),
                        child: AnticThinkingAccordion(
                          thinkingText: _streamingReasoning,
                          isStreaming: false,
                          startedAt: _thinkingStartedAtByConv[_activeConvId],
                        ),
                      ),
                    if (_streamingText.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      AnticAssistantReplyBody(
                        content: _streamingText,
                        isThinkingLive: false,
                      ),
                      if (_isSending &&
                          _streamingMediaStatus == null &&
                          !(_liveToolsByConv[_activeConvId] ?? const []).any(
                            (r) => r.status == ToolExecutionStatus.running,
                          ))
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 11,
                                height: 11,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.8,
                                  color: AnticColors.emerald,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Working…',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AnticColors.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                )
              : null,
      onAction: (ev) => _sendMessage(
        overridePrompt: ev.toFollowUpMessage(),
      ),
    );
  }

  /// Returns the native reasoning-effort options supported by [modelId], or an
  /// empty list if the model does not expose configurable reasoning modes.
  List<String> _reasoningOptionsForModel(String modelId) {
    final id = modelId.toLowerCase();
    if (id.contains('o1') ||
        id.contains('o3') ||
        id.contains('o4') ||
        id.contains('gpt-5')) {
      return const ['Low', 'Medium', 'High'];
    }
    if (id.contains('claude-3.7') ||
        id.contains('claude-4') ||
        id.contains('sonnet-4') ||
        id.contains('opus-4')) {
      return const ['Auto', 'Standard', 'Extended'];
    }
    if (id.contains('gemini-2.5') ||
        id.contains('gemini-3') ||
        id.contains('qwen3') ||
        id.contains('deepseek-r1') ||
        id.contains('thinking')) {
      return const ['Auto', 'Low', 'Medium', 'High'];
    }
    if (id.contains('qwq') || id.contains('reason')) {
      return const ['Auto', 'Low', 'Medium', 'High'];
    }
    return const [];
  }

  Widget _buildComposer(
    AgentResourcesBundle res, {
    Workspace? workspace,
    required List<String> reasoningOpts,
    required String activeReasoning,
  }) {
    _draftCtrl.updateSkillSlugs([
      for (final s in res.skills.where((s) => s.enabled))
        AnticSlashCommandExpander.slugify(s.name),
    ]);
    final sp = ref.watch(workspaceSpeechControllerProvider(widget.workspaceId));
    final spCtrl = ref.read(
      workspaceSpeechControllerProvider(widget.workspaceId).notifier,
    );
    final voiceTargetKey = 'agent:${widget.agent.id}';
    if (sp.isVoiceSessionActive && sp.voiceSessionTargetKey == voiceTargetKey) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: AnticLiveVoiceDock(
          phase: sp.voiceSessionPhase,
          muted: sp.voiceSessionMuted,
          liveTranscript: sp.liveTranscript,
          detectedLanguage: sp.detectedSttLanguage,
          playbackDebugMeta: sp.routingConfig.showPlaybackDebugTag
              ? sp.activePlaybackMeta
              : null,
          sttDebugMeta: sp.routingConfig.showPlaybackDebugTag
              ? sp.activeSttMeta
              : null,
          audioLevels: sp.audioLevels,
          controller: _draftCtrl,
          onAttach: _attachReference,
          onToggleMute: spCtrl.toggleVoiceSessionMute,
          onEndSession: spCtrl.stopVoiceSession,
          onSendTyped: () {
            spCtrl.markVoiceSessionThinking(voiceTargetKey);
            unawaited(_sendMessage());
          },
        ),
      );
    }
    if (sp.isTranscribing) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AnticColors.surfaceRaised,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AnticColors.emeraldLine),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AnticColors.emerald,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Transcribing speech…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                    if (sp.routingConfig.showPlaybackDebugTag &&
                        sp.activeSttMeta != null)
                      AnticSttDebugTag(
                        meta: sp.activeSttMeta!,
                        isActive: true,
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Cancel transcription',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close_rounded, size: 16),
                onPressed: spCtrl.cancelTranscription,
              ),
            ],
          ),
        ),
      );
    }
    if (sp.isRecording) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: LiveVoiceBar(
          liveTranscript: sp.liveTranscript,
          confirmedTranscript: sp.confirmedTranscript,
          interimTranscript: sp.interimTranscript,
          detectedLanguage: sp.detectedSttLanguage,
          sttDebugMeta: sp.routingConfig.showPlaybackDebugTag
              ? sp.activeSttMeta
              : null,
          audioLevels: sp.audioLevels,
          onCancel: spCtrl.cancelRecording,
          onStop: () async {
            final text = await spCtrl.stopAndTranscribe();
            if (text != null && text.isNotEmpty && mounted) {
              final cur = _draftCtrl.text.trim();
              _draftCtrl.text = cur.isEmpty ? text : '$cur $text';
            }
          },
          onSend: () async {
            final text = await spCtrl.stopAndTranscribe();
            if (text != null && text.isNotEmpty && mounted) {
              final cur = _draftCtrl.text.trim();
              _draftCtrl.text = cur.isEmpty ? text : '$cur $text';
              await _sendMessage();
            }
          },
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_queuedMessages.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: AnticQueuedMessagesPanel(
                items: [
                  for (final q in _queuedMessages)
                    AnticQueuedChatItem(id: q.id, prompt: q.prompt),
                ],
                expanded: _queueExpanded,
                subtitle: 'Sends after agent finishes working',
                onToggleExpanded: () =>
                    setState(() => _queueExpanded = !_queueExpanded),
                onReorder: (oldIdx, newIdx) {
                  if (_activeConvId == null) return;
                  setState(() {
                    final qList = _queueFor(_activeConvId!);
                    final item = qList.removeAt(oldIdx);
                    qList.insert(newIdx, item);
                    _persistQueuedAndSteers(_activeConvId!);
                  });
                },
                onSteer: (msgId) {
                  final activeId = _activeConvId;
                  if (activeId == null) return;
                  final qList = _queueFor(activeId);
                  final idx = qList.indexWhere((q) => q.id == msgId);
                  if (idx < 0) return;
                  if (!_isSending && !_isRemoteConvThinking) {
                    // Agent is idle — send this queued message immediately.
                    final item = qList.removeAt(idx);
                    setState(() {});
                    unawaited(
                      _sendMessage(
                        overridePrompt: item.prompt,
                        targetConvId: activeId,
                      ),
                    );
                    return;
                  }
                  if (_isSending) {
                    // Antigravity-style graceful mid-turn steering: immediately
                    // surface the steered prompt in chat and inject it right
                    // after the active thinking/tool step completes (no abort!).
                    final item = qList.removeAt(idx);
                    setState(() {});
                    unawaited(() async {
                      await _repo.addMessage(
                        AgentMessage(
                          id: _uuid.v4(),
                          conversationId: activeId,
                          role: 'user',
                          content: item.prompt,
                          createdAt: DateTime.now(),
                        ),
                      );
                      _pendingSteersByConv
                          .putIfAbsent(activeId, () => <String>[])
                          .add(item.prompt);
                      _persistQueuedAndSteers(activeId);
                      if (mounted && _activeConvId == activeId) {
                        await _selectConversation(activeId);
                      }
                    }());
                    return;
                  }
                  // Remote tab is busy — move to front and stop remote turn.
                  setState(() {
                    if (idx > 0) {
                      final moved = qList.removeAt(idx);
                      qList.insert(0, moved);
                    }
                  });
                  _stopStreaming();
                  _drainNextQueuedFor(activeId);
                },
                onEdit: (item) {
                  final match = _queuedMessages
                      .where((q) => q.id == item.id)
                      .firstOrNull;
                  if (match != null) _editQueuedAgentMessage(match);
                },
                onDelete: (msgId) {
                  if (_activeConvId == null) return;
                  setState(
                    () {
                      _queueFor(_activeConvId!)
                          .removeWhere((q) => q.id == msgId);
                      _persistQueuedAndSteers(_activeConvId!);
                    },
                  );
                },
              ),
            ),
          ],
          if (sp.routingConfig.showPlaybackDebugTag &&
              sp.activeSttMeta != null &&
              sp.lastTranscription.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AnticSttDebugTag(
                  meta: sp.activeSttMeta!,
                  isActive: false,
                ),
              ),
            ),
          AnticChatComposer(
            inputKey: const ValueKey('panel-chat-input'),
            micKey: const ValueKey('agent-chat-mic'),
            voiceSessionKey: const ValueKey('agent-chat-voice-mode'),
            stopKey: const ValueKey('panel-chat-stop'),
            sendKey: const ValueKey('panel-chat-send'),
            queueKey: const ValueKey('panel-chat-queue'),
            controller: _draftCtrl,
            focusNode: _draftFocusNode,
            hintText: 'Ask ${widget.agent.name} anything…',
            isSending: _isSending || _isRemoteConvThinking,
            isTranscribing: sp.isTranscribing,
            isRecording: sp.isRecording,
            commandItems: () {
              final hubModels = ref.watch(
                modelHubControllerProvider(widget.workspaceId).select(
                  (h) => h.models,
                ),
              );
              final mentionRefs = <AnticChatMentionRef>[
                for (final a in widget.allAgents)
                  AnticChatMentionRef(
                    slug: AnticSlashCommandExpander.slugify(a.name),
                    kind: 'Agent',
                    label: a.name,
                    summary: a.description?.isNotEmpty == true
                        ? a.description!
                        : a.type.name,
                  ),
                for (final m in hubModels)
                  AnticChatMentionRef(
                    slug: AnticSlashCommandExpander.slugify(m.name),
                    kind: 'Model',
                    label: m.name,
                    summary: m.modelIdentifier,
                  ),
                for (final k in res.knowledgeFiles)
                  AnticChatMentionRef(
                    slug: AnticSlashCommandExpander.slugify(k.name),
                    kind: 'Knowledge',
                    label: k.name,
                    summary: k.sourceType,
                  ),
                for (final mcp in res.mcpServers)
                  AnticChatMentionRef(
                    slug: AnticSlashCommandExpander.slugify(mcp.name),
                    kind: 'MCP',
                    label: mcp.name,
                    summary: mcp.endpoint,
                  ),
              ];
              _draftCtrl.updateMentionSlugs(mentionRefs.map((r) => r.slug));
              return [
                ...buildAnticChatCommands(
                  skills: [
                    for (final s in res.skills.where((s) => s.enabled))
                      (id: s.id, name: s.name, description: s.description),
                  ],
                  onNewChat: () => unawaited(_newConversation()),
                  onOpenConfigure: widget.onOpenConfigure,
                ),
                ...buildAnticMentionItems(mentionRefs),
              ];
            }(),
            attachTooltip: 'Attach file reference',
            onAttach: _attachReference,
            onAttachFolder: _attachFolderReference,
            onOpenWebContext: _attachWebReference,
            onOpenMcpSetup: widget.onOpenConfigure,
            mcpStatusLabel: res.mcpServers.isEmpty
                ? 'Set up'
                : '${formatCompactCount(res.mcpServers.length)} active',
            onMicPressed: sp.isTranscribing
                ? null
                : () async {
                    if (sp.isRecording) {
                      final text = await spCtrl.stopAndTranscribe();
                      if (text != null && text.isNotEmpty && mounted) {
                        final cur = _draftCtrl.text.trim();
                        _draftCtrl.text = cur.isEmpty ? text : '$cur $text';
                      }
                    } else {
                      await spCtrl.startRecording();
                    }
                  },
            onVoiceSessionPressed: sp.isTranscribing
                ? null
                : () => unawaited(
                      spCtrl.startVoiceSession(
                        targetKey: voiceTargetKey,
                        onUtterance: (spoken) =>
                            _sendMessage(overridePrompt: spoken),
                        onInterrupt: _stopStreaming,
                      ),
                    ),
            onStopPressed: _stopStreaming,
            onSend: _sendMessage,
            topSlot: _stagedAttachments.isEmpty
                ? null
                : Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final att in _stagedAttachments)
                          AnticAttachmentChip(
                            attachment: att,
                            workspace: workspace,
                            onRemove: () => setState(
                              () {
                                _stagedAttachments.removeWhere(
                                  (a) => a.id == att.id,
                                );
                                unawaited(
                                  _draftStore.saveAttachments(
                                    _draftScopeKey,
                                    _stagedAttachments,
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
            leadingTrigger: reasoningOpts.isEmpty
                ? null
                : Tooltip(
                    message: _isSending
                        ? 'Thinking effort (applies to next turn)'
                        : 'Thinking effort',
                    child: InkWell(
                      key: const ValueKey('chat-reasoning-picker'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(
                        () => _showSettingsPopup = !_showSettingsPopup,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.psychology_outlined,
                              size: 14,
                              color: activeReasoning.isNotEmpty
                                  ? AnticColors.emerald
                                  : AnticColors.textMuted,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Thinking: ${activeReasoning.isNotEmpty ? activeReasoning : 'Medium'}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: activeReasoning.isNotEmpty
                                    ? AnticColors.textPrimary
                                    : AnticColors.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Icon(
                              _showSettingsPopup
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 15,
                              color: AnticColors.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TinyFilterChip extends StatelessWidget {
  const _TinyFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          color: selected
              ? AnticColors.emerald.withValues(alpha: 0.16)
              : Colors.transparent,
          border: Border.all(
            color: selected ? AnticColors.emeraldLine : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected
                ? AnticColors.textPrimary
                : AnticColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TAB 2: CONFIGURE INTERFACE (compact internal navigation for all resources)
// ─────────────────────────────────────────────────────────────────────────────

enum _CfgSection {
  overview('Overview', Icons.dashboard_outlined),
  soul('Soul', Icons.auto_awesome_outlined),
  brain('Brain', Icons.psychology_outlined),
  memory('Memory', Icons.layers_outlined),
  models('Models', Icons.memory_rounded),
  triggers('Triggers', Icons.bolt_rounded),
  skills('Skills', Icons.extension_outlined),
  tools('Tools', Icons.build_outlined),
  mcp('MCP', Icons.dns_outlined),
  knowledge('Knowledge', Icons.folder_outlined),
  permissions('Permissions', Icons.shield_outlined);

  const _CfgSection(this.label, this.icon);

  final String label;
  final IconData icon;
}

class _AgentPanelConfigureTab extends ConsumerStatefulWidget {
  const _AgentPanelConfigureTab({
    super.key,
    required this.workspaceId,
    required this.agent,
    required this.allAgents,
    required this.workspaceModels,
    this.wouldCreateCycle,
    required this.onSaveAgent,
    this.onOpenModelsHub,
  });

  final String workspaceId;
  final AgentEntity agent;
  final List<AgentEntity> allAgents;
  final List<WorkspaceModelEntry> workspaceModels;
  final bool Function(String agentId, String? parentId)? wouldCreateCycle;
  final Future<void> Function(AgentEntity updated) onSaveAgent;
  final VoidCallback? onOpenModelsHub;

  @override
  ConsumerState<_AgentPanelConfigureTab> createState() =>
      _AgentPanelConfigureTabState();
}

class _AgentPanelConfigureTabState
    extends ConsumerState<_AgentPanelConfigureTab> {
  static const _uuid = Uuid();
  _CfgSection _section = _CfgSection.overview;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  final GlobalKey _cfgContentKey = GlobalKey();
  late String _iconKey;
  String? _parentId;

  late final AgentRepository _repo;
  late final ChatDraftPersistence _formDrafts;
  bool _restoringFormDraft = false;
  StreamSubscription<String>? _remoteSyncSub;

  String get _overviewDraftKey =>
      'agent_overview_${widget.workspaceId}_${widget.agent.id}';

  void _onOverviewChanged() {
    if (_restoringFormDraft) return;
    final nameChanged = _nameCtrl.text != widget.agent.name;
    final descChanged = _descCtrl.text != (widget.agent.description ?? '');
    if (!nameChanged && !descChanged) {
      unawaited(_formDrafts.clearFormDraft(_overviewDraftKey));
      return;
    }
    _formDrafts.saveFormDraftDebounced(_overviewDraftKey, {
      'name': _nameCtrl.text,
      'desc': _descCtrl.text,
    });
  }

  Future<void> _restoreOverviewDraft() async {
    final saved = await _formDrafts.loadFormDraft(_overviewDraftKey);
    if (!mounted || saved.isEmpty) return;
    _restoringFormDraft = true;
    if (saved['name'] != null && saved['name']!.isNotEmpty) {
      _nameCtrl.text = saved['name']!;
    }
    if (saved['desc'] != null) {
      _descCtrl.text = saved['desc']!;
    }
    _restoringFormDraft = false;
  }

  void _reload() {
    if (mounted) {
      ref.invalidate(agentResourcesProvider(widget.agent.id));
      ref.invalidate(
        agentTriggersProvider((
          workspaceId: widget.workspaceId,
          agentId: widget.agent.id,
        )),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _repo = ref.read(agentRepositoryProvider);
    _formDrafts = ChatDraftPersistence(ref.read(appPrefsStoreProvider));
    _nameCtrl = TextEditingController(text: widget.agent.name);
    _descCtrl = TextEditingController(text: widget.agent.description ?? '');
    _nameCtrl.addListener(_onOverviewChanged);
    _descCtrl.addListener(_onOverviewChanged);
    unawaited(_restoreOverviewDraft());
    _iconKey = widget.agent.iconKey;
    _parentId = widget.agent.parentId;
    _remoteSyncSub = WorkspaceSyncBus.instance.remoteAppliedStream.listen((wsId) {
      if (mounted && wsId == widget.workspaceId) {
        _reload();
      }
    });
  }

  @override
  void didUpdateWidget(covariant _AgentPanelConfigureTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.agent.id != widget.agent.id) {
      _nameCtrl.text = widget.agent.name;
      _descCtrl.text = widget.agent.description ?? '';
      _iconKey = widget.agent.iconKey;
      _parentId = widget.agent.parentId;
      return;
    }
    if (oldWidget.agent.name != widget.agent.name &&
        _nameCtrl.text == oldWidget.agent.name) {
      _nameCtrl.text = widget.agent.name;
    }
    if (oldWidget.agent.description != widget.agent.description &&
        _descCtrl.text == (oldWidget.agent.description ?? '')) {
      _descCtrl.text = widget.agent.description ?? '';
    }
    if (oldWidget.agent.iconKey != widget.agent.iconKey) {
      _iconKey = widget.agent.iconKey;
    }
    if (oldWidget.agent.parentId != widget.agent.parentId) {
      _parentId = widget.agent.parentId;
    }
  }

  @override
  void dispose() {
    unawaited(_remoteSyncSub?.cancel());
    _nameCtrl.removeListener(_onOverviewChanged);
    _descCtrl.removeListener(_onOverviewChanged);
    _formDrafts.dispose();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final resAsync = ref.watch(agentResourcesProvider(widget.agent.id));
    final triggers = ref
            .watch(
              agentTriggersProvider((
                workspaceId: widget.workspaceId,
                agentId: widget.agent.id,
              )),
            )
            .asData
            ?.value ??
        const [];

    return resAsync.when(
      loading: () =>
          const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      error: (e, _) => Center(child: InlineMessage.error('$e')),
      data: (res) {
        String? badgeFor(_CfgSection s) => switch (s) {
          _CfgSection.memory => res.memories.isEmpty
              ? null
              : formatCompactCount(res.memories.length),
          _CfgSection.triggers => triggers.isEmpty
              ? null
              : formatCompactCount(triggers.where((x) => x.enabled).length),
          _CfgSection.skills => res.skills.isEmpty
              ? null
              : formatCompactCount(res.skills.where((x) => x.enabled).length),
          _CfgSection.tools => res.tools.isEmpty
              ? null
              : formatCompactCount(res.tools.where((x) => x.enabled).length),
          _CfgSection.mcp => res.mcpServers.isEmpty
              ? null
              : formatCompactCount(res.mcpServers.length),
          _CfgSection.knowledge => res.knowledgeFiles.isEmpty
              ? null
              : formatCompactCount(res.knowledgeFiles.length),
          _ => null,
        };

        const groups = [
          ('IDENTITY', [_CfgSection.overview, _CfgSection.soul]),
          ('INTELLIGENCE', [
            _CfgSection.brain,
            _CfgSection.memory,
            _CfgSection.models,
          ]),
          ('ACTIVATION', [_CfgSection.triggers]),
          ('CAPABILITIES', [
            _CfgSection.skills,
            _CfgSection.tools,
            _CfgSection.mcp,
            _CfgSection.knowledge,
          ]),
          ('GOVERNANCE', [_CfgSection.permissions]),
        ];

        return LayoutBuilder(
          builder: (context, box) {
            final compact = box.maxWidth < 500;
            final content = KeyedSubtree(
              key: _cfgContentKey,
              child: AnticKeyboardScrollScope(
                builder: (context, ctrl) => SingleChildScrollView(
                  controller: ctrl,
                  padding: const EdgeInsets.all(Gap.md),
                  child: _buildSectionBody(res),
                ),
              ),
            );

            if (compact) {
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: DropdownButtonFormField<_CfgSection>(
                      isExpanded: true,
                      initialValue: _section,
                      dropdownColor: AnticColors.obsidian,
                      decoration: const InputDecoration(
                        labelText: 'Agent Section',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      items: [
                        for (final s in _CfgSection.values)
                          DropdownMenuItem(
                            value: s,
                            child: Row(
                              children: [
                                Icon(s.icon, size: 14),
                                const SizedBox(width: 8),
                                Expanded(child: Text(s.label)),
                                if (badgeFor(s) != null)
                                  Text(
                                    badgeFor(s)!,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: AnticColors.textMuted,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _section = v);
                      },
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(child: content),
                ],
              );
            }

            return Row(
              children: [
                Container(
                  width: 158,
                  color: AnticColors.surfaceInput,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 6,
                    ),
                    children: [
                      for (final (groupLabel, items) in groups) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
                          child: Text(
                            groupLabel,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: AnticColors.textMuted,
                            ),
                          ),
                        ),
                        for (final s in items)
                          InkWell(
                            key: ValueKey('cfg-tab-${s.name}'),
                            onTap: () => setState(() => _section = s),
                            borderRadius: BorderRadius.circular(7),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 1),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                color: s == _section
                                    ? AnticColors.emerald.withValues(
                                        alpha: 0.14,
                                      )
                                    : Colors.transparent,
                                border: Border.all(
                                  color: s == _section
                                      ? AnticColors.emeraldLine
                                      : Colors.transparent,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    s.icon,
                                    size: 14,
                                    color: s == _section
                                        ? AnticColors.emerald
                                        : AnticColors.textSecondary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      s.label,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: s == _section
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                        color: s == _section
                                            ? AnticColors.textPrimary
                                            : AnticColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  if (badgeFor(s) != null)
                                    Text(
                                      badgeFor(s)!,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: s == _section
                                            ? AnticColors.emerald
                                            : AnticColors.textMuted,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        const SizedBox(height: 4),
                      ],
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: content),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildSectionBody(AgentResourcesBundle res) {
    return switch (_section) {
      _CfgSection.overview => _buildOverview(res),
      _CfgSection.soul => AgentSoulSection(
        key: ValueKey('soul-${widget.agent.id}'),
        soul: res.soul,
        onSave: (s) async {
          await _repo.saveSoul(s);
          _reload();
        },
      ),
      _CfgSection.brain => () {
        final hub = ref.watch(
          modelHubControllerProvider(widget.workspaceId).select(
            (h) => (models: h.models, providers: h.providers),
          ),
        );
        return AgentBrainSection(
          key: ValueKey('brain-${widget.agent.id}'),
          brain: res.brain,
          registeredModels: hub.models,
          providers: hub.providers,
          canDelegatePermission: res.permissions.canDelegate,
          onOpenModels: () => setState(() => _section = _CfgSection.models),
          onSave: (b) async {
            await _repo.saveBrain(b);
            await ref
                .read(studioControllerProvider(widget.workspaceId).notifier)
                .refreshAgentModelLabel(widget.agent.id);
            _reload();
          },
        );
      }(),
      _CfgSection.memory => AgentMemorySection(
        key: ValueKey('memory-${widget.agent.id}'),
        agentId: widget.agent.id,
        brain: res.brain,
        items: res.memories,
        onSaveItem: (item) async {
          await _repo.saveMemory(item);
          _reload();
        },
        onDeleteItem: (id) async {
          final ok = await confirmAnticDelete(
            context,
            title: 'Delete Memory?',
            message: 'Permanently delete this memory record from the agent?',
          );
          if (!ok) return;
          await _repo.deleteMemory(id);
          _reload();
        },
        onSavePolicy: ({required retrievalMode, required retentionPolicy}) async {
          await _repo.saveBrain(
            res.brain.copyWith(
              memoryRetrievalMode: retrievalMode,
              memoryRetentionPolicy: retentionPolicy,
            ),
          );
          _reload();
        },
      ),
      _CfgSection.models => () {
        final hub = ref.watch(
          modelHubControllerProvider(widget.workspaceId).select(
            (h) => (models: h.models, providers: h.providers),
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AgentModelsSection(
          key: ValueKey('models-${widget.agent.id}'),
          brain: res.brain,
          registeredModels: hub.models,
          providers: hub.providers,
          onSaveBrain: (next) async {
            await _repo.saveBrain(next);
            await ref
                .read(studioControllerProvider(widget.workspaceId).notifier)
                .refreshAgentModelLabel(widget.agent.id);
            _reload();
          },
          onTestModel: (model) async {
            final provider = model.providerConnectionId == null
                ? null
                : hub.providers
                    .where((p) => p.id == model.providerConnectionId)
                    .firstOrNull;
            if (provider == null) {
              throw Exception(
                'Model "${model.name}" has no connected provider. Connect a runtime or API in Models → Providers.',
              );
            }
            final startedAt = DateTime.now();
            try {
              final reply = await ref
                  .read(modelProviderGatewayProvider)
                  .sendPlaygroundCompletion(
                    model: model,
                    provider: provider,
                    history: [
                      ModelPlaygroundMessage(
                        id: _uuid.v4(),
                        conversationId: 'test',
                        role: 'user',
                        content: 'Respond with OK.',
                        modelRef: model.modelIdentifier,
                        createdAt: startedAt,
                      ),
                    ],
                    systemPrompt: 'Reply concisely with OK.',
                    temperature: 0.0,
                  );
              final doneAt = DateTime.now();
              await _repo.saveExecutionLog(
                AgentExecutionLog(
                  id: _uuid.v4(),
                  agentId: widget.agent.id,
                  workspaceId: widget.workspaceId,
                  executionType: ExecutionType.modelInvocation,
                  status: ExecutionStatus.completed,
                  summary: 'Model test: ${model.name}',
                  startedAt: startedAt,
                  completedAt: doneAt,
                  durationMs: doneAt.difference(startedAt).inMilliseconds,
                  modelRef: model.modelIdentifier,
                  eventsJson: jsonEncode([
                    'Tested ${model.name} via ${provider.name}',
                    'Response: $reply',
                  ]),
                ),
              );
              _reload();
              return 'OK (${doneAt.difference(startedAt).inMilliseconds}ms): $reply';
            } catch (e) {
              final doneAt = DateTime.now();
              await _repo.saveExecutionLog(
                AgentExecutionLog(
                  id: _uuid.v4(),
                  agentId: widget.agent.id,
                  workspaceId: widget.workspaceId,
                  executionType: ExecutionType.modelInvocation,
                  status: ExecutionStatus.failed,
                  summary: 'Model test failed: ${model.name}',
                  startedAt: startedAt,
                  completedAt: doneAt,
                  durationMs: doneAt.difference(startedAt).inMilliseconds,
                  modelRef: model.modelIdentifier,
                  errorDetail: e.toString().replaceFirst('Exception: ', ''),
                  eventsJson: jsonEncode(['Test failed: $e']),
                ),
              );
              _reload();
              rethrow;
            }
          },
          onOpenModelsHub: widget.onOpenModelsHub,
        ),
            const SizedBox(height: Gap.md),
            _buildAgentVoiceOverrideCard(),
          ],
        );
      }(),
      _CfgSection.triggers => AgentTriggersSection(
        key: ValueKey('triggers-${widget.agent.id}'),
        workspaceId: widget.workspaceId,
        agent: widget.agent,
        permissions: res.permissions,
      ),
      _CfgSection.skills => AgentSkillsSection(
        key: ValueKey('skills-${widget.agent.id}'),
        agentId: widget.agent.id,
        skills: res.skills,
        onSave: (s) async {
          await _repo.saveSkill(s);
          _reload();
        },
        onDelete: (id) async {
          final ok = await confirmAnticDelete(
            context,
            title: 'Remove Skill?',
            message: 'Remove this skill from "${widget.agent.name}"?',
          );
          if (!ok) return;
          await _repo.deleteSkill(id);
          _reload();
        },
      ),
      _CfgSection.tools => AgentToolsSection(
        key: ValueKey('tools-${widget.agent.id}'),
        agentId: widget.agent.id,
        workspaceId: widget.workspaceId,
        resources: res,
        onSave: (t) async {
          await _repo.saveTool(t);
          _reload();
        },
        onDelete: (id) async {
          final ok = await confirmAnticDelete(
            context,
            title: 'Remove Tool?',
            message: 'Remove this tool from "${widget.agent.name}"?',
          );
          if (!ok) return;
          await _repo.deleteTool(id);
          _reload();
        },
      ),
      _CfgSection.mcp => AgentMcpSection(
        key: ValueKey('mcp-${widget.agent.id}'),
        agentId: widget.agent.id,
        servers: res.mcpServers,
        onSave: (s) async {
          await _repo.saveMcpServer(s);
          _reload();
        },
        onDelete: (id) async {
          final ok = await confirmAnticDelete(
            context,
            title: 'Delete MCP Server?',
            message: 'Remove this MCP server from "${widget.agent.name}"?',
          );
          if (!ok) return;
          await _repo.deleteMcpServer(id);
          _reload();
        },
      ),
      _CfgSection.knowledge => AgentKnowledgeSection(
        key: ValueKey('knowledge-${widget.agent.id}'),
        agentId: widget.agent.id,
        files: res.knowledgeFiles,
        onSave: (f) async {
          await _repo.saveKnowledgeFile(f);
          _reload();
        },
        onDelete: (id) async {
          final ok = await confirmAnticDelete(
            context,
            title: 'Remove Knowledge File?',
            message: 'Remove this knowledge reference from "${widget.agent.name}"?',
          );
          if (!ok) return;
          await _repo.deleteKnowledgeFile(id);
          _reload();
        },
      ),
      _CfgSection.permissions => AgentPermissionsSection(
        permissions: res.permissions,
        onSave: (next) async {
          await _repo.savePermissions(next);
          _reload();
        },
      ),
    };
  }

  Widget _buildAgentVoiceOverrideCard() {
    final sp = ref.watch(workspaceSpeechControllerProvider(widget.workspaceId));
    final spCtrl = ref.read(
      workspaceSpeechControllerProvider(widget.workspaceId).notifier,
    );
    final localSuite = kIsWeb
        ? null
        : (ref.watch(hostRuntimeSuiteProvider).asData?.value ??
              ref.read(hostRuntimeProvisionerProvider).snapshot);
    final ttsConns = sp.connections
        .where((c) {
          if (!c.enabled ||
              !c.kind.supportsTts ||
              !SpeechProviderKind.pickerOptions.contains(c.kind)) {
            return false;
          }
          final localSpec = SpeechCatalog.findLocalByKind(c.kind);
          if (localSpec != null && localSuite != null) {
            final rtKind = HostRuntimeKind.tryFromWire(
              localSpec.runtimeComponentWire,
            );
            if (rtKind != null &&
                !localSuite.component(rtKind).status.isInstalled) {
              return false;
            }
          }
          return true;
        })
        .toList(growable: false);
    final ov = sp.agentOverrides[widget.agent.id];
    final selectedConnId =
        (ov?.ttsConnectionId != null &&
            ttsConns.any((c) => c.id == ov!.ttsConnectionId))
        ? ov!.ttsConnectionId
        : null;
    final activeConn = selectedConnId != null
        ? ttsConns.where((c) => c.id == selectedConnId).firstOrNull
        : sp.defaultTtsConnection;
    final voices = activeConn == null
        ? const <dynamic>[]
        : (sp.discoveries[activeConn.id]?.voices ?? const []);

    return Container(
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.volume_up_rounded, size: 15, color: AnticColors.emerald),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Voice & Speech (Optional Agent Override)',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              if (sp.isSpeaking &&
                  sp.activeSpeakingMessageId == 'agent-test-${widget.agent.id}')
                TextButton(
                  onPressed: spCtrl.stopSpeaking,
                  child: const Text('Stop', style: TextStyle(fontSize: 11.5)),
                )
              else
                TextButton(
                  onPressed: activeConn == null
                      ? null
                      : () => spCtrl.speakMessage(
                          messageId: 'agent-test-${widget.agent.id}',
                          text: 'Hello, I am ${widget.agent.name}.',
                          agentId: widget.agent.id,
                        ),
                  child: const Text(
                    'Test Voice',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<String?>(
            key: ValueKey('agent-tts-conn-$selectedConnId-${ttsConns.length}'),
            isExpanded: true,
            initialValue: selectedConnId,
            dropdownColor: AnticColors.obsidian,
            decoration: const InputDecoration(
              labelText: 'TTS Provider',
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(
                  'Inherit Workspace Default (${sp.defaultTtsConnection?.name ?? 'None'})',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              for (final c in ttsConns)
                DropdownMenuItem<String?>(
                  value: c.id,
                  child: Text(
                    '${c.name} (${c.kind.isLocal ? 'Local' : 'Cloud'})',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
            onChanged: (id) => spCtrl.setAgentVoiceOverride(
              widget.agent.id,
              AgentVoiceOverride(
                ttsConnectionId: id,
                voiceId: ov?.voiceId ?? '',
                speed: ov?.speed,
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (voices.isNotEmpty)
            DropdownButtonFormField<String>(
              key: ValueKey('agent-tts-voice-${ov?.voiceId ?? ''}-${voices.length}'),
              isExpanded: true,
              initialValue:
                  (ov?.voiceId.isEmpty ?? true) ||
                      !voices.any((v) => v.id == ov!.voiceId)
                  ? ''
                  : ov!.voiceId,
              dropdownColor: AnticColors.obsidian,
              decoration: const InputDecoration(
                labelText: 'Voice',
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
              items: [
                const DropdownMenuItem<String>(
                  value: '',
                  child: Text(
                    'Auto / Inherit Workspace Voice',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                for (final v in voices)
                  DropdownMenuItem<String>(
                    value: v.id as String,
                    child: Text(
                      '${v.name}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
              onChanged: (v) => spCtrl.setAgentVoiceOverride(
                widget.agent.id,
                AgentVoiceOverride(
                  ttsConnectionId: selectedConnId,
                  voiceId: v ?? '',
                  speed: ov?.speed,
                ),
              ),
            )
          else
            TextFormField(
              key: ValueKey('agent-voice-id-${widget.agent.id}'),
              initialValue: ov?.voiceId ?? '',
              style: const TextStyle(fontSize: 12),
              decoration: const InputDecoration(
                labelText: 'Voice ID override (blank = inherit / auto-detect)',
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
              ),
              onChanged: (v) => spCtrl.setAgentVoiceOverride(
                widget.agent.id,
                AgentVoiceOverride(
                  ttsConnectionId: selectedConnId,
                  voiceId: v.trim(),
                  speed: ov?.speed,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOverview(AgentResourcesBundle res) {
    final triggers = ref
            .watch(
              agentTriggersProvider((
                workspaceId: widget.workspaceId,
                agentId: widget.agent.id,
              )),
            )
            .asData
            ?.value ??
        const [];
    final validParents = widget.allAgents.where((a) {
      if (a.id == widget.agent.id) return false;
      if (widget.wouldCreateCycle != null &&
          widget.wouldCreateCycle!(widget.agent.id, a.id)) {
        return false;
      }
      return true;
    }).toList(growable: false);
    final safeParentId =
        validParents.any((a) => a.id == _parentId) ? _parentId : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Tooltip(
              message: 'Choose agent icon',
              child: InkWell(
                onTap: () async {
                  final picked = await showAgentIconPicker(
                    context,
                    currentIconKey: _iconKey,
                  );
                  if (picked != null && mounted) {
                    setState(() => _iconKey = picked);
                  }
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AnticColors.emerald.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AnticColors.emeraldLine),
                  ),
                  child: Icon(
                    AgentIconCatalog.resolve(_iconKey),
                    size: 20,
                    color: AnticColors.emerald,
                  ),
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Agent name'),
              ),
            ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        AnticRichTextEditor(
          controller: _descCtrl,
          label: 'Description',
          hintText: 'What this agent is responsible for…',
          minLines: 4,
          maxLines: 10,
        ),
        const SizedBox(height: Gap.sm),
        DropdownButtonFormField<String?>(
          key: ValueKey('agent-parent-$safeParentId-${validParents.length}'),
          isExpanded: true,
          initialValue: safeParentId,
          dropdownColor: AnticColors.obsidian,
          decoration: InputDecoration(
            labelText: 'Parent agent',
            suffixIcon: Tooltip(
              message:
                  'Role (Root Orchestrator / Orchestrator / Specialized) is derived from hierarchy.',
              child: Icon(
                Icons.info_outline_rounded,
                size: 15,
                color: AnticColors.textMuted,
              ),
            ),
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('None (Top-level root)'),
            ),
            for (final p in validParents)
              DropdownMenuItem<String?>(value: p.id, child: Text(p.name)),
          ],
          onChanged: (v) => setState(() => _parentId = v),
        ),
        const SizedBox(height: Gap.md),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _MiniStat('Role', widget.agent.type.label),
            _MiniStat('Status', widget.agent.status.label),
            _MiniStat('Model', res.brain.modelName.isEmpty ? 'Unassigned' : res.brain.modelName),
            _MiniStat('Memories', formatCompactCount(res.memories.length)),
            _MiniStat('Triggers', formatCompactCount(triggers.length)),
            _MiniStat('Skills', formatCompactCount(res.skills.length)),
            _MiniStat('Tools', formatCompactCount(res.tools.length)),
            _MiniStat('MCP', formatCompactCount(res.mcpServers.length)),
            _MiniStat('Knowledge', formatCompactCount(res.knowledgeFiles.length)),
          ],
        ),
        Builder(
          builder: (context) {
            final children = widget.allAgents
                .where((a) => a.parentId == widget.agent.id)
                .toList(growable: false);
            if (children.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: Gap.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Child agents (${formatCompactCount(children.length)})',
                    style: TextStyle(
                      fontSize: 11,
                      color: AnticColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final c in children)
                        _MiniStat(c.type.label, c.name),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: Gap.sm),
        Text(
          'Created ${_fmtDate(widget.agent.createdAt)} · Updated ${_fmtDate(widget.agent.updatedAt)}',
          style: TextStyle(fontSize: 10.5, color: AnticColors.textMuted),
        ),
        const SizedBox(height: Gap.md),
        Row(
          children: [
            Expanded(
              child: AnticButton(
                label: 'Save Agent',
                onPressed: () => widget.onSaveAgent(
                  widget.agent.copyWith(
                    name: _nameCtrl.text.trim().isEmpty
                        ? widget.agent.name
                        : _nameCtrl.text.trim(),
                    description: () => _descCtrl.text.trim().isEmpty
                        ? null
                        : _descCtrl.text.trim(),
                    iconKey: _iconKey,
                    parentId: () => safeParentId,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  String _fmtDate(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10, color: AnticColors.textMuted),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AnticColors.emerald,
            ),
          ),
        ],
      ),
    );
  }
}
