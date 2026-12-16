import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';

/// Shared Rich Message Renderer used in BOTH Model Playground and Agent Chat.
/// Renders Markdown (headings, lists, inline bold/italic/code, blockquotes &
/// callouts, tables), syntax-styled fenced code blocks with 1-click copy, and
/// native ANTIC UI blocks (`antic-card`, `antic-chart`) with zero hardcoded
/// colors and full compatibility with parent `SelectionArea`.
class RichMessageRenderer extends StatelessWidget {
  const RichMessageRenderer({
    super.key,
    required this.content,
    this.baseFontSize = 13.0,
  });

  final String content;
  final double baseFontSize;

  @override
  Widget build(BuildContext context) {
    final blocks = _parseBlocks(content);
    if (blocks.isEmpty) {
      return Text(
        content,
        style: TextStyle(
          fontSize: baseFontSize,
          color: AnticColors.textPrimary,
          height: 1.5,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _buildBlock(blocks[i]),
        ],
      ],
    );
  }

  Widget _buildBlock(_MdBlock b) {
    switch (b.kind) {
      case _BlockKind.code:
        if (b.lang == 'antic-card') {
          final card = _tryBuildAnticCard(b.body);
          if (card != null) return card;
        }
        if (b.lang == 'antic-chart') {
          final chart = _tryBuildAnticChart(b.body);
          if (chart != null) return chart;
        }
        return _CodeBlockView(language: b.lang, code: b.body);

      case _BlockKind.heading:
        final size = switch (b.level) {
          1 => baseFontSize + 5,
          2 => baseFontSize + 3,
          _ => baseFontSize + 1.5,
        };
        return Text.rich(
          _parseInline(b.body, baseSize: size, bold: true),
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w700,
            color: AnticColors.textPrimary,
            height: 1.35,
          ),
        );

      case _BlockKind.callout:
        final isWarn = b.lang == 'warning' || b.lang == 'caution';
        final accent = isWarn ? AnticColors.heritageGold : AnticColors.emerald;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border(left: BorderSide(color: accent, width: 3)),
          ),
          child: Text.rich(
            _parseInline(b.body, baseSize: baseFontSize - 0.5),
            style: TextStyle(
              fontSize: baseFontSize - 0.5,
              color: AnticColors.textPrimary,
              height: 1.45,
            ),
          ),
        );

      case _BlockKind.table:
        return _buildTable(b.rows);

      case _BlockKind.listItem:
        return Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                b.lang.isEmpty ? '•  ' : '${b.lang} ',
                style: TextStyle(
                  fontSize: baseFontSize,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.emerald,
                  height: 1.48,
                ),
              ),
              Expanded(
                child: Text.rich(
                  _parseInline(b.body, baseSize: baseFontSize),
                  style: TextStyle(
                    fontSize: baseFontSize,
                    color: AnticColors.textPrimary,
                    height: 1.48,
                  ),
                ),
              ),
            ],
          ),
        );

      case _BlockKind.paragraph:
        return Text.rich(
          _parseInline(b.body, baseSize: baseFontSize),
          style: TextStyle(
            fontSize: baseFontSize,
            color: AnticColors.textPrimary,
            height: 1.5,
          ),
        );
    }
  }

  Widget _buildTable(List<List<String>> rows) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final colCount = rows.first.length;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AnticColors.hairline),
        ),
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder.symmetric(
            inside: BorderSide(color: AnticColors.hairline),
          ),
          children: [
            for (var r = 0; r < rows.length; r++)
              TableRow(
                decoration: BoxDecoration(
                  color: r == 0
                      ? AnticColors.surfaceInput
                      : (r.isOdd
                            ? Colors.transparent
                            : AnticColors.surfaceInput.withValues(alpha: 0.35)),
                ),
                children: [
                  for (var c = 0; c < colCount; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Text.rich(
                        _parseInline(
                          c < rows[r].length ? rows[r][c] : '',
                          baseSize: baseFontSize - 0.8,
                          bold: r == 0,
                        ),
                        style: TextStyle(
                          fontSize: baseFontSize - 0.8,
                          fontWeight: r == 0
                              ? FontWeight.w600
                              : FontWeight.normal,
                          color: r == 0
                              ? AnticColors.emerald
                              : AnticColors.textPrimary,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget? _tryBuildAnticCard(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;
      final title = decoded['title']?.toString() ?? '';
      final subtitle = decoded['subtitle']?.toString() ?? '';
      final body = decoded['body']?.toString() ?? '';
      final badge = decoded['badge']?.toString() ?? '';
      final items = (decoded['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList(growable: false);
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AnticColors.surfaceRaised,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AnticColors.emeraldLine),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (title.isNotEmpty)
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: baseFontSize + 1,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                  ),
                if (badge.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AnticColors.emerald.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AnticRadii.pill),
                      border: Border.all(color: AnticColors.emeraldLine),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.emerald,
                      ),
                    ),
                  ),
              ],
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11.5,
                  color: AnticColors.textMuted,
                ),
              ),
            ],
            if (body.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                body,
                style: TextStyle(
                  fontSize: baseFontSize - 0.5,
                  color: AnticColors.textSecondary,
                ),
              ),
            ],
            if (items.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  for (final it in items)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          it['label']?.toString() ?? '',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: AnticColors.textMuted,
                          ),
                        ),
                        Text(
                          it['value']?.toString() ?? '',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ],
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Widget? _tryBuildAnticChart(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;
      final title = decoded['title']?.toString() ?? 'Chart';
      final data = (decoded['data'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList(growable: false);
      if (data.isEmpty) return null;
      final maxVal = data.fold<double>(
        0.0001,
        (acc, d) {
          final v = (d['value'] as num?)?.toDouble() ?? 0.0;
          return v > acc ? v : acc;
        },
      );
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AnticColors.surfaceRaised,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AnticColors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AnticColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            for (final d in data) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            d['label']?.toString() ?? '',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AnticColors.textSecondary,
                            ),
                          ),
                        ),
                        Text(
                          '${d['value'] ?? 0}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.emerald,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        minHeight: 7,
                        value: (((d['value'] as num?)?.toDouble() ?? 0.0) /
                                maxVal)
                            .clamp(0.0, 1.0),
                        backgroundColor: AnticColors.surfaceInput,
                        color: AnticColors.emerald,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    } catch (_) {
      return null;
    }
  }

  TextSpan _parseInline(
    String text, {
    required double baseSize,
    bool bold = false,
  }) {
    final spans = <InlineSpan>[];
    final pattern = RegExp(
      r'(`[^`]+`|\*\*[^*]+\*\*|\*[^*]+\*)',
    );
    var idx = 0;
    for (final m in pattern.allMatches(text)) {
      if (m.start > idx) {
        spans.add(
          TextSpan(
            text: text.substring(idx, m.start),
            style: bold ? const TextStyle(fontWeight: FontWeight.w700) : null,
          ),
        );
      }
      final token = m.group(0)!;
      if (token.startsWith('`') && token.endsWith('`')) {
        spans.add(
          TextSpan(
            text: ' ${token.substring(1, token.length - 1)} ',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: baseSize - 0.8,
              color: AnticColors.softEmerald,
              backgroundColor: AnticColors.surfaceInput,
            ),
          ),
        );
      } else if (token.startsWith('**') && token.endsWith('**')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      } else if (token.startsWith('*') && token.endsWith('*')) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      }
      idx = m.end;
    }
    if (idx < text.length) {
      spans.add(
        TextSpan(
          text: text.substring(idx),
          style: bold ? const TextStyle(fontWeight: FontWeight.w700) : null,
        ),
      );
    }
    return TextSpan(children: spans);
  }

  List<_MdBlock> _parseBlocks(String raw) {
    final lines = raw.replaceAll('\r\n', '\n').split('\n');
    final out = <_MdBlock>[];
    var i = 0;

    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();

      if (trimmed.isEmpty) {
        i++;
        continue;
      }

      // Fenced code / antic-card / antic-chart block
      if (trimmed.startsWith('```')) {
        final lang = trimmed.substring(3).trim().toLowerCase();
        final buf = StringBuffer();
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          if (buf.isNotEmpty) buf.writeln();
          buf.write(lines[i]);
          i++;
        }
        if (i < lines.length) i++;
        out.add(_MdBlock(_BlockKind.code, buf.toString(), lang: lang));
        continue;
      }

      // Markdown heading
      final hMatch = RegExp(r'^(#{1,3})\s+(.+)$').firstMatch(trimmed);
      if (hMatch != null) {
        out.add(
          _MdBlock(
            _BlockKind.heading,
            hMatch.group(2)!.trim(),
            level: hMatch.group(1)!.length,
          ),
        );
        i++;
        continue;
      }

      // Markdown table (header + separator |---|---|)
      if (trimmed.startsWith('|') &&
          i + 1 < lines.length &&
          RegExp(r'^\|?[\s:\-|]+\|?$').hasMatch(lines[i + 1].trim()) &&
          lines[i + 1].contains('-')) {
        final rows = <List<String>>[];
        rows.add(_splitTableRow(trimmed));
        i += 2; // skip separator
        while (i < lines.length && lines[i].trim().startsWith('|')) {
          rows.add(_splitTableRow(lines[i].trim()));
          i++;
        }
        out.add(_MdBlock(_BlockKind.table, '', rows: rows));
        continue;
      }

      // Blockquote / Callout
      if (trimmed.startsWith('>')) {
        final buf = StringBuffer();
        var calloutKind = 'note';
        while (i < lines.length && lines[i].trim().startsWith('>')) {
          var part = lines[i].trim().substring(1).trim();
          final tag = RegExp(r'^\[!(NOTE|TIP|WARNING|CAUTION|IMPORTANT)\]\s*',
                  caseSensitive: false)
              .firstMatch(part);
          if (tag != null) {
            calloutKind = tag.group(1)!.toLowerCase();
            part = part.substring(tag.end);
          }
          if (part.isNotEmpty) {
            if (buf.isNotEmpty) buf.writeln();
            buf.write(part);
          }
          i++;
        }
        out.add(_MdBlock(_BlockKind.callout, buf.toString(), lang: calloutKind));
        continue;
      }

      // Bullet or numbered list item
      final bulletMatch = RegExp(r'^[-*+]\s+(.+)$').firstMatch(trimmed);
      if (bulletMatch != null) {
        out.add(_MdBlock(_BlockKind.listItem, bulletMatch.group(1)!));
        i++;
        continue;
      }
      final numMatch = RegExp(r'^(\d+\.)\s+(.+)$').firstMatch(trimmed);
      if (numMatch != null) {
        out.add(
          _MdBlock(_BlockKind.listItem, numMatch.group(2)!, lang: numMatch.group(1)!),
        );
        i++;
        continue;
      }

      // Plain paragraph (collect consecutive non-special lines)
      final pBuf = StringBuffer(line);
      i++;
      while (i < lines.length) {
        final next = lines[i].trim();
        if (next.isEmpty ||
            next.startsWith('```') ||
            next.startsWith('#') ||
            next.startsWith('>') ||
            next.startsWith('|') ||
            RegExp(r'^([-*+]|\d+\.)\s+').hasMatch(next)) {
          break;
        }
        pBuf.writeln();
        pBuf.write(lines[i]);
        i++;
      }
      out.add(_MdBlock(_BlockKind.paragraph, pBuf.toString()));
    }

    return out;
  }

  List<String> _splitTableRow(String row) {
    var r = row.trim();
    if (r.startsWith('|')) r = r.substring(1);
    if (r.endsWith('|')) r = r.substring(0, r.length - 1);
    return r.split('|').map((c) => c.trim()).toList(growable: false);
  }
}

