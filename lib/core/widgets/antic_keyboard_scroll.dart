import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/antic_colors.dart';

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

  /// Returns scroll command:
  /// - `-1`: PageUp (scroll up 85% viewport)
  /// - `+1`: PageDown (scroll down 85% viewport)
  /// - `-2`: Home (scroll to top, unless editing non-empty text in a TextField)
  /// - `+2`: End (scroll to bottom, unless editing non-empty text in a TextField)
  static int? _scrollActionForEvent(KeyEvent event) {
    final kb = HardwareKeyboard.instance;
    if (kb.isShiftPressed || kb.isMetaPressed || kb.isAltPressed) {
      return null;
    }
    final l = event.logicalKey;
    final p = event.physicalKey;
    final isPgUp = l == LogicalKeyboardKey.pageUp || p == PhysicalKeyboardKey.pageUp;
    final isPgDn = l == LogicalKeyboardKey.pageDown || p == PhysicalKeyboardKey.pageDown;
    if (kb.isControlPressed) {
      if (isPgUp) return -2;
      if (isPgDn) return 2;
      return null;
    }
    if (isPgUp) return -1;
    if (isPgDn) return 1;
    if (l == LogicalKeyboardKey.home || p == PhysicalKeyboardKey.home) {
      return _isEditingNonEmptyTextField() ? null : -2;
    }
    if (l == LogicalKeyboardKey.end || p == PhysicalKeyboardKey.end) {
      return _isEditingNonEmptyTextField() ? null : 2;
    }
    return null;
  }

  static bool _isEditingNonEmptyTextField() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    final editable = ctx.findAncestorStateOfType<EditableTextState>();
    if (editable == null) return false;
    return editable.textEditingValue.text.isNotEmpty;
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
    if (pos.pixels < pos.maxScrollExtent - 0.5) return true;
    return _hasMoreForScrollable(scrollable);
  }

  static bool _hasMoreForScrollable(ScrollableState s) {
    for (var i = _scopes.length - 1; i >= 0; i--) {
      final sc = _scopes[i];
      if (!sc.mounted) continue;
      if (sc._ctrl.hasClients && sc._ctrl.positions.contains(s.position)) {
        if (sc.widget.hasMoreForEdge != null) {
          return sc.widget.hasMoreForEdge!();
        }
        return false;
      }
    }
    return false;
  }

  static bool _onGlobalHardwareKey(KeyEvent event) {
    final action = _scrollActionForEvent(event);
    if (action == null) return false;
    if (event is KeyUpEvent) return true;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    final direction = action < 0 ? -1 : 1;
    final jumpToEdge = action.abs() == 2;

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
              (s.position.maxScrollExtent > s.position.minScrollExtent ||
                  _hasMoreForScrollable(s))) {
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
            _animatePosition(
              hovered.first.state,
              direction,
              jumpToEdge: jumpToEdge,
            );
            return true;
          }
        }

        // 2. Next, check any visible explicit AnticKeyboardScrollScope that
        //    can scroll in `direction`.
        if (_scrollTopmostScope(direction, jumpToEdge: jumpToEdge)) {
          return true;
        }

        // 3. Fallback: scroll the largest visible vertical scrollable that can
        //    still move in `direction` (or largest overall).
        final movable = candidates
            .where((c) => _canScrollInDirection(c.state, direction))
            .toList(growable: false);
        final pool = movable.isNotEmpty ? movable : candidates;
        final sorted = [...pool]..sort((a, b) => b.area.compareTo(a.area));
        _animatePosition(
          sorted.first.state,
          direction,
          jumpToEdge: jumpToEdge,
        );
        return true;
      }
    }

    return _scrollTopmostScope(direction, jumpToEdge: jumpToEdge);
  }

  static bool _scrollTopmostScope(int direction, {bool jumpToEdge = false}) {
    for (var i = _scopes.length - 1; i >= 0; i--) {
      final scope = _scopes[i];
      if (!scope.mounted) continue;
      if (!_isElementVisible(scope.context as Element)) continue;
      if (!scope._ctrl.hasClients) continue;
      final pos = scope._ctrl.position;
      final hasMore = scope.widget.hasMoreForEdge?.call() ??
          (scope.widget.onLoadMoreForEdge != null);
      if (pos.maxScrollExtent <= pos.minScrollExtent &&
          !(direction > 0 && hasMore)) {
        continue;
      }
      final canMove = direction < 0
          ? pos.pixels > pos.minScrollExtent + 0.5
          : (pos.pixels < pos.maxScrollExtent - 0.5 || hasMore);
      if (!canMove) continue;
      scope._pageScroll(direction, jumpToEdge: jumpToEdge);
      return true;
    }
    return false;
  }

  static int _edgeJumpNonce = 0;
  static final Expando<double> _pendingTargets = Expando<double>(
    'antic_pending_scroll_target',
  );
  static final Expando<DateTime> _pendingTargetTimes = Expando<DateTime>(
    'antic_pending_scroll_target_time',
  );

  /// Iteratively settles a `Home`/`End` jump (or `jumpToTrueEdge` call) across
  /// lazy variable-height `ListView.builder` slivers & infinite-scroll lists
  /// until `minScrollExtent` / `maxScrollExtent` stops expanding and the
  /// viewport is cleanly painted at the genuine edge (never stopping at the
  /// estimated end of the visible cache).
  static Future<void> _jumpToTrueEdge(
    ScrollPosition pos,
    int visualDir,
    bool Function() isStillAttached, {
    Future<bool> Function()? onLoadMoreForEdge,
    Future<bool> Function()? onExpandAllForEnd,
  }) async {
    final nonce = ++_edgeJumpNonce;
    _pendingTargets[pos] = null;
    if (visualDir > 0 && onExpandAllForEnd != null) {
      final expanded = await onExpandAllForEnd();
      if (nonce != _edgeJumpNonce || !isStillAttached()) return;
      if (expanded) {
        await WidgetsBinding.instance.endOfFrame;
        if (nonce != _edgeJumpNonce || !isStillAttached()) return;
      }
    }
    var settledFrames = 0;
    for (var step = 0; step < 80; step++) {
      if (nonce != _edgeJumpNonce || !isStillAttached()) return;
      if (!pos.hasPixels || !pos.hasContentDimensions) return;
      final edge = visualDir < 0 ? pos.minScrollExtent : pos.maxScrollExtent;
      final beforeExtent = edge;
      pos.jumpTo(edge.clamp(pos.minScrollExtent, pos.maxScrollExtent));
      await WidgetsBinding.instance.endOfFrame;
      if (nonce != _edgeJumpNonce || !isStillAttached()) return;
      if (!pos.hasPixels || !pos.hasContentDimensions) return;
      final afterEdge =
          visualDir < 0 ? pos.minScrollExtent : pos.maxScrollExtent;
      if ((pos.pixels - afterEdge).abs() <= 1.0 &&
          (afterEdge - beforeExtent).abs() <= 1.0) {
        if (visualDir > 0 && onLoadMoreForEdge != null) {
          final loadedMore = await onLoadMoreForEdge();
          if (nonce != _edgeJumpNonce || !isStillAttached()) return;
          if (loadedMore) {
            settledFrames = 0;
            await WidgetsBinding.instance.endOfFrame;
            continue;
          }
        }
        settledFrames++;
        if (settledFrames >= 2) break;
      } else {
        settledFrames = 0;
      }
    }
  }

  /// Lazy-sliver-aware `PageUp` / `PageDown` step that:
  /// 1. Accumulates target smoothly across rapid taps & held `KeyRepeatEvent`
  ///    without getting stuck resetting to `pos.pixels` on in-flight animations.
  /// 2. When stepping into the end of a lazy `ListView.builder` whose
  ///    `maxScrollExtent` is still an estimate of the visible cache, settles
  ///    newly materialized slivers so `PgUp` / `PgDn` always reaches the true
  ///    end of the list rather than stalling at the visible view boundary.
  static Future<void> _pageStepLazy(
    ScrollPosition pos,
    int visualDir,
    bool Function() isStillAttached, {
    Future<bool> Function()? onLoadMoreForEdge,
  }) async {
    final nonce = ++_edgeJumpNonce;
    if (!pos.hasPixels || !pos.hasContentDimensions) return;
    final stride = (pos.viewportDimension * 0.85).clamp(160.0, 2400.0);
    final now = DateTime.now();
    final lastTime = _pendingTargetTimes[pos];
    final lastTarget = _pendingTargets[pos];
    final useCumulative = lastTarget != null &&
        lastTime != null &&
        now.difference(lastTime).inMilliseconds < 240 &&
        ((visualDir > 0 && lastTarget >= pos.pixels) ||
            (visualDir < 0 && lastTarget <= pos.pixels));

    final base = useCumulative ? lastTarget : pos.pixels;
    final desired = base + stride * visualDir;
    if (visualDir > 0 &&
        onLoadMoreForEdge != null &&
        desired >= pos.maxScrollExtent - stride * 0.5) {
      await onLoadMoreForEdge();
      if (nonce != _edgeJumpNonce || !isStillAttached()) return;
      await WidgetsBinding.instance.endOfFrame;
      if (nonce != _edgeJumpNonce || !isStillAttached()) return;
      if (!pos.hasPixels || !pos.hasContentDimensions) return;
    }
    final clamped = desired.clamp(pos.minScrollExtent, pos.maxScrollExtent);
    _pendingTargets[pos] = clamped;
    _pendingTargetTimes[pos] = now;

    await pos.animateTo(
      clamped,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
    );
    if (nonce != _edgeJumpNonce || !isStillAttached()) return;
    if (!pos.hasPixels || !pos.hasContentDimensions) return;

    // If we hit a lazy list's estimated edge while still having remaining
    // desired stride (or newly materialized items expanded the extent), step
    // cleanly into the newly laid-out items!
    final remaining = (desired - pos.pixels) * visualDir;
    if (remaining > 8.0) {
      if (visualDir > 0 && onLoadMoreForEdge != null) {
        await onLoadMoreForEdge();
        if (nonce != _edgeJumpNonce || !isStillAttached()) return;
      }
      await WidgetsBinding.instance.endOfFrame;
      if (nonce != _edgeJumpNonce || !isStillAttached()) return;
      if (!pos.hasPixels || !pos.hasContentDimensions) return;
      final refreshedTarget =
          desired.clamp(pos.minScrollExtent, pos.maxScrollExtent);
      if ((refreshedTarget - pos.pixels).abs() > 2.0) {
        _pendingTargets[pos] = refreshedTarget;
        _pendingTargetTimes[pos] = DateTime.now();
        await pos.animateTo(
          refreshedTarget,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  static Future<bool> Function()? _loaderForScrollable(ScrollableState s) {
    for (var i = _scopes.length - 1; i >= 0; i--) {
      final sc = _scopes[i];
      if (!sc.mounted || sc.widget.onLoadMoreForEdge == null) continue;
      if (sc._ctrl.hasClients && sc._ctrl.positions.contains(s.position)) {
        return sc.widget.onLoadMoreForEdge;
      }
    }
    return null;
  }

  static Future<bool> Function()? _expandAllForScrollable(ScrollableState s) {
    for (var i = _scopes.length - 1; i >= 0; i--) {
      final sc = _scopes[i];
      if (!sc.mounted || sc.widget.onExpandAllForEnd == null) continue;
      if (sc._ctrl.hasClients && sc._ctrl.positions.contains(s.position)) {
        return sc.widget.onExpandAllForEnd;
      }
    }
    return null;
  }

  static void _animatePosition(
    ScrollableState scrollable,
    int direction, {
    bool jumpToEdge = false,
  }) {
    final pos = scrollable.position;
    final visualDir =
        scrollable.axisDirection == AxisDirection.up ? -direction : direction;
    final loader = _loaderForScrollable(scrollable);
    if (jumpToEdge) {
      unawaited(
        _jumpToTrueEdge(
          pos,
          visualDir,
          () => scrollable.mounted,
          onLoadMoreForEdge: loader,
          onExpandAllForEnd: _expandAllForScrollable(scrollable),
        ),
      );
      return;
    }
    unawaited(
      _pageStepLazy(
        pos,
        visualDir,
        () => scrollable.mounted,
        onLoadMoreForEdge: loader,
      ),
    );
  }
}

/// Wraps any scrollable page, chat, or dialog so `PageUp` and `PageDown`
/// reliably scroll by ~85% of the viewport height — even when focus is inside
/// a `SelectionArea`, button, or chat `TextField`, or when holding the key down
/// (`KeyRepeatEvent`).
/// Global bi-directional wheel-scroll ownership arbiter matching Antigravity:
/// - While scrolling a **parent** container (e.g. chat), if a nested scrollable
///   (Plan card, Work-Phase timeline, Thinking box) scrolls underneath the
///   stationary cursor, the parent keeps wheel ownership until the user moves
///   the cursor `>= 14px`.
/// - While scrolling a **nested child**, hitting its top/bottom edge keeps
///   wheel ownership locked to the child (never leaking to the parent) until
///   the user moves the cursor `>= 14px`.
abstract final class AnticWheelScrollArbiter {
  static const double unlockDistance = 14.0;
  static ScrollController? _owner;
  static Offset? _lockedAt;

  static void onPointerMoved(Offset globalPos) {
    final anchor = _lockedAt;
    if (anchor != null && (globalPos - anchor).distance >= unlockDistance) {
      _owner = null;
      _lockedAt = null;
    }
  }

  static void releaseIfOwner(ScrollController ctrl) {
    if (identical(_owner, ctrl)) {
      _owner = null;
      _lockedAt = null;
    }
  }

  /// Returns the currently owning [ScrollController] if a *different* mounted
  /// scrollable owns wheel input within [unlockDistance] of [globalPos].
  static ScrollController? otherOwnerAt(
    ScrollController candidate,
    Offset globalPos,
  ) {
    onPointerMoved(globalPos);
    final o = _owner;
    if (o == null || identical(o, candidate)) return null;
    if (!o.hasClients) {
      _owner = null;
      _lockedAt = null;
      return null;
    }
    return o;
  }

  static bool isOwner(ScrollController ctrl) => identical(_owner, ctrl);

  static void claim(ScrollController ctrl, Offset globalPos) {
    _owner = ctrl;
    _lockedAt = globalPos;
  }
}

class AnticKeyboardScrollScope extends StatefulWidget {
  const AnticKeyboardScrollScope({
    super.key,
    this.controller,
    this.hasMoreForEdge,
    this.onLoadMoreForEdge,
    this.onExpandAllForEnd,
    required this.builder,
  });

  /// Iteratively settles a `ScrollController` to its true top or bottom across
  /// lazy variable-height `ListView.builder` slivers without overshooting or
  /// stopping halfway at an estimated `maxScrollExtent`.
  static Future<void> jumpToTrueEdge(
    ScrollController controller, {
    required bool bottom,
    Future<bool> Function()? onLoadMoreForEdge,
    Future<bool> Function()? onExpandAllForEnd,
  }) async {
    if (!controller.hasClients) return;
    await _KeyboardScrollDispatcher._jumpToTrueEdge(
      controller.position,
      bottom ? 1 : -1,
      () => controller.hasClients,
      onLoadMoreForEdge: onLoadMoreForEdge,
      onExpandAllForEnd: onExpandAllForEnd,
    );
  }

  /// Optional external [ScrollController]. If omitted, an internal controller
  /// is created and disposed automatically and passed to [builder].
  final ScrollController? controller;

  /// Optional synchronous predicate reporting whether additional unloaded pages
  /// remain beyond the current `maxScrollExtent`. Prevents `PageDown`/`End`
  /// from falling through to an outer scrollable before loading the next page.
  final bool Function()? hasMoreForEdge;

  /// Optional async page loader for infinite virtualized lists so `PageDown`
  /// and `End` load subsequent pages seamlessly to the genuine end of the list.
  final Future<bool> Function()? onLoadMoreForEdge;

  /// Optional instant-expand callback invoked on `End` / `Ctrl+PgDn` so local
  /// infinite lists jump straight to the very last item in 1 frame (while
  /// `ListView.builder` still mounts only the visible bottom viewport in RAM).
  final Future<bool> Function()? onExpandAllForEnd;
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

  void _pageScroll(int direction, {bool jumpToEdge = false}) {
    if (!_ctrl.hasClients) return;
    final pos = _ctrl.position;
    if (jumpToEdge) {
      unawaited(
        _KeyboardScrollDispatcher._jumpToTrueEdge(
          pos,
          direction,
          () => mounted && _ctrl.hasClients,
          onLoadMoreForEdge: widget.onLoadMoreForEdge,
          onExpandAllForEnd: widget.onExpandAllForEnd,
        ),
      );
      return;
    }
    unawaited(
      _KeyboardScrollDispatcher._pageStepLazy(
        pos,
        direction,
        () => mounted && _ctrl.hasClients,
        onLoadMoreForEdge: widget.onLoadMoreForEdge,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return widget.builder(context, _ctrl);
  }
}

/// Reusable virtualized infinite-scroll list that:
/// - Never mounts every item in RAM: exposes only [pageSize] items initially
///   and expands lazily on scroll near bottom (plus tight [cacheExtent]).
/// - Supports optional external async page fetching ([externalHasMore] +
///   [onLoadMoreExternal]) for SQL/API-paginated feeds.
/// - Integrates [AnticKeyboardScrollScope] (`PageUp`/`PageDown`/`Home`/`End`)
///   so `PageDown`/`End` paginate seamlessly to the genuine very last item.
/// - Traps mouse-wheel momentum at top/bottom edge until pointer nudges >=6px
///   when [trapNestedWheel] is enabled.
class AnticInfiniteScrollList extends StatefulWidget {
  const AnticInfiniteScrollList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.separatorBuilder,
    this.pageSize = 25,
    this.cacheExtent = 180.0,
    this.itemExtent,
    this.padding,
    this.controller,
    this.showScrollbar = false,
    this.trapNestedWheel = true,
    this.externalHasMore = false,
    this.onLoadMoreExternal,
    this.loadingFooter,
    this.resetKey,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final IndexedWidgetBuilder? separatorBuilder;
  final int pageSize;
  final double cacheExtent;
  final double? itemExtent;
  final EdgeInsetsGeometry? padding;
  final ScrollController? controller;
  final bool showScrollbar;
  final bool trapNestedWheel;
  final bool externalHasMore;
  final Future<bool> Function()? onLoadMoreExternal;
  final Widget? loadingFooter;
  final Object? resetKey;

  @override
  State<AnticInfiniteScrollList> createState() =>
      _AnticInfiniteScrollListState();
}

class _AnticInfiniteScrollListState extends State<AnticInfiniteScrollList> {
  ScrollController? _ownedCtrl;
  late int _visibleCount;
  bool _loadingExternal = false;
  Offset? _wheelLockedAt;

  ScrollController get _ctrl =>
      widget.controller ?? (_ownedCtrl ??= ScrollController());

  bool get _hasMoreLocal => _visibleCount < widget.itemCount;
  bool get _hasMore => _hasMoreLocal || widget.externalHasMore;

  @override
  void initState() {
    super.initState();
    _visibleCount = math.min(widget.itemCount, widget.pageSize);
    _ctrl.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant AnticInfiniteScrollList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onScroll);
      _ownedCtrl?.removeListener(_onScroll);
      _ctrl.addListener(_onScroll);
    }
    if (oldWidget.resetKey != widget.resetKey) {
      _visibleCount = math.min(widget.itemCount, widget.pageSize);
    } else if (widget.itemCount < _visibleCount) {
      _visibleCount = math.min(widget.itemCount, math.max(widget.pageSize, _visibleCount));
      if (_visibleCount > widget.itemCount) {
        _visibleCount = widget.itemCount;
      }
    } else if (_visibleCount < widget.pageSize && widget.itemCount > _visibleCount) {
      _visibleCount = math.min(widget.itemCount, widget.pageSize);
    }
  }

  @override
  void dispose() {
    _ctrl.removeListener(_onScroll);
    _ownedCtrl?.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!mounted || !_ctrl.hasClients || !_hasMore) return;
    if (_ctrl.position.extentAfter < 180.0) {
      unawaited(_loadNextPage());
    }
  }

  Future<bool> _loadNextPage() async {
    if (!mounted) return false;
    if (_hasMoreLocal) {
      final next = math.min(widget.itemCount, _visibleCount + widget.pageSize);
      if (next > _visibleCount) {
        setState(() => _visibleCount = next);
        await WidgetsBinding.instance.endOfFrame;
        return true;
      }
    }
    if (widget.externalHasMore &&
        widget.onLoadMoreExternal != null &&
        !_loadingExternal) {
      setState(() => _loadingExternal = true);
      try {
        final loaded = await widget.onLoadMoreExternal!();
        if (mounted && loaded) {
          setState(() {
            _visibleCount = math.min(
              widget.itemCount,
              math.max(_visibleCount + widget.pageSize, widget.pageSize),
            );
          });
          await WidgetsBinding.instance.endOfFrame;
        }
        return loaded;
      } finally {
        if (mounted) setState(() => _loadingExternal = false);
      }
    }
    return false;
  }

  Widget _wrapWheelTrap(Widget child) {
    if (!widget.trapNestedWheel) return child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerHover: (e) {
        AnticWheelScrollArbiter.onPointerMoved(e.position);
        final anchor = _wheelLockedAt;
        if (anchor != null &&
            (e.position - anchor).distance >=
                AnticWheelScrollArbiter.unlockDistance) {
          _wheelLockedAt = null;
        }
      },
      onPointerMove: (e) {
        AnticWheelScrollArbiter.onPointerMoved(e.position);
        final anchor = _wheelLockedAt;
        if (anchor != null &&
            (e.position - anchor).distance >=
                AnticWheelScrollArbiter.unlockDistance) {
          _wheelLockedAt = null;
        }
      },
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent || !_ctrl.hasClients) return;
        final dy = event.scrollDelta.dy;
        if (dy == 0) return;
        final other = AnticWheelScrollArbiter.otherOwnerAt(_ctrl, event.position);
        if (other != null) {
          GestureBinding.instance.pointerSignalResolver.register(event, (ev) {
            if (ev is! PointerScrollEvent || !other.hasClients) return;
            final cur = other.position;
            final target = (cur.pixels + ev.scrollDelta.dy).clamp(
              cur.minScrollExtent,
              cur.maxScrollExtent,
            );
            if ((target - cur.pixels).abs() > 0.1) {
              other.jumpTo(target);
            }
          });
          return;
        }
        final pos = _ctrl.position;
        if (pos.maxScrollExtent <= pos.minScrollExtent) return;
        final atTop = pos.pixels <= pos.minScrollExtent + 0.5;
        final atBottom = pos.pixels >= pos.maxScrollExtent - 0.5 && !_hasMore;
        final canInner = (dy < 0 && !atTop) || (dy > 0 && !atBottom);
        if (!canInner &&
            _wheelLockedAt == null &&
            !AnticWheelScrollArbiter.isOwner(_ctrl)) {
          return;
        }
        _wheelLockedAt = event.position;
        AnticWheelScrollArbiter.claim(_ctrl, event.position);
        GestureBinding.instance.pointerSignalResolver.register(event, (ev) {
          if (ev is! PointerScrollEvent || !_ctrl.hasClients) return;
          final cur = _ctrl.position;
          final target = (cur.pixels + ev.scrollDelta.dy).clamp(
            cur.minScrollExtent,
            cur.maxScrollExtent,
          );
          if ((target - cur.pixels).abs() > 0.1) {
            _ctrl.jumpTo(target);
          }
          if (cur.extentAfter < 180.0 && _hasMore) {
            unawaited(_loadNextPage());
          }
        });
      },
      child: child,
    );
  }

  Future<bool> _expandAllLocalForEnd() async {
    if (!mounted || !_hasMoreLocal) return false;
    setState(() => _visibleCount = widget.itemCount);
    await WidgetsBinding.instance.endOfFrame;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final displayed = math.min(_visibleCount, widget.itemCount);
    final showFooter = _hasMore && (widget.loadingFooter != null || _loadingExternal);
    final count = displayed + (showFooter ? 1 : 0);

    return AnticKeyboardScrollScope(
      controller: _ctrl,
      hasMoreForEdge: () => _hasMore,
      onLoadMoreForEdge: _loadNextPage,
      onExpandAllForEnd: _expandAllLocalForEnd,
      builder: (context, ctrl) {
        Widget list;
        if (widget.separatorBuilder != null) {
          list = ListView.separated(
            controller: ctrl,
            padding: widget.padding,
            scrollCacheExtent: ScrollCacheExtent.pixels(widget.cacheExtent),
            itemCount: count,
            separatorBuilder: (ctx, i) => i < displayed - 1
                ? widget.separatorBuilder!(ctx, i)
                : const SizedBox.shrink(),
            itemBuilder: (ctx, i) {
              if (i >= displayed) {
                return widget.loadingFooter ??
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Center(
                        child: SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 1.8),
                        ),
                      ),
                    );
              }
              return widget.itemBuilder(ctx, i);
            },
          );
        } else {
          list = ListView.builder(
            controller: ctrl,
            padding: widget.padding,
            itemExtent: showFooter ? null : widget.itemExtent,
            scrollCacheExtent: ScrollCacheExtent.pixels(widget.cacheExtent),
            itemCount: count,
            itemBuilder: (ctx, i) {
              if (i >= displayed) {
                return widget.loadingFooter ??
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Center(
                        child: SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 1.8),
                        ),
                      ),
                    );
              }
              return widget.itemBuilder(ctx, i);
            },
          );
        }
        if (widget.showScrollbar) {
          list = Scrollbar(controller: ctrl, thumbVisibility: true, child: list);
        }
        return _wrapWheelTrap(list);
      },
    );
  }
}

