import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/antic_colors.dart';

/// Shared IDE-style multi-line editor for complex text/prompt/schema fields
/// (Agent Soul, Description, Skills, Memory, System Instructions, JSON Schema).
///
/// Features a synchronized line-number gutter with active-line highlight,
/// crisp monospace IDE typography, clean status bar (`Ln / chars`), rich
/// rendered preview toggle, copy button, and fullscreen expand modal.
class AnticRichTextEditor extends StatefulWidget {
  const AnticRichTextEditor({
    super.key,
    required this.controller,
    required this.label,
    this.hintText = '',
    this.minLines = 4,
    this.maxLines = 14,
    this.monospace = false,
    this.showFormattingToolbar = true,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String hintText;
  final int minLines;
  final int maxLines;
  final bool monospace;
  final bool showFormattingToolbar;
  final ValueChanged<String>? onChanged;

  @override
  State<AnticRichTextEditor> createState() => _AnticRichTextEditorState();
}

class _AnticRichTextEditorState extends State<AnticRichTextEditor> {
  static const double _fontSize = 12.5;
  static const double _lineHeight = 1.55;
  static const double _linePixelHeight = _fontSize * _lineHeight;
  static const double _verticalPadding = 10.0;

  final ScrollController _textScrollCtrl = ScrollController();
  final ScrollController _gutterScrollCtrl = ScrollController();
  final FocusNode _focusNode = FocusNode();

  bool _focused = false;
  bool _copied = false;
  String _lastObservedText = '';
  int _lastObservedActiveLine = 1;

  @override
  void initState() {
    super.initState();
    _lastObservedText = widget.controller.text;
    _lastObservedActiveLine = _activeLineNumber();
    widget.controller.addListener(_onControllerChanged);
    _focusNode.addListener(_onFocusChanged);
    _textScrollCtrl.addListener(_syncGutterScroll);
  }

  @override
  void didUpdateWidget(covariant AnticRichTextEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      _lastObservedText = widget.controller.text;
      _lastObservedActiveLine = _activeLineNumber();
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _focusNode.removeListener(_onFocusChanged);
    _textScrollCtrl.removeListener(_syncGutterScroll);
    _textScrollCtrl.dispose();
    _gutterScrollCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final text = widget.controller.text;
    final activeLine = _activeLineNumber();
    if (text == _lastObservedText && activeLine == _lastObservedActiveLine) {
      return;
    }
    _lastObservedText = text;
    _lastObservedActiveLine = activeLine;
    setState(() {});
  }

  void _onFocusChanged() {
    if (mounted) setState(() => _focused = _focusNode.hasFocus);
  }

  void _syncGutterScroll() {
    if (_gutterScrollCtrl.hasClients && _textScrollCtrl.hasClients) {
      final target = _textScrollCtrl.offset.clamp(
        0.0,
        _gutterScrollCtrl.position.maxScrollExtent,
      );
      if ((_gutterScrollCtrl.offset - target).abs() > 0.5) {
        _gutterScrollCtrl.jumpTo(target);
      }
    }
  }

  int _activeLineNumber() {
    final val = widget.controller.value;
    final pos = val.selection.isValid
        ? val.selection.baseOffset.clamp(0, val.text.length)
        : val.text.length;
    if (pos == 0) return 1;
    return '\n'.allMatches(val.text.substring(0, pos)).length + 1;
  }

  int _totalLineCount() {
    final text = widget.controller.text;
    if (text.isEmpty) return 1;
    return '\n'.allMatches(text).length + 1;
  }

  Future<void> _copyText() async {
    await Clipboard.setData(ClipboardData(text: widget.controller.text));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  TextStyle _editorTextStyle() => TextStyle(
    fontSize: _fontSize,
    height: _lineHeight,
    fontFamily: 'Consolas',
    fontFamilyFallback: const [
      'JetBrains Mono',
      'Cascadia Code',
      'Fira Code',
      'monospace',
    ],
    letterSpacing: 0.15,
    color: AnticColors.textPrimary,
  );

  String? _cachedWrapText;
  double _cachedWrapWidth = -1;
  TextScaler? _cachedWrapScaler;
  List<int> _cachedWrapCounts = const [1];

  List<int> _wrappedLineCountsPerLogicalLine(
    String text,
    double maxTextWidth,
    TextStyle style,
    TextDirection textDirection,
  ) {
    final scaler = MediaQuery.textScalerOf(context);
    if (_cachedWrapText == text &&
        (_cachedWrapWidth - maxTextWidth).abs() < 0.5 &&
        _cachedWrapScaler == scaler) {
      return _cachedWrapCounts;
    }
    final logicalLines = text.split('\n');
    if (maxTextWidth <= 20) {
      final res = List<int>.filled(logicalLines.length, 1);
      _cachedWrapText = text;
      _cachedWrapWidth = maxTextWidth;
      _cachedWrapScaler = scaler;
      _cachedWrapCounts = res;
      return res;
    }
    // For huge buffers (> 250 lines), use fast monospace character-width
    // estimation instead of running hundreds of synchronous TextPainter layouts
    // on the main UI thread (prevents Windows main-thread stalls).
    if (logicalLines.length > 250) {
      final approxCharsPerLine = math.max(12, (maxTextWidth / 7.8).floor());
      final counts = <int>[
        for (final line in logicalLines)
          line.isEmpty ? 1 : math.max(1, (line.length / approxCharsPerLine).ceil()),
      ];
      _cachedWrapText = text;
      _cachedWrapWidth = maxTextWidth;
      _cachedWrapScaler = scaler;
      _cachedWrapCounts = counts;
      return counts;
    }
    final counts = <int>[];
    for (final line in logicalLines) {
      if (line.isEmpty) {
        counts.add(1);
        continue;
      }
      final tp = TextPainter(
        text: TextSpan(text: line, style: style),
        textDirection: textDirection,
        textScaler: scaler,
      )..layout(maxWidth: maxTextWidth);
      counts.add(math.max(1, tp.computeLineMetrics().length));
      tp.dispose();
    }
    _cachedWrapText = text;
    _cachedWrapWidth = maxTextWidth;
    _cachedWrapScaler = scaler;
    _cachedWrapCounts = counts;
    return counts;
  }

  Widget _buildIdeEditorSurface({
    required ScrollController textScroll,
    required ScrollController gutterScroll,
    required FocusNode? focusNode,
    required bool expands,
    required int minLines,
    required int maxLines,
    bool autofocus = false,
  }) {
    final logicalLineCount = _totalLineCount();
    final activeLine = _activeLineNumber();
    final gutterWidth = logicalLineCount >= 100 ? 44.0 : 36.0;
    final style = _editorTextStyle();
    final textDirection = Directionality.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableTextW = math.max(
          40.0,
          constraints.maxWidth - gutterWidth - 20.0,
        );
        final wrappedCounts = _wrappedLineCountsPerLogicalLine(
          widget.controller.text,
          availableTextW,
          style,
          textDirection,
        );
        final totalVisualLines = wrappedCounts.fold<int>(0, (s, c) => s + c);
        final clampedVisualLines = totalVisualLines.clamp(minLines, maxLines);
        final boxHeight =
            (clampedVisualLines * _linePixelHeight) + (_verticalPadding * 2) + 4;

        final gutterChildren = <Widget>[];
        for (var i = 0; i < wrappedCounts.length; i++) {
          final lineNum = i + 1;
          final spanRows = wrappedCounts[i];
          gutterChildren.add(
            SizedBox(
              height: spanRows * _linePixelHeight,
              child: Align(
                alignment: Alignment.topRight,
                child: SizedBox(
                  height: _linePixelHeight,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '$lineNum',
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.0,
                        fontFamily: 'Consolas',
                        fontFamilyFallback: const ['monospace'],
                        fontWeight: lineNum == activeLine
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: lineNum == activeLine
                            ? AnticColors.emerald
                            : AnticColors.textMuted.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        final editorRow = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // IDE line-number gutter (word-wrap aligned like VS Code)
            Container(
              width: gutterWidth,
              decoration: BoxDecoration(
                color: AnticColors.surfaceRaised.withValues(alpha: 0.65),
                border: Border(
                  right: BorderSide(
                    color: AnticColors.hairline.withValues(alpha: 0.8),
                  ),
                ),
              ),
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(
                  context,
                ).copyWith(scrollbars: false),
                child: SingleChildScrollView(
                  controller: gutterScroll,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    vertical: _verticalPadding,
                    horizontal: 6,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: gutterChildren,
                  ),
                ),
              ),
            ),
            // Main IDE text buffer
            Expanded(
              child: TextField(
                controller: widget.controller,
                focusNode: focusNode,
                scrollController: textScroll,
                autofocus: autofocus,
                expands: true,
                minLines: null,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                textAlignVertical: TextAlignVertical.top,
                cursorColor: AnticColors.emerald,
                cursorWidth: 1.8,
                onChanged: (v) {
                  widget.onChanged?.call(v);
                },
                style: style,
                decoration: InputDecoration(
                  hintText: widget.hintText,
                  hintStyle: style.copyWith(
                    color: AnticColors.textMuted.withValues(alpha: 0.6),
                  ),
                  filled: false,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: _verticalPadding,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
          ],
        );

        if (expands) return editorRow;
        return SizedBox(height: boxHeight, child: editorRow);
      },
    );
  }

  Widget _headerBtn({
    required String tooltip,
    required IconData icon,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            color: active
                ? AnticColors.emerald.withValues(alpha: 0.16)
                : Colors.transparent,
          ),
          child: Icon(
            icon,
            size: 13.5,
            color: active ? AnticColors.emerald : AnticColors.textMuted,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final charCount = widget.controller.text.length;
    final lineCount = _totalLineCount();
    final activeLine = _activeLineNumber();

    return Container(
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _focused ? AnticColors.emeraldLine : AnticColors.hairline,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Clean IDE tab / header bar (no H/B/I clutter)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AnticColors.surfaceRaised,
                border: Border(bottom: BorderSide(color: AnticColors.hairline)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ),
                  Text(
                    'Ln $activeLine/$lineCount · $charCount',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontFamily: 'Consolas',
                      color: AnticColors.textMuted,
                    ),
                  ),
                  const SizedBox(width: 6),
                  _headerBtn(
                    tooltip: _copied ? 'Copied' : 'Copy',
                    icon: _copied
                        ? Icons.check_rounded
                        : Icons.content_copy_rounded,
                    active: _copied,
                    onTap: _copyText,
                  ),
                ],
              ),
            ),
            _buildIdeEditorSurface(
              textScroll: _textScrollCtrl,
              gutterScroll: _gutterScrollCtrl,
              focusNode: _focusNode,
              expands: false,
              minLines: widget.minLines,
              maxLines: widget.maxLines,
            ),
          ],
        ),
      ),
    );
  }
}
