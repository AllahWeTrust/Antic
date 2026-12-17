import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// App-wide `PageUp` / `PageDown` keyboard scroll host.
///
/// Mount once inside `MaterialApp.builder` so **every** vertical scrollable
/// screen, panel, chat, list, or modal dialog in ANTIC responds to `PageUp`
/// and `PageDown` (including holding the key down) without requiring manual
/// focus or per-screen wrappers.
///
/// Never calls `dependOnInheritedWidgetOfExactType` (`ModalRoute.of` /
/// `TickerMode.valuesOf`) inside keyboard event callbacks — walks the live
/// `Element` tree and prunes `Offstage(offstage: true)` and
/// `TickerMode(enabled: false)` subtrees directly.
class AnticGlobalKeyboardScroll extends StatefulWidget {
  const AnticGlobalKeyboardScroll({super.key, required this.child});

  final Widget child;

  @override
  State<AnticGlobalKeyboardScroll> createState() =>
      _AnticGlobalKeyboardScrollState();
}

class _AnticGlobalKeyboardScrollState extends State<AnticGlobalKeyboardScroll> {
  static _AnticGlobalKeyboardScrollState? _activeHost;
  static Offset? _lastPointerPos;

  @override
  void initState() {
    super.initState();
    _activeHost = this;
    _lastPointerPos = null;
    _KeyboardScrollDispatcher.ensureRegistered();
  }

  @override
  void dispose() {
    if (_activeHost == this) {
      _activeHost = null;
      _lastPointerPos = null;
    }
    _KeyboardScrollDispatcher.unregisterIfIdle();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerHover: (e) => _lastPointerPos = e.position,
      onPointerDown: (e) => _lastPointerPos = e.position,
      onPointerMove: (e) => _lastPointerPos = e.position,
      child: widget.child,
    );
  }
}

class _ScrollCandidate {
  const _ScrollCandidate({
    required this.state,
    required this.rect,
    required this.depth,
    required this.order,
  });

  final ScrollableState state;
  final Rect rect;
  final int depth;
  final int order;

  double get area => rect.width * rect.height;
}

class _KeyboardScrollDispatcher {
  static bool _registered = false;
  static final List<_AnticKeyboardScrollScopeState> _scopes = [];

  static void ensureRegistered() {
    if (_registered) return;
    HardwareKeyboard.instance.addHandler(_onGlobalHardwareKey);
    _registered = true;
  }

  static void unregisterIfIdle() {
    if (_AnticGlobalKeyboardScrollState._activeHost == null &&
        _scopes.isEmpty &&
        _registered) {
      HardwareKeyboard.instance.removeHandler(_onGlobalHardwareKey);
      _registered = false;
    }
  }

  static void registerScope(_AnticKeyboardScrollScopeState scope) {
    _scopes.add(scope);
    ensureRegistered();
  }

  static void unregisterScope(_AnticKeyboardScrollScopeState scope) {
    _scopes.remove(scope);
    unregisterIfIdle();
  }

  static int? _directionForEvent(KeyEvent event) {
    final l = event.logicalKey;
    final p = event.physicalKey;
    if (l == LogicalKeyboardKey.pageUp || p == PhysicalKeyboardKey.pageUp) {
      return -1;
    }
    if (l == LogicalKeyboardKey.pageDown || p == PhysicalKeyboardKey.pageDown) {
      return 1;
    }
    return null;
  }

  static bool _isElementVisible(Element element) {
    var visible = true;
    element.visitAncestorElements((ancestor) {
      final w = ancestor.widget;
      if (w is Offstage && w.offstage) {
        visible = false;
        return false;
      }
      if (w is TickerMode && !w.enabled) {
        visible = false;
        return false;
      }
      return true;
    });
    return visible;
  }

  static bool _canScrollInDirection(ScrollableState scrollable, int direction) {
    final pos = scrollable.position;
    final visualDir =
        scrollable.axisDirection == AxisDirection.up ? -direction : direction;
    if (visualDir < 0) return pos.pixels > pos.minScrollExtent + 0.5;
    return pos.pixels < pos.maxScrollExtent - 0.5;
  }

  static bool _onGlobalHardwareKey(KeyEvent event) {
    final direction = _directionForEvent(event);
    if (direction == null) return false;
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return false;
    }
    // Consume KeyUpEvent for PageUp/PageDown too so focused TextFields don't
    // react to the key-up after we already scrolled.
    if (event is KeyUpEvent) return true;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;

    final host = _AnticGlobalKeyboardScrollState._activeHost;
    final rootElem = (host != null && host.mounted)
        ? host.context as Element
        : WidgetsBinding.instance.rootElement;

