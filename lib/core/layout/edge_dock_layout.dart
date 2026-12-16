import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/agent/agent_types.dart';

/// Deterministic collision-free edge-docking resolver shared across all
/// draggable & edge-snapping Studio elements (floating sidebar, minimized
/// agent squircle, and fixed canvas chrome).
abstract final class EdgeDockResolver {
  /// Returns the fixed canvas HUD rects (zoom controls, view pill, bottom-right
  /// agent count + settings button) that edge-docked draggables must never cover.
  static List<Rect> fixedCanvasChromeRects(Size bounds) => [
    // Top-right zoom / orbit / reset toolbar
    Rect.fromLTWH(math.max(0, bounds.width - 210), 8, 202, 42),
    // Bottom-left view mode pill
    Rect.fromLTWH(8, math.max(0, bounds.height - 44), 146, 38),
    // Bottom-right agents count pill + App Settings button
    Rect.fromLTWH(
      math.max(0, bounds.width - 224),
      math.max(0, bounds.height - 48),
      216,
      44,
    ),
  ];

  /// Computes the docked rect of [FloatingStudioSidebar] at [edgeOffset]
  /// (`0.0..1.0` along the chosen [side]) before collision shifting.
  static Rect sidebarRect({
    required SidebarDockSide side,
    required Size bounds,
    required double barW,
    required double barH,
    double edgeOffset = 0.0,
    double margin = 12,
    List<Rect> occupied = const [],
  }) {
    final maxLeft = math.max(margin, bounds.width - barW - margin);
    final maxTop = math.max(margin, bounds.height - barH - margin);
    final t = edgeOffset.clamp(0.0, 1.0);
    final availX = math.max(0.0, maxLeft - margin);
    final availY = math.max(0.0, maxTop - margin);
    final desired = switch (side) {
      SidebarDockSide.left => Rect.fromLTWH(
        margin,
        margin + availY * t,
        barW,
        barH,
      ),
      SidebarDockSide.right => Rect.fromLTWH(
        maxLeft,
        margin + availY * t,
        barW,
        barH,
      ),
      SidebarDockSide.top => Rect.fromLTWH(
        margin + availX * t,
        margin,
        barW,
        barH,
      ),
      SidebarDockSide.bottom => Rect.fromLTWH(
        margin + availX * t,
        maxTop,
        barW,
        barH,
      ),
    };
    return resolveSlot(
      desired: desired,
      edge: side,
      bounds: bounds,
      occupied: occupied,
      margin: margin,
    );
  }

  /// Finds the nearest non-overlapping slot along [edge] (or an adjacent edge
  /// if [edge] has no free space) so docked items never stack on top of each other.
  static Rect resolveSlot({
    required Rect desired,
    required SidebarDockSide edge,
    required Size bounds,
    required List<Rect> occupied,
    double margin = 12,
    double gap = 10,
  }) {
    if (occupied.isEmpty) return _clamp(desired, bounds, margin);

    final clampedDesired = _clamp(desired, bounds, margin);
    if (!_hitsAny(clampedDesired, occupied, gap)) return clampedDesired;

    final edgesToTry = <SidebarDockSide>[
      edge,
      for (final other in SidebarDockSide.values)
        if (other != edge) other,
    ];

    for (final tryEdge in edgesToTry) {
      final candidates = _candidatesAlongEdge(
        edge: tryEdge,
        size: desired.size,
        preferredCenter: desired.center,
        bounds: bounds,
        occupied: occupied,
        margin: margin,
        gap: gap,
      );
      Rect? best;
      double bestDist = double.infinity;
      for (final c in candidates) {
        if (_hitsAny(c, occupied, gap)) continue;
        final d = (c.center - desired.center).distance;
        if (d < bestDist) {
          bestDist = d;
          best = c;
        }
      }
      if (best != null) return best;
    }
    return clampedDesired;
  }

  static List<Rect> _candidatesAlongEdge({
    required SidebarDockSide edge,
    required Size size,
    required Offset preferredCenter,
    required Size bounds,
    required List<Rect> occupied,
    required double margin,
    required double gap,
  }) {
    final maxX = math.max(margin, bounds.width - size.width - margin);
    final maxY = math.max(margin, bounds.height - size.height - margin);
    final out = <Rect>[];

    if (edge == SidebarDockSide.left || edge == SidebarDockSide.right) {
      final x = edge == SidebarDockSide.left ? margin : maxX;
      final ys = <double>[
        (preferredCenter.dy - size.height / 2).clamp(margin, maxY),
        margin,
        maxY,
      ];
      for (final o in occupied) {
        ys.add((o.bottom + gap).clamp(margin, maxY));
        ys.add((o.top - gap - size.height).clamp(margin, maxY));
      }
      for (final y in ys) {
        out.add(Rect.fromLTWH(x, y, size.width, size.height));
      }
    } else {
      final y = edge == SidebarDockSide.top ? margin : maxY;
      final xs = <double>[
        (preferredCenter.dx - size.width / 2).clamp(margin, maxX),
        margin,
        maxX,
      ];
      for (final o in occupied) {
        xs.add((o.right + gap).clamp(margin, maxX));
        xs.add((o.left - gap - size.width).clamp(margin, maxX));
      }
      for (final x in xs) {
        out.add(Rect.fromLTWH(x, y, size.width, size.height));
      }
    }
    return out;
  }

  static Rect _clamp(Rect r, Size bounds, double margin) {
    final maxX = math.max(margin, bounds.width - r.width - margin);
    final maxY = math.max(margin, bounds.height - r.height - margin);
    return Rect.fromLTWH(
      r.left.clamp(margin, maxX),
      r.top.clamp(margin, maxY),
      r.width,
      r.height,
    );
  }

  static bool _hitsAny(Rect candidate, List<Rect> occupied, double gap) {
    final inflated = candidate.inflate(gap * 0.5);
    for (final o in occupied) {
      if (inflated.overlaps(o)) return true;
    }
    return false;
  }
}
