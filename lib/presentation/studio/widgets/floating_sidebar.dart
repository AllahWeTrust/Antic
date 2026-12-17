import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/layout/edge_dock_layout.dart';
import '../../../core/layout/responsive_scale.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../domain/agent/agent_types.dart';

/// Fixed-size, 4-edge-snapping floating navigation rail.
///
/// - Snaps to the nearest edge (left, right, top, bottom) on release.
/// - Takes a vertical icon-rail layout on left/right edges and a horizontal
///   icon-bar layout on top/bottom edges.
/// - Non-resizable so it never overflows or obstructs the canvas.
class FloatingStudioSidebar extends StatefulWidget {
  const FloatingStudioSidebar({
    super.key,
    required this.dockSide,
    this.edgeOffset = 0.0,
    required this.expanded,
    required this.activeSection,
    required this.containerSize,
    required this.onDockChanged,
    required this.onToggleExpanded,
    required this.onSectionSelected,
  });

  final SidebarDockSide dockSide;
  final double edgeOffset;
  final bool expanded;
  final StudioSection activeSection;
  final Size containerSize;
  final void Function(SidebarDockSide side, {double? edgeOffset}) onDockChanged;
  final VoidCallback onToggleExpanded;
  final ValueChanged<StudioSection> onSectionSelected;

  @override
  State<FloatingStudioSidebar> createState() => _FloatingStudioSidebarState();
}

class _FloatingStudioSidebarState extends State<FloatingStudioSidebar> {
  Offset? _dragPos;
  SidebarDockSide? _liveSide;
  DateTime? _handleDownAt;