/// Reusable virtualized infinite-scroll grid with `PageUp`/`PageDown`/`Home`/`End`
/// genuine-edge pagination and tight [cacheExtent].
class AnticInfiniteGridView extends StatefulWidget {
  const AnticInfiniteGridView({
    super.key,
    required this.itemCount,
    required this.gridDelegate,
    required this.itemBuilder,
    this.pageSize = 24,
    this.cacheExtent = 260.0,
    this.padding,
    this.controller,
    this.trapNestedWheel = true,
  });

  final int itemCount;
  final SliverGridDelegate gridDelegate;
  final IndexedWidgetBuilder itemBuilder;
  final int pageSize;
  final double cacheExtent;
  final EdgeInsetsGeometry? padding;
  final ScrollController? controller;
  final bool trapNestedWheel;

  @override
  State<AnticInfiniteGridView> createState() => _AnticInfiniteGridViewState();
}

class _AnticInfiniteGridViewState extends State<AnticInfiniteGridView> {
  ScrollController? _ownedCtrl;
  late int _visibleCount;

  ScrollController get _ctrl =>
      widget.controller ?? (_ownedCtrl ??= ScrollController());

  bool get _hasMore => _visibleCount < widget.itemCount;

  @override
  void initState() {
    super.initState();
    _visibleCount = math.min(widget.itemCount, widget.pageSize);
    _ctrl.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant AnticInfiniteGridView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.itemCount < _visibleCount) {
      _visibleCount = widget.itemCount;
    } else if (_visibleCount < widget.pageSize &&
        widget.itemCount > _visibleCount) {
      _visibleCount = math.min(widget.itemCount, widget.pageSize);
    }
  }

  @override
  void dispose() {
    _ctrl.removeListener(_onScroll);
    _ownedCtrl?.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!mounted || !_ctrl.hasClients || !_hasMore) return;
    if (_ctrl.position.extentAfter < 200.0) {
      unawaited(_loadNextPage());
    }
  }

  Future<bool> _loadNextPage() async {
    if (!mounted || !_hasMore) return false;
    final next = math.min(widget.itemCount, _visibleCount + widget.pageSize);
    if (next <= _visibleCount) return false;
    setState(() => _visibleCount = next);
    await WidgetsBinding.instance.endOfFrame;
    return true;
  }

  Future<bool> _expandAllLocalForEnd() async {
    if (!mounted || !_hasMore) return false;
    setState(() => _visibleCount = widget.itemCount);
    await WidgetsBinding.instance.endOfFrame;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final displayed = math.min(_visibleCount, widget.itemCount);
    return AnticKeyboardScrollScope(
      controller: _ctrl,
      hasMoreForEdge: () => _hasMore,
      onLoadMoreForEdge: _loadNextPage,
      onExpandAllForEnd: _expandAllLocalForEnd,
      builder: (context, ctrl) => GridView.builder(
        controller: ctrl,
        padding: widget.padding,
        scrollCacheExtent: ScrollCacheExtent.pixels(widget.cacheExtent),
        gridDelegate: widget.gridDelegate,
        itemCount: displayed,
        itemBuilder: widget.itemBuilder,
      ),
    );
  }
}

