import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/agent/studio_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../domain/agent/agent.dart';
import '../../../domain/agent/agent_types.dart';
import '../layouts/hierarchy_layouts.dart';
import 'agent_node_widget.dart';
import 'contextual_action_menu.dart';

/// Bulk actions available when multiple agents are selected via Ctrl+Click
/// across Radial, Tree, and 3D Graph views.
enum BulkAgentAction { duplicate, moveToParent, pause, resume, delete }

class _ProjectedPoint {
  const _ProjectedPoint({
    required this.screen,
    required this.depth,
    required this.scale,
  });

  final Offset screen;
  final double depth;
  final double scale;
}

/// Centerpiece interactive hierarchy canvas supporting Radial, Tree, and
/// 3D Force-Directed Graph views with pan, zoom, 3D orbit rotation, persistent
/// node dragging, viewport culling, and contextual action menu.
class HierarchyCanvas extends StatefulWidget {
  const HierarchyCanvas({
    super.key,
    required this.agents,
    this.agentModelLabels = const {},
    required this.relationships,
    required this.viewMode,
    required this.treeOrientation,
    required this.selectedAgentId,
    this.selectedAgentIds = const {},
    required this.connectingFromId,
    required this.collapsedIds,
    required this.savedPositions,
    required this.thinkingAgentIds,
    required this.activeDelegations,
    required this.onSelectAgent,
    this.onToggleSelectAgent,
    required this.onOpenAgent,
    required this.onToggleCollapse,
    required this.onNodeMoved,
    this.onNodesMoved,
    required this.onCompleteConnection,
    required this.onCancelConnection,
    required this.onContextualAction,
    this.onBulkAction,
    required this.onToggleTreeOrientation,
    this.onResetLayout,
    this.initialZoom = 0.92,
    this.initialPan = Offset.zero,
    this.onCameraChanged,
    this.inspectorPopoverBuilder,
  });

  final List<AgentEntity> agents;
  final Map<String, String> agentModelLabels;
  final List<AgentRelationship> relationships;
  final HierarchyViewMode viewMode;
  final TreeOrientation treeOrientation;
  final String? selectedAgentId;
  final Set<String> selectedAgentIds;
  final String? connectingFromId;
  final Set<String> collapsedIds;
  final Map<String, (double, double)> savedPositions;
  final Set<String> thinkingAgentIds;
  final List<ActiveDelegation> activeDelegations;
  final ValueChanged<String?> onSelectAgent;
  final ValueChanged<String>? onToggleSelectAgent;
  final ValueChanged<AgentEntity> onOpenAgent;
  final ValueChanged<String> onToggleCollapse;
  final void Function(String agentId, double x, double y) onNodeMoved;
  final void Function(Map<String, (double, double)> updates)? onNodesMoved;
  final void Function(String sourceId, String targetId) onCompleteConnection;
  final VoidCallback onCancelConnection;
  final void Function(AgentEntity agent, ContextualAgentAction action)
  onContextualAction;
  final void Function(Set<String> agentIds, BulkAgentAction action)?
  onBulkAction;
  final VoidCallback onToggleTreeOrientation;
  final VoidCallback? onResetLayout;
  final double initialZoom;
  final Offset initialPan;
  final void Function(double zoom, Offset pan)? onCameraChanged;

  /// Optional builder for a floating inspector popover anchored near the
  /// selected node when Configure is clicked.
  final Widget Function(AgentEntity agent, Offset nodeScreenPos, Size canvasSize)?
  inspectorPopoverBuilder;

  @override
  State<HierarchyCanvas> createState() => _HierarchyCanvasState();
}

