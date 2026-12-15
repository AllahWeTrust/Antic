import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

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
    required this.expanded,
    required this.activeSection,
    required this.containerSize,
    required this.onDockChanged,
    required this.onToggleExpanded,
    required this.onSectionSelected,
  });

  final SidebarDockSide dockSide;
  final bool expanded;
  final StudioSection activeSection;
  final Size containerSize;
  final ValueChanged<SidebarDockSide> onDockChanged;
  final VoidCallback onToggleExpanded;
  final ValueChanged<StudioSection> onSectionSelected;

  @override
  State<FloatingStudioSidebar> createState() => _FloatingStudioSidebarState();
}

class _FloatingStudioSidebarState extends State<FloatingStudioSidebar> {
  Offset? _dragPos;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final rs = ResponsiveScale.of(context);
    final isHoriz = widget.dockSide.isHorizontal;
    final margin = rs.gap(12);

    final barW = isHoriz
        ? math.min(widget.containerSize.width - margin * 2, 232.0)
        : rs.sp(52).clamp(44.0, 56.0);
    final barH = isHoriz ? rs.sp(48).clamp(42.0, 52.0) : 228.0;

    final maxLeft = math.max(margin, widget.containerSize.width - barW - margin);
    final maxTop = math.max(margin, widget.containerSize.height - barH - margin);

    final docked = switch (widget.dockSide) {
      SidebarDockSide.left => Offset(margin, margin),
      SidebarDockSide.right => Offset(maxLeft, margin),
      SidebarDockSide.top => Offset(
        ((widget.containerSize.width - barW) / 2).clamp(margin, maxLeft),
        margin,
      ),
      SidebarDockSide.bottom => Offset(
        ((widget.containerSize.width - barW) / 2).clamp(margin, maxLeft),
        maxTop,
      ),
    };

    final pos = _dragPos ?? docked;

    final navItems = [
      _NavItem(
        key: const ValueKey('nav-agent-studio'),
        icon: Icons.hub_outlined,
        label: 'Agent Overview',
        horizontalBar: isHoriz,
        selected: widget.activeSection == StudioSection.agentStudio,
        onTap: () => widget.onSectionSelected(StudioSection.agentStudio),
      ),
      _NavItem(
        key: const ValueKey('nav-models'),
        icon: Icons.memory_rounded,
        label: 'Models',
        horizontalBar: isHoriz,
        selected: widget.activeSection == StudioSection.models,
        onTap: () => widget.onSectionSelected(StudioSection.models),
      ),
      _NavItem(
        key: const ValueKey('nav-workspace'),
        icon: Icons.workspaces_outlined,
        label: 'Workspace',
        horizontalBar: isHoriz,
        selected: widget.activeSection == StudioSection.workspace,
        onTap: () => widget.onSectionSelected(StudioSection.workspace),
      ),
      _NavItem(
        key: const ValueKey('nav-settings'),
        icon: Icons.settings_outlined,
        label: 'Settings',
        horizontalBar: isHoriz,
        selected: widget.activeSection == StudioSection.settings,
        onTap: () => widget.onSectionSelected(StudioSection.settings),
      ),
    ];

    final handle = Tooltip(
      message: 'Drag to dock to any edge',
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: Container(
          width: isHoriz ? 28 : null,
          height: isHoriz ? 28 : rs.sp(28).clamp(24.0, 32.0),
          alignment: Alignment.center,
          child: Icon(
            Icons.drag_indicator_rounded,
            size: rs.sp(16).clamp(14.0, 18.0),
            color: AnticColors.textMuted,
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
        onPanStart: (_) => setState(() => _dragPos = docked),
        onPanUpdate: (d) {
          final cur = (_dragPos ?? docked) + d.delta;
          setState(() {
            _dragPos = Offset(
              cur.dx.clamp(margin, maxLeft),
              cur.dy.clamp(margin, maxTop),
            );
          });
        },
        onPanEnd: (_) {
          final cur = _dragPos ?? docked;
          final cx = cur.dx + barW / 2;
          final cy = cur.dy + barH / 2;
          final w = widget.containerSize.width;
          final h = widget.containerSize.height;

          final dLeft = cx;
          final dRight = w - cx;
          final dTop = cy;
          final dBottom = h - cy;
          final minD = math.min(math.min(dLeft, dRight), math.min(dTop, dBottom));

          final target = minD == dTop
              ? SidebarDockSide.top
              : minD == dBottom
              ? SidebarDockSide.bottom
              : minD == dRight
              ? SidebarDockSide.right
              : SidebarDockSide.left;

          setState(() => _dragPos = null);
          if (target != widget.dockSide) {
            widget.onDockChanged(target);
          }
        },
        child: Semantics(
          container: true,
          label: 'Navigation sidebar',
          child: AnimatedContainer(
            key: const ValueKey('floating-sidebar'),
            duration: AnticMotion.fast,
            curve: AnticMotion.curve,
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
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool horizontalBar;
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

    return Tooltip(
      message: widget.label,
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
              height: widget.horizontalBar ? 34 : 38,
              padding: EdgeInsets.symmetric(
                horizontal: widget.horizontalBar ? 10 : 0,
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
              child: Center(
                child: Icon(widget.icon, size: 19, color: fg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
