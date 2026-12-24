import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../domain/agent/agent.dart';
import '../../../domain/agent/agent_types.dart';

/// Output of any hierarchy layout engine (Radial, Tree, or Graph).
class LayoutResult {
  const LayoutResult({
    required this.positions,
    required this.visibleIds,
    required this.hiddenChildCounts,
  });

  final Map<String, Offset> positions;
  final Set<String> visibleIds;
  final Map<String, int> hiddenChildCounts;
}

/// Computes visible subtree filtering shared by all 3 layout modes.
({
  List<AgentEntity> roots,
  Map<String, List<AgentEntity>> childrenMap,
  Set<String> visibleIds,
  Map<String, int> hiddenCounts,
})
buildHierarchyIndex(List<AgentEntity> agents, Set<String> collapsedIds) {
  final byId = {for (final a in agents) a.id: a};
  final childrenMap = <String, List<AgentEntity>>{};
  final roots = <AgentEntity>[];

  for (final a in agents) {
    if (a.parentId == null || !byId.containsKey(a.parentId)) {
      roots.add(a);
    } else {
      childrenMap.putIfAbsent(a.parentId!, () => []).add(a);
    }
  }

  final visibleIds = <String>{};
  final hiddenCounts = <String, int>{};

  int countDescendants(String id, [Set<String>? visited]) {
    final seen = visited ?? <String>{id};
    var total = 0;
    for (final c in childrenMap[id] ?? const <AgentEntity>[]) {
      if (!seen.add(c.id)) continue;
      total += 1 + countDescendants(c.id, seen);
    }
    return total;
  }

  void walk(AgentEntity node) {
    if (!visibleIds.add(node.id)) return;
    if (collapsedIds.contains(node.id)) {
      final hidden = countDescendants(node.id);
      if (hidden > 0) hiddenCounts[node.id] = hidden;
      return;
    }
    for (final child in childrenMap[node.id] ?? const <AgentEntity>[]) {
      walk(child);
    }
  }

  for (final r in roots) {
    walk(r);
  }

  return (
    roots: roots,
    childrenMap: childrenMap,
    visibleIds: visibleIds,
    hiddenCounts: hiddenCounts,
  );
}

/// Radial View layout:
/// - Root orchestrator at (0, 0).
/// - Direct children arranged on an orbital ring around the root, spaced
///   proportionally to their subtree weights to prevent overlap.
/// - Deeper levels fan out around their parent on outward arcs.
LayoutResult computeRadialLayout(
  List<AgentEntity> agents,
  Set<String> collapsedIds,
) {
  final idx = buildHierarchyIndex(agents, collapsedIds);
  final positions = <String, Offset>{};
  if (idx.roots.isEmpty) {
    return LayoutResult(
      positions: positions,
      visibleIds: idx.visibleIds,
      hiddenChildCounts: idx.hiddenCounts,
    );
  }

  int weight(String id, [Set<String>? visited]) {
    if (collapsedIds.contains(id)) return 1;
    final seen = visited ?? <String>{id};
    final kids = idx.childrenMap[id] ?? const <AgentEntity>[];
    if (kids.isEmpty) return 1;
    var sum = 0;
    for (final c in kids) {
      if (!seen.add(c.id)) continue;
      sum += weight(c.id, seen);
    }
    return sum == 0 ? 1 : sum;
  }

  final placedRadial = <String>{};
  void layoutSubtree(
    AgentEntity parent,
    Offset center,
    double parentAngle,
    int depth,
  ) {
    if (collapsedIds.contains(parent.id) || depth > 64) return;
    final kids = idx.childrenMap[parent.id] ?? const <AgentEntity>[];
    if (kids.isEmpty) return;

    if (depth == 0) {
      // Full 360° orbit around root orchestrator, starting at top (-pi/2).
      final totalW = kids.fold<int>(0, (s, k) => s + math.max(1, weight(k.id)));
      const ringRadius = 238.0;
      var cursor = -math.pi / 2;
      for (final child in kids) {
        if (!placedRadial.add(child.id)) continue;
        final share = (math.max(1, weight(child.id)) / totalW) * (math.pi * 2);
        final angle = cursor + share / 2;
        final pos = Offset(
          center.dx + math.cos(angle) * ringRadius,
          center.dy + math.sin(angle) * ringRadius,
        );
        positions[child.id] = pos;
        layoutSubtree(child, pos, angle, 1);
        cursor += share;
      }
    } else {
      // Outward fan arc around the parent node.
      final radius = depth == 1 ? 164.0 : 138.0;
      final unplaced = [
        for (final k in kids)
          if (placedRadial.add(k.id)) k,
      ];
      final n = unplaced.length;
      if (n == 0) return;
      final spread = (n == 1)
          ? 0.0
          : math.min(math.pi * 0.78, (n - 1) * 0.52);
      final start = parentAngle - spread / 2;
      for (var i = 0; i < n; i++) {
        final angle = n == 1 ? parentAngle : start + (spread * i) / (n - 1);
        final pos = Offset(
          center.dx + math.cos(angle) * radius,
          center.dy + math.sin(angle) * radius,
        );
        positions[unplaced[i].id] = pos;
        layoutSubtree(unplaced[i], pos, angle, depth + 1);
      }
    }
  }

  // Place roots symmetrically centered around origin so multiple roots stay
  // visible inside the viewport instead of being pushed off the right edge.
  final hasSubtreeKids = idx.roots.any(
    (r) => (idx.childrenMap[r.id] ?? const []).isNotEmpty,
  );
  final rootSpacing = hasSubtreeKids ? 520.0 : 280.0;
  final centerOffset = (idx.roots.length - 1) / 2.0;
  for (var i = 0; i < idx.roots.length; i++) {
    final root = idx.roots[i];
    if (!placedRadial.add(root.id)) continue;
    final origin = Offset((i - centerOffset) * rootSpacing, 0);
    positions[root.id] = origin;
    layoutSubtree(root, origin, -math.pi / 2, 0);
  }

  return LayoutResult(
    positions: positions,
    visibleIds: idx.visibleIds,
    hiddenChildCounts: idx.hiddenCounts,
  );
}