    if (rootElem != null) {
      final candidates = <_ScrollCandidate>[];
      var orderCounter = 0;

      void visit(Element element, int depth) {
        final w = element.widget;
        // Prune hidden/inactive routes and offstage subtrees without ever
        // calling dependOnInheritedWidgetOfExactType.
        if (w is Offstage && w.offstage) return;
        if (w is TickerMode && !w.enabled) return;

        if (element is StatefulElement && element.state is ScrollableState) {
          final s = element.state as ScrollableState;
          if (s.mounted &&
              (s.axisDirection == AxisDirection.down ||
                  s.axisDirection == AxisDirection.up) &&
              s.position.hasPixels &&
              s.position.hasViewportDimension &&
              s.position.maxScrollExtent > s.position.minScrollExtent) {
            final ro = element.renderObject;
            if (ro is RenderBox &&
                ro.attached &&
                ro.hasSize &&
                !ro.size.isEmpty) {
              final topLeft = ro.localToGlobal(Offset.zero);
              final rect = topLeft & ro.size;
              candidates.add(
                _ScrollCandidate(
                  state: s,
                  rect: rect,
                  depth: depth,
                  order: orderCounter++,
                ),
              );
            }
          }
        }
        element.visitChildren((child) => visit(child, depth + 1));
      }

      visit(rootElem, 0);

      if (candidates.isNotEmpty) {
        // 1. If the pointer is over a visible vertical scrollable that can
        //    actually move in `direction`, scroll the innermost/topmost one.
        //    (If an inner box like a thinking trace or sidebar is already at
        //    its edge, fall through to the outer/main scrollable!)
        final pointer = _AnticGlobalKeyboardScrollState._lastPointerPos;
        if (pointer != null) {
          final hovered = candidates
              .where(
                (c) =>
                    c.rect.contains(pointer) &&
                    _canScrollInDirection(c.state, direction),
              )
              .toList(growable: false);
          if (hovered.isNotEmpty) {
            hovered.sort((a, b) {
              final byOrder = b.order.compareTo(a.order);
              if (byOrder != 0) return byOrder;
              return b.depth.compareTo(a.depth);
            });
            _animatePosition(hovered.first.state, direction);
            return true;
          }
        }

        // 2. Next, check any visible explicit AnticKeyboardScrollScope that
        //    can scroll in `direction`.
        if (_scrollTopmostScope(direction)) {
          return true;
        }

        // 3. Fallback: scroll the largest visible vertical scrollable that can
        //    still move in `direction` (or largest overall).
        final movable = candidates
            .where((c) => _canScrollInDirection(c.state, direction))
            .toList(growable: false);
        final pool = movable.isNotEmpty ? movable : candidates;
        final sorted = [...pool]..sort((a, b) => b.area.compareTo(a.area));
        _animatePosition(sorted.first.state, direction);
        return true;
      }
    }

    return _scrollTopmostScope(direction);
  }

  static bool _scrollTopmostScope(int direction) {
    for (var i = _scopes.length - 1; i >= 0; i--) {
      final scope = _scopes[i];
      if (!scope.mounted) continue;
      if (!_isElementVisible(scope.context as Element)) continue;
      if (!scope._ctrl.hasClients) continue;
      final pos = scope._ctrl.position;
      if (pos.maxScrollExtent <= pos.minScrollExtent) continue;
      final canMove = direction < 0
          ? pos.pixels > pos.minScrollExtent + 0.5
          : pos.pixels < pos.maxScrollExtent - 0.5;
      if (!canMove) continue;
      scope._pageScroll(direction);
      return true;
    }
    return false;
  }

  static void _animatePosition(ScrollableState scrollable, int direction) {
    final pos = scrollable.position;
    final visualDir =
        scrollable.axisDirection == AxisDirection.up ? -direction : direction;
    final delta = pos.viewportDimension * 0.85 * visualDir;
    final target = (pos.pixels + delta).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    pos.animateTo(
      target,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
    );
  }
}

/// Wraps any scrollable page, chat, or dialog so `PageUp` and `PageDown`
/// reliably scroll by ~85% of the viewport height — even when focus is inside
/// a `SelectionArea`, button, or chat `TextField`, or when holding the key down
/// (`KeyRepeatEvent`).
class AnticKeyboardScrollScope extends StatefulWidget {
  const AnticKeyboardScrollScope({
    super.key,
    this.controller,
    required this.builder,
  });

  /// Optional external [ScrollController]. If omitted, an internal controller
  /// is created and disposed automatically and passed to [builder].
  final ScrollController? controller;
  final Widget Function(BuildContext context, ScrollController controller)
      builder;

  @override
  State<AnticKeyboardScrollScope> createState() =>
      _AnticKeyboardScrollScopeState();
}

class _AnticKeyboardScrollScopeState extends State<AnticKeyboardScrollScope> {
  ScrollController? _owned;

  ScrollController get _ctrl =>
      widget.controller ?? (_owned ??= ScrollController());

  @override
  void initState() {
    super.initState();
    _KeyboardScrollDispatcher.registerScope(this);
  }

  @override
  void dispose() {
    _KeyboardScrollDispatcher.unregisterScope(this);
    _owned?.dispose();
    super.dispose();
  }

  void _pageScroll(int direction) {
    if (!_ctrl.hasClients) return;
    final pos = _ctrl.position;
    final delta = pos.viewportDimension * 0.85 * direction;
    final target = (pos.pixels + delta).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    _ctrl.animateTo(
      target,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(context, _ctrl);
  }
}