enum _BlockKind { paragraph, heading, code, table, callout, listItem }

class _MdBlock {
  const _MdBlock(
    this.kind,
    this.body, {
    this.lang = '',
    this.level = 1,
    this.rows = const [],
  });

  final _BlockKind kind;
  final String body;
  final String lang;
  final int level;
  final List<List<String>> rows;
}

/// Extracts `<think>...</think>` blocks emitted by models into separate
/// `(thinkingText, visibleBody)` so thinking is displayed cleanly in
/// [AnticThinkingAccordion] without leaking raw tags into the response.
({String thinking, String body}) splitThinkTags(String raw) {
  final matches = RegExp(
    r'<think>([\s\S]*?)</think>',
    caseSensitive: false,
  ).allMatches(raw);
  if (matches.isEmpty) {
    // Handle still-streaming unclosed <think> tag
    final openIdx = raw.toLowerCase().indexOf('<think>');
    if (openIdx != -1) {
      final before = raw.substring(0, openIdx).trim();
      final thinking = raw.substring(openIdx + 7).trim();
      return (thinking: thinking, body: before);
    }
    return (thinking: '', body: raw);
  }
  final thinkBuf = StringBuffer();
  for (final m in matches) {
    final t = m.group(1)?.trim() ?? '';
    if (t.isNotEmpty) {
      if (thinkBuf.isNotEmpty) thinkBuf.writeln('\n');
      thinkBuf.write(t);
    }
  }
  final cleaned = raw
      .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '')
      .trim();
  return (thinking: thinkBuf.toString(), body: cleaned);
}