/// Tree View layout:
/// Conventional top-down (vertical) or left-to-right (horizontal) hierarchy
/// with automatic non-overlapping subtree widths.
LayoutResult computeTreeLayout(
  List<AgentEntity> agents,
  Set<String> collapsedIds,
  TreeOrientation orientation,
) {
  final idx = buildHierarchyIndex(agents, collapsedIds);
  final positions = <String, Offset>{};
  if (idx.roots.isEmpty) {
    return LayoutResult(
      positions: positions,
      visibleIds: idx.visibleIds,
      hiddenChildCounts: idx.hiddenCounts,
    );
  }

  final isVert = orientation == TreeOrientation.vertical;
  final slotGap = isVert ? 148.0 : 108.0;
  final levelGap = isVert ? 168.0 : 236.0;

  final widths = <String, double>{};
  final measuring = <String>{};
  double measure(AgentEntity node) {
    final existing = widths[node.id];
    if (existing != null) return existing;
    if (!measuring.add(node.id)) return slotGap;
    if (collapsedIds.contains(node.id)) {
      return widths[node.id] = slotGap;
    }
    final kids = idx.childrenMap[node.id] ?? const <AgentEntity>[];
    if (kids.isEmpty) {
      return widths[node.id] = slotGap;
    }
    var sum = 0.0;
    for (final k in kids) {
      sum += measure(k);
    }
    return widths[node.id] = math.max(slotGap, sum);
  }

  var totalSpan = 0.0;
  for (final r in idx.roots) {
    totalSpan += measure(r);
  }

  final placedTree = <String>{};
  void place(AgentEntity node, double startSlot, int depth) {
    if (!placedTree.add(node.id) || depth > 64) return;
    final w = widths[node.id] ?? slotGap;
    final centerSlot = startSlot + w / 2 - totalSpan / 2;
    final depthCoord = depth * levelGap - levelGap;
    positions[node.id] = isVert
        ? Offset(centerSlot, depthCoord)
        : Offset(depthCoord, centerSlot);

    if (collapsedIds.contains(node.id)) return;
    var cursor = startSlot;
    for (final k in idx.childrenMap[node.id] ?? const <AgentEntity>[]) {
      final kw = widths[k.id] ?? slotGap;
      place(k, cursor, depth + 1);
      cursor += kw;
    }
  }

  var rootCursor = 0.0;
  for (final r in idx.roots) {
    final rw = widths[r.id] ?? slotGap;
    place(r, rootCursor, 0);
    rootCursor += rw;
  }

  return LayoutResult(
    positions: positions,
    visibleIds: idx.visibleIds,
    hiddenChildCounts: idx.hiddenCounts,
  );
}

