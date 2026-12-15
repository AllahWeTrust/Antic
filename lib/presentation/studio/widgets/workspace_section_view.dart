import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/agent/studio_controller.dart';
import '../../../application/model/model_hub_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../core/widgets/deployment_style.dart';
import '../../../domain/workspace/workspace.dart';
import '../../../domain/workspace/workspace_manifest.dart';

/// Workspace-level management dashboard:
/// - Identity, deployment & storage location
/// - Templates, layout reset & portable JSON export
/// (Model management lives in the dedicated Models sidebar destination.)
class WorkspaceSectionView extends ConsumerWidget {
  const WorkspaceSectionView({
    super.key,
    required this.workspace,
    required this.studio,
    required this.controller,
    required this.onChooseTemplate,
  });

  final Workspace workspace;
  final StudioState studio;
  final StudioController controller;
  final VoidCallback onChooseTemplate;

  Future<void> _exportPortableJson(BuildContext context, WidgetRef ref) async {
    final hub = ref.read(modelHubControllerProvider(workspace.id));
    final payload = {
      'format': WorkspaceManifest.formatId,
      'schemaVersion': WorkspaceManifest.currentSchemaVersion,
      'workspace': {
        'id': workspace.id,
        'name': workspace.name,
        'description': workspace.description,
        'deployment': workspace.deployment.wireName,
      },
      'models': hub.models.map((m) => m.toJson()).toList(),
      'agents': [
        for (final a in studio.agents)
          {
            'id': a.id,
            'parentId': a.parentId,
            'name': a.name,
            'type': a.type.wireName,
            'iconKey': a.iconKey,
          },
      ],
    };
    await Clipboard.setData(
      ClipboardData(text: const JsonEncoder.withIndent('  ').convert(payload)),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Portable workspace JSON copied to clipboard.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    AnticColors.of(context);
    final hub = ref.watch(modelHubControllerProvider(workspace.id));

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Gap.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnticPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          workspace.deployment.icon,
                          size: 20,
                          color: workspace.deployment.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            workspace.name,
                            style: const TextStyle(
                              fontFamily: AnticTheme.displayFont,
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AnticRadii.pill),
                            border: Border.all(color: AnticColors.hairline),
                          ),
                          child: Text(
                            workspace.deployment.label,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: workspace.deployment.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Host location: ${workspace.location}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (workspace.description != null &&
                        workspace.description!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        workspace.description!,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                    const SizedBox(height: Gap.md),
                    Text(
                      '${studio.agents.length} agents · '
                      '${studio.relationships.length} relationships · '
                      '${hub.models.length} registered models · '
                      '${hub.providers.length} provider connections',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: Gap.lg),
                    Wrap(
                      spacing: Gap.sm,
                      runSpacing: Gap.sm,
                      children: [
                        AnticButton(
                          label: 'Load Template',
                          icon: Icons.auto_awesome_outlined,
                          variant: AnticButtonVariant.outline,
                          onPressed: onChooseTemplate,
                        ),
                        AnticButton(
                          label: 'Reset Layout Positions',
                          icon: Icons.restart_alt_rounded,
                          variant: AnticButtonVariant.outline,
                          onPressed: () async {
                            await controller.resetPositionsForMode(
                              studio.viewMode,
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('All node positions reset.'),
                              ),
                            );
                          },
                        ),
                        AnticButton(
                          label: 'Export Portable JSON',
                          icon: Icons.file_download_outlined,
                          variant: AnticButtonVariant.outline,
                          onPressed: () => _exportPortableJson(context, ref),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