/// Bounded infinite-scroll container for item lists embedded inside settings
/// or configuration panels (Skills, Tools, MCP Servers, Knowledge, Triggers,
/// Memories, Speech Connections, API Tokens, etc.).
///
/// Separates dynamic item lists into their own visually distinct, bordered
/// scrollable viewport with [AnticInfiniteScrollList] pagination and
/// bi-directional 14px wheel-scroll arbitration so long lists never flood or
/// hijack the outer settings scroll.
class AnticBoundedListContainer extends StatelessWidget {
  const AnticBoundedListContainer({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.maxHeight = 360.0,
    this.minHeight = 96.0,
    this.estimatedItemHeight = 76.0,
    this.pageSize = 25,
    this.cacheExtent = 220.0,
    this.padding = const EdgeInsets.all(8),
    this.separatorBuilder,
    this.showScrollbar = true,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double maxHeight;
  final double minHeight;
  final double estimatedItemHeight;
  final int pageSize;
  final double cacheExtent;
  final EdgeInsetsGeometry padding;
  final IndexedWidgetBuilder? separatorBuilder;
  final bool showScrollbar;

  @override
  Widget build(BuildContext context) {
    final resolvedHeight =
        (itemCount * estimatedItemHeight + 18.0).clamp(minHeight, maxHeight);
    return Container(
      height: resolvedHeight,
      decoration: BoxDecoration(
        color: AnticColors.obsidian.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: AnticInfiniteScrollList(
        itemCount: itemCount,
        itemBuilder: itemBuilder,
        separatorBuilder: separatorBuilder,
        pageSize: pageSize,
        cacheExtent: cacheExtent,
        padding: padding,
        showScrollbar: showScrollbar,
        trapNestedWheel: true,
      ),
    );
  }
}

/// Shows a crisp interactive [Scrollbar] immediately whenever the cursor
/// hovers inside a nested scrollable container so the user always knows it
/// is scrollable even before scrolling.
class AnticHoverScrollbar extends StatefulWidget {
  const AnticHoverScrollbar({
    super.key,
    required this.controller,
    required this.child,
    this.alwaysVisible = false,
  });

  final ScrollController controller;
  final Widget child;
  final bool alwaysVisible;

  @override
  State<AnticHoverScrollbar> createState() => _AnticHoverScrollbarState();
}

class _AnticHoverScrollbarState extends State<AnticHoverScrollbar> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: Scrollbar(
        controller: widget.controller,
        thumbVisibility: widget.alwaysVisible || _hovered,
        interactive: true,
        thickness: 5,
        radius: const Radius.circular(4),
        child: widget.child,
      ),
    );
  }
}
