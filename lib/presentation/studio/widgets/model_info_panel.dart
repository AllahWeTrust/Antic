import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_specification.dart';

/// Opens a URL in the host OS browser on desktop platforms.
Future<bool> openExternalDocUrl(String url) async {
  final trimmed = url.trim();
  if (!trimmed.startsWith('https://') && !trimmed.startsWith('http://')) {
    return false;
  }
  if (kIsWeb) return false;
  try {
    if (Platform.isWindows) {
      await Process.start('cmd', ['/c', 'start', '', trimmed]);
      return true;
    } else if (Platform.isMacOS) {
      await Process.start('open', [trimmed]);
      return true;
    } else if (Platform.isLinux) {
      await Process.start('xdg-open', [trimmed]);
      return true;
    }
  } catch (_) {}
  return false;
}

/// Opens the detailed Model Information Panel modal for [model].
Future<void> showModelInfoPanel(
  BuildContext context, {
  required WorkspaceModel model,
  ProviderConnection? connection,
  Future<void> Function(String url)? onOpenUrl,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AnticColors.obsidian,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AnticColors.hairline),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 740),
        child: ModelInfoPanel(
          model: model,
          connection: connection,
          onOpenUrl: onOpenUrl,
          onClose: () => Navigator.of(ctx).pop(),
        ),
      ),
    ),
  );
}

/// Detailed, capability-driven Model Information Panel displaying verified vs.
/// documented capabilities, model-specific parameters, hardware/engine specs,
/// known limitations, and official documentation links.
class ModelInfoPanel extends StatelessWidget {
  const ModelInfoPanel({
    super.key,
    required this.model,
    this.connection,
    this.onOpenUrl,
    this.onClose,
  });