  SidebarDockSide _nearestEdge(double cx, double cy) {
    final w = widget.containerSize.width;
    final h = widget.containerSize.height;
    final dLeft = cx;
    final dRight = w - cx;
    final dTop = cy;
    final dBottom = h - cy;
    final minD = math.min(math.min(dLeft, dRight), math.min(dTop, dBottom));
    if (minD == dTop) return SidebarDockSide.top;
    if (minD == dBottom) return SidebarDockSide.bottom;
    if (minD == dRight) return SidebarDockSide.right;
    return SidebarDockSide.left;
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final rs = ResponsiveScale.of(context);
    final activeSide = _liveSide ?? widget.dockSide;
    final isHoriz = activeSide.isHorizontal;
    final margin = rs.gap(12);

    final showLabels = widget.expanded && widget.containerSize.width >= 480;
    double widthFor(bool horiz) => horiz
        ? math.min(
            widget.containerSize.width - margin * 2,
            showLabels ? 304.0 : 188.0,
          )
        : (showLabels ? 184.0 : rs.sp(52).clamp(44.0, 56.0));
    double heightFor(bool horiz) => horiz
        ? (showLabels ? 62.0 : rs.sp(48).clamp(42.0, 52.0))
        : 186.0;

    final barW = widthFor(isHoriz);
    final barH = heightFor(isHoriz);

    final dockedIsHoriz = widget.dockSide.isHorizontal;
    final dockedBarW = widthFor(dockedIsHoriz);
    final dockedBarH = heightFor(dockedIsHoriz);

    final dockedRect = EdgeDockResolver.sidebarRect(
      side: widget.dockSide,
      bounds: widget.containerSize,
      barW: dockedBarW,
      barH: dockedBarH,
      edgeOffset: widget.edgeOffset,
      margin: margin,
      occupied: EdgeDockResolver.fixedCanvasChromeRects(widget.containerSize),
    );
    final docked = dockedRect.topLeft;

    final pos = _dragPos ?? docked;

    final navItems = [
      _NavItem(
        key: const ValueKey('nav-agent-studio'),
        icon: Icons.hub_outlined,
        label: 'Agent Overview',
        horizontalBar: isHoriz,
        showLabel: showLabels,
        selected: widget.activeSection == StudioSection.agentStudio,
        onTap: () => widget.onSectionSelected(StudioSection.agentStudio),
      ),
      _NavItem(
        key: const ValueKey('nav-models'),
        icon: Icons.memory_rounded,
        label: 'Models',
        horizontalBar: isHoriz,
        showLabel: showLabels,
        selected: widget.activeSection == StudioSection.models,
        onTap: () => widget.onSectionSelected(StudioSection.models),
      ),
      _NavItem(
        key: const ValueKey('nav-workspace'),
        icon: Icons.workspaces_outlined,
        label: 'Workspace',
        horizontalBar: isHoriz,
        showLabel: showLabels,
        selected: widget.activeSection == StudioSection.workspace,
        onTap: () => widget.onSectionSelected(StudioSection.workspace),
      ),
    ];

    final handle = Tooltip(
      message: showLabels
          ? 'Click to collapse · Drag to dock to any edge'
          : 'Click to expand · Drag to dock to any edge',
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(
          key: const ValueKey('sidebar-toggle-expand'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _handleDownAt = DateTime.now(),
          onTapCancel: () => _handleDownAt = null,
          onTap: () {
            final down = _handleDownAt;
            _handleDownAt = null;
            if (_dragPos != null) return;
            if (down != null &&
                DateTime.now().difference(down).inMilliseconds > 280) {
              return;
            }
            widget.onToggleExpanded();
          },
          child: Container(
            width: isHoriz ? 28 : double.infinity,
            height: isHoriz ? 28 : rs.sp(28).clamp(24.0, 32.0),
            alignment: Alignment.center,
            child: Icon(
              Icons.drag_indicator_rounded,
              size: rs.sp(16).clamp(14.0, 18.0),
              color: AnticColors.textMuted,
            ),
          ),
        ),
      ),
    );

    return AnimatedPositioned(
      duration: _dragPos == null ? AnticMotion.medium : Duration.zero,
      curve: AnticMotion.curve,
      left: pos.dx,
      top: pos.dy,
      child: GestureDetector(
        onPanStart: (_) => setState(() {
          _dragPos = docked;
          _liveSide = widget.dockSide;
        }),
        onPanUpdate: (d) {
          final cur = (_dragPos ?? docked) + d.delta;
          final cx = cur.dx + barW / 2;
          final cy = cur.dy + barH / 2;
          final nextSide = _nearestEdge(cx, cy);
          final nextIsHoriz = nextSide.isHorizontal;
          final nextW = widthFor(nextIsHoriz);
          final nextH = heightFor(nextIsHoriz);
          final nextMaxLeft = math.max(
            margin,
            widget.containerSize.width - nextW - margin,
          );
          final nextMaxTop = math.max(
            margin,
            widget.containerSize.height - nextH - margin,
          );
          // Re-center around the drag center when switching between vertical & horizontal
          // so the bar morphs smoothly under the cursor without jumping away.
          final rawLeft = nextIsHoriz != isHoriz ? (cx - nextW / 2) : cur.dx;
          final rawTop = nextIsHoriz != isHoriz ? (cy - nextH / 2) : cur.dy;
          setState(() {
            _liveSide = nextSide;
            _dragPos = Offset(
              rawLeft.clamp(margin, nextMaxLeft),
              rawTop.clamp(margin, nextMaxTop),
            );
          });
        },
        onPanEnd: (_) {
          final cur = _dragPos ?? docked;
          final cx = cur.dx + barW / 2;
          final cy = cur.dy + barH / 2;
          final w = widget.containerSize.width;
          final h = widget.containerSize.height;
          final target = _liveSide ?? _nearestEdge(cx, cy);

          // Compute normalized 0..1 position along the target edge so the user
          // can freely position the sidebar anywhere along that edge.
          final targetIsHoriz = target.isHorizontal;
          final targetBarW = widthFor(targetIsHoriz);
          final targetBarH = heightFor(targetIsHoriz);
          final spanX = math.max(1.0, w - targetBarW - margin * 2);
          final spanY = math.max(1.0, h - targetBarH - margin * 2);
          final nextOffset = targetIsHoriz
              ? ((cx - targetBarW / 2 - margin) / spanX).clamp(0.0, 1.0)
              : ((cy - targetBarH / 2 - margin) / spanY).clamp(0.0, 1.0);

          setState(() {
            _dragPos = null;
            _liveSide = null;
          });
          widget.onDockChanged(target, edgeOffset: nextOffset);
        },
        child: Semantics(
          container: true,
          label: 'Navigation sidebar',
          child: Container(
            key: const ValueKey('floating-sidebar'),
            width: isHoriz ? null : barW,
            height: isHoriz ? barH : null,
            padding: EdgeInsets.symmetric(
              horizontal: rs.gap(isHoriz ? 8 : 6),
              vertical: rs.gap(isHoriz ? 5 : 8),
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AnticRadii.panel - 4),
              color: AnticColors.obsidian.withValues(alpha: 0.94),
              border: Border.all(
                color: _dragPos != null
                    ? AnticColors.gold
                    : AnticColors.goldLine.withValues(alpha: 0.45),
              ),
              boxShadow: [
                BoxShadow(
                  color: AnticColors.shadow,
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: isHoriz
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      handle,
                      const VerticalDivider(width: 12, indent: 6, endIndent: 6),
                      for (var i = 0; i < navItems.length; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        navItems[i],
                      ],
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      handle,
                      const Divider(height: 10),
                      for (var i = 0; i < navItems.length; i++) ...[
                        if (i > 0) const SizedBox(height: 4),
                        navItems[i],
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.horizontalBar,
    required this.showLabel,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool horizontalBar;
  final bool showLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.selected;
    final fg = active
        ? AnticColors.gold
        : _hovered
        ? AnticColors.marble
        : AnticColors.textSecondary;

    final content = widget.showLabel
        ? (widget.horizontalBar
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(widget.icon, size: 18, color: fg),
                    const SizedBox(height: 2),
                    Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                        color: fg,
                      ),
                    ),
                  ],
                )
              : Row(
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    Icon(widget.icon, size: 19, color: fg),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: active
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ))
        : Center(
            child: Icon(widget.icon, size: 19, color: fg),
          );

    return Tooltip(
      message: widget.showLabel ? '' : widget.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(AnticRadii.control),
            child: AnimatedContainer(
              duration: AnticMotion.fast,
              height: widget.horizontalBar
                  ? (widget.showLabel ? 48 : 34)
                  : 38,
              padding: EdgeInsets.symmetric(
                horizontal: widget.showLabel
                    ? 10
                    : (widget.horizontalBar ? 10 : 0),
                vertical: widget.horizontalBar && widget.showLabel ? 4 : 0,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AnticRadii.control),
                color: active
                    ? AnticColors.gold.withValues(alpha: 0.14)
                    : _hovered
                    ? AnticColors.gold.withValues(alpha: 0.08)
                    : Colors.transparent,
                border: Border.all(
                  color: active ? AnticColors.goldLine : Colors.transparent,
                ),
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}