class _HierarchyCanvasState extends State<HierarchyCanvas>
    with TickerProviderStateMixin {
  late Offset _pan = widget.initialPan;
  late double _zoom = widget.initialZoom;
  final Map<String, Offset> _dragOverrides = {};
  final Map<String, bool> _ctrlAtPointerDown = {};
  late final AnimationController _pulseCtrl;
  LayoutResult? _cachedLayout;
  List<AgentEntity>? _cachedLayoutAgents;
  List<AgentRelationship>? _cachedLayoutRels;
  Set<String>? _cachedLayoutCollapsed;
  HierarchyViewMode? _cachedLayoutViewMode;
  TreeOrientation? _cachedLayoutOrientation;

  LayoutResult _resolveLayout() {
    if (_cachedLayout != null &&
        identical(_cachedLayoutAgents, widget.agents) &&
        identical(_cachedLayoutRels, widget.relationships) &&
        identical(_cachedLayoutCollapsed, widget.collapsedIds) &&
        _cachedLayoutViewMode == widget.viewMode &&
        _cachedLayoutOrientation == widget.treeOrientation) {
      return _cachedLayout!;
    }
    _cachedLayoutAgents = widget.agents;
    _cachedLayoutRels = widget.relationships;
    _cachedLayoutCollapsed = widget.collapsedIds;
    _cachedLayoutViewMode = widget.viewMode;
    _cachedLayoutOrientation = widget.treeOrientation;
    return _cachedLayout = switch (widget.viewMode) {
      HierarchyViewMode.radial => computeRadialLayout(
        widget.agents,
        widget.collapsedIds,
      ),
      HierarchyViewMode.tree => computeTreeLayout(
        widget.agents,
        widget.collapsedIds,
        widget.treeOrientation,
      ),
      HierarchyViewMode.graph => computeGraphLayout(
        widget.agents,
        widget.relationships,
        widget.collapsedIds,
      ),
    };
  }

  // 3D Graph camera angles (radians)
  double _yaw = 0.36;
  double _pitch = -0.24;
  bool _orbitMode = true;

  static const double _minZoom = 0.35;
  static const double _maxZoom = 2.2;
  static const double _cameraDist = 1100.0;

  bool get _is3dGraph => widget.viewMode == HierarchyViewMode.graph;
  bool get _hasLiveActivity =>
      widget.activeDelegations.isNotEmpty || widget.thinkingAgentIds.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (_hasLiveActivity) _pulseCtrl.repeat();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(HierarchyCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewMode != widget.viewMode ||
        oldWidget.treeOrientation != widget.treeOrientation) {
      _dragOverrides.clear();
    }
    if (_hasLiveActivity && !_pulseCtrl.isAnimating) {
      _pulseCtrl.repeat();
    } else if (!_hasLiveActivity && _pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
    }
  }

  double _zForAgent(AgentEntity a) {
    if (a.type == AgentType.rootOrchestrator) return 0;
    final h = a.id.hashCode;
    final sign = h.isEven ? 1.0 : -1.0;
    final frac = (h.abs() % 100) / 100.0;
    return a.type == AgentType.orchestrator
        ? sign * (45.0 + frac * 75.0)
        : sign * (95.0 + frac * 115.0);
  }

  _ProjectedPoint _project(
    Offset worldXY,
    double worldZ,
    Offset center,
  ) {
    if (!_is3dGraph) {
      return _ProjectedPoint(
        screen: center + _pan + worldXY * _zoom,
        depth: 0,
        scale: _zoom,
      );
    }

    // Rotate around Y (yaw) then X (pitch) with inverted Z-axis movement.
    final cosY = math.cos(_yaw);
    final sinY = math.sin(_yaw);
    final x1 = worldXY.dx * cosY - worldZ * sinY;
    final z1 = worldXY.dx * sinY + worldZ * cosY;

    final cosX = math.cos(_pitch);
    final sinX = math.sin(_pitch);
    final y2 = worldXY.dy * cosX + z1 * sinX;
    final z2 = -worldXY.dy * sinX + z1 * cosX;

    final persp = (_cameraDist / (_cameraDist + z2)).clamp(0.55, 1.55);
    return _ProjectedPoint(
      screen: center + _pan + Offset(x1, y2) * (_zoom * persp),
      depth: -z2,
      scale: _zoom * persp,
    );
  }

  /// Maps a 2D screen drag delta back into world (x, y) coordinates.
  Offset _screenDeltaToWorld(Offset delta, double depthScale) {
    final s = math.max(0.25, depthScale);
    if (!_is3dGraph) return delta / s;
    final cosY = math.cos(_yaw);
    final cosX = math.cos(_pitch);
    final dx = delta.dx / (s * (cosY.abs() < 0.25 ? (cosY < 0 ? -0.25 : 0.25) : cosY));
    final dy = delta.dy / (s * (cosX.abs() < 0.25 ? (cosX < 0 ? -0.25 : 0.25) : cosX));
    return Offset(dx, dy);
  }

  void _setZoom(double next, {Offset? focal, Size? size}) {
    final clamped = next.clamp(_minZoom, _maxZoom);
    if (focal != null && size != null) {
      final center = Offset(size.width / 2, size.height / 2);
      final worldBefore = (focal - center - _pan) / _zoom;
      setState(() {
        _zoom = clamped;
        _pan = focal - center - worldBefore * _zoom;
      });
    } else {
      setState(() => _zoom = clamped);
    }
  }

  void _fitToView(Map<String, Offset> positions, Size size) {
    if (positions.isEmpty || size.isEmpty) {
      setState(() {
        _pan = Offset.zero;
        _zoom = 0.92;
        _yaw = 0.36;
        _pitch = -0.24;
      });
      return;
    }
    var minX = double.infinity;
    var maxX = double.negativeInfinity;
    var minY = double.infinity;
    var maxY = double.negativeInfinity;
    for (final p in positions.values) {
      if (p.dx < minX) minX = p.dx;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dy > maxY) maxY = p.dy;
    }
    const pad = 160.0;
    final spanW = math.max(240.0, (maxX - minX) + pad * 2);
    final spanH = math.max(200.0, (maxY - minY) + pad * 2);
    final fitZoom = math
        .min(size.width / spanW, size.height / spanH)
        .clamp(_minZoom, 1.15);
    final mid = Offset((minX + maxX) / 2, (minY + maxY) / 2);
    setState(() {
      _zoom = fitZoom;
      _pan = -mid * fitZoom;
      if (_is3dGraph) {
        _yaw = 0.36;
        _pitch = -0.24;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final layout = _resolveLayout();

    final positions = <String, Offset>{
      for (final entry in layout.positions.entries)
        entry.key: _dragOverrides[entry.key] ??
            (widget.savedPositions[entry.key] != null
                ? Offset(
                    widget.savedPositions[entry.key]!.$1,
                    widget.savedPositions[entry.key]!.$2,
                  )
                : entry.value),
    };

    final childCounts = <String, int>{};
    for (final a in widget.agents) {
      if (a.parentId != null) {
        childCounts[a.parentId!] = (childCounts[a.parentId!] ?? 0) + 1;
      }
    }

    return SelectionContainer.disabled(
      child: LayoutBuilder(
        builder: (context, constraints) {
        final size = constraints.biggest;
        final center = Offset(size.width / 2, size.height / 2);

        final projected = <String, _ProjectedPoint>{};
        for (final a in widget.agents) {
          final w = positions[a.id];
          if (w == null) continue;
          projected[a.id] = _project(w, _zForAgent(a), center);
        }

        // Painter's algorithm: sort back-to-front by projected depth in 3D Graph.
        final orderedAgents = widget.agents
            .where((a) => projected.containsKey(a.id))
            .toList()
          ..sort(
            (a, b) => projected[a.id]!.depth.compareTo(projected[b.id]!.depth),
          );

        // Bounding box of all visible nodes (used for both Radial rings & 3D Graph grid).
        var minX = double.infinity;
        var maxX = double.negativeInfinity;
        var minY = double.infinity;
        var maxY = double.negativeInfinity;
        var minZ = double.infinity;
        var maxZ = double.negativeInfinity;

        for (final a in orderedAgents) {
          final pos = positions[a.id];
          if (pos == null) continue;
          final z = _zForAgent(a);
          if (pos.dx < minX) minX = pos.dx;
          if (pos.dx > maxX) maxX = pos.dx;
          if (pos.dy < minY) minY = pos.dy;
          if (pos.dy > maxY) maxY = pos.dy;
          if (z < minZ) minZ = z;
          if (z > maxZ) maxZ = z;
        }

        final hasNodes = minX.isFinite;
        final gridCenterXY = hasNodes
            ? Offset((minX + maxX) / 2, (minY + maxY) / 2)
            : Offset.zero;
        final gridCenterZ = hasNodes ? (minZ + maxZ) / 2 : 0.0;
        // Grid spans 3x width x 3x depth = 9x the nodes' occupied area.
        final contentSpanX = hasNodes ? math.max(180.0, (maxX - minX) + 120.0) : 220.0;
        final contentSpanZ = hasNodes ? math.max(180.0, (maxZ - minZ) + 120.0) : 220.0;
        final gridFloorY = hasNodes ? maxY + 95.0 : 180.0;

        // Radial concentric circles always follow the center of everything.
        final radialOriginXY = gridCenterXY;

        final effectiveSelectedIds = <String>{
          ...widget.selectedAgentIds,
          if (widget.selectedAgentId != null) widget.selectedAgentId!,
        };
        final isMultiSelected = effectiveSelectedIds.length > 1;
        final selectedAgent = (isMultiSelected || widget.selectedAgentId == null)
            ? null
            : orderedAgents
                  .where((a) => a.id == widget.selectedAgentId)
                  .firstOrNull;

        return ClipRect(
          child: Stack(
            children: [
              // Interactive canvas layer (pan, zoom, orbit, nodes).
              // Overlays (inspector popover, menus, controls) live outside
              // this Listener so scrolling inside them never zooms the canvas.
              Positioned.fill(
                child: Listener(
                  onPointerSignal: (event) {
                    if (event is PointerScrollEvent &&
                        event.scrollDelta.dy != 0) {
                      GestureBinding.instance.pointerSignalResolver.register(
                        event,
                        (ev) {
                          if (ev is! PointerScrollEvent || !mounted) return;
                          final factor = ev.scrollDelta.dy > 0 ? 0.9 : 1.11;
                          _setZoom(
                            _zoom * factor,
                            focal: ev.localPosition,
                            size: size,
                          );
                        },
                      );
                    }
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (widget.connectingFromId != null) {
                        widget.onCancelConnection();
                      } else {
                        widget.onSelectAgent(null);
                      }
                    },
                    onPanUpdate: (d) {
                      setState(() {
                        if (_is3dGraph && _orbitMode) {
                          _yaw -= d.delta.dx * 0.0075;
                          _pitch = (_pitch - d.delta.dy * 0.0065).clamp(
                            -1.15,
                            1.15,
                          );
                        } else {
                          _pan += d.delta;
                        }
                      });
                    },
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: AnimatedBuilder(
                            animation: _pulseCtrl,
                            builder: (context, _) => CustomPaint(
                              painter: _CanvasEdgesPainter(
                                agents: widget.agents,
                                relationships: widget.relationships,
                                activeDelegations: widget.activeDelegations,
                                pulseProgress: _pulseCtrl.value,
                                projected: projected,
                                viewMode: widget.viewMode,
                                treeOrientation: widget.treeOrientation,
                                selectedAgentIds: effectiveSelectedIds,
                                center: center,
                                pan: _pan,
                                zoom: _zoom,
                                yaw: _yaw,
                                pitch: _pitch,
                                radialOriginXY: radialOriginXY,
                                gridCenterXY: gridCenterXY,
                                gridCenterZ: gridCenterZ,
                                gridFloorY: gridFloorY,
                                contentSpanX: contentSpanX,
                                contentSpanZ: contentSpanZ,
                                project3d: (w, z) => _project(w, z, center),
                              ),
                            ),
                          ),
                        ),

                        for (final agent in orderedAgents)
                          Builder(
                            builder: (context) {
                              final p = projected[agent.id]!;
                              final nodeSize = AgentNodeWidget.sizeFor(
                                agent,
                                widget.viewMode,
                              );
                              final scaledW = nodeSize.width * p.scale;
                              final scaledH = nodeSize.height * p.scale;

                              if (p.screen.dx + scaledW < -40 ||
                                  p.screen.dx - scaledW > size.width + 40 ||
                                  p.screen.dy + scaledH < -40 ||
                                  p.screen.dy - scaledH > size.height + 40) {
                                return const SizedBox.shrink();
                              }

                              final depthOpacity = _is3dGraph
                                  ? (0.68 + ((p.depth + 260) / 520) * 0.32)
                                      .clamp(0.56, 1.0)
                                  : 1.0;

                              final isNodeSelected =
                                  effectiveSelectedIds.contains(agent.id);
                              return Positioned(
                                left: p.screen.dx - scaledW / 2,
                                top: p.screen.dy - scaledH / 2,
                                child: Opacity(
                                  opacity: isNodeSelected ? 1.0 : depthOpacity,
                                  child: Transform.scale(
                                    scale: p.scale,
                                    alignment: Alignment.topLeft,
                                    child: Listener(
                                      onPointerDown: (_) {
                                        _ctrlAtPointerDown[agent.id] =
                                            HardwareKeyboard
                                                .instance
                                                .isControlPressed ||
                                            HardwareKeyboard
                                                .instance
                                                .isMetaPressed;
                                      },
                                      child: widget.thinkingAgentIds
                                              .contains(agent.id)
                                          ? AnimatedBuilder(
                                              animation: _pulseCtrl,
                                              builder: (context, _) =>
                                                  AgentNodeWidget(
                                                agent: agent,
                                                viewMode: widget.viewMode,
                                                selected: isNodeSelected,
                                                modelLabel: widget
                                                    .agentModelLabels[agent.id],
                                                isThinking: true,
                                                pulseProgress: _pulseCtrl.value,
                                                isConnectSource: agent.id ==
                                                    widget.connectingFromId,
                                                isConnectingMode:
                                                    widget.connectingFromId !=
                                                    null,
                                                hasChildren:
                                                    (childCounts[agent.id] ??
                                                        0) >
                                                    0,
                                                isCollapsed: widget.collapsedIds
                                                    .contains(agent.id),
                                                hiddenCount:
                                                    layout.hiddenChildCounts[
                                                        agent.id] ??
                                                    0,
                                                onTap: () {
                                                  final ctrlHeld =
                                                      (_ctrlAtPointerDown
                                                              .remove(
                                                                agent.id,
                                                              ) ??
                                                          false) ||
                                                      HardwareKeyboard
                                                          .instance
                                                          .isControlPressed ||
                                                      HardwareKeyboard
                                                          .instance
                                                          .isMetaPressed;
                                                  if (widget.connectingFromId !=
                                                      null) {
                                                    if (widget
                                                            .connectingFromId !=
                                                        agent.id) {
                                                      widget
                                                          .onCompleteConnection(
                                                        widget
                                                            .connectingFromId!,
                                                        agent.id,
                                                      );
                                                    } else {
                                                      widget
                                                          .onCancelConnection();
                                                    }
                                                  } else if (ctrlHeld &&
                                                      widget.onToggleSelectAgent !=
                                                          null) {
                                                    widget
                                                        .onToggleSelectAgent!(
                                                      agent.id,
                                                    );
                                                  } else {
                                                    widget.onSelectAgent(
                                                      agent.id,
                                                    );
                                                  }
                                                },
                                                onDoubleTap: () =>
                                                    widget.onOpenAgent(agent),
                                                onToggleCollapse: () => widget
                                                    .onToggleCollapse(agent.id),
                                                onDragUpdate: (delta) {
                                                  final dWorld =
                                                      _screenDeltaToWorld(
                                                    delta,
                                                    p.scale,
                                                  );
                                                  final group =
                                                      effectiveSelectedIds
                                                                  .length >
                                                              1 &&
                                                          effectiveSelectedIds
                                                              .contains(
                                                                agent.id,
                                                              )
                                                      ? effectiveSelectedIds
                                                      : {agent.id};
                                                  setState(() {
                                                    for (final gid in group) {
                                                      final cur =
                                                          _dragOverrides[gid] ??
                                                          positions[gid] ??
                                                          Offset.zero;
                                                      _dragOverrides[gid] =
                                                          cur + dWorld;
                                                    }
                                                  });
                                                },
                                                onDragEnd: () {
                                                  final group =
                                                      effectiveSelectedIds
                                                                  .length >
                                                              1 &&
                                                          effectiveSelectedIds
                                                              .contains(
                                                                agent.id,
                                                              )
                                                      ? effectiveSelectedIds
                                                      : {agent.id};
                                                  if (group.length > 1 &&
                                                      widget.onNodesMoved !=
                                                          null) {
                                                    final updates =
                                                        <
                                                          String,
                                                          (double, double)
                                                        >{};
                                                    for (final gid in group) {
                                                      final cur =
                                                          _dragOverrides
                                                              .remove(gid);
                                                      if (cur != null) {
                                                        updates[gid] = (
                                                          cur.dx,
                                                          cur.dy,
                                                        );
                                                      }
                                                    }
                                                    if (updates.isNotEmpty) {
                                                      widget.onNodesMoved!(
                                                        updates,
                                                      );
                                                    }
                                                  } else {
                                                    final cur = _dragOverrides
                                                        .remove(agent.id);
                                                    if (cur != null) {
                                                      widget.onNodeMoved(
                                                        agent.id,
                                                        cur.dx,
                                                        cur.dy,
                                                      );
                                                    }
                                                  }
                                                },
                                              ),
                                            )
                                          : AgentNodeWidget(
                                      agent: agent,
                                      viewMode: widget.viewMode,
                                      selected: isNodeSelected,
                                      modelLabel:
                                          widget.agentModelLabels[agent.id],
                                      isThinking: false,
                                      isConnectSource:
                                          agent.id == widget.connectingFromId,
                                      isConnectingMode:
                                          widget.connectingFromId != null,
                                      hasChildren:
                                          (childCounts[agent.id] ?? 0) > 0,
                                      isCollapsed: widget.collapsedIds.contains(
                                        agent.id,
                                      ),
                                      hiddenCount:
                                          layout.hiddenChildCounts[agent.id] ??
                                          0,
                                      onTap: () {
                                        final ctrlHeld =
                                            (_ctrlAtPointerDown.remove(
                                                  agent.id,
                                                ) ??
                                                false) ||
                                            HardwareKeyboard
                                                .instance
                                                .isControlPressed ||
                                            HardwareKeyboard
                                                .instance
                                                .isMetaPressed;
                                        if (widget.connectingFromId != null) {
                                          if (widget.connectingFromId !=
                                              agent.id) {
                                            widget.onCompleteConnection(
                                              widget.connectingFromId!,
                                              agent.id,
                                            );
                                          } else {
                                            widget.onCancelConnection();
                                          }
                                        } else if (ctrlHeld &&
                                            widget.onToggleSelectAgent !=
                                                null) {
                                          widget.onToggleSelectAgent!(agent.id);
                                        } else {
                                          widget.onSelectAgent(agent.id);
                                        }
                                      },
                                      onDoubleTap: () =>
                                          widget.onOpenAgent(agent),
                                      onToggleCollapse: () =>
                                          widget.onToggleCollapse(agent.id),
                                      onDragUpdate: (screenDelta) {
                                        final worldDelta = _screenDeltaToWorld(
                                          screenDelta,
                                          p.scale,
                                        );
                                        final dragGroup = isNodeSelected &&
                                                effectiveSelectedIds.length > 1
                                            ? effectiveSelectedIds
                                            : {agent.id};
                                        setState(() {
                                          for (final id in dragGroup) {
                                            final base =
                                                _dragOverrides[id] ??
                                                positions[id] ??
                                                Offset.zero;
                                            _dragOverrides[id] =
                                                base + worldDelta;
                                          }
                                        });
                                      },
                                      onDragEnd: () {
                                        final dragGroup = isNodeSelected &&
                                                effectiveSelectedIds.length > 1
                                            ? effectiveSelectedIds
                                            : {agent.id};
                                        final moved = <String, (double, double)>{};
                                        for (final id in dragGroup) {
                                          final pos = _dragOverrides[id];
                                          if (pos != null) {
                                            moved[id] = (pos.dx, pos.dy);
                                          }
                                        }
                                        if (moved.isEmpty) return;
                                        if (moved.length > 1 &&
                                            widget.onNodesMoved != null) {
                                          widget.onNodesMoved!(moved);
                                        } else {
                                          for (final e in moved.entries) {
                                            widget.onNodeMoved(
                                              e.key,
                                              e.value.$1,
                                              e.value.$2,
                                            );
                                          }
                                        }
                                        setState(() {
                                          for (final id in moved.keys) {
                                            _dragOverrides.remove(id);
                                          }
                                        });
                                      },
                                    ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),

              if (isMultiSelected &&
                  widget.connectingFromId == null &&
                  widget.onBulkAction != null)
                Positioned(
                  top: 12,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _BulkSelectionBar(
                      count: effectiveSelectedIds.length,
                      onAction: (action) => widget.onBulkAction!(
                        Set<String>.from(effectiveSelectedIds),
                        action,
                      ),
                      onClear: () => widget.onSelectAgent(null),
                    ),
                  ),
                ),

              if (selectedAgent != null && widget.connectingFromId == null)
                Builder(
                  builder: (context) {
                    final p = projected[selectedAgent.id]!;
                    final nodeH =
                        AgentNodeWidget.sizeFor(
                          selectedAgent,
                          widget.viewMode,
                        ).height *
                        p.scale;
                    return ContextualActionMenu(
                      anchor: Offset(p.screen.dx, p.screen.dy - nodeH / 2),
                      canvasSize: size,
                      canAddSibling: selectedAgent.parentId != null,
                      onAction: (action) =>
                          widget.onContextualAction(selectedAgent, action),
                    );
                  },
                ),

              if (selectedAgent != null &&
                  widget.inspectorPopoverBuilder != null)
                widget.inspectorPopoverBuilder!(
                  selectedAgent,
                  projected[selectedAgent.id]!.screen,
                  size,
                ),

                  if (widget.connectingFromId != null)
                    Positioned(
                      top: 12,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: AnticColors.obsidian.withValues(alpha: 0.95),
                            borderRadius: BorderRadius.circular(
                              AnticRadii.pill,
                            ),
                            border: Border.all(color: AnticColors.patinaBright),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.link_rounded,
                                size: 16,
                                color: AnticColors.patinaBright,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Click another agent to create a relationship',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AnticColors.marble,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Tooltip(
                                message: 'Cancel connection',
                                child: InkWell(
                                  onTap: widget.onCancelConnection,
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 16,
                                    color: AnticColors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  Positioned(
                    top: 12,
                    right: 12,
                    child: _CanvasZoomControls(
                      zoom: _zoom,
                      showTreeOrientation:
                          widget.viewMode == HierarchyViewMode.tree,
                      treeOrientation: widget.treeOrientation,
                      show3dToggle: _is3dGraph,
                      orbitMode: _orbitMode,
                      onToggleOrbit: () =>
                          setState(() => _orbitMode = !_orbitMode),
                      onZoomOut: () => _setZoom(_zoom * 0.85),
                      onZoomIn: () => _setZoom(_zoom * 1.18),
                      onFit: () => _fitToView(positions, size),
                      onResetLayout: widget.onResetLayout,
                      viewModeLabel: widget.viewMode.label,
                      onToggleTreeOrientation: widget.onToggleTreeOrientation,
                    ),
                  ),

                  Positioned(
                    left: 14,
                    bottom: 12,
                    child: _CanvasPill(
                      icon: switch (widget.viewMode) {
                        HierarchyViewMode.radial => Icons.track_changes_rounded,
                        HierarchyViewMode.tree => Icons.account_tree_outlined,
                        HierarchyViewMode.graph => Icons.threed_rotation_rounded,
                      },
                      label: _is3dGraph
                          ? '3D Graph View'
                          : '${widget.viewMode.label} View',
                    ),
                  ),
              Positioned(
                right: 54,
                bottom: 12,
                child: _CanvasPill(
                  icon: Icons.hub_outlined,
                  label:
                      '${formatCompactCount(widget.agents.length)} Agents  ·  '
                      '${formatCompactCount(widget.relationships.length)} Links',
                ),
              ),
            ],
          ),
        );
      },
      ),
    );
  }
}

class _CanvasZoomControls extends StatelessWidget {
  const _CanvasZoomControls({
    required this.zoom,
    required this.showTreeOrientation,
    required this.treeOrientation,
    required this.show3dToggle,
    required this.orbitMode,
    required this.onToggleOrbit,
    required this.onZoomOut,
    required this.onZoomIn,
    required this.onFit,
    this.onResetLayout,
    required this.viewModeLabel,
    required this.onToggleTreeOrientation,
  });

  final double zoom;
  final bool showTreeOrientation;
  final TreeOrientation treeOrientation;
  final bool show3dToggle;
  final bool orbitMode;
  final VoidCallback onToggleOrbit;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomIn;
  final VoidCallback onFit;
  final VoidCallback? onResetLayout;
  final String viewModeLabel;
  final VoidCallback onToggleTreeOrientation;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AnticColors.obsidian.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(AnticRadii.control),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (show3dToggle) ...[
            Tooltip(
              message: orbitMode
                  ? '3D Orbit active (click for Pan)'
                  : 'Pan active (click for 3D Orbit)',
              child: InkWell(
                key: const ValueKey('graph-orbit-toggle'),
                onTap: onToggleOrbit,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    orbitMode
                        ? Icons.threed_rotation_rounded
                        : Icons.pan_tool_outlined,
                    size: 16,
                    color: AnticColors.gold,
                  ),
                ),
              ),
            ),
            const VerticalDivider(width: 8, indent: 6, endIndent: 6),
          ],
          if (showTreeOrientation) ...[
            Tooltip(
              message: treeOrientation == TreeOrientation.vertical
                  ? 'Switch to horizontal tree'
                  : 'Switch to vertical tree',
              child: InkWell(
                key: const ValueKey('tree-orientation-toggle'),
                onTap: onToggleTreeOrientation,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    treeOrientation == TreeOrientation.vertical
                        ? Icons.swap_horiz_rounded
                        : Icons.swap_vert_rounded,
                    size: 16,
                    color: AnticColors.gold,
                  ),
                ),
              ),
            ),
            const VerticalDivider(width: 8, indent: 6, endIndent: 6),
          ],
          Tooltip(
            message: 'Zoom out',
            child: InkWell(
              key: const ValueKey('canvas-zoom-out'),
              onTap: onZoomOut,
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  Icons.remove_rounded,
                  size: 15,
                  color: AnticColors.marble,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '${(zoom * 100).round()}%',
              style: TextStyle(
                fontSize: 11.5,
                color: AnticColors.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Tooltip(
            message: 'Zoom in',
            child: InkWell(
              key: const ValueKey('canvas-zoom-in'),
              onTap: onZoomIn,
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  Icons.add_rounded,
                  size: 15,
                  color: AnticColors.marble,
                ),
              ),
            ),
          ),
          const VerticalDivider(width: 8, indent: 6, endIndent: 6),
          Tooltip(
            message: 'Fit hierarchy to screen',
            child: InkWell(
              key: const ValueKey('canvas-fit'),
              onTap: onFit,
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                  Icons.fit_screen_outlined,
                  size: 15,
                  color: AnticColors.marble,
                ),
              ),
            ),
          ),
          if (onResetLayout != null)
            Tooltip(
              message: 'Reset $viewModeLabel layout positions',
              child: InkWell(
                key: const ValueKey('canvas-reset-layout'),
                onTap: onResetLayout,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    Icons.restart_alt_rounded,
                    size: 15,
                    color: AnticColors.marble,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CanvasPill extends StatelessWidget {
  const _CanvasPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AnticColors.obsidian.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(AnticRadii.pill),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AnticColors.gold),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: AnticColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _CanvasEdgesPainter extends CustomPainter {
  const _CanvasEdgesPainter({
    required this.agents,
    required this.relationships,
    required this.activeDelegations,
    required this.pulseProgress,
    required this.projected,
    required this.viewMode,
    required this.treeOrientation,
    required this.selectedAgentIds,
    required this.center,
    required this.pan,
    required this.zoom,
    required this.yaw,
    required this.pitch,
    required this.radialOriginXY,
    required this.gridCenterXY,
    required this.gridCenterZ,
    required this.gridFloorY,
    required this.contentSpanX,
    required this.contentSpanZ,
    required this.project3d,
  });

  final List<AgentEntity> agents;
  final List<AgentRelationship> relationships;
  final List<ActiveDelegation> activeDelegations;
  final double pulseProgress;
  final Map<String, _ProjectedPoint> projected;
  final HierarchyViewMode viewMode;
  final TreeOrientation treeOrientation;
  final Set<String> selectedAgentIds;
  final Offset center;
  final Offset pan;
  final double zoom;
  final double yaw;
  final double pitch;
  final Offset radialOriginXY;
  final Offset gridCenterXY;
  final double gridCenterZ;
  final double gridFloorY;
  final double contentSpanX;
  final double contentSpanZ;
  final _ProjectedPoint Function(Offset worldXY, double z) project3d;

  @override
  void paint(Canvas canvas, Size size) {
    // Radial orbit guides always follow the center of all visible nodes.
    if (viewMode == HierarchyViewMode.radial) {
      final origin = center + pan + radialOriginXY * zoom;
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = AnticColors.gold.withValues(alpha: 0.11);
      final maxDist = math.max(
        395.0,
        math.max(contentSpanX, contentSpanZ) * 0.52,
      );
      for (final f in [0.35, 0.62, 1.0]) {
        canvas.drawCircle(origin, maxDist * f * zoom, ringPaint);
      }
    }

    // 3x3 square 3D grid centered on the nodes with total area = 9x the
    // occupied content area (3 * spanX by 3 * spanZ).
    if (viewMode == HierarchyViewMode.graph) {
      final gridPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = AnticColors.gold.withValues(alpha: 0.12);
      final side = math.max(contentSpanX, contentSpanZ);
      final halfTotal = (side * 1.5).clamp(240.0, 1200.0); // 3 * side total -> 9x area
      final cell = (halfTotal * 2) / 3.0;
      for (var i = 0; i <= 3; i++) {
        final offset = -halfTotal + i * cell;
        final a = project3d(
          Offset(gridCenterXY.dx + offset, gridFloorY),
          gridCenterZ - halfTotal,
        ).screen;
        final b = project3d(
          Offset(gridCenterXY.dx + offset, gridFloorY),
          gridCenterZ + halfTotal,
        ).screen;
        canvas.drawLine(a, b, gridPaint);

        final c = project3d(
          Offset(gridCenterXY.dx - halfTotal, gridFloorY),
          gridCenterZ + offset,
        ).screen;
        final d = project3d(
          Offset(gridCenterXY.dx + halfTotal, gridFloorY),
          gridCenterZ + offset,
        ).screen;
        canvas.drawLine(c, d, gridPaint);
      }
    }

    // Parent-child hierarchy edges
    for (final a in agents) {
      final pid = a.parentId;
      if (pid == null) continue;
      final pProj = projected[pid];
      final cProj = projected[a.id];
      if (pProj == null || cProj == null) continue;

      final p = pProj.screen;
      final c = cProj.screen;
      final isHighlighted =
          selectedAgentIds.contains(a.id) || selectedAgentIds.contains(pid);

      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isHighlighted ? 2.0 : 1.3
        ..color = isHighlighted
            ? AnticColors.gold.withValues(alpha: 0.85)
            : AnticColors.gold.withValues(alpha: 0.35);

      if (viewMode == HierarchyViewMode.tree) {
        final path = Path()..moveTo(p.dx, p.dy);
        if (treeOrientation == TreeOrientation.vertical) {
          final midY = (p.dy + c.dy) / 2;
          path.cubicTo(p.dx, midY, c.dx, midY, c.dx, c.dy);
        } else {
          final midX = (p.dx + c.dx) / 2;
          path.cubicTo(midX, p.dy, midX, c.dy, c.dx, c.dy);
        }
        canvas.drawPath(path, paint);
      } else {
        canvas.drawLine(p, c, paint);
      }
    }

    // Cross-agent relationship edges in 3D Graph View
    if (viewMode == HierarchyViewMode.graph) {
      for (final r in relationships) {
        final sProj = projected[r.sourceAgentId];
        final tProj = projected[r.targetAgentId];
        if (sProj == null || tProj == null) continue;
        final s = sProj.screen;
        final t = tProj.screen;

        final color = switch (r.type) {
          RelationshipType.communication => AnticColors.emerald,
          RelationshipType.delegation => AnticColors.heritageGold,
          RelationshipType.dependency => AnticColors.steelBright,
          RelationshipType.sharedResource => AnticColors.softEmerald,
        };
        final isSel =
            selectedAgentIds.contains(r.sourceAgentId) ||
            selectedAgentIds.contains(r.targetAgentId);

        final mid = Offset((s.dx + t.dx) / 2, (s.dy + t.dy) / 2);
        final perp = Offset(-(t.dy - s.dy), t.dx - s.dx);
        final len = math.max(1.0, perp.distance);
        final ctrl = mid + Offset(perp.dx / len * 26, perp.dy / len * 26);

        final path = Path()
          ..moveTo(s.dx, s.dy)
          ..quadraticBezierTo(ctrl.dx, ctrl.dy, t.dx, t.dy);

        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSel ? 2.0 : 1.3
          ..color = color.withValues(alpha: isSel ? 0.85 : 0.48);
        canvas.drawPath(path, paint);
      }
    }

    // Live delegation energy pulses animated across Radial, Tree, and 3D Graph!
    for (final d in activeDelegations) {
      final sProj = projected[d.sourceAgentId];
      final tProj = projected[d.targetAgentId];
      if (sProj == null || tProj == null) continue;
      final s = sProj.screen;
      final t = tProj.screen;

      // Outer luminous glow beam + vivid rotating-gradient core beam
      final outerBeam = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7.0
        ..color = AnticColors.emerald.withValues(alpha: 0.28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
      canvas.drawLine(s, t, outerBeam);

      final beamPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..shader = LinearGradient(
          colors: [
            AnticColors.emerald,
            AnticColors.heritageGold,
            AnticColors.softEmerald,
          ],
        ).createShader(Rect.fromPoints(s, t));
      canvas.drawLine(s, t, beamPaint);

      // Two staggered traveling energy comets from orchestrator -> child
      for (final offset in const [0.0, 0.5]) {
        final phase = (pulseProgress + offset) % 1.0;
        final pos = Offset.lerp(s, t, phase)!;
        final haloPaint = Paint()
          ..color = AnticColors.emerald.withValues(alpha: 0.58)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
        canvas.drawCircle(pos, 13, haloPaint);

        final midPaint = Paint()
          ..color = AnticColors.softEmerald.withValues(alpha: 0.9);
        canvas.drawCircle(pos, 6.2, midPaint);

        final corePaint = Paint()..color = AnticColors.heritageGold;
        canvas.drawCircle(pos, 3.6, corePaint);
      }
    }
  }

  @override
  bool shouldRepaint(_CanvasEdgesPainter old) =>
      old.pulseProgress != pulseProgress ||
      old.viewMode != viewMode ||
      old.treeOrientation != treeOrientation ||
      old.center != center ||
      old.pan != pan ||
      old.zoom != zoom ||
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.radialOriginXY != radialOriginXY ||
      old.gridCenterXY != gridCenterXY ||
      old.gridCenterZ != gridCenterZ ||
      old.gridFloorY != gridFloorY ||
      old.contentSpanX != contentSpanX ||
      old.contentSpanZ != contentSpanZ ||
      !identical(old.agents, agents) ||
      !identical(old.relationships, relationships) ||
      !identical(old.activeDelegations, activeDelegations) ||
      old.selectedAgentIds.length != selectedAgentIds.length ||
      !old.selectedAgentIds.containsAll(selectedAgentIds) ||
      old.projected.length != projected.length;
}

class _BulkSelectionBar extends StatelessWidget {
  const _BulkSelectionBar({
    required this.count,
    required this.onAction,
    required this.onClear,
  });

  final int count;
  final ValueChanged<BulkAgentAction> onAction;
  final VoidCallback onClear;

  Widget _btn({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) {
    final c = color ?? AnticColors.textPrimary;
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14.5, color: c),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: c,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Container(
      key: const ValueKey('canvas-bulk-action-bar'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AnticColors.obsidian.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(AnticRadii.pill),
        border: Border.all(color: AnticColors.emeraldLine),
        boxShadow: [
          BoxShadow(
            color: AnticColors.shadow.withValues(alpha: 0.45),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: AnticColors.emerald.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(AnticRadii.pill),
            ),
            child: Text(
              '${formatCompactCount(count)} selected',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AnticColors.emerald,
              ),
            ),
          ),
          const SizedBox(width: 6),
          _btn(
            key: const ValueKey('bulk-duplicate'),
            icon: Icons.copy_all_rounded,
            label: 'Duplicate',
            onTap: () => onAction(BulkAgentAction.duplicate),
          ),
          _btn(
            key: const ValueKey('bulk-move'),
            icon: Icons.drive_file_move_outlined,
            label: 'Move',
            onTap: () => onAction(BulkAgentAction.moveToParent),
          ),
          _btn(
            key: const ValueKey('bulk-pause'),
            icon: Icons.pause_circle_outline_rounded,
            label: 'Pause',
            onTap: () => onAction(BulkAgentAction.pause),
          ),
          _btn(
            key: const ValueKey('bulk-resume'),
            icon: Icons.play_circle_outline_rounded,
            label: 'Resume',
            onTap: () => onAction(BulkAgentAction.resume),
          ),
          _btn(
            key: const ValueKey('bulk-delete'),
            icon: Icons.delete_outline_rounded,
            label: 'Delete',
            color: AnticColors.danger,
            onTap: () => onAction(BulkAgentAction.delete),
          ),
          const SizedBox(width: 2),
          Tooltip(
            message: 'Clear selection',
            child: InkWell(
              key: const ValueKey('bulk-clear'),
              onTap: onClear,
              borderRadius: BorderRadius.circular(999),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.close_rounded,
                  size: 15,
                  color: AnticColors.textMuted,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