  final WorkspaceModel model;
  final ProviderConnection? connection;
  final Future<void> Function(String url)? onOpenUrl;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final spec = ModelSpecificationResolver.resolve(
      model,
      connection: connection,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.md, Gap.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            spec.modelName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AnticTheme.displayFont,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AnticColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: Gap.sm),
                        _BadgePill(
                          label: spec.primaryModalityLabel,
                          color: AnticColors.emerald,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${spec.architecture} · ${spec.publisher} · ${spec.repositoryId}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (onClose != null)
                IconButton(
                  key: const ValueKey('model-info-close'),
                  tooltip: 'Close',
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: AnticColors.textMuted,
                  ),
                  onPressed: onClose,
                ),
            ],
          ),
        ),
        Divider(height: 1, color: AnticColors.hairline),

        // Scrollable Body
        Expanded(
          child: AnticKeyboardScrollScope(
            builder: (context, scrollCtrl) => SingleChildScrollView(
              controller: scrollCtrl,
              padding: const EdgeInsets.all(Gap.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    spec.description,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: AnticColors.textPrimary,
                    ),
                  ),
                  if (spec.documentationNotice != null) ...[
                    const SizedBox(height: Gap.sm),
                    Container(
                      key: const ValueKey('model-info-doc-notice'),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AnticColors.warning.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AnticColors.warning.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 15,
                            color: AnticColors.warning,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              spec.documentationNotice!,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AnticColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Specifications Grid
                  const SizedBox(height: Gap.md),
                  const _SectionHeader(title: 'Specifications & Provenance'),
                  const SizedBox(height: Gap.xs),
                  _InfoGrid(
                    rows: [
                      ('Identifier', spec.modelIdentifier),
                      ('Publisher', spec.publisher),
                      ('Repository', spec.repositoryId),
                      ('Version / Revision', spec.versionOrRevision),
                      ('Format', spec.formatLabel),
                      ('Precision / Quantization', spec.precisionOrQuantization),
                      ('Size', spec.sizeLabel),
                      ('Required Engine', spec.requiredEngine),
                      ('License', spec.license),
                      (
                        'Hardware Requirements',
                        spec.hardwareRequirements ??
                            'Not specified in available metadata',
                      ),
                    ],
                  ),

                  // Capabilities (Input / Output / Tasks)
                  const SizedBox(height: Gap.md),
                  const _SectionHeader(title: 'Supported Inputs'),
                  const SizedBox(height: Gap.xs),
                  for (final entry in spec.inputModalities)
                    _CapabilityRow(entry: entry),

                  const SizedBox(height: Gap.sm),
                  const _SectionHeader(title: 'Supported Outputs'),
                  const SizedBox(height: Gap.xs),
                  for (final entry in spec.outputModalities)
                    _CapabilityRow(entry: entry),

                  const SizedBox(height: Gap.sm),
                  const _SectionHeader(title: 'Supported Tasks'),
                  const SizedBox(height: Gap.xs),
                  for (final entry in spec.supportedTasks)
                    _CapabilityRow(entry: entry),

                  if (spec.unsupportedCapabilities.isNotEmpty) ...[
                    const SizedBox(height: Gap.sm),
                    const _SectionHeader(title: 'Unsupported Capabilities'),
                    const SizedBox(height: Gap.xs),
                    for (final item in spec.unsupportedCapabilities)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.block_rounded,
                              size: 13,
                              color: AnticColors.textMuted,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                item,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AnticColors.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],

                  // Model-Specific Generation Parameters
                  if (spec.parameters.isNotEmpty) ...[
                    const SizedBox(height: Gap.md),
                    const _SectionHeader(title: 'Model-Specific Parameters'),
                    const SizedBox(height: Gap.xs),
                    for (final param in spec.parameters)
                      _ParameterCard(param: param),
                  ],

                  // Known Limitations
                  if (spec.knownLimitations.isNotEmpty) ...[
                    const SizedBox(height: Gap.md),
                    const _SectionHeader(title: 'Known Limitations'),
                    const SizedBox(height: Gap.xs),
                    for (final lim in spec.knownLimitations)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 14,
                              color: AnticColors.warning,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                lim,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AnticColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],

                  // Documentation Links
                  const SizedBox(height: Gap.md),
                  const _SectionHeader(title: 'Official Documentation & Model Card'),
                  const SizedBox(height: Gap.xs),
                  if (spec.documentationLinks.isEmpty)
                    Text(
                      'No external documentation URL is linked to this model.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AnticColors.textMuted,
                      ),
                    )
                  else
                    for (final link in spec.documentationLinks)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AnticColors.surfaceInput,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AnticColors.hairline),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.menu_book_outlined,
                              size: 15,
                              color: AnticColors.emerald,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    link.label,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AnticColors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    '${link.sourceKind} · ${link.url}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AnticColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Copy URL',
                              icon: Icon(
                                Icons.copy_rounded,
                                size: 14,
                                color: AnticColors.textMuted,
                              ),
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: link.url),
                                );
                              },
                            ),
                            TextButton.icon(
                              key: ValueKey('open-doc-${link.url}'),
                              icon: Icon(
                                Icons.open_in_new_rounded,
                                size: 13,
                                color: AnticColors.emerald,
                              ),
                              label: Text(
                                'Open',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AnticColors.emerald,
                                ),
                              ),
                              onPressed: () async {
                                if (onOpenUrl != null) {
                                  await onOpenUrl!(link.url);
                                } else {
                                  await openExternalDocUrl(link.url);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
        color: AnticColors.textMuted,
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AnticRadii.pill),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _InfoGrid extends StatelessWidget {
  const _InfoGrid({required this.rows});
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        children: [
          for (final (k, v) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 155,
                    child: Text(
                      k,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      v,
                      style: TextStyle(
                        fontSize: 12,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CapabilityRow extends StatelessWidget {
  const _CapabilityRow({required this.entry});
  final ModelCapabilityEntry entry;

  @override
  Widget build(BuildContext context) {
    final badgeColor = switch (entry.status) {
      CapabilityVerificationLevel.implementedVerified => AnticColors.emerald,
      CapabilityVerificationLevel.documented => AnticColors.heritageGold,
      CapabilityVerificationLevel.unverifiedUnknown => AnticColors.warning,
      CapabilityVerificationLevel.unsupported => AnticColors.textMuted,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: AnticColors.textPrimary,
                  ),
                ),
                if (entry.notes.isNotEmpty)
                  Text(
                    entry.notes,
                    style: TextStyle(
                      fontSize: 11,
                      color: AnticColors.textMuted,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _BadgePill(label: entry.status.label, color: badgeColor),
        ],
      ),
    );
  }
}

class _ParameterCard extends StatelessWidget {
  const _ParameterCard({required this.param});
  final ModelParameterSpec param;

  @override
  Widget build(BuildContext context) {
    final bounds = <String>[
      'Type: ${param.dataType}',
      if (param.defaultValue.isNotEmpty) 'Default: ${param.defaultValue}',
      if (param.minValue != null || param.maxValue != null)
        'Range: ${param.minValue ?? '—'}–${param.maxValue ?? '—'}',
      if (param.recommendedRange != null)
        'Recommended: ${param.recommendedRange}',
      param.required ? 'Required' : 'Optional',
      param.userConfigurable ? 'Configurable' : 'Fixed',
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                param.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.textPrimary,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                param.name,
                style: TextStyle(
                  fontSize: 11,
                  color: AnticColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            param.description,
            style: TextStyle(
              fontSize: 11.5,
              color: AnticColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            bounds.join(' · '),
            style: TextStyle(
              fontSize: 11,
              color: AnticColors.emerald,
            ),
          ),
        ],
      ),
    );
  }
}
