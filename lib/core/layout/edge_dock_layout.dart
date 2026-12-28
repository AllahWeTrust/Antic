import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../domain/agent/agent_types.dart';

/// Deterministic collision-free edge-docking resolver shared across all
/// draggable & edge-snapping Studio elements (floating sidebar, minimized
/// agent squircle, and fixed canvas chrome).
abstract final class EdgeDockResolver {
  /// Returns the fixed canvas HUD rects (zoom/orientation/orbit/reset toolbar,
  /// view pill, bottom-right agent count pill) that edge-docked draggables must
  /// never cover. Pass [origin] when the canvas occupies a sub-rect inside a
  /// docked split layout.
  static List<Rect> fixedCanvasChromeRects(
    Size bounds, {
    Offset origin = Offset.zero,
  }) => [
    // Top-right zoom / tree-orientation / orbit / reset toolbar
    Rect.fromLTWH(
      origin.dx + math.max(0, bounds.width - 256),
      origin.dy + 8,
      math.min(248, bounds.width * 0.72),
      44,
    ),
    // Bottom-left view mode pill (e.g. Radial View / Tree View / 3D Graph View)
    Rect.fromLTWH(
      origin.dx + 8,
      origin.dy + math.max(0, bounds.height - 46),
      math.min(180, bounds.width * 0.45),
      40,
    ),
    // Bottom-right agents & links count pill (e.g. "1 Agents · 0 Links")
    Rect.fromLTWH(
      origin.dx + math.max(0, bounds.width - 196),
      origin.dy + math.max(0, bounds.height - 46),
      math.min(188, bounds.width * 0.45),
      40,
    ),
  ];

  /// Returns screen-specific occupied content/chrome rects so the floating
  /// sidebar automatically glides to an empty area whenever the active screen
  /// changes, without reserving permanent layout padding or overriding the
  /// user's saved dock preference.
  static List<Rect> occupiedRectsForSection(
    StudioSection section,
    Size bounds, {
    bool isPlaygroundOpen = false,
    Offset origin = Offset.zero,
  }) {
    switch (section) {
      case StudioSection.agentStudio:
        return fixedCanvasChromeRects(bounds, origin: origin);
      case StudioSection.models:
        if (isPlaygroundOpen) {
          // Include top header + optional Task Cost bar so floating sidebar
          // parked beside Model Chats never overlaps Task Cost details.
          const headerH = 92.0;
          final topLeftW = math.min(340.0, bounds.width * 0.42);
          final topRightW = math.min(560.0, bounds.width * 0.48);
          final chatsW = math.min(236.0, bounds.width * 0.36);
          final chatAreaW = math.max(0.0, bounds.width - chatsW);
          final chatColW = math.min(740.0, math.max(0.0, chatAreaW - 24));
          final chatColLeft =
              chatsW + math.max(0.0, (chatAreaW - chatColW) / 2);
          return [
            // Top-left header cluster (Back to Models + Model name + Info icon)
            Rect.fromLTWH(origin.dx, origin.dy, topLeftW, headerH),
            // Top-right header cluster (Raw/Agentic + Tools badge + Permissions + Copy Chat)
            Rect.fromLTWH(
              origin.dx + math.max(0.0, bounds.width - topRightW),
              origin.dy,
              topRightW,
              headerH,
            ),
            // Left Model Chats sidebar (+ New, Search chats, previous chats)
            Rect.fromLTWH(
              origin.dx,
              origin.dy + headerH,
              chatsW,
              math.max(0.0, bounds.height - headerH),
            ),
            // Centered chat conversation & composer column (leaves empty
            // vertical channels to the right of Model Chats AND on the right edge)
            if (chatColW > 0)
              Rect.fromLTWH(
                origin.dx + chatColLeft,
                origin.dy + headerH + 12,
                chatColW,
                math.max(0.0, bounds.height - headerH - 12),
              ),
          ];
        }
        // Models Hub: centered 920px content column (open margins on left & right)
        final hubW = math.min(920.0, bounds.width);
        final hubLeft = math.max(0.0, (bounds.width - hubW) / 2);
        return [
          Rect.fromLTWH(origin.dx + hubLeft, origin.dy, hubW, bounds.height),
        ];
      case StudioSection.workspace:
      case StudioSection.settings:
        // Workspace & Settings: centered 740px content column (open margins on left & right)
        final colW = math.min(740.0, bounds.width);
        final colLeft = math.max(0.0, (bounds.width - colW) / 2);
        return [
          Rect.fromLTWH(origin.dx + colLeft, origin.dy, colW, bounds.height),
        ];
    }
  }