/// Antigravity-style collapsible thinking process accordion (`Thinking for Xs` / `Thought for Xs`).
class AnticThinkingAccordion extends StatefulWidget {
  const AnticThinkingAccordion({
    super.key,
    required this.thinkingText,
    this.isStreaming = false,
    this.elapsedSeconds,
  });

  final String thinkingText;
  final bool isStreaming;
  final int? elapsedSeconds;

  @override
  State<AnticThinkingAccordion> createState() => _AnticThinkingAccordionState();
}

class _AnticThinkingAccordionState extends State<AnticThinkingAccordion> {
  late bool _expanded = widget.isStreaming;
  Timer? _timer;
  int _seconds = 0;
  bool _copied = false;
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _seconds = widget.elapsedSeconds ?? 0;
    if (widget.isStreaming) _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _seconds++);
    });
  }

  @override
  void didUpdateWidget(covariant AnticThinkingAccordion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isStreaming && !oldWidget.isStreaming) {
      _expanded = true;
      _seconds = 0;
      _startTimer();
    } else if (!widget.isStreaming && oldWidget.isStreaming) {
      _timer?.cancel();
      _timer = null;
    }
    if (widget.isStreaming &&
        _expanded &&
        widget.thinkingText.length > oldWidget.thinkingText.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollCtrl.hasClients) {
          _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final secs = widget.elapsedSeconds ?? _seconds;
    final label = widget.isStreaming
        ? (secs > 0 ? 'Thinking for ${secs}s' : 'Thinking…')
        : (secs > 0 ? 'Thought for ${secs}s' : 'Thought Process');
    final trimmedThinking = widget.thinkingText.trim();
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              InkWell(
                onTap: () => setState(() => _expanded = !_expanded),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.isStreaming) ...[
                        SizedBox(
                          width: 11,
                          height: 11,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.6,
                            color: AnticColors.emerald,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: widget.isStreaming
                              ? AnticColors.emerald
                              : AnticColors.textMuted,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _expanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 15,
                        color: AnticColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
              if (trimmedThinking.isNotEmpty) ...[
                const SizedBox(width: 8),
                InkWell(
                  key: const ValueKey('thinking-copy-btn'),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: trimmedThinking));
                    setState(() => _copied = true);
                    Future<void>.delayed(const Duration(seconds: 2), () {
                      if (mounted) setState(() => _copied = false);
                    });
                  },
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 3,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _copied ? Icons.check_rounded : Icons.copy_rounded,
                          size: 12.5,
                          color: _copied
                              ? AnticColors.emerald
                              : AnticColors.textMuted,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          _copied ? 'Copied' : 'Copy',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: _copied
                                ? AnticColors.emerald
                                : AnticColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (_expanded && trimmedThinking.isNotEmpty)
            Container(
              constraints: const BoxConstraints(maxHeight: 220),
              margin: const EdgeInsets.only(top: 4, bottom: 8),
              padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: AnticColors.hairline,
                    width: 2,
                  ),
                ),
              ),
              child: Scrollbar(
                controller: _scrollCtrl,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _scrollCtrl,
                  child: SelectableText(
                    trimmedThinking,
                    style: TextStyle(
                      fontSize: 12,
                      color: AnticColors.textSecondary,
                      height: 1.5,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
  }
}

class _CodeBlockView extends StatefulWidget {
  const _CodeBlockView({required this.language, required this.code});

  final String language;
  final String code;

  @override
  State<_CodeBlockView> createState() => _CodeBlockViewState();
}

class _CodeBlockViewState extends State<_CodeBlockView> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AnticColors.surfaceRaised,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(7),
                ),
                border: Border(
                  bottom: BorderSide(color: AnticColors.hairline),
                ),
              ),
              child: Row(
                children: [
                  Text(
                    widget.language.isEmpty ? 'code' : widget.language,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AnticColors.emerald,
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: widget.code));
                      setState(() => _copied = true);
                      Future<void>.delayed(const Duration(seconds: 2), () {
                        if (mounted) setState(() => _copied = false);
                      });
                    },
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _copied ? Icons.check_rounded : Icons.copy_rounded,
                            size: 12.5,
                            color: _copied
                                ? AnticColors.emerald
                                : AnticColors.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _copied ? 'Copied' : 'Copy',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: _copied
                                  ? AnticColors.emerald
                                  : AnticColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(10),
            child: Text(
              widget.code,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: AnticColors.textPrimary,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
