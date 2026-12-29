import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../domain/model/interaction_contract.dart';
import 'antic_media_widgets.dart';

/// Event emitted when the user clicks a native interactive action button inside
/// an `antic-action` chat card (e.g. "Share Draft", "Execute Trade", "Approve").
class AnticChatActionEvent {
  const AnticChatActionEvent({
    required this.cardTitle,
    required this.actionId,
    required this.label,
    this.payload = const {},
    this.editedBody = '',
    this.values = const {},
  });

  final String cardTitle;
  final String actionId;
  final String label;
  final Map<String, dynamic> payload;
  final String editedBody;
  final Map<String, dynamic> values;

  /// Human-readable follow-up message sent back to the agent/model when the
  /// user clicks the interactive card button.
  String toFollowUpMessage() {
    final buf = StringBuffer('[Action Confirmed: "$label"');
    if (cardTitle.isNotEmpty) buf.write(' on "$cardTitle"');
    if (actionId.isNotEmpty) buf.write(' (id=$actionId)');
    buf.write(']');
    if (editedBody.trim().isNotEmpty) {
      buf.write('\nContent:\n${editedBody.trim()}');
    }
    if (values.isNotEmpty) {
      buf.write('\nSelected Options: ${jsonEncode(values)}');
    }
    if (payload.isNotEmpty) {
      buf.write('\nPayload: ${jsonEncode(payload)}');
    }
    return buf.toString();
  }
}

typedef AnticChatActionCallback = void Function(AnticChatActionEvent event);

