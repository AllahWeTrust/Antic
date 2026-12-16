import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../domain/model/interaction_contract.dart';

/// Postman-inspired Request Inspector for debugging actual model provider
/// requests. Credentials in headers and query params are always redacted.
Future<void> showRequestInspectorDialog(
  BuildContext context, {
  required List<RequestInspectionRecord> records,
}) => showDialog<void>(
  context: context,
  barrierColor: AnticColors.barrier,
  builder: (_) => _RequestInspectorDialog(records: records),
);

class _RequestInspectorDialog extends StatefulWidget {
  const _RequestInspectorDialog({required this.records});

  final List<RequestInspectionRecord> records;

  @override
  State<_RequestInspectorDialog> createState() =>
      _RequestInspectorDialogState();
}

enum _InspectorTab { payload, headers, response, stream }

class _RequestInspectorDialogState extends State<_RequestInspectorDialog> {
  int _selectedIdx = 0;
  _InspectorTab _tab = _InspectorTab.payload;

  String _pretty(Object? data) =>
      const JsonEncoder.withIndent('  ').convert(data ?? const {});

  @override
  Widget build(BuildContext context) {
    final hasRecords = widget.records.isNotEmpty;
    final rec = hasRecords
        ? widget.records[_selectedIdx.clamp(0, widget.records.length - 1)]
        : null;

    return Dialog(
      backgroundColor: AnticColors.obsidian,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AnticRadii.panel),
        side: BorderSide(color: AnticColors.emeraldLine),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860, maxHeight: 620),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.sm, Gap.md),
              child: Row(
                children: [
                  Icon(
                    Icons.http_rounded,
                    size: 18,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Request Inspector',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Credentials sanitized',
                    style: TextStyle(
                      fontSize: 11,
                      color: AnticColors.textMuted,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: !hasRecords
                  ? Center(
                      child: Text(
                        'No requests recorded yet. Send a chat prompt or test a model to inspect the wire request.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AnticColors.textMuted,
                        ),
                      ),
                    )
                  : Row(
                      children: [
                        SizedBox(
                          width: 240,
                          child: ListView.builder(
                            scrollCacheExtent: const ScrollCacheExtent.pixels(140),
                            itemCount: widget.records.length,
                            itemBuilder: (context, i) {
                              final r = widget.records[i];
                              final selected = i == _selectedIdx;
                              final ok = r.error == null;
                              return InkWell(
                                onTap: () => setState(() => _selectedIdx = i),
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? AnticColors.emerald.withValues(
                                            alpha: 0.14,
                                          )
                                        : Colors.transparent,
                                    border: Border(
                                      bottom: BorderSide(
                                        color: AnticColors.hairline,
                                      ),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            r.method,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: ok
                                                  ? AnticColors.emerald
                                                  : AnticColors.danger,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              r.connectionName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            '${r.durationMs}ms',
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: AnticColors.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${r.template.label}${r.statusCode != null ? ' · HTTP ${r.statusCode}' : ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: AnticColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const VerticalDivider(width: 1),
                        if (rec != null)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(Gap.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AnticColors.surfaceInput,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: AnticColors.hairline,
                                      ),
                                    ),
                                    child: SelectableText(
                                      '${rec.method} ${rec.sanitizedUrl}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontFamily: 'monospace',
                                        color: AnticColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: Gap.sm),
                                  Wrap(
                                    spacing: 6,
                                    children: [
                                      for (final (t, label) in const [
                                        (_InspectorTab.payload, 'Payload'),
                                        (_InspectorTab.headers, 'Headers'),
                                        (_InspectorTab.response, 'Response'),
                                        (_InspectorTab.stream, 'Stream'),
                                      ])
                                        ChoiceChip(
                                          label: Text(
                                            label,
                                            style: const TextStyle(fontSize: 11),
                                          ),
                                          selected: _tab == t,
                                          onSelected: (_) =>
                                              setState(() => _tab = t),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: Gap.sm),
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: AnticColors.surfaceInput,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: AnticColors.hairline,
                                        ),
                                      ),
                                      child: SingleChildScrollView(
                                        child: SelectableText(
                                          switch (_tab) {
                                            _InspectorTab.payload =>
                                              _pretty(rec.payload),
                                            _InspectorTab.headers =>
                                              _pretty(rec.sanitizedHeaders),
                                            _InspectorTab.response =>
                                              rec.error != null
                                                  ? 'ERROR:\n${rec.error}'
                                                  : _pretty(
                                                      rec.normalizedResponse
                                                          ?.toJson(),
                                                    ),
                                            _InspectorTab.stream =>
                                              rec.streamEvents.isEmpty
                                                  ? 'No streaming events (non-streaming request).'
                                                  : rec.streamEvents.join('\n'),
                                          },
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontFamily: 'monospace',
                                            color: rec.error != null &&
                                                    _tab ==
                                                        _InspectorTab.response
                                                ? AnticColors.danger
                                                : AnticColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