/// Graph View layout:
/// Genuine force-directed network layout (Fruchterman-Reingold) incorporating
/// both hierarchy edges and cross-agent relationship edges. Respects persisted
/// user-dragged coordinates (`posX`, `posY`) while relaxing unpositioned nodes.
LayoutResult computeGraphLayout(
  List<AgentEntity> agents,
  List<AgentRelationship> relationships,
  Set<String> collapsedIds,
) {
  final idx = buildHierarchyIndex(agents, collapsedIds);
  final visible = agents
      .where((a) => idx.visibleIds.contains(a.id))
      .toList(growable: false);
  final positions = <String, Offset>{};
  if (visible.isEmpty) {
    return LayoutResult(
      positions: positions,
      visibleIds: idx.visibleIds,
      hiddenChildCounts: idx.hiddenCounts,
    );
  }

  // Seed positions: use persisted coordinates if available, else deterministic
  // scattered initial coordinates (NOT concentric circles!).
  final pinned = <String>{};
  final rng = math.Random(42);
  for (final a in visible) {
    if (a.posX != null && a.posY != null) {
      positions[a.id] = Offset(a.posX!, a.posY!);
      pinned.add(a.id);
    } else {
      positions[a.id] = Offset(
        (rng.nextDouble() - 0.5) * 620,
        (rng.nextDouble() - 0.5) * 440,
      );
    }
  }

  // Build undirected edge list (hierarchy + cross-connections).
  final edges = <(String, String, double)>[];
  for (final a in visible) {
    if (a.parentId != null && idx.visibleIds.contains(a.parentId)) {
      edges.add((a.parentId!, a.id, 175.0));
    }
  }
  for (final r in relationships) {
    if (idx.visibleIds.contains(r.sourceAgentId) &&
        idx.visibleIds.contains(r.targetAgentId)) {
      edges.add((r.sourceAgentId, r.targetAgentId, 240.0));
    }
  }

  // Only run relaxation for unpinned nodes (so user-dragged positions stay put).
  if (pinned.length < visible.length) {
    const iterations = 75;
    const repulsion = 26000.0;
    for (var iter = 0; iter < iterations; iter++) {
      final disp = {for (final a in visible) a.id: Offset.zero};
      final temp = 28.0 * (1.0 - iter / iterations);

      // Pairwise repulsion.
      for (var i = 0; i < visible.length; i++) {
        for (var j = i + 1; j < visible.length; j++) {
          final u = visible[i].id;
          final v = visible[j].id;
          final delta = positions[u]! - positions[v]!;
          final dist = math.max(24.0, delta.distance);
          final force = repulsion / (dist * dist);
          final push = Offset(delta.dx / dist * force, delta.dy / dist * force);
          disp[u] = disp[u]! + push;
          disp[v] = disp[v]! - push;
        }
      }

      // Spring attraction along edges.
      for (final (u, v, ideal) in edges) {
        final delta = positions[u]! - positions[v]!;
        final dist = math.max(1.0, delta.distance);
        final force = (dist - ideal) * 0.08;
        final pull = Offset(delta.dx / dist * force, delta.dy / dist * force);
        disp[u] = disp[u]! - pull;
        disp[v] = disp[v]! + pull;
      }

      // Apply displacements with gentle center gravity.
      for (final a in visible) {
        if (pinned.contains(a.id)) continue;
        var d = disp[a.id]! - positions[a.id]! * 0.015;
        final len = d.distance;
        if (len > temp) d = Offset(d.dx / len * temp, d.dy / len * temp);
        positions[a.id] = positions[a.id]! + d;
      }
    }
  }

  return LayoutResult(
    positions: positions,
    visibleIds: idx.visibleIds,
    hiddenChildCounts: idx.hiddenCounts,
  );
}
