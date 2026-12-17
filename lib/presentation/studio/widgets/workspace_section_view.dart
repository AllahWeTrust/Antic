import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/agent/studio_controller.dart';
import '../../../application/model/model_hub_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../core/widgets/deployment_style.dart';
import '../../../domain/workspace/workspace.dart';
import 'managed_runtime_section.dart';
import 'voice_speech_settings_view.dart';

/// Workspace-level management dashboard:
/// - Identity, deployment & storage location
/// (Model management lives in Models; settings export/import lives in Settings.)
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    AnticColors.of(context);
    final hub = ref.watch(modelHubControllerProvider(workspace.id));

    return AnticKeyboardScrollScope(
      builder: (context, scrollCtrl) => SingleChildScrollView(
        controller: scrollCtrl,
        padding: const EdgeInsets.all(Gap.xxl),
        child: Center(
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
                  ],
                ),
              ),
              const SizedBox(height: Gap.lg),
              ManagedRuntimeSection(
                deployment: workspace.deployment,
                remoteHostLabel: workspace.location,
              ),
              const SizedBox(height: Gap.lg),
              VoiceSpeechSettingsView(workspaceId: workspace.id),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
