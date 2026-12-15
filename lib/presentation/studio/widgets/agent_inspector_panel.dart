import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/agent/studio_controller.dart';
import '../../../application/providers.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/agent_icons.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../domain/agent/agent.dart';
import '../../../domain/agent/agent_types.dart';
import 'icon_picker_dialog.dart';

/// Right-side collapsible, independently scrollable Agent Inspector matching
/// the ANTIC Agent Studio reference.
class AgentInspectorPanel extends ConsumerStatefulWidget {
  const AgentInspectorPanel({
    super.key,
    required this.workspaceId,
    required this.agent,
    required this.allAgents,
    required this.onClose,
    required this.onOpenWorkspace,
    required this.onOpenChat,
    required this.onSaveAgent,
  });

  final String workspaceId;
  final AgentEntity agent;
  final List<AgentEntity> allAgents;
  final VoidCallback onClose;
  final VoidCallback onOpenWorkspace;
  final VoidCallback onOpenChat;
  final Future<void> Function(AgentEntity updated) onSaveAgent;

  @override
  ConsumerState<AgentInspectorPanel> createState() =>
      _AgentInspectorPanelState();
}

class _AgentInspectorPanelState extends ConsumerState<AgentInspectorPanel> {
  late TextEditingController _name;
  late TextEditingController _desc;
  late String _iconKey;
  late AgentType _type;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _syncFromWidget();
  }

  @override
  void didUpdateWidget(AgentInspectorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.agent.id != widget.agent.id) {
      _name.dispose();
      _desc.dispose();
      _syncFromWidget();
    }
  }

  void _syncFromWidget() {
    _name = TextEditingController(text: widget.agent.name);
    _desc = TextEditingController(text: widget.agent.description ?? '');
    _iconKey = widget.agent.iconKey;
    _type = widget.agent.type;
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || _name.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      await widget.onSaveAgent(
        widget.agent.copyWith(
          name: _name.text.trim(),
          description: () => _desc.text.trim().isEmpty ? null : _desc.text.trim(),
          iconKey: _iconKey,
          type: _type,
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Agent changes saved.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.agent;
    final resourcesAsync = ref.watch(agentResourcesProvider(a.id));

    return Material(
      key: const ValueKey('agent-inspector-panel'),
      color: AnticColors.obsidian.withValues(alpha: 0.97),
      elevation: 16,
      shadowColor: AnticColors.shadow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AnticRadii.panel - 2),
        side: BorderSide(color: AnticColors.goldLine),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.sm, Gap.md),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AnticColors.gold.withValues(alpha: 0.14),
                    border: Border.all(color: AnticColors.goldLine),
                  ),
                  child: Icon(
                    AgentIconCatalog.resolve(_iconKey),
                    size: 20,
                    color: AnticColors.gold,
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              a.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: AnticColors.marble,
                              ),
                            ),
                          ),
                          if (a.isSample) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: AnticColors.hairline),
                              ),
                              child: Text(
                                'SAMPLE',
                                style: TextStyle(
                                  fontSize: 8.5,
                                  color: AnticColors.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              a.type.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AnticColors.patinaBright,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: AnticColors.patinaBright,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            a.status.label,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AnticColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const ValueKey('inspector-close'),
                  tooltip: 'Collapse inspector',
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  color: AnticColors.textSecondary,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.md),
            child: Row(
              children: [
                Expanded(
                  child: AnticButton(
                    key: const ValueKey('inspector-open-chat'),
                    label: 'Chat',
                    icon: Icons.chat_bubble_outline_rounded,
                    onPressed: widget.onOpenChat,
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: AnticButton(
                    key: const ValueKey('inspector-open-workspace'),
                    label: 'Workspace',
                    icon: Icons.open_in_new_rounded,
                    variant: AnticButtonVariant.outline,
                    onPressed: widget.onOpenWorkspace,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Scrollable body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Gap.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _SectionLabel('Identity'),
                  const SizedBox(height: Gap.sm),
                  TextField(
                    key: const ValueKey('inspector-name'),
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                  const SizedBox(height: Gap.sm),
                  TextField(
                    key: const ValueKey('inspector-desc'),
                    controller: _desc,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: Gap.sm),
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: AnticColors.canvasBlack,
                          border: Border.all(color: AnticColors.hairline),
                        ),
                        child: Icon(
                          AgentIconCatalog.resolve(_iconKey),
                          size: 19,
                          color: AnticColors.gold,
                        ),
                      ),
                      const SizedBox(width: Gap.sm),
                      OutlinedButton(
                        onPressed: () async {
                          final picked = await showAgentIconPicker(
                            context,
                            currentIconKey: _iconKey,
                          );
                          if (picked != null && mounted) {
                            setState(() => _iconKey = picked);
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AnticColors.marble,
                          side: BorderSide(color: AnticColors.hairline),
                        ),
                        child: const Text(
                          'Change icon',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.sm),
                  DropdownButtonFormField<AgentType>(
                    initialValue: _type,
                    isExpanded: true,
                    dropdownColor: AnticColors.obsidian,
                    decoration: const InputDecoration(labelText: 'Agent Type'),
                    items: [
                      for (final t in AgentType.values)
                        DropdownMenuItem(value: t, child: Text(t.label)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _type = v);
                    },
                  ),
                  const SizedBox(height: Gap.lg),

                  // Lazy-loaded agent resources preview
                  resourcesAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(Gap.md),
                      child: Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                    error: (e, _) => InlineMessage.error('$e'),
                    data: (res) => _ResourceSummary(
                      agentId: a.id,
                      bundle: res,
                      onPermissionChanged: (perms) async {
                        await ref
                            .read(agentRepositoryProvider)
                            .savePermissions(perms);
                        ref.invalidate(agentResourcesProvider(a.id));
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Footer save bar
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(Gap.md),
            child: Row(
              children: [
                Expanded(
                  child: AnticButton(
                    label: 'Reset',
                    variant: AnticButtonVariant.ghost,
                    onPressed: () => setState(() {
                      _name.text = a.name;
                      _desc.text = a.description ?? '';
                      _iconKey = a.iconKey;
                      _type = a.type;
                    }),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  flex: 2,
                  child: AnticButton(
                    key: const ValueKey('inspector-save'),
                    label: 'Save changes',
                    busy: _saving,
                    onPressed: _save,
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

class _ResourceSummary extends StatelessWidget {
  const _ResourceSummary({
    required this.agentId,
    required this.bundle,
    required this.onPermissionChanged,
  });

  final String agentId;
  final AgentResourcesBundle bundle;
  final ValueChanged<AgentPermissions> onPermissionChanged;

  @override
  Widget build(BuildContext context) {
    final p = bundle.permissions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionLabel('Model'),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AnticColors.canvasBlack.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(AnticRadii.control),
            border: Border.all(color: AnticColors.hairline),
          ),
          child: Row(
            children: [
              Icon(
                Icons.memory_rounded,
                size: 16,
                color: AnticColors.gold,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${bundle.brain.provider} · ${bundle.brain.modelName}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AnticColors.marble,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        _ChipGroup(
          label: 'Tools (${bundle.tools.length})',
          items: bundle.tools.map((t) => t.name).toList(),
          emptyText: 'No tools attached',
        ),
        const SizedBox(height: Gap.md),
        _ChipGroup(
          label: 'MCP Servers (${bundle.mcpServers.length})',
          items: bundle.mcpServers.map((m) => m.name).toList(),
          emptyText: 'No MCP servers',
          accent: AnticColors.patinaBright,
        ),
        const SizedBox(height: Gap.md),
        _ChipGroup(
          label: 'Skills (${bundle.skills.length})',
          items: bundle.skills.map((s) => s.name).toList(),
          emptyText: 'No skills configured',
        ),
        const SizedBox(height: Gap.md),
        const _SectionLabel('Permissions'),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Read knowledge & files',
            style: TextStyle(fontSize: 12.5),
          ),
          value: p.readKnowledge,
          onChanged: (v) => onPermissionChanged(p.copyWith(readKnowledge: v)),
        ),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('Execute tools', style: TextStyle(fontSize: 12.5)),
          value: p.executeTools,
          onChanged: (v) => onPermissionChanged(p.copyWith(executeTools: v)),
        ),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Peer communication',
            style: TextStyle(fontSize: 12.5),
          ),
          value: p.canCommunicate,
          onChanged: (v) => onPermissionChanged(p.copyWith(canCommunicate: v)),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
        color: AnticColors.gold,
      ),
    );
  }
}

class _ChipGroup extends StatelessWidget {
  const _ChipGroup({
    required this.label,
    required this.items,
    required this.emptyText,
    this.accent,
  });

  final String label;
  final List<String> items;
  final String emptyText;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(label),
        const SizedBox(height: 6),
        if (items.isEmpty)
          Text(
            emptyText,
            style: TextStyle(fontSize: 12, color: AnticColors.textMuted),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final name in items)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AnticColors.canvasBlack.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AnticColors.hairline),
                  ),
                  child: Text(
                    name,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: accent ?? AnticColors.marble,
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}