/// Splits [text] into [InlineSpan]s highlighting every case-insensitive
/// occurrence of [query] (used by the in-app `Ctrl+F` find bar).
List<InlineSpan> anticHighlightTextSpans(
  String text,
  String? query, {
  TextStyle? baseStyle,
}) {
  final q = (query ?? '').trim();
  if (q.isEmpty || text.isEmpty) {
    return [TextSpan(text: text, style: baseStyle)];
  }
  final lowerText = text.toLowerCase();
  final lowerQ = q.toLowerCase();
  final spans = <InlineSpan>[];
  var cursor = 0;
  while (cursor < text.length) {
    final idx = lowerText.indexOf(lowerQ, cursor);
    if (idx < 0) {
      spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
      break;
    }
    if (idx > cursor) {
      spans.add(TextSpan(text: text.substring(cursor, idx), style: baseStyle));
    }
    spans.add(
      TextSpan(
        text: text.substring(idx, idx + q.length),
        style: (baseStyle ?? const TextStyle()).copyWith(
          backgroundColor: const Color(0x66F59E0B),
          color: AnticColors.textPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    cursor = idx + q.length;
  }
  return spans;
}

/// Shared Rich Message Renderer used in BOTH Model Playground and Agent Chat.
/// Renders Markdown (headings, lists, inline bold/italic/code, blockquotes &
/// callouts, tables), syntax-styled fenced code blocks with 1-click copy, and
/// native ANTIC UI blocks (`antic-card`, `antic-chart`, `antic-action`) with
/// zero hardcoded colors and full compatibility with parent `SelectionArea`.
class RichMessageRenderer extends StatelessWidget {
  const RichMessageRenderer({
    super.key,
    required this.content,
    this.baseFontSize = 13.0,
    this.onAction,
    this.highlightQuery,
  });

  final String content;
  final double baseFontSize;
  final AnticChatActionCallback? onAction;
  final String? highlightQuery;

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
        if (b.lang == 'antic-action') {
          final actionCard = _tryBuildAnticActionCard(b.body);
          if (actionCard != null) return actionCard;
        }
        if (b.lang == 'antic-media') {
          final mediaCard = _tryBuildAnticMediaCard(b.body);
          if (mediaCard != null) return mediaCard;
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
        final mdImg = _tryParseMarkdownImageParagraph(b.body);
        if (mdImg != null) return mdImg;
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

  Widget? _tryBuildAnticMediaCard(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson.trim());
      if (decoded is Map<String, dynamic>) {
        final img = AnticGeneratedImage.fromJson(decoded);
        if (img.hasRenderableSource) {
          return AnticInlineGeneratedImageCard(image: img);
        }
      }
    } catch (_) {}
    return null;
  }

  Widget? _tryParseMarkdownImageParagraph(String body) {
    final trimmed = body.trim();
    final m = RegExp(r'^!\[([^\]]*)\]\(([^)\s]+)\)$').firstMatch(trimmed);
    if (m == null) return null;
    final alt = m.group(1)?.trim() ?? '';
    final src = m.group(2)?.trim() ?? '';
    if (src.isEmpty) return null;
    final dataMatch = RegExp(
      r'^data:(image/[a-zA-Z0-9.+-]+);base64,(.+)$',
      dotAll: true,
    ).firstMatch(src);
    if (dataMatch != null) {
      return AnticInlineGeneratedImageCard(
        image: AnticGeneratedImage(
          base64Data: dataMatch.group(2)!.trim(),
          mimeType: dataMatch.group(1)!,
          revisedPrompt: alt,
        ),
      );
    }
    if (src.startsWith('http://') || src.startsWith('https://')) {
      return AnticInlineGeneratedImageCard(
        image: AnticGeneratedImage(url: src, revisedPrompt: alt),
      );
    }
    return null;
  }

  Widget _buildTable(List<List<String>> rows) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final colCount = rows.first.length;
    return Scrollbar(
      thumbVisibility: false,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AnticColors.hairline),
          ),
          child: Table(
            defaultColumnWidth: rows.length > 20
                ? const FixedColumnWidth(180)
                : const IntrinsicColumnWidth(),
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
                              : AnticColors.surfaceInput.withValues(
                                  alpha: 0.35,
                                )),
                  ),
                  children: [
                    for (var c = 0; c < colCount; c++)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 240),
                        child: Padding(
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
                            softWrap: true,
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
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _tryBuildAnticActionCard(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;
      final title = decoded['title']?.toString() ?? '';
      final subtitle = decoded['subtitle']?.toString() ?? '';
      final badge = decoded['badge']?.toString() ?? '';
      final body = decoded['body']?.toString() ?? '';
      final editable = decoded['editable'] == true;
      final fields =
          (decoded['fields'] as List<dynamic>? ??
                  decoded['items'] as List<dynamic>? ??
                  const [])
              .whereType<Map<String, dynamic>>()
              .toList(growable: false);
      final checkboxes = (decoded['checkboxes'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList(growable: false);
      final toggles = (decoded['toggles'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList(growable: false);
      final selects = (decoded['selects'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList(growable: false);
      final inputs = (decoded['inputs'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList(growable: false);
      final rawActions = (decoded['actions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList(growable: false);
      if (title.isEmpty &&
          body.isEmpty &&
          rawActions.isEmpty &&
          checkboxes.isEmpty &&
          toggles.isEmpty &&
          selects.isEmpty &&
          inputs.isEmpty) {
        return null;
      }
      return _AnticInteractiveActionCard(
        title: title,
        subtitle: subtitle,
        badge: badge,
        body: body,
        editable: editable,
        fields: fields,
        checkboxes: checkboxes,
        toggles: toggles,
        selects: selects,
        inputs: inputs,
        actions: rawActions,
        baseFontSize: baseFontSize,
        onAction: onAction,
      );
    } catch (_) {
      return null;
    }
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
                style: TextStyle(fontSize: 11.5, color: AnticColors.textMuted),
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
      final maxVal = data.fold<double>(0.0001, (acc, d) {
        final v = (d['value'] as num?)?.toDouble() ?? 0.0;
        return v > acc ? v : acc;
      });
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
                        value:
                            (((d['value'] as num?)?.toDouble() ?? 0.0) / maxVal)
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

  static final _inlinePattern = RegExp(r'(`[^`]+`|\*\*[^*]+\*\*|\*[^*]+\*)');
  static final _headingRe = RegExp(r'^(#{1,3})\s+(.+)$');
  static final _tableSepRe = RegExp(r'^\|?[\s:\-|]+\|?$');
  static final _calloutTagRe = RegExp(
    r'^\[!(NOTE|TIP|WARNING|CAUTION|IMPORTANT)\]\s*',
    caseSensitive: false,
  );
  static final _bulletRe = RegExp(r'^[-*+]\s+(.+)$');
  static final _numListRe = RegExp(r'^(\d+\.)\s+(.+)$');
  static final _paraBreakRe = RegExp(r'^([-*+]|\d+\.)\s+');

  TextSpan _parseInline(
    String text, {
    required double baseSize,
    bool bold = false,
  }) {
    final spans = <InlineSpan>[];
    var idx = 0;
    for (final m in _inlinePattern.allMatches(text)) {
      if (m.start > idx) {
        spans.addAll(
          anticHighlightTextSpans(
            text.substring(idx, m.start),
            highlightQuery,
            baseStyle: bold
                ? const TextStyle(fontWeight: FontWeight.w700)
                : null,
          ),
        );
      }
      final token = m.group(0)!;
      if (token.startsWith('`') && token.endsWith('`')) {
        spans.addAll(
          anticHighlightTextSpans(
            ' ${token.substring(1, token.length - 1)} ',
            highlightQuery,
            baseStyle: TextStyle(
              fontFamily: 'monospace',
              fontSize: baseSize - 0.8,
              color: AnticColors.softEmerald,
              backgroundColor: AnticColors.surfaceInput,
            ),
          ),
        );
      } else if (token.startsWith('**') && token.endsWith('**')) {
        spans.addAll(
          anticHighlightTextSpans(
            token.substring(2, token.length - 2),
            highlightQuery,
            baseStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      } else if (token.startsWith('*') && token.endsWith('*')) {
        spans.addAll(
          anticHighlightTextSpans(
            token.substring(1, token.length - 1),
            highlightQuery,
            baseStyle: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      }
      idx = m.end;
    }
    if (idx < text.length) {
      spans.addAll(
        anticHighlightTextSpans(
          text.substring(idx),
          highlightQuery,
          baseStyle: bold ? const TextStyle(fontWeight: FontWeight.w700) : null,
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
      final hMatch = _headingRe.firstMatch(trimmed);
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
          _tableSepRe.hasMatch(lines[i + 1].trim()) &&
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
          final tag = _calloutTagRe.firstMatch(part);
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
        out.add(
          _MdBlock(_BlockKind.callout, buf.toString(), lang: calloutKind),
        );
        continue;
      }

      // Bullet or numbered list item
      final bulletMatch = _bulletRe.firstMatch(trimmed);
      if (bulletMatch != null) {
        out.add(_MdBlock(_BlockKind.listItem, bulletMatch.group(1)!));
        i++;
        continue;
      }
      final numMatch = _numListRe.firstMatch(trimmed);
      if (numMatch != null) {
        out.add(
          _MdBlock(
            _BlockKind.listItem,
            numMatch.group(2)!,
            lang: numMatch.group(1)!,
          ),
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
            _paraBreakRe.hasMatch(next)) {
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

final _thinkBlockRe = RegExp(
  r'<think>([\s\S]*?)</think>',
  caseSensitive: false,
);

/// Extracts `<think>...</think>` blocks emitted by models into separate
/// `(thinkingText, visibleBody)` so thinking is displayed cleanly in
/// [AnticThinkingAccordion] without leaking raw tags into the response.
({String thinking, String body}) splitThinkTags(String raw) {
  if (!raw.contains('<') && !raw.contains('>')) {
    return (thinking: '', body: raw.trim());
  }
  final matches = _thinkBlockRe.allMatches(raw);
  final thinkBuf = StringBuffer();
  for (final m in matches) {
    final t = m.group(1)?.trim() ?? '';
    if (t.isNotEmpty) {
      if (thinkBuf.isNotEmpty) thinkBuf.writeln('\n');
      thinkBuf.write(t);
    }
  }
  var remainder = raw.replaceAll(_thinkBlockRe, '');
  // Also strip any trailing unclosed <think> tag (even after earlier closed ones).
  final openIdx = remainder.toLowerCase().indexOf('<think>');
  if (openIdx != -1) {
    final unclosed = remainder.substring(openIdx + 7).trim();
    if (unclosed.isNotEmpty) {
      if (thinkBuf.isNotEmpty) thinkBuf.writeln('\n');
      thinkBuf.write(unclosed);
    }
    remainder = remainder.substring(0, openIdx);
  }
  return (thinking: thinkBuf.toString(), body: remainder.trim());
}

/// Antigravity-style collapsible thinking process accordion (`Thinking for Xs` / `Thought for Xs`).
class AnticThinkingAccordion extends StatefulWidget {
  const AnticThinkingAccordion({
    super.key,
    required this.thinkingText,
    this.isStreaming = false,
    this.elapsedSeconds,
    this.startedAt,
    this.highlightQuery,
  });

  final String thinkingText;
  final bool isStreaming;
  final int? elapsedSeconds;
  final DateTime? startedAt;
  final String? highlightQuery;

  @override
  State<AnticThinkingAccordion> createState() => _AnticThinkingAccordionState();
}

/// Isolated 1-second elapsed timer label wrapped in [SelectionContainer.disabled]
/// so ticking `Thinking for 1s -> 2s -> 3s` NEVER rebuilds the parent
/// [AnticThinkingAccordion] or clears an active text selection inside the body.
class _ThinkingTimerLabel extends StatefulWidget {
  const _ThinkingTimerLabel({
    required this.isStreaming,
    this.elapsedSeconds,
    this.startedAt,
  });

  final bool isStreaming;
  final int? elapsedSeconds;
  final DateTime? startedAt;

  @override
  State<_ThinkingTimerLabel> createState() => _ThinkingTimerLabelState();
}

class _ThinkingTimerLabelState extends State<_ThinkingTimerLabel> {
  Timer? _timer;
  int _seconds = 0;

  int _computeElapsed() {
    final s = widget.startedAt;
    if (s == null) return _seconds;
    return DateTime.now().difference(s).inSeconds.clamp(0, 86400);
  }

  @override
  void initState() {
    super.initState();
    _seconds =
        widget.elapsedSeconds ??
        (widget.startedAt != null ? _computeElapsed() : 0);
    if (widget.isStreaming) _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _seconds = widget.startedAt != null
              ? _computeElapsed()
              : _seconds + 1;
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant _ThinkingTimerLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isStreaming && !oldWidget.isStreaming) {
      _seconds =
          widget.elapsedSeconds ??
          (widget.startedAt != null ? _computeElapsed() : 0);
      _startTimer();
    } else if (!widget.isStreaming && oldWidget.isStreaming) {
      _timer?.cancel();
      _timer = null;
      if (widget.startedAt != null && widget.elapsedSeconds == null) {
        _seconds = _computeElapsed();
      }
    } else if (widget.startedAt != oldWidget.startedAt &&
        widget.startedAt != null) {
      _seconds = _computeElapsed();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final secs = widget.elapsedSeconds ?? _seconds;
    final label = widget.isStreaming
        ? (secs > 0 ? 'Thinking for ${secs}s' : 'Thinking…')
        : (secs > 0 ? 'Thought for ${secs}s' : 'Thought Process');
    return Text(
      label,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: widget.isStreaming ? AnticColors.emerald : AnticColors.textMuted,
      ),
    );
  }
}

class _AnticThinkingAccordionState extends State<AnticThinkingAccordion> {
  late bool _expanded = widget.isStreaming;
  bool _copied = false;
  final ScrollController _scrollCtrl = ScrollController();

  bool _pointerDown = false;
  bool _followTail = true;
  Offset? _scrollLockedAt;

  @override
  void didUpdateWidget(covariant AnticThinkingAccordion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isStreaming && !oldWidget.isStreaming) {
      _expanded = true;
    }
    if (widget.isStreaming &&
        _expanded &&
        _followTail &&
        !_pointerDown &&
        widget.thinkingText.length > oldWidget.thinkingText.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _followTail && !_pointerDown && _scrollCtrl.hasClients) {
          final pos = _scrollCtrl.position;
          if (pos.maxScrollExtent - pos.pixels <= 64) {
            _scrollCtrl.jumpTo(pos.maxScrollExtent);
          }
        }
      });
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trimmedThinking = widget.thinkingText.trim();
    final paragraphs = trimmedThinking.isEmpty
        ? const <String>[]
        : trimmedThinking
              .split(RegExp(r'\n{2,}'))
              .map((p) => p.trim())
              .where((p) => p.isNotEmpty)
              .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Keep the ticking header + Copy button outside SelectionArea so
        // timer ticks NEVER invalidate text highlighted inside the body.
        SelectionContainer.disabled(
          child: Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              InkWell(
                onTap: () => setState(() => _expanded = !_expanded),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 4,
                    horizontal: 2,
                  ),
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
                      _ThinkingTimerLabel(
                        isStreaming: widget.isStreaming,
                        elapsedSeconds: widget.elapsedSeconds,
                        startedAt: widget.startedAt,
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _expanded
                            ? Icons.keyboard_arrow_down_rounded
                            : Icons.chevron_right_rounded,
                        size: 15,
                        color: AnticColors.textMuted,
                      ),
                    ],
                  ),
                ),
              ),
              if (trimmedThinking.isNotEmpty)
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
          ),
        ),
        if (_expanded && (trimmedThinking.isNotEmpty || widget.isStreaming))
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            margin: const EdgeInsets.only(top: 4, bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: AnticColors.hairline, width: 2),
              ),
            ),
            child: trimmedThinking.isEmpty
                ? SelectionContainer.disabled(
                    child: Text(
                      'Reasoning in progress…',
                      style: TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: AnticColors.textMuted,
                        height: 1.45,
                      ),
                    ),
                  )
                : Listener(
                    onPointerDown: (_) => _pointerDown = true,
                    onPointerUp: (_) => _pointerDown = false,
                    onPointerCancel: (_) => _pointerDown = false,
                    onPointerHover: (e) {
                      final anchor = _scrollLockedAt;
                      if (anchor != null &&
                          (e.position - anchor).distance >= 6.0) {
                        _scrollLockedAt = null;
                      }
                    },
                    onPointerMove: (e) {
                      final anchor = _scrollLockedAt;
                      if (anchor != null &&
                          (e.position - anchor).distance >= 6.0) {
                        _scrollLockedAt = null;
                      }
                    },
                    onPointerSignal: (event) {
                      if (event is! PointerScrollEvent ||
                          !_scrollCtrl.hasClients) {
                        return;
                      }
                      final pos = _scrollCtrl.position;
                      if (pos.maxScrollExtent <= 0.5) return;
                      final dy = event.scrollDelta.dy;
                      if (dy == 0) return;
                      final atTop = pos.pixels <= 0.5;
                      final atBottom = pos.pixels >= pos.maxScrollExtent - 0.5;
                      final canInner =
                          (dy < 0 && !atTop) || (dy > 0 && !atBottom);
                      if (!canInner && _scrollLockedAt == null) return;
                      _scrollLockedAt = event.position;
                      GestureBinding.instance.pointerSignalResolver.register(
                        event,
                        (ev) {
                          if (ev is! PointerScrollEvent ||
                              !_scrollCtrl.hasClients) {
                            return;
                          }
                          final cur = _scrollCtrl.position;
                          final target = (cur.pixels + ev.scrollDelta.dy).clamp(
                            0.0,
                            cur.maxScrollExtent,
                          );
                          if ((target - cur.pixels).abs() > 0.01) {
                            _scrollCtrl.jumpTo(target);
                          }
                        },
                      );
                    },
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (n) {
                        if (n is UserScrollNotification ||
                            n is ScrollUpdateNotification) {
                          final m = n.metrics;
                          _followTail = (m.maxScrollExtent - m.pixels) <= 24;
                        }
                        return false;
                      },
                      child: Scrollbar(
                        controller: _scrollCtrl,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: _scrollCtrl,
                          // Per-paragraph Text widgets preserve selection on
                          // earlier paragraphs even while new tokens stream below.
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < paragraphs.length; i++)
                                Padding(
                                  padding: EdgeInsets.only(
                                    bottom: i == paragraphs.length - 1 ? 0 : 8,
                                  ),
                                  child: Text(
                                    paragraphs[i],
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AnticColors.textSecondary,
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                            ],
                          ),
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
              border: Border(bottom: BorderSide(color: AnticColors.hairline)),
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

/// Native interactive Flutter action card rendered inside any chat message from
/// an ```` ```antic-action ```` JSON block (e.g. social media draft boxes with
/// Share/Edit buttons, trading order tickets with Execute/Cancel buttons, or
/// workflow approvals). Shared across Model Chat and Agent Chat.
class _AnticInteractiveActionCard extends StatefulWidget {
  const _AnticInteractiveActionCard({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.body,
    required this.editable,
    required this.fields,
    required this.checkboxes,
    required this.toggles,
    required this.selects,
    required this.inputs,
    required this.actions,
    required this.baseFontSize,
    this.onAction,
  });

  final String title;
  final String subtitle;
  final String badge;
  final String body;
  final bool editable;
  final List<Map<String, dynamic>> fields;
  final List<Map<String, dynamic>> checkboxes;
  final List<Map<String, dynamic>> toggles;
  final List<Map<String, dynamic>> selects;
  final List<Map<String, dynamic>> inputs;
  final List<Map<String, dynamic>> actions;
  final double baseFontSize;
  final AnticChatActionCallback? onAction;

  @override
  State<_AnticInteractiveActionCard> createState() =>
      _AnticInteractiveActionCardState();
}

class _AnticInteractiveActionCardState
    extends State<_AnticInteractiveActionCard> {
  late final TextEditingController _bodyCtrl;
  final Map<String, bool> _checkboxValues = {};
  final Map<String, bool> _toggleValues = {};
  final Map<String, String> _selectValues = {};
  final Map<String, TextEditingController> _inputCtrls = {};
  String? _triggeredLabel;

  @override
  void initState() {
    super.initState();
    _bodyCtrl = TextEditingController(text: widget.body);
    for (var i = 0; i < widget.checkboxes.length; i++) {
      final cb = widget.checkboxes[i];
      final id = cb['id']?.toString() ?? cb['label']?.toString() ?? 'cb_$i';
      _checkboxValues[id] = cb['checked'] == true || cb['value'] == true;
    }
    for (var i = 0; i < widget.toggles.length; i++) {
      final tg = widget.toggles[i];
      final id = tg['id']?.toString() ?? tg['label']?.toString() ?? 'tg_$i';
      _toggleValues[id] = tg['value'] == true || tg['checked'] == true;
    }
    for (var i = 0; i < widget.selects.length; i++) {
      final sel = widget.selects[i];
      final id = sel['id']?.toString() ?? sel['label']?.toString() ?? 'sel_$i';
      final opts = (sel['options'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false);
      final initial = sel['value']?.toString();
      if (initial != null && opts.contains(initial)) {
        _selectValues[id] = initial;
      } else if (opts.isNotEmpty) {
        _selectValues[id] = opts.first;
      }
    }
    for (var i = 0; i < widget.inputs.length; i++) {
      final inp = widget.inputs[i];
      final id = inp['id']?.toString() ?? inp['label']?.toString() ?? 'in_$i';
      _inputCtrls[id] = TextEditingController(
        text: inp['value']?.toString() ?? '',
      );
    }
  }

  @override
  void dispose() {
    _bodyCtrl.dispose();
    for (final c in _inputCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _collectInteractiveValues() {
    return <String, dynamic>{
      ..._checkboxValues,
      ..._toggleValues,
      ..._selectValues,
      for (final e in _inputCtrls.entries) e.key: e.value.text,
    };
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    return Container(
      key: const ValueKey('antic-interactive-action-card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AnticColors.surfaceRaised,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AnticColors.emeraldLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (widget.title.isNotEmpty)
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      fontSize: widget.baseFontSize + 1,
                      fontWeight: FontWeight.w600,
                      color: AnticColors.textPrimary,
                    ),
                  ),
                ),
              if (widget.badge.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AnticColors.emerald.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AnticRadii.pill),
                    border: Border.all(
                      color: AnticColors.emerald.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    widget.badge,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AnticColors.emerald,
                    ),
                  ),
                ),
            ],
          ),
          if (widget.subtitle.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              widget.subtitle,
              style: TextStyle(
                fontSize: widget.baseFontSize - 1,
                color: AnticColors.textMuted,
              ),
            ),
          ],
          if (widget.fields.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final f in widget.fields)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AnticColors.surfaceInput,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AnticColors.hairline),
                    ),
                    child: RichText(
                      text: TextSpan(
                        children: [
                          TextSpan(
                            text: '${f['label'] ?? ''}: ',
                            style: TextStyle(
                              fontSize: 11,
                              color: AnticColors.textMuted,
                            ),
                          ),
                          TextSpan(
                            text: '${f['value'] ?? ''}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AnticColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
          if (widget.body.isNotEmpty || widget.editable) ...[
            const SizedBox(height: 10),
            if (widget.editable)
              TextField(
                controller: _bodyCtrl,
                minLines: 2,
                maxLines: 6,
                style: TextStyle(
                  fontSize: widget.baseFontSize - 0.5,
                  color: AnticColors.textPrimary,
                  height: 1.45,
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AnticColors.surfaceInput,
                  isDense: true,
                  contentPadding: const EdgeInsets.all(10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: AnticColors.hairline),
                  ),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: Text(
                  widget.body,
                  style: TextStyle(
                    fontSize: widget.baseFontSize - 0.5,
                    color: AnticColors.textPrimary,
                    height: 1.45,
                  ),
                ),
              ),
          ],
          if (widget.checkboxes.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (var i = 0; i < widget.checkboxes.length; i++)
              Builder(
                builder: (context) {
                  final cb = widget.checkboxes[i];
                  final id =
                      cb['id']?.toString() ??
                      cb['label']?.toString() ??
                      'cb_$i';
                  final label = cb['label']?.toString() ?? id;
                  final checked = _checkboxValues[id] ?? false;
                  return InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => setState(() => _checkboxValues[id] = !checked),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 22,
                            height: 22,
                            child: Checkbox(
                              value: checked,
                              activeColor: AnticColors.emerald,
                              onChanged: (v) => setState(
                                () => _checkboxValues[id] = v ?? false,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: widget.baseFontSize - 0.5,
                                color: AnticColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
          if (widget.toggles.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (var i = 0; i < widget.toggles.length; i++)
              Builder(
                builder: (context) {
                  final tg = widget.toggles[i];
                  final id =
                      tg['id']?.toString() ??
                      tg['label']?.toString() ??
                      'tg_$i';
                  final label = tg['label']?.toString() ?? id;
                  final val = _toggleValues[id] ?? false;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: widget.baseFontSize - 0.5,
                              color: AnticColors.textPrimary,
                            ),
                          ),
                        ),
                        SizedBox(
                          height: 26,
                          child: Switch(
                            value: val,
                            activeThumbColor: AnticColors.emerald,
                            onChanged: (v) =>
                                setState(() => _toggleValues[id] = v),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
          if (widget.selects.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (var i = 0; i < widget.selects.length; i++)
                  Builder(
                    builder: (context) {
                      final sel = widget.selects[i];
                      final id =
                          sel['id']?.toString() ??
                          sel['label']?.toString() ??
                          'sel_$i';
                      final label = sel['label']?.toString() ?? id;
                      final opts =
                          (sel['options'] as List<dynamic>? ?? const [])
                              .map((e) => e.toString())
                              .toSet()
                              .toList(growable: false);
                      if (opts.isEmpty) return const SizedBox.shrink();
                      final rawCur = _selectValues[id];
                      final current = (rawCur != null && opts.contains(rawCur))
                          ? rawCur
                          : opts.first;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AnticColors.surfaceInput,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AnticColors.hairline),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$label: ',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AnticColors.textMuted,
                              ),
                            ),
                            DropdownButton<String>(
                              value: current,
                              isDense: true,
                              underline: const SizedBox.shrink(),
                              dropdownColor: AnticColors.obsidian,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AnticColors.textPrimary,
                              ),
                              items: [
                                for (final o in opts)
                                  DropdownMenuItem(value: o, child: Text(o)),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _selectValues[id] = v);
                                }
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ],
          if (widget.inputs.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (var i = 0; i < widget.inputs.length; i++)
              Builder(
                builder: (context) {
                  final inp = widget.inputs[i];
                  final id =
                      inp['id']?.toString() ??
                      inp['label']?.toString() ??
                      'in_$i';
                  final label = inp['label']?.toString() ?? id;
                  final placeholder = inp['placeholder']?.toString() ?? '';
                  final ctrl = _inputCtrls.putIfAbsent(
                    id,
                    () => TextEditingController(
                      text: inp['value']?.toString() ?? '',
                    ),
                  );
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: TextField(
                      controller: ctrl,
                      style: TextStyle(
                        fontSize: widget.baseFontSize - 0.5,
                        color: AnticColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        labelText: label,
                        hintText: placeholder.isNotEmpty ? placeholder : null,
                        filled: true,
                        fillColor: AnticColors.surfaceInput,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide(color: AnticColors.hairline),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
          if (widget.actions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final act in widget.actions)
                  Builder(
                    builder: (context) {
                      final id = act['id']?.toString() ?? '';
                      final label = act['label']?.toString() ?? 'Confirm';
                      final style = (act['style']?.toString() ?? 'primary')
                          .toLowerCase();
                      final payload = act['payload'] is Map
                          ? Map<String, dynamic>.from(act['payload'] as Map)
                          : const <String, dynamic>{};
                      final variant = switch (style) {
                        'primary' => AnticButtonVariant.primary,
                        'ghost' => AnticButtonVariant.ghost,
                        _ => AnticButtonVariant.outline,
                      };
                      return AnticButton(
                        label: label,
                        variant: variant,
                        onPressed: widget.onAction == null
                            ? null
                            : () {
                                setState(() => _triggeredLabel = label);
                                widget.onAction!(
                                  AnticChatActionEvent(
                                    cardTitle: widget.title,
                                    actionId: id,
                                    label: label,
                                    payload: payload,
                                    editedBody: widget.editable
                                        ? _bodyCtrl.text
                                        : widget.body,
                                    values: _collectInteractiveValues(),
                                  ),
                                );
                              },
                      );
                    },
                  ),
                if (_triggeredLabel != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 14,
                        color: AnticColors.emerald,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Sent: $_triggeredLabel',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: AnticColors.emerald,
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
  }
}