  /// Resolves the best collision-free slot AND effective [SidebarDockSide] for
  /// [FloatingStudioSidebar] across all 4 edges, using each edge's true
  /// horizontal or vertical bar size.
  static ({Rect rect, SidebarDockSide side}) resolveSidebarSlot({
    required SidebarDockSide preferredSide,
    required Size bounds,
    required Size Function(bool isHorizontal) sizeForOrientation,
    double edgeOffset = 0.0,
    double margin = 12,
    double gap = 10,
    List<Rect> occupied = const [],
  }) {
    Rect desiredFor(SidebarDockSide side) {
      final sz = sizeForOrientation(side.isHorizontal);
      final maxLeft = math.max(margin, bounds.width - sz.width - margin);
      final maxTop = math.max(margin, bounds.height - sz.height - margin);
      final t = edgeOffset.clamp(0.0, 1.0);
      final availX = math.max(0.0, maxLeft - margin);
      final availY = math.max(0.0, maxTop - margin);
      return switch (side) {
        SidebarDockSide.left => Rect.fromLTWH(
          margin,
          margin + availY * t,
          sz.width,
          sz.height,
        ),
        SidebarDockSide.right => Rect.fromLTWH(
          maxLeft,
          margin + availY * t,
          sz.width,
          sz.height,
        ),
        SidebarDockSide.top => Rect.fromLTWH(
          margin + availX * t,
          margin,
          sz.width,
          sz.height,
        ),
        SidebarDockSide.bottom => Rect.fromLTWH(
          margin + availX * t,
          maxTop,
          sz.width,
          sz.height,
        ),
      };
    }

    final preferredDesired = _clamp(desiredFor(preferredSide), bounds, margin);
    if (occupied.isEmpty || !_hitsAny(preferredDesired, occupied, gap)) {
      return (rect: preferredDesired, side: preferredSide);
    }

    final edgesToTry = <SidebarDockSide>[
      preferredSide,
      for (final other in SidebarDockSide.values)
        if (other != preferredSide) other,
    ];

    for (final tryEdge in edgesToTry) {
      final sz = sizeForOrientation(tryEdge.isHorizontal);
      // 1. Prefer genuine outer-edge slots on `tryEdge` first (e.g. open top
      //    header gap in Model Playground).
      // 2. Only if the entire outer edge is blocked (e.g. left edge covered by
      //    Model Chats), try inward-stepped lanes just past edge-aligned panels.
      for (final includeInward in const [false, true]) {
        final candidates = _candidatesAlongEdge(
          edge: tryEdge,
          size: sz,
          preferredCenter: preferredDesired.center,
          bounds: bounds,
          occupied: occupied,
          margin: margin,
          gap: gap,
          includeInward: includeInward,
        );
        Rect? best;
        double bestDist = double.infinity;
        for (final c in candidates) {
          if (_hitsAny(c, occupied, gap)) continue;
          final d = (c.center - preferredDesired.center).distance;
          if (d < bestDist) {
            bestDist = d;
            best = c;
          }
        }
        if (best != null) {
          return (rect: best, side: tryEdge);
        }
      }
    }
    return (rect: preferredDesired, side: preferredSide);
  }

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
      for (final includeInward in const [false, true]) {
        final candidates = _candidatesAlongEdge(
          edge: tryEdge,
          size: desired.size,
          preferredCenter: desired.center,
          bounds: bounds,
          occupied: occupied,
          margin: margin,
          gap: gap,
          includeInward: includeInward,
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
    bool includeInward = false,
  }) {
    final maxX = math.max(margin, bounds.width - size.width - margin);
    final maxY = math.max(margin, bounds.height - size.height - margin);
    final out = <Rect>[];

    if (edge == SidebarDockSide.left || edge == SidebarDockSide.right) {
      final xs = <double>[
        if (!includeInward) edge == SidebarDockSide.left ? margin : maxX,
      ];
      if (includeInward) {
        for (final o in occupied) {
          if (edge == SidebarDockSide.left &&
              o.left <= margin + gap &&
              o.right + gap <= maxX) {
            xs.add(o.right + gap);
          } else if (edge == SidebarDockSide.right &&
              o.right >= bounds.width - margin - gap &&
              o.left - gap - size.width >= margin) {
            xs.add(o.left - gap - size.width);
          }
        }
      }
      final ys = <double>[
        (preferredCenter.dy - size.height / 2).clamp(margin, maxY),
        margin,
        maxY,
      ];
      for (final o in occupied) {
        ys.add((o.bottom + gap).clamp(margin, maxY));
        ys.add((o.top - gap - size.height).clamp(margin, maxY));
      }
      for (final x in xs) {
        for (final y in ys) {
          out.add(Rect.fromLTWH(x, y, size.width, size.height));
        }
      }
    } else {
      final ys = <double>[
        if (!includeInward) edge == SidebarDockSide.top ? margin : maxY,
      ];
      if (includeInward) {
        for (final o in occupied) {
          if (edge == SidebarDockSide.top &&
              o.top <= margin + gap &&
              o.bottom + gap <= maxY) {
            ys.add(o.bottom + gap);
          } else if (edge == SidebarDockSide.bottom &&
              o.bottom >= bounds.height - margin - gap &&
              o.top - gap - size.height >= margin) {
            ys.add(o.top - gap - size.height);
          }
        }
      }
      final xs = <double>[
        (preferredCenter.dx - size.width / 2).clamp(margin, maxX),
        margin,
        maxX,
      ];
      for (final o in occupied) {
        xs.add((o.right + gap).clamp(margin, maxX));
        xs.add((o.left - gap - size.width).clamp(margin, maxX));
      }
      for (final y in ys) {
        for (final x in xs) {
          out.add(Rect.fromLTWH(x, y, size.width, size.height));
        }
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
