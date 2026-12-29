import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/agent_icons.dart';
import '../../../domain/agent/agent.dart';
import '../../../domain/agent/agent_types.dart';

/// Renders one agent node on the hierarchy canvas.
///
/// - Radial & Graph views: luminous circular obsidian/gold/patina nodes.
/// - Tree view: clean rounded hierarchical cards.
class AgentNodeWidget extends StatefulWidget {
  const AgentNodeWidget({
    super.key,
    required this.agent,
    required this.viewMode,
    required this.selected,
    this.modelLabel,
    required this.isThinking,
    this.pulseProgress = 0.0,
    required this.isConnectSource,
    required this.isConnectingMode,
    required this.hasChildren,
    required this.isCollapsed,
    required this.hiddenCount,
    required this.onTap,
    required this.onDoubleTap,
    required this.onToggleCollapse,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  final AgentEntity agent;
  final HierarchyViewMode viewMode;
  final bool selected;
  final String? modelLabel;
  final bool isThinking;
  final double pulseProgress;
  final bool isConnectSource;
  final bool isConnectingMode;
  final bool hasChildren;
  final bool isCollapsed;
  final int hiddenCount;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;
  final VoidCallback onToggleCollapse;
  final ValueChanged<Offset> onDragUpdate;
  final VoidCallback onDragEnd;

  static Size sizeFor(AgentEntity a, HierarchyViewMode mode) {
    if (mode == HierarchyViewMode.tree) {
      return switch (a.type) {
        AgentType.rootOrchestrator => const Size(176, 72),
        AgentType.orchestrator => const Size(154, 66),
        AgentType.specialized => const Size(138, 56),
      };
    }
    return switch (a.type) {
      AgentType.rootOrchestrator => const Size(134, 134),
      AgentType.orchestrator => const Size(106, 106),
      AgentType.specialized => const Size(82, 82),
    };
  }

  @override
  State<AgentNodeWidget> createState() => _AgentNodeWidgetState();
}

class _AgentNodeWidgetState extends State<AgentNodeWidget> {
  bool _hovered = false;

  Color get _statusColor => switch (widget.agent.status) {
    AgentStatus.active => AnticColors.heritageGold,
    AgentStatus.idle => AnticColors.steelBright,
    AgentStatus.paused => AnticColors.heritageBronze,
    AgentStatus.error => AnticColors.danger,
  };

  @override
  Widget build(BuildContext context) {
    final a = widget.agent;
    final size = AgentNodeWidget.sizeFor(a, widget.viewMode);
    final isRoot = a.type == AgentType.rootOrchestrator;
    final isOrch = a.type == AgentType.orchestrator;
    final activeBorder = widget.selected
        ? AnticColors.emerald
        : widget.isConnectSource
        ? AnticColors.softEmerald
        : _hovered
        ? AnticColors.emeraldLine
        : isRoot
        ? AnticColors.heritageGold
        : isOrch
        ? AnticColors.mutedEmerald
        : AnticColors.hairline;

    final glowColor = widget.isThinking
        ? AnticColors.emerald
        : widget.selected
        ? AnticColors.emerald
        : widget.isConnectSource
        ? AnticColors.softEmerald
        : isRoot
        ? AnticColors.heritageGold
        : isOrch
        ? AnticColors.deepEmerald
        : Colors.transparent;

    final isTree = widget.viewMode == HierarchyViewMode.tree;
    final breath = widget.isThinking
        ? (0.5 + 0.5 * math.sin(widget.pulseProgress * math.pi * 2))
        : 0.0;
    return MouseRegion(
      cursor: widget.isConnectingMode
          ? SystemMouseCursors.precise
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: ValueKey('agent-node-${a.id}'),
        onTap: widget.onTap,
        onDoubleTap: widget.onDoubleTap,
        onPanUpdate: (d) => widget.onDragUpdate(d.delta),
        onPanEnd: (_) => widget.onDragEnd(),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            // Rotating luminous gradient thinking halo (Radial, Tree, & Graph)
            if (widget.isThinking)
              Positioned(
                left: -6,
                right: -6,
                top: -6,
                bottom: -6,
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _RotatingThinkingHaloPainter(
                      progress: widget.pulseProgress,
                      isRoundedRect: isTree,
                      borderRadius: isTree ? 16.0 : (size.width + 12) / 2,
                      primary: AnticColors.emerald,
                      secondary: AnticColors.heritageGold,
                      highlight: AnticColors.softEmerald,
                    ),
                  ),
                ),
              ),
            AnimatedContainer(
              duration: AnticMotion.fast,
              width: size.width,
              height: size.height,
              padding: EdgeInsets.all(isTree ? 8 : 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(
                  isTree ? 12 : size.width / 2,
                ),
                gradient: RadialGradient(
                  center: const Alignment(0, -0.3),
                  radius: 0.95,
                  colors: [
                    if (widget.isThinking)
                      AnticColors.emerald.withValues(alpha: 0.16 + breath * 0.12)
                    else if (widget.selected)
                      AnticColors.emerald.withValues(alpha: 0.18)
                    else if (isRoot)
                      AnticColors.heritageGold.withValues(alpha: 0.14)
                    else if (isOrch)
                      AnticColors.mutedEmerald.withValues(alpha: 0.35)
                    else
                      AnticColors.surfaceRaised,
                    AnticColors.obsidian.withValues(alpha: 0.98),
                  ],
                ),
                border: Border.all(
                  color: widget.isThinking ? AnticColors.emerald : activeBorder,
                  width: widget.isThinking || widget.selected || isRoot ? 2.2 : 1.2,
                ),
                boxShadow: [
                  if (glowColor != Colors.transparent)
                    BoxShadow(
                      color: glowColor.withValues(
                        alpha: widget.isThinking
                            ? (0.38 + breath * 0.32)
                            : widget.selected
                            ? 0.36
                            : isRoot
                            ? 0.26
                            : 0.16,
                      ),
                      blurRadius: widget.isThinking
                          ? (22 + breath * 14)
                          : (widget.selected ? 22 : 16),
                      spreadRadius: widget.isThinking
                          ? (2 + breath * 4)
                          : (widget.selected ? 2 : 0),
                    ),
                ],
              ),
              child: isTree
                  ? _treeContent(a)
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: size.width - 12,
                        child: _circleContent(a, isRoot, isOrch),
                      ),
                    ),
            ),
            // Live Thinking pill badge with rotating gradient border (like media gen)
            if (widget.isThinking)
              Positioned(
                top: -15,
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _RotatingThinkingHaloPainter(
                      progress: widget.pulseProgress,
                      isRoundedRect: true,
                      borderRadius: 999,
                      strokeWidth: 1.7,
                      showOuterWave: false,
                      primary: AnticColors.emerald,
                      secondary: AnticColors.heritageGold,
                      highlight: AnticColors.softEmerald,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: AnticColors.obsidian.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Opacity(
                            opacity: 0.55 + 0.45 * breath,
                            child: Transform.scale(
                              scale: 0.84 + 0.24 * breath,
                              child: Icon(
                                Icons.auto_awesome_rounded,
                                size: 10.5,
                                color: Color.lerp(
                                  AnticColors.emerald,
                                  AnticColors.softEmerald,
                                  breath,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Thinking',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              color: AnticColors.textPrimary,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.hasChildren)
              Positioned(
                bottom: -9,
                child: Tooltip(
                  message: widget.isCollapsed
                      ? 'Expand ${formatCompactCount(widget.hiddenCount)} hidden'
                      : 'Collapse branch',
                  child: GestureDetector(
                    key: ValueKey('agent-collapse-${a.id}'),
                    onTap: widget.onToggleCollapse,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: AnticColors.obsidian,
                        borderRadius: BorderRadius.circular(AnticRadii.pill),
                        border: Border.all(
                          color: widget.isCollapsed
                              ? AnticColors.gold
                              : AnticColors.hairline,
                        ),
                      ),
                      child: Text(
                        widget.isCollapsed
                            ? '+${formatCompactCount(widget.hiddenCount)}'
                            : '−',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: widget.isCollapsed
                              ? AnticColors.gold
                              : AnticColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _circleContent(AgentEntity a, bool isRoot, bool isOrch) {
    final iconSize = isRoot ? 26.0 : (isOrch ? 22.0 : 18.0);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          AgentIconCatalog.resolve(a.iconKey),
          size: iconSize,
          color: widget.selected
              ? AnticColors.emerald
              : isRoot
              ? AnticColors.heritageGold
              : isOrch
              ? AnticColors.softEmerald
              : AnticColors.textPrimary,
        ),
        SizedBox(height: isRoot ? 5 : 3),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            a.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: isRoot ? 12 : (isOrch ? 10.5 : 9.5),
              fontWeight: isRoot || isOrch ? FontWeight.w600 : FontWeight.w500,
              color: AnticColors.marble,
              height: 1.15,
            ),
          ),
        ),
        if (isRoot || isOrch) ...[
          const SizedBox(height: 3),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: AnticColors.patina.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(AnticRadii.pill),
              border: Border.all(
                color: AnticColors.patina.withValues(alpha: 0.6),
                width: 0.8,
              ),
            ),
            child: Text(
              isRoot ? 'Orchestrator' : a.type.label,
              style: TextStyle(
                fontSize: 8.5,
                color: AnticColors.patinaBright,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
        if (widget.modelLabel != null && widget.modelLabel!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              widget.modelLabel!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: isRoot ? 8.5 : (isOrch ? 8.0 : 7.5),
                fontWeight: FontWeight.w500,
                color: AnticColors.softEmerald,
                height: 1.1,
              ),
            ),
          ),
        ],
        const SizedBox(height: 3),
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: _statusColor,
            shape: BoxShape.circle,
          ),
        ),
      ],
    );
  }

