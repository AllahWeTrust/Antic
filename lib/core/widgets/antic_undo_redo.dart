import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A single reversible parameter or settings change (Brain dropdowns, sliders,
/// permissions switches, theme/palette, voice settings, Model Playground params).
class AnticUndoableAction {
  const AnticUndoableAction({
    required this.label,
    required this.undo,
    required this.redo,
  });

  final String label;
  final FutureOr<void> Function() undo;
  final FutureOr<void> Function() redo;
}

/// App-wide DRY undo/redo stack for agentic & settings parameterization.
///
/// Whenever a user changes a dropdown, slider, toggle, theme, or agent config
/// parameter, the widget calls `AnticParamUndoManager.instance.record(...)`.
/// Pressing `Ctrl+Z` / `Ctrl+Y` (or `Ctrl+Shift+Z`) anywhere outside an active
/// text-editing undo step reverses or reapplies the change cleanly.
class AnticParamUndoManager {
  AnticParamUndoManager._();

  static final AnticParamUndoManager instance = AnticParamUndoManager._();
  static const int _maxHistory = 100;

  final List<AnticUndoableAction> _undoStack = [];
  final List<AnticUndoableAction> _redoStack = [];
  bool _applying = false;

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  void record(AnticUndoableAction action) {
    if (_applying) return;
    _undoStack.add(action);
    if (_undoStack.length > _maxHistory) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  bool undo() {
    if (_undoStack.isEmpty || _applying) return false;
    final action = _undoStack.removeLast();
    _applying = true;
    try {
      final res = action.undo();
      if (res is Future) {
        unawaited(
          res.whenComplete(() {
            _applying = false;
          }),
        );
      } else {
        _applying = false;
      }
      _redoStack.add(action);
      return true;
    } catch (_) {
      _applying = false;
      return false;
    }
  }

  bool redo() {
    if (_redoStack.isEmpty || _applying) return false;
    final action = _redoStack.removeLast();
    _applying = true;
    try {
      final res = action.redo();
      if (res is Future) {
        unawaited(
          res.whenComplete(() {
            _applying = false;
          }),
        );
      } else {
        _applying = false;
      }
      _undoStack.add(action);
      return true;
    } catch (_) {
      _applying = false;
      return false;
    }
  }

  @visibleForTesting
  void clear() {
    _undoStack.clear();
    _redoStack.clear();
    _applying = false;
  }
}

class _TextUndoHistory {
  _TextUndoHistory(TextEditingValue initial) : _stack = [initial], _index = 0;

  static const int _maxEntries = 120;
  static const Duration _coalesceWindow = Duration(milliseconds: 350);

  final List<TextEditingValue> _stack;
  int _index;
  DateTime _lastPushAt = DateTime.now();
  bool isApplying = false;

  bool get canUndo => _index > 0;
  bool get canRedo => _index < _stack.length - 1;

  void onValueChanged(TextEditingValue next) {
    if (isApplying) return;
    final cur = _stack[_index];
    if (next.text == cur.text) return;

    final now = DateTime.now();
    final deltaLen = (next.text.length - cur.text.length).abs();
    final isSingleCharBurst =
        deltaLen == 1 &&
        now.difference(_lastPushAt) < _coalesceWindow &&
        _index > 0 &&
        _index == _stack.length - 1;

    if (isSingleCharBurst) {
      // Coalesce rapid single-character typing into one undo step,
      // while paste / multi-char delete / new bursts always start a new step.
      _stack[_index] = next;
    } else {
      if (_index < _stack.length - 1) {
        _stack.removeRange(_index + 1, _stack.length);
      }
      _stack.add(next);
      if (_stack.length > _maxEntries) {
        _stack.removeAt(0);
      }
      _index = _stack.length - 1;
    }
    _lastPushAt = now;
  }

  TextEditingValue? undo() {
    if (!canUndo) return null;
    _index--;
    return _stack[_index];
  }

  TextEditingValue? redo() {
    if (!canRedo) return null;
    _index++;
    return _stack[_index];
  }
}

/// Automatically attaches lightweight Undo/Redo history to EVERY focused
/// `TextEditingController` in ANTIC (chat composer, search, Agent Edit,
/// Model Playground, Settings, dialogs) with zero per-field boilerplate.
class AnticTextUndoTracker {
  AnticTextUndoTracker._();

  static final AnticTextUndoTracker instance = AnticTextUndoTracker._();
  final Expando<_TextUndoHistory> _histories = Expando('antic_text_undo');
  final Expando<VoidCallback> _listeners = Expando('antic_text_undo_listener');

  void ensureTracked(TextEditingController ctrl) {
    if (_histories[ctrl] != null) return;
    final hist = _TextUndoHistory(ctrl.value);
    _histories[ctrl] = hist;
    void listener() => hist.onValueChanged(ctrl.value);
    _listeners[ctrl] = listener;
    ctrl.addListener(listener);
  }

  bool canUndo(TextEditingController ctrl) =>
      _histories[ctrl]?.canUndo ?? false;

  bool canRedo(TextEditingController ctrl) =>
      _histories[ctrl]?.canRedo ?? false;

  bool undo(TextEditingController ctrl) {
    ensureTracked(ctrl);
    final hist = _histories[ctrl]!;
    final prev = hist.undo();
    if (prev == null) return false;
    hist.isApplying = true;
    try {
      ctrl.value = prev;
    } finally {
      hist.isApplying = false;
    }
    return true;
  }

  bool redo(TextEditingController ctrl) {
    ensureTracked(ctrl);
    final hist = _histories[ctrl]!;
    final next = hist.redo();
    if (next == null) return false;
    hist.isApplying = true;
    try {
      ctrl.value = next;
    } finally {
      hist.isApplying = false;
    }
    return true;
  }
}

class _AnticUndoIntent extends Intent {
  const _AnticUndoIntent();
}

class _AnticRedoIntent extends Intent {
  const _AnticRedoIntent();
}

/// Root-level keyboard scope providing reliable `Ctrl+Z`, `Ctrl+Y`, and
/// `Ctrl+Shift+Z` Undo/Redo across ALL text inputs AND agentic/settings
/// parameters on both Desktop and Web.
class AnticUndoRedoScope extends StatefulWidget {
  const AnticUndoRedoScope({super.key, required this.child});

  final Widget child;

  @override
  State<AnticUndoRedoScope> createState() => _AnticUndoRedoScopeState();
}

class _AnticUndoRedoScopeState extends State<AnticUndoRedoScope> {
  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocusChanged);
    HardwareKeyboard.instance.addHandler(_handleKeyEvent);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusChanged);
    HardwareKeyboard.instance.removeHandler(_handleKeyEvent);
    super.dispose();
  }

  TextEditingController? _focusedTextController() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return null;
    final editable = ctx.findAncestorStateOfType<EditableTextState>();
    if (editable == null || editable.widget.readOnly) return null;
    return editable.widget.controller;
  }

  void _onFocusChanged() {
    final ctrl = _focusedTextController();
    if (ctrl != null) {
      AnticTextUndoTracker.instance.ensureTracked(ctrl);
    }
  }

  bool _performUndo() {
    final ctrl = _focusedTextController();
    if (ctrl != null) {
      AnticTextUndoTracker.instance.ensureTracked(ctrl);
      return AnticTextUndoTracker.instance.undo(ctrl);
    }
    return AnticParamUndoManager.instance.undo();
  }

  bool _performRedo() {
    final ctrl = _focusedTextController();
    if (ctrl != null) {
      AnticTextUndoTracker.instance.ensureTracked(ctrl);
      return AnticTextUndoTracker.instance.redo(ctrl);
    }
    return AnticParamUndoManager.instance.redo();
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    final hw = HardwareKeyboard.instance;
    final primaryMod =
        (hw.isControlPressed || hw.isMetaPressed) && !hw.isAltPressed;
    if (!primaryMod) return false;

    final label = event.logicalKey.keyLabel.toLowerCase();
    final isZ = event.logicalKey == LogicalKeyboardKey.keyZ || label == 'z';
    final isY = event.logicalKey == LogicalKeyboardKey.keyY || label == 'y';
    final isUndo = isZ && !hw.isShiftPressed;
    final isRedo = (isY && !hw.isShiftPressed) || (isZ && hw.isShiftPressed);
    if (!isUndo && !isRedo) return false;

    return isUndo ? _performUndo() : _performRedo();
  }

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            _AnticUndoIntent(),
        SingleActivator(LogicalKeyboardKey.keyZ, meta: true):
            _AnticUndoIntent(),
        SingleActivator(LogicalKeyboardKey.keyY, control: true):
            _AnticRedoIntent(),
        SingleActivator(LogicalKeyboardKey.keyY, meta: true):
            _AnticRedoIntent(),
        SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true):
            _AnticRedoIntent(),
        SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true):
            _AnticRedoIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _AnticUndoIntent: CallbackAction<_AnticUndoIntent>(
            onInvoke: (_) => _performUndo(),
          ),
          _AnticRedoIntent: CallbackAction<_AnticRedoIntent>(
            onInvoke: (_) => _performRedo(),
          ),
        },
        child: widget.child,
      ),
    );
  }
}
