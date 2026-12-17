import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../application/agent/agent_execution_layer.dart';
import '../../../application/agent/studio_controller.dart';
import '../../../application/app_prefs_provider.dart';
import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../application/speech/workspace_speech_controller.dart';
import '../../../core/layout/edge_dock_layout.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/agent_icons.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../domain/agent/agent.dart';
import '../../../domain/agent/agent_repository.dart';
import '../../../domain/agent/agent_types.dart';
import '../../../domain/model/interaction_contract.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_specification.dart';
import '../../../infrastructure/platform/clipboard_image_service.dart';
import 'agent_capability_sections.dart';
import 'agent_config_sections.dart';
import 'icon_picker_dialog.dart';
import 'live_voice_bar.dart';
import 'model_info_panel.dart';
import 'request_inspector_dialog.dart';
import 'shared_chat_widgets.dart';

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
    required String toAgentId,
    required String prompt,
    String? resumeConversationId,
  }) onDelegateToChild;
  final ValueChanged<AgentStatus> onExecutionStatusChanged;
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
    final maxW = (widget.canvasSize.width - 24).clamp(_minW, 1200.0);
    final maxH = (widget.canvasSize.height - 24).clamp(_minH, 960.0);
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
      left = (left + dLeft).clamp(12.0, right - _minW);
    }
    if (dRight != 0) {
      right = (right + dRight).clamp(
        left + _minW,
        widget.canvasSize.width - 12,
      );
    }
    if (dTop != 0) {
      top = (top + dTop).clamp(12.0, bottom - _minH);
    }
    if (dBottom != 0) {
      bottom = (bottom + dBottom).clamp(
        top + _minH,
        widget.canvasSize.height - 12,
      );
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
          onPanEnd: (_) {
            final cur = _minimizedDragPos ?? snapped;
            final cx = cur.dx + sz / 2;
            final cy = cur.dy + sz / 2;
            final dLeft = cx;
            final dRight = w - cx;
            final dTop = cy;
            final dBottom = h - cy;
            final minD = [dLeft, dRight, dTop, dBottom]
                .reduce((a, b) => a < b ? a : b);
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
          },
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
                        '$openCount',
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
      // Docked mode: rendered directly inside Studio's Row/Column so it resizes
      // the hierarchy canvas instead of covering it.
      return panelBody;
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
      color: AnticColors.obsidian,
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
                              openAgent.id == widget.agent.id &&
                              widget.isThinking,
                          onDelegateToChild: widget.onDelegateToChild,
                          onExecutionStatusChanged:
                              widget.onExecutionStatusChanged,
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
                        _tabScrollCtrl.hasClients) {
                      final pos = _tabScrollCtrl.position;
                      final delta = event.scrollDelta.dy != 0
                          ? event.scrollDelta.dy
                          : event.scrollDelta.dx;
                      _tabScrollCtrl.jumpTo(
                        (pos.pixels + delta).clamp(
                          pos.minScrollExtent,
                          pos.maxScrollExtent,
                        ),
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
                              InkWell(
                                key: ValueKey('panel-agent-tab-close-${a.id}'),
                                onTap: () => widget.onCloseAgentTab?.call(a.id),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 12,
                                  color: AnticColors.textMuted,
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
              InkWell(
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
              InkWell(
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

  @override
  ConsumerState<_AgentPanelChatTab> createState() => _AgentPanelChatTabState();
}

class _AgentPanelChatTabState extends ConsumerState<_AgentPanelChatTab> {
  static const _uuid = Uuid();
  ConversationFilter _filter = ConversationFilter.mixed;
  bool _showHistory = true;
  bool _narrowHistoryOpen = false;
  bool _showDelegateBar = false;
  bool _isSending = false;
  String? _activeConvId;
  List<AgentMessage> _messages = const [];
  final ScrollController _messagesScrollCtrl = ScrollController();
  final List<({String id, String prompt})> _queuedMessages = [];
  bool _queueExpanded = true;
  final _draftCtrl = TextEditingController();
  late final FocusNode _draftFocusNode = FocusNode(
    onKeyEvent: (node, event) {
      if (event is KeyDownEvent) {
        if ((event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
            !HardwareKeyboard.instance.isShiftPressed) {
          if (_showDelegateBar) {
            _sendDelegation();
          } else {
            _sendMessage();
          }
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
  int _retentionLimit = 0; // 0 = Unlimited, 50, 200
  String? _delegateTargetId;
  String? _delegateResumeConvId;
  List<AgentConversation> _targetConversations = const [];

  AgentRepository get _repo => ref.read(agentRepositoryProvider);

  List<AgentEntity> get _children => widget.allAgents
      .where((a) => a.parentId == widget.agent.id)
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _loadRetention();
  }

  @override
  void didUpdateWidget(covariant _AgentPanelChatTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.agent.id != widget.agent.id) {
      // Strict conversation isolation when switching agents.
      setState(() {
        _activeConvId = null;
        _messages = const [];
        _queuedMessages.clear();
        _isSending = false;
        _draftCtrl.clear();
        _delegateTargetId = null;
        _delegateResumeConvId = null;
        _targetConversations = const [];
        _showDelegateBar = false;
      });
      _loadRetention();
    }
  }

  @override
  void dispose() {
    _messagesScrollCtrl.dispose();
    _draftFocusNode.dispose();
    _draftCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRetention() async {
    final raw = await _repo.readStudioPref(
      widget.workspaceId,
      'chat_retention_${widget.agent.id}',
    );
    if (mounted) {
      setState(() => _retentionLimit = int.tryParse(raw ?? '') ?? 0);
    }
  }

  Future<void> _setRetention(int limit) async {
    setState(() => _retentionLimit = limit);
    await _repo.writeStudioPref(
      widget.workspaceId,
      'chat_retention_${widget.agent.id}',
      '$limit',
    );
  }

  Future<void> _selectConversation(String id) async {
    final msgs = await _repo.listMessages(id);
    if (!mounted) return;
    setState(() {
      _activeConvId = id;
      _messages = msgs;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_messagesScrollCtrl.hasClients) {
        _messagesScrollCtrl.jumpTo(
          _messagesScrollCtrl.position.maxScrollExtent,
        );
      }
    });
  }

  static String _deriveAgentChatTitle(String text) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return 'New Chat';
    return clean.length > 36 ? '${clean.substring(0, 36)}…' : clean;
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
    if (result != null && result.trim().isNotEmpty && mounted) {
      setState(() {
        final idx = _queuedMessages.indexWhere((q) => q.id == item.id);
        if (idx >= 0) {
          _queuedMessages[idx] = (id: item.id, prompt: result.trim());
        }
      });
    }
  }

  Future<void> _sendMessage({String? overridePrompt}) async {
    final text = (overridePrompt ?? _draftCtrl.text).trim();
    if (text.isEmpty) return;
    if (_isSending) {
      // Queue follow-up while agent is busy (Antigravity-style steering queue).
      if (overridePrompt == null) _draftCtrl.clear();
      setState(() {
        _queuedMessages.add((id: _uuid.v4(), prompt: text));
      });
      return;
    }
    var convId = _activeConvId;
    if (convId == null) {
      convId = _uuid.v4();
      await _repo.saveConversation(
        AgentConversation(
          id: convId,
          agentId: widget.agent.id,
          title: _deriveAgentChatTitle(text),
          channel: ConversationChannel.human,
          updatedAt: DateTime.now(),
        ),
      );
      _activeConvId = convId;
    } else if (_messages.isEmpty) {
      // Auto-title the conversation from its very first message.
      final res = await _repo.loadResources(widget.agent.id);
      final existing = res.conversations
          .where((c) => c.id == convId)
          .firstOrNull;
      if (existing != null &&
          (existing.title.trim().toLowerCase() == 'new chat' ||
              existing.title.startsWith('Chat '))) {
        await _repo.saveConversation(
          AgentConversation(
            id: existing.id,
            agentId: existing.agentId,
            title: _deriveAgentChatTitle(text),
            channel: existing.channel,
            updatedAt: DateTime.now(),
          ),
        );
      }
    }
    await _repo.addMessage(
      AgentMessage(
        id: _uuid.v4(),
        conversationId: convId,
        role: 'user',
        content: text,
        createdAt: DateTime.now(),
      ),
    );
    _draftCtrl.clear();
    ref.invalidate(agentResourcesProvider(widget.agent.id));
    await _selectConversation(convId);

    if (!mounted) return;
    setState(() => _isSending = true);
    widget.onExecutionStatusChanged(AgentStatus.active);
    var failed = false;
    final startedAt = DateTime.now();
    final events = <String>['Received manual chat prompt'];
    String? usedModelRef;
    var execStatus = ExecutionStatus.completed;
    String? execError;

    try {
      final res = await _repo.loadResources(widget.agent.id);
      if (!res.permissions.allowManualExecution) {
        execStatus = ExecutionStatus.blocked;
        events.add('Blocked: Manual execution disabled in Permissions');
        throw Exception(
          'Execution blocked by Permissions: "Manual execution (Chat)" is disabled for ${widget.agent.name}.',
        );
      }

      final hub = ref.read(modelHubControllerProvider(widget.workspaceId));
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
      final reasoningOpts = _reasoningOptionsForModel(
        matchedModel.modelIdentifier,
      );
      final reasoningEffort = reasoningOpts.contains(res.brain.reasoningMode)
          ? res.brain.reasoningMode
          : '';
      final reasoningCfg = AnticReasoningConfig(
        enabled: reasoningEffort.isNotEmpty && reasoningEffort != 'Off',
        effort: reasoningEffort,
      );

      final interactionMessages = _messages
          .where((m) => m.role != 'error')
          .map(
            (m) => m.role == 'assistant'
                ? AnticInteractionMessage.agent(m.content)
                : AnticInteractionMessage.human(m.content),
          )
          .toList(growable: false);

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

      final execLayer = AgentExecutionLayer(
        gateway: ref.read(modelProviderGatewayProvider),
        toolExecutor: BuiltinAgentToolExecutor(_repo),
        repo: _repo,
      );
      final turn = await execLayer.runTurn(
        agent: widget.agent,
        model: matchedModel,
        provider: provider,
        fallbackModel: fallbackModel,
        fallbackProvider: fallbackProvider,
        resources: res,
        initialMessages: interactionMessages,
        reasoning: reasoningCfg,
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

      await _repo.addMessage(
        AgentMessage(
          id: _uuid.v4(),
          conversationId: convId,
          role: 'assistant',
          content: reply,
          createdAt: DateTime.now(),
        ),
      );
      ref.invalidate(agentResourcesProvider(widget.agent.id));
      await _selectConversation(convId);
    } catch (e) {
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
          createdAt: DateTime.now(),
        ),
      );
      ref.invalidate(agentResourcesProvider(widget.agent.id));
      await _selectConversation(convId);
    } finally {
      final finishedAt = DateTime.now();
      await _repo.saveExecutionLog(
        AgentExecutionLog(
          id: _uuid.v4(),
          agentId: widget.agent.id,
          workspaceId: widget.workspaceId,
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
      ref.invalidate(agentResourcesProvider(widget.agent.id));
      widget.onExecutionStatusChanged(
        failed ? AgentStatus.error : AgentStatus.idle,
      );
      if (mounted) {
        setState(() => _isSending = false);
        if (_queuedMessages.isNotEmpty) {
          final next = _queuedMessages.removeAt(0);
          setState(() {});
          unawaited(
            Future.microtask(() => _sendMessage(overridePrompt: next.prompt)),
          );
        }
      }
    }
  }

  Future<void> _tryAttachClipboardImage() async {
    final path = await ClipboardImageService.readImageToTempFile();
    if (path == null || !mounted) return;
    final name = path.split(RegExp(r'[/\\]')).last;
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'png';
    final bytes = await File(path).length();
    final sizeLabel = bytes >= 1024 * 1024
        ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '${(bytes / 1024).toStringAsFixed(1)} KB';
    await _repo.saveKnowledgeFile(
      AgentKnowledgeFile(
        id: _uuid.v4(),
        agentId: widget.agent.id,
        name: name,
        sourceType: ext,
        sizeLabel: sizeLabel,
        indexed: false,
      ),
    );
    if (!mounted) return;
    ref.invalidate(agentResourcesProvider(widget.agent.id));
    final prefix = _draftCtrl.text.trim();
    _draftCtrl.text = prefix.isEmpty
        ? '[Attached: $name] '
        : '$prefix [Attached: $name]';
  }

  Future<void> _attachReference() async {
    final files = await ref
        .read(nativeFilePickerProvider)
        .pickFiles(allowMultiple: true);
    if (files.isEmpty || !mounted) return;
    for (final f in files) {
      await _repo.saveKnowledgeFile(
        AgentKnowledgeFile(
          id: _uuid.v4(),
          agentId: widget.agent.id,
          name: f.name,
          sourceType: f.extension,
          sizeLabel: f.formattedSize,
          indexed: false,
        ),
      );
    }
    ref.invalidate(agentResourcesProvider(widget.agent.id));
    final tags = files.map((f) => '[Attached: ${f.name}]').join(' ');
    final prefix = _draftCtrl.text.trim();
    _draftCtrl.text = prefix.isEmpty ? '$tags ' : '$prefix $tags';
  }

  Future<void> _loadTargetConversations(String targetId) async {
    final res = await _repo.loadResources(targetId);
    if (!mounted) return;
    final agentConvs = res.conversations
        .where((c) => c.channel == ConversationChannel.agent)
        .toList(growable: false);
    setState(() {
      _delegateTargetId = targetId;
      _targetConversations = agentConvs;
      _delegateResumeConvId = null;
    });
  }

  Future<void> _sendDelegation() async {
    final targetId = _delegateTargetId;
    final text = _draftCtrl.text.trim();
    if (targetId == null || text.isEmpty) return;
    await widget.onDelegateToChild(
      toAgentId: targetId,
      prompt: text,
      resumeConversationId: _delegateResumeConvId,
    );
    _draftCtrl.clear();
    if (mounted) setState(() => _showDelegateBar = false);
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
            final chatColumn = Column(
              children: [
                _buildChatToolbar(narrow, res),
                const Divider(height: 1),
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
                if (_children.isNotEmpty && _showDelegateBar)
                  _buildDelegateBar(),
                _buildComposer(res),
              ],
            );

            return Row(
              children: [
                if (showSidebar) ...[
                  SizedBox(
                    width: 174,
                    child: _buildHistoryPane(filtered, profileName),
                  ),
                  const VerticalDivider(width: 1),
                ],
                Expanded(child: chatColumn),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildChatToolbar(bool narrow, AgentResourcesBundle res) {
    final historyVisible = narrow ? _narrowHistoryOpen : _showHistory;
    final hub = ref.watch(modelHubControllerProvider(widget.workspaceId));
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
            const SizedBox(width: 2),
          ],
          _HeaderIconBtn(
            key: const ValueKey('chat-request-inspector'),
            tooltip: 'Inspect Provider Requests',
            icon: Icons.http_rounded,
            onTap: () => showRequestInspectorDialog(
              context,
              records: ref.read(modelProviderGatewayProvider).recentInspections,
            ),
          ),
          const SizedBox(width: 2),
          PopupMenuButton<int>(
            tooltip: 'Conversation retention',
            color: AnticColors.obsidian,
            onSelected: _setRetention,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 0, child: Text('Keep Unlimited')),
              PopupMenuItem(value: 50, child: Text('Keep Last 50')),
              PopupMenuItem(value: 200, child: Text('Keep Last 200')),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.history_toggle_off_rounded,
                    size: 13,
                    color: AnticColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _retentionLimit == 0 ? 'All' : 'Last $_retentionLimit',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AnticColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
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
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 11.5),
              decoration: const InputDecoration(
                hintText: 'Search chats…',
                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              ),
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
                : ListView.builder(
                    scrollCacheExtent: const ScrollCacheExtent.pixels(160),
                    itemCount: conversations.length,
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
                              InkWell(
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
                              InkWell(
                                onTap: () async {
                                  final ok = await confirmAnticDelete(
                                    context,
                                    title: 'Delete Chat?',
                                    message:
                                        'Delete "${c.title}" and all its messages?',
                                    confirmLabel: 'Delete',
                                  );
                                  if (ok) {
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
    final showThinking = _isSending || widget.isThinking;
    if (_messages.isEmpty && !showThinking) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Gap.lg),
          child: Text(
            'Start a conversation with ${widget.agent.name} or delegate a task below.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: AnticColors.textMuted),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, paneBox) {
        final contentMaxW = paneBox.maxWidth >= 900
            ? (paneBox.maxWidth * 0.80).clamp(680.0, 960.0)
            : paneBox.maxWidth;
        final maxHumanWidth = (contentMaxW - Gap.md * 2) * 0.77;
        final sidePad = paneBox.maxWidth >= 900
            ? ((paneBox.maxWidth - contentMaxW) / 2).clamp(Gap.md, 400.0)
            : Gap.md;
        return AnticKeyboardScrollScope(
          controller: _messagesScrollCtrl,
          builder: (context, scrollCtrl) => SelectionArea(
            child: ListView.builder(
              controller: scrollCtrl,
              padding: EdgeInsets.symmetric(horizontal: sidePad, vertical: Gap.md),
              scrollCacheExtent: const ScrollCacheExtent.pixels(220),
              itemCount: _messages.length + (showThinking ? 1 : 0),
          itemBuilder: (context, i) {
            if (i == _messages.length) {
              return Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    color: AnticColors.emerald.withValues(alpha: 0.08),
                    border: Border.all(
                      color: AnticColors.emerald.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: AnticColors.emerald,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${widget.agent.name} is processing…',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AnticColors.emerald,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            final m = _messages[i];
            final isUser = m.role == 'user';
            final isDelegator = m.role == 'delegator';
            final isError = m.role == 'error';

            if (isUser) {
              // Human message: right-aligned, capped at 77% width, no name header.
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxHumanWidth),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: AnticColors.mutedEmerald.withValues(alpha: 0.38),
                        border: Border.all(color: AnticColors.emeraldLine),
                      ),
                      child: Text(
                        m.content,
                        style: TextStyle(
                          fontSize: 13,
                          color: AnticColors.textPrimary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }

            // AI response: borderless full-width; Error/Delegator keep subtle tinted box.
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Container(
                width: double.infinity,
                padding: isError || isDelegator
                    ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
                    : const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                decoration: isError || isDelegator
                    ? BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: isError
                            ? AnticColors.danger.withValues(alpha: 0.10)
                            : AnticColors.heritageGold.withValues(alpha: 0.10),
                        border: Border.all(
                          color: isError
                              ? AnticColors.danger.withValues(alpha: 0.50)
                              : AnticColors.heritageGold.withValues(alpha: 0.45),
                        ),
                      )
                    : null,
                child: isError
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.error_outline_rounded,
                              size: 15,
                              color: AnticColors.danger,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              m.content,
                              style: TextStyle(
                                fontSize: 13,
                                color: AnticColors.danger,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnticAssistantReplyBody(content: m.content),
                          const SizedBox(height: 4),
                          Builder(
                            builder: (context) {
                              final sp = ref.watch(
                                workspaceSpeechControllerProvider(
                                  widget.workspaceId,
                                ),
                              );
                              final spCtrl = ref.read(
                                workspaceSpeechControllerProvider(
                                  widget.workspaceId,
                                ).notifier,
                              );
                              final isThis =
                                  sp.activeSpeakingMessageId == m.id;
                              final agentRes = ref
                                  .watch(agentResourcesProvider(widget.agent.id))
                                  .asData
                                  ?.value;
                              final modelLabel =
                                  (agentRes?.brain.modelName ?? '').trim();
                              return Row(
                                  children: [
                                    if (modelLabel.isNotEmpty) ...[
                                      Icon(
                                        Icons.auto_awesome_rounded,
                                        size: 11.5,
                                        color: AnticColors.emerald,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        modelLabel,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: AnticColors.emerald,
                                        ),
                                      ),
                                    ],
                                    const Spacer(),
                                    Tooltip(
                                      message: 'Copy message',
                                      child: InkWell(
                                        onTap: () => Clipboard.setData(
                                          ClipboardData(text: m.content),
                                        ),
                                        borderRadius: BorderRadius.circular(5),
                                        child: Padding(
                                          padding: const EdgeInsets.all(3),
                                          child: Icon(
                                            Icons.copy_rounded,
                                            size: 13.5,
                                            color: AnticColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    if (isThis && sp.isSpeaking)
                                    InkWell(
                                      onTap: spCtrl.stopSpeaking,
                                      borderRadius: BorderRadius.circular(5),
                                      child: Padding(
                                        padding: const EdgeInsets.all(3),
                                        child: Icon(
                                          Icons.stop_rounded,
                                          size: 14,
                                          color: AnticColors.danger,
                                        ),
                                      ),
                                    )
                                  else
                                    Tooltip(
                                      message:
                                          'Read aloud (${sp.defaultTtsConnection?.name ?? 'TTS'})',
                                      child: InkWell(
                                        onTap: () => spCtrl.speakMessage(
                                          messageId: m.id,
                                          text: m.content,
                                          agentId: widget.agent.id,
                                        ),
                                        borderRadius: BorderRadius.circular(5),
                                        child: Padding(
                                          padding: const EdgeInsets.all(3),
                                          child: Icon(
                                            Icons.volume_up_outlined,
                                            size: 14,
                                            color: AnticColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                            },
                          ),
                        ],
                      ),
              ),
            );
          },
        ),
        ),
        );
      },
    );
  }

  Widget _buildDelegateBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        border: Border(top: BorderSide(color: AnticColors.hairline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.alt_route_rounded,
                size: 14,
                color: AnticColors.heritageGold,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  dropdownColor: AnticColors.obsidian,
                  hint: const Text(
                    'Select child agent to delegate…',
                    style: TextStyle(fontSize: 11.5),
                  ),
                  value: _delegateTargetId,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AnticColors.textPrimary,
                  ),
                  items: [
                    for (final c in _children)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) _loadTargetConversations(v);
                  },
                ),
              ),
            ],
          ),
          if (_delegateTargetId != null) ...[
            const SizedBox(height: 4),
            DropdownButton<String?>(
              isExpanded: true,
              isDense: true,
              underline: const SizedBox.shrink(),
              dropdownColor: AnticColors.obsidian,
              value: _delegateResumeConvId,
              style: TextStyle(
                fontSize: 11,
                color: AnticColors.textSecondary,
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Start new agent thread'),
                ),
                for (final c in _targetConversations)
                  DropdownMenuItem<String?>(
                    value: c.id,
                    child: Text('Resume: ${c.title}'),
                  ),
              ],
              onChanged: (v) => setState(() => _delegateResumeConvId = v),
            ),
          ],
        ],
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
      return const ['Off', 'Standard', 'Extended'];
    }
    if (id.contains('gemini-2.5') ||
        id.contains('gemini-3') ||
        id.contains('qwen3') ||
        id.contains('deepseek-r1') ||
        id.contains('thinking')) {
      return const ['Off', 'Low', 'Medium', 'High'];
    }
    if (id.contains('qwq') || id.contains('reason')) {
      return const ['Off', 'Low', 'Medium', 'High'];
    }
    return const [];
  }

  Widget _buildComposer(AgentResourcesBundle res) {
    final sp = ref.watch(workspaceSpeechControllerProvider(widget.workspaceId));
    final spCtrl = ref.read(
      workspaceSpeechControllerProvider(widget.workspaceId).notifier,
    );
    if (sp.isRecording) {
      return Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AnticColors.surfaceRaised,
          border: Border(top: BorderSide(color: AnticColors.hairline)),
        ),
        child: LiveVoiceBar(
          liveTranscript: sp.liveTranscript,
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
    final reasoningOpts = _reasoningOptionsForModel(res.brain.modelName);
    final activeReasoning = reasoningOpts.contains(res.brain.reasoningMode)
        ? res.brain.reasoningMode
        : (reasoningOpts.isNotEmpty ? reasoningOpts.first : null);
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AnticColors.surfaceRaised,
        border: Border(top: BorderSide(color: AnticColors.hairline)),
      ),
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
                  setState(() {
                    final item = _queuedMessages.removeAt(oldIdx);
                    _queuedMessages.insert(newIdx, item);
                  });
                },
                onSteer: (msgId) {
                  setState(() {
                    final idx = _queuedMessages.indexWhere((q) => q.id == msgId);
                    if (idx > 0) {
                      final moved = _queuedMessages.removeAt(idx);
                      _queuedMessages.insert(0, moved);
                    }
                  });
                },
                onEdit: (item) {
                  final match = _queuedMessages
                      .where((q) => q.id == item.id)
                      .firstOrNull;
                  if (match != null) _editQueuedAgentMessage(match);
                },
                onDelete: (msgId) => setState(
                  () => _queuedMessages.removeWhere((q) => q.id == msgId),
                ),
              ),
            ),
          ],
          Row(
            children: [
          Tooltip(
            message: 'Attach file reference',
            child: InkWell(
              onTap: _attachReference,
              borderRadius: BorderRadius.circular(7),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  Icons.attach_file_rounded,
                  size: 16,
                  color: AnticColors.textSecondary,
                ),
              ),
            ),
          ),
          Builder(
            builder: (context) {
              final sp = ref.watch(
                workspaceSpeechControllerProvider(widget.workspaceId),
              );
              final spCtrl = ref.read(
                workspaceSpeechControllerProvider(widget.workspaceId).notifier,
              );
              return Tooltip(
                message: sp.isRecording
                    ? 'Stop recording & transcribe'
                    : 'Voice input (Push-to-talk STT)',
                child: InkWell(
                  key: const ValueKey('agent-chat-mic'),
                  onTap: sp.isTranscribing
                      ? null
                      : () async {
                          if (sp.isRecording) {
                            final text = await spCtrl.stopAndTranscribe();
                            if (text != null && text.isNotEmpty && mounted) {
                              final cur = _draftCtrl.text.trim();
                              _draftCtrl.text =
                                  cur.isEmpty ? text : '$cur $text';
                            }
                          } else {
                            await spCtrl.startRecording();
                          }
                        },
                  borderRadius: BorderRadius.circular(7),
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: sp.isTranscribing
                        ? SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: AnticColors.emerald,
                            ),
                          )
                        : Icon(
                            sp.isRecording
                                ? Icons.stop_circle_rounded
                                : Icons.mic_none_rounded,
                            size: 16,
                            color: sp.isRecording
                                ? AnticColors.danger
                                : AnticColors.textSecondary,
                          ),
                  ),
                ),
              );
            },
          ),
          if (reasoningOpts.isNotEmpty && activeReasoning != null) ...[
            const SizedBox(width: 2),
            PopupMenuButton<String>(
              key: const ValueKey('chat-reasoning-picker'),
              tooltip: 'Reasoning effort (${res.brain.modelName})',
              color: AnticColors.obsidian,
              onSelected: (v) async {
                await _repo.saveBrain(res.brain.copyWith(reasoningMode: v));
                ref.invalidate(agentResourcesProvider(widget.agent.id));
              },
              itemBuilder: (_) => [
                for (final opt in reasoningOpts)
                  PopupMenuItem(
                    value: opt,
                    child: Text('Reasoning: $opt'),
                  ),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  color: AnticColors.emerald.withValues(alpha: 0.10),
                  border: Border.all(color: AnticColors.emeraldLine),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.psychology_outlined,
                      size: 13.5,
                      color: AnticColors.emerald,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      activeReasoning,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.emerald,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (_children.isNotEmpty) ...[
            const SizedBox(width: 2),
            Tooltip(
              message: 'Delegate prompt to child agent',
              child: InkWell(
                onTap: () =>
                    setState(() => _showDelegateBar = !_showDelegateBar),
                borderRadius: BorderRadius.circular(7),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    color: _showDelegateBar
                        ? AnticColors.heritageGold.withValues(alpha: 0.16)
                        : Colors.transparent,
                    border: Border.all(
                      color: _showDelegateBar
                          ? AnticColors.heritageGold
                          : AnticColors.hairline,
                    ),
                  ),
                  child: Icon(
                    Icons.alt_route_rounded,
                    size: 15,
                    color: _showDelegateBar
                        ? AnticColors.heritageGold
                        : AnticColors.textSecondary,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(width: 6),
          Expanded(
            child: TextField(
              key: const ValueKey('panel-chat-input'),
              controller: _draftCtrl,
              focusNode: _draftFocusNode,
              minLines: 1,
              maxLines: 4,
              style: const TextStyle(fontSize: 12.5),
              onSubmitted: (_) =>
                  _showDelegateBar ? _sendDelegation() : _sendMessage(),
              decoration: InputDecoration(
                hintText: _showDelegateBar
                    ? 'Enter task to delegate…'
                    : 'Message ${widget.agent.name}…',
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            key: const ValueKey('panel-chat-send'),
            onTap: _showDelegateBar ? _sendDelegation : _sendMessage,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: _showDelegateBar
                    ? AnticColors.heritageGold
                    : AnticColors.emerald,
              ),
              child: Icon(
                _showDelegateBar
                    ? Icons.alt_route_rounded
                    : Icons.send_rounded,
                size: 15,
                color: AnticColors.onPrimary,
              ),
            ),
          ),
        ],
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
  skills('Skills', Icons.extension_outlined),
  tools('Tools', Icons.build_outlined),
  mcp('MCP', Icons.dns_outlined),
  knowledge('Knowledge', Icons.folder_outlined),
  permissions('Permissions', Icons.shield_outlined),
  activity('Activity', Icons.timeline_rounded);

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
  late String _iconKey;
  String? _parentId;

  AgentRepository get _repo => ref.read(agentRepositoryProvider);

  void _reload() => ref.invalidate(agentResourcesProvider(widget.agent.id));

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.agent.name);
    _descCtrl = TextEditingController(text: widget.agent.description ?? '');
    _iconKey = widget.agent.iconKey;
    _parentId = widget.agent.parentId;
  }

  @override
  void didUpdateWidget(covariant _AgentPanelConfigureTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.agent.id != widget.agent.id) {
      _nameCtrl.text = widget.agent.name;
      _descCtrl.text = widget.agent.description ?? '';
      _iconKey = widget.agent.iconKey;
      _parentId = widget.agent.parentId;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final resAsync = ref.watch(agentResourcesProvider(widget.agent.id));

    return resAsync.when(
      loading: () =>
          const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      error: (e, _) => Center(child: InlineMessage.error('$e')),
      data: (res) {
        String? badgeFor(_CfgSection s) => switch (s) {
          _CfgSection.memory =>
            res.memories.isEmpty ? null : '${res.memories.length}',
          _CfgSection.skills =>
            res.skills.isEmpty ? null : '${res.skills.where((x) => x.enabled).length}',
          _CfgSection.tools =>
            res.tools.isEmpty ? null : '${res.tools.where((x) => x.enabled).length}',
          _CfgSection.mcp =>
            res.mcpServers.isEmpty ? null : '${res.mcpServers.length}',
          _CfgSection.knowledge =>
            res.knowledgeFiles.isEmpty ? null : '${res.knowledgeFiles.length}',
          _CfgSection.activity =>
            res.executionLogs.isEmpty ? null : '${res.executionLogs.length}',
          _ => null,
        };

        const groups = [
          ('IDENTITY', [_CfgSection.overview, _CfgSection.soul]),
          ('INTELLIGENCE', [
            _CfgSection.brain,
            _CfgSection.memory,
            _CfgSection.models,
          ]),
          ('CAPABILITIES', [
            _CfgSection.skills,
            _CfgSection.tools,
            _CfgSection.mcp,
            _CfgSection.knowledge,
          ]),
          ('GOVERNANCE', [_CfgSection.permissions, _CfgSection.activity]),
        ];

        return LayoutBuilder(
          builder: (context, box) {
            final compact = box.maxWidth < 500;
            final content = SingleChildScrollView(
              padding: const EdgeInsets.all(Gap.md),
              child: _buildSectionBody(res),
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
                                Text(s.label),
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
      _CfgSection.brain => AgentBrainSection(
        key: ValueKey('brain-${widget.agent.id}'),
        brain: res.brain,
        onSave: (b) async {
          await _repo.saveBrain(b);
          _reload();
        },
      ),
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
        final hub = ref.watch(modelHubControllerProvider(widget.workspaceId));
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
      _CfgSection.activity => AgentActivitySection(
        logs: res.executionLogs,
        allAgents: widget.allAgents,
      ),
    };
  }

  Widget _buildAgentVoiceOverrideCard() {
    final sp = ref.watch(workspaceSpeechControllerProvider(widget.workspaceId));
    final spCtrl = ref.read(
      workspaceSpeechControllerProvider(widget.workspaceId).notifier,
    );
    final ttsConns = sp.connections
        .where((c) => c.kind.supportsTts)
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
        TextField(
          controller: _descCtrl,
          maxLines: 2,
          decoration: const InputDecoration(labelText: 'Description'),
        ),
        const SizedBox(height: Gap.sm),
        DropdownButtonFormField<String?>(
          isExpanded: true,
          initialValue: safeParentId,
          dropdownColor: AnticColors.obsidian,
          decoration: const InputDecoration(
            labelText: 'Parent agent',
            helperText:
                'Role (Root Orchestrator / Orchestrator / Specialized) is derived from hierarchy.',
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
            _MiniStat('Memories', '${res.memories.length}'),
            _MiniStat('Skills', '${res.skills.length}'),
            _MiniStat('Tools', '${res.tools.length}'),
            _MiniStat('MCP', '${res.mcpServers.length}'),
            _MiniStat('Activity', '${res.executionLogs.length}'),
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
                    'Child agents (${children.length})',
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