  Widget _treeContent(AgentEntity a) {
    final isOrch = a.type.isOrchestrator;
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: (isOrch ? AnticColors.gold : AnticColors.patina).withValues(
              alpha: 0.16,
            ),
            border: Border.all(
              color: isOrch ? AnticColors.goldLine : AnticColors.patinaLine,
            ),
          ),
          child: Icon(
            AgentIconCatalog.resolve(a.iconKey),
            size: 16,
            color: isOrch ? AnticColors.gold : AnticColors.marble,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                a.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.marble,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: _statusColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      (widget.modelLabel != null &&
                              widget.modelLabel!.isNotEmpty)
                          ? widget.modelLabel!
                          : a.type.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        color: (widget.modelLabel != null &&
                                widget.modelLabel!.isNotEmpty)
                            ? AnticColors.softEmerald
                            : AnticColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RotatingThinkingHaloPainter extends CustomPainter {
  const _RotatingThinkingHaloPainter({
    required this.progress,
    required this.isRoundedRect,
    required this.borderRadius,
    required this.primary,
    required this.secondary,
    required this.highlight,
    this.strokeWidth = 2.6,
    this.showOuterWave = true,
  });

  final double progress;
  final bool isRoundedRect;
  final double borderRadius;
  final Color primary;
  final Color secondary;
  final Color highlight;
  final double strokeWidth;
  final bool showOuterWave;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final angle = progress * math.pi * 2;
    final shader = SweepGradient(
      colors: [
        primary.withValues(alpha: 0.12),
        primary,
        highlight,
        secondary,
        primary.withValues(alpha: 0.12),
      ],
      stops: const [0.0, 0.32, 0.55, 0.78, 1.0],
      transform: GradientRotation(angle),
    ).createShader(rect);

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = shader;

    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth + 3.0
      ..shader = shader
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeWidth / 2),
      Radius.circular(borderRadius),
    );
    if (isRoundedRect) {
      canvas.drawRRect(rrect, glowPaint);
      canvas.drawRRect(rrect, ringPaint);
    } else {
      final center = rect.center;
      final radius = math.min(size.width, size.height) / 2 - strokeWidth / 2;
      canvas.drawCircle(center, radius, glowPaint);
      canvas.drawCircle(center, radius, ringPaint);
    }

    if (showOuterWave) {
      final expand = progress * 14.0;
      final waveAlpha = ((1.0 - progress) * 0.45).clamp(0.0, 1.0);
      final wavePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = primary.withValues(alpha: waveAlpha);
      if (isRoundedRect) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            rect.inflate(expand),
            Radius.circular(borderRadius + expand * 0.5),
          ),
          wavePaint,
        );
      } else {
        final center = rect.center;
        final radius = math.min(size.width, size.height) / 2 + expand;
        canvas.drawCircle(center, radius, wavePaint);
      }
    }
  }

  @override
  bool shouldRepaint(_RotatingThinkingHaloPainter old) =>
      old.progress != progress ||
      old.primary != primary ||
      old.secondary != secondary ||
      old.isRoundedRect != isRoundedRect;
}
