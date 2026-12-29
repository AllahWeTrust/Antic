import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../app/routes.dart';
import '../../application/agent/studio_controller.dart';
import '../../application/providers.dart';
import '../../application/workspace/opened_workspace.dart';
import '../../core/layout/responsive_scale.dart';
import '../../core/theme/antic_colors.dart';
import '../../core/theme/antic_theme.dart';
import '../../core/utils/antic_number_format.dart';
import '../../core/widgets/agent_icons.dart';
import '../../core/widgets/antic_button.dart';
import '../../core/widgets/antic_confirm_dialog.dart';
import '../../core/widgets/antic_keyboard_scroll.dart';
import '../../core/widgets/antic_panel.dart';
import '../../core/widgets/antic_secret_field.dart';
import '../../domain/agent/agent.dart';
import '../../domain/agent/agent_repository.dart';

enum AgentWorkspaceTab {
  overview('Overview', Icons.dashboard_outlined),
  soul('Soul', Icons.auto_awesome_outlined),
  brain('Brain', Icons.psychology_outlined),
  memory('Memory', Icons.layers_outlined),
  conversations('Conversations', Icons.chat_bubble_outline_rounded),
  skills('Skills', Icons.extension_outlined),
  tools('Tools', Icons.build_outlined),
  mcp('MCP Servers', Icons.dns_outlined),
  knowledge('Knowledge', Icons.folder_outlined),
  models('Models', Icons.memory_rounded),
  permissions('Permissions', Icons.shield_outlined);

  const AgentWorkspaceTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Dedicated workspace owned by a single agent, providing all per-agent
/// configuration and resource sections persisted via Drift.
class AgentWorkspaceScreen extends ConsumerStatefulWidget {
  const AgentWorkspaceScreen({
    super.key,
    required this.workspaceId,
    required this.agentId,
  });

  final String workspaceId;
  final String agentId;

  @override
  ConsumerState<AgentWorkspaceScreen> createState() =>
      _AgentWorkspaceScreenState();
}

class _AgentWorkspaceScreenState extends ConsumerState<AgentWorkspaceScreen> {
  AgentWorkspaceTab _tab = AgentWorkspaceTab.overview;
  static const _uuid = Uuid();

  AgentRepository get _repo => ref.read(agentRepositoryProvider);

  void _reload() => ref.invalidate(agentResourcesProvider(widget.agentId));

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final wsAsync = ref.watch(openedWorkspaceProvider(widget.workspaceId));
    final studio = ref.watch(studioControllerProvider(widget.workspaceId));
    final agent = studio.agents
        .where((a) => a.id == widget.agentId)
        .firstOrNull;
    final resourcesAsync = ref.watch(agentResourcesProvider(widget.agentId));
    final rs = ResponsiveScale.of(context);
    final wsName = wsAsync.asData?.value.name ?? 'Workspace';

    return Scaffold(
      body: AnticBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              // Top bar with breadcrumbs & Back to Agent Studio
              Container(
                height: rs.sp(54).clamp(44.0, 56.0),
                padding: EdgeInsets.symmetric(horizontal: rs.gap(14)),
                color: AnticColors.obsidian.withValues(alpha: 0.9),
                child: Row(
                  children: [
                    TextButton.icon(
                      key: const ValueKey('agent-ws-back'),
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go(AppRoutes.workspace(widget.workspaceId));
                        }
                      },
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        size: 17,
                        color: AnticColors.emerald,
                      ),
                      label: Text(
                        'Back to Agent Studio',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AnticColors.emerald,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$wsName  /  Agent Overview  /',
                      style: TextStyle(
                        fontSize: 12,
                        color: AnticColors.textMuted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (agent != null) ...[
                      Icon(
                        AgentIconCatalog.resolve(agent.iconKey),
                        size: 18,
                        color: AnticColors.gold,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          agent.name,
                          key: const ValueKey('agent-ws-title'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.marble,
                          ),
                        ),
                      ),
                    ] else
                      const Expanded(child: Text('Agent Workspace')),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Horizontal scrollable tab strip
              SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Gap.md,
                    vertical: 6,
                  ),
                  itemCount: AgentWorkspaceTab.values.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, i) {
                    final t = AgentWorkspaceTab.values[i];
                    final active = t == _tab;
                    return InkWell(
                      key: ValueKey('agent-tab-${t.name}'),
                      onTap: () => setState(() => _tab = t),
                      borderRadius: BorderRadius.circular(AnticRadii.pill),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AnticRadii.pill),
                          color: active
                              ? AnticColors.gold.withValues(alpha: 0.16)
                              : Colors.transparent,
                          border: Border.all(
                            color: active
                                ? AnticColors.goldLine
                                : AnticColors.hairline,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              t.icon,
                              size: 14,
                              color: active
                                  ? AnticColors.gold
                                  : AnticColors.textSecondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              t.label,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: active
                                    ? AnticColors.marble
                                    : AnticColors.textSecondary,
                                fontWeight: active
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: resourcesAsync.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  error: (e, _) => Center(child: InlineMessage.error('$e')),
                  data: (res) => AnticKeyboardScrollScope(
                    builder: (context, scrollCtrl) => SingleChildScrollView(
                      controller: scrollCtrl,
                      padding: EdgeInsets.all(rs.gap(20)),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 820),
                          child: _buildTabBody(agent, res),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabBody(AgentEntity? agent, AgentResourcesBundle res) {
    return switch (_tab) {
      AgentWorkspaceTab.overview => _OverviewSection(
        agent: agent,
        bundle: res,
      ),
      AgentWorkspaceTab.soul => _SoulSection(
        soul: res.soul,
        onSave: (s) async {
          await _repo.saveSoul(s);
          _reload();
        },
      ),
      AgentWorkspaceTab.brain => _BrainSection(
        brain: res.brain,
        onSave: (b) async {
          await _repo.saveBrain(b);
          _reload();
        },
      ),
      AgentWorkspaceTab.memory => _MemorySection(
        agentId: widget.agentId,
        items: res.memories,
        onAdd: (title, content, cat) async {
          await _repo.saveMemory(
            AgentMemoryItem(
              id: _uuid.v4(),
              agentId: widget.agentId,
              title: title,
              content: content,
              category: cat,
              createdAt: DateTime.now(),
            ),
          );
          _reload();
        },
        onDelete: (id) async {
          final ok = await confirmAnticDelete(
            context,
            title: 'Delete Memory?',
            message: 'Permanently delete this memory record from the agent?',
          );
          if (!ok) return;
          await _repo.deleteMemory(id);
          _reload();
        },
      ),
      AgentWorkspaceTab.conversations => _DedicatedAgentConversations(
        agentId: widget.agentId,
        conversations: res.conversations,
        repo: _repo,
        onChanged: _reload,
      ),
      AgentWorkspaceTab.skills => _ListToggleSection<AgentSkill>(
        title: 'Skills',
        emptyText: 'No skills installed for this agent.',
        items: res.skills,
        nameOf: (s) => s.name,
        descOf: (s) => s.description,
        enabledOf: (s) => s.enabled,
        onToggle: (s, val) async {
          await _repo.saveSkill(
            AgentSkill(
              id: s.id,
              agentId: s.agentId,
              name: s.name,
              description: s.description,
              enabled: val,
            ),
          );
          _reload();
        },
        onAdd: (name, desc) async {
          await _repo.saveSkill(
            AgentSkill(
              id: _uuid.v4(),
              agentId: widget.agentId,
              name: name,
              description: desc,
              enabled: true,
            ),
          );
          _reload();
        },
        onDelete: (s) async {
          final ok = await confirmAnticDelete(
            context,
            title: 'Remove Skill?',
            message: 'Remove skill "${s.name}" from this agent?',
          );
          if (!ok) return;
          await _repo.deleteSkill(s.id);
          _reload();
        },
      ),
      AgentWorkspaceTab.tools => _ListToggleSection<AgentTool>(
        title: 'Tools',
        emptyText: 'No tools configured for this agent.',
        items: res.tools,
        nameOf: (t) => '${t.name} (${t.permissionLevel})',
        descOf: (t) => t.description,
        enabledOf: (t) => t.enabled,
        onToggle: (t, val) async {
          await _repo.saveTool(
            AgentTool(
              id: t.id,
              agentId: t.agentId,
              name: t.name,
              description: t.description,
              enabled: val,
              permissionLevel: t.permissionLevel,
            ),
          );
          _reload();
        },
        onAdd: (name, desc) async {
          await _repo.saveTool(
            AgentTool(
              id: _uuid.v4(),
              agentId: widget.agentId,
              name: name,
              description: desc,
              enabled: true,
              permissionLevel: 'Standard',
            ),
          );
          _reload();
        },
        onDelete: (t) async {
          final ok = await confirmAnticDelete(
            context,
            title: 'Remove Tool?',
            message: 'Remove tool "${t.name}" from this agent?',
          );
          if (!ok) return;
          await _repo.deleteTool(t.id);
          _reload();
        },
      ),
      AgentWorkspaceTab.mcp => _McpSection(
        agentId: widget.agentId,
        servers: res.mcpServers,
        onAdd: (name, endpoint) async {
          await _repo.saveMcpServer(
            AgentMcpServer(
              id: _uuid.v4(),
              agentId: widget.agentId,
              name: name,
              endpoint: endpoint,
              status: 'Not verified',
              toolsSummary: '',
            ),
          );
          _reload();
        },
        onDelete: (id) async {
          final ok = await confirmAnticDelete(
            context,
            title: 'Delete MCP Server?',
            message: 'Remove this MCP server configuration from the agent?',
          );
          if (!ok) return;
          await _repo.deleteMcpServer(id);
          _reload();
        },
      ),
      AgentWorkspaceTab.knowledge => _KnowledgeSection(
        agentId: widget.agentId,
        files: res.knowledgeFiles,
        onAdd: (name, type) async {
          await _repo.saveKnowledgeFile(
            AgentKnowledgeFile(
              id: _uuid.v4(),
              agentId: widget.agentId,
              name: name,
              sourceType: type,
              sizeLabel: 'Local ref',
              indexed: false,
            ),
          );
          _reload();
        },
        onDelete: (id) async {
          final ok = await confirmAnticDelete(
            context,
            title: 'Remove Knowledge File?',
            message: 'Remove this knowledge reference from the agent?',
          );
          if (!ok) return;
          await _repo.deleteKnowledgeFile(id);
          _reload();
        },
      ),
      AgentWorkspaceTab.models => _ModelsSection(
        brain: res.brain,
        onSave: (b) async {
          await _repo.saveBrain(b);
          _reload();
        },
      ),
      AgentWorkspaceTab.permissions => _PermissionsSection(
        permissions: res.permissions,
        onSave: (p) async {
          await _repo.savePermissions(p);
          _reload();
        },
      ),
    };
  }
}

class _OverviewSection extends StatelessWidget {
  const _OverviewSection({required this.agent, required this.bundle});

  final AgentEntity? agent;
  final AgentResourcesBundle bundle;

  @override
  Widget build(BuildContext context) {
    return AnticPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            agent?.name ?? 'Agent',
            style: TextStyle(
              fontFamily: AnticTheme.displayFont,
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: AnticColors.marble,
            ),
          ),
          if (agent?.description != null) ...[
            const SizedBox(height: Gap.xs),
            Text(
              agent!.description!,
              style: TextStyle(
                fontSize: 13.5,
                color: AnticColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: Gap.lg),
          Wrap(
            spacing: Gap.md,
            runSpacing: Gap.md,
            children: [
              _StatBox('Model', bundle.brain.modelName),
              _StatBox('Memories', formatCompactCount(bundle.memories.length)),
              _StatBox('Conversations', formatCompactCount(bundle.conversations.length)),
              _StatBox('Skills', formatCompactCount(bundle.skills.length)),
              _StatBox('Tools', formatCompactCount(bundle.tools.length)),
              _StatBox('MCP Servers', formatCompactCount(bundle.mcpServers.length)),
              _StatBox('Files', formatCompactCount(bundle.knowledgeFiles.length)),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AnticColors.canvasBlack.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AnticRadii.control),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AnticColors.gold,
            ),
          ),
        ],
      ),
    );
  }
}

class _SoulSection extends StatefulWidget {
  const _SoulSection({required this.soul, required this.onSave});

  final AgentSoul soul;
  final Future<void> Function(AgentSoul) onSave;

  @override
  State<_SoulSection> createState() => _SoulSectionState();
}

class _SoulSectionState extends State<_SoulSection> {
  late final _purpose = TextEditingController(text: widget.soul.purpose);
  late final _personality = TextEditingController(
    text: widget.soul.personality,
  );
  late final _instructions = TextEditingController(
    text: widget.soul.systemInstructions,
  );

  @override
  void dispose() {
    _purpose.dispose();
    _personality.dispose();
    _instructions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnticPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Soul / Identity',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AnticColors.marble,
            ),
          ),
          const SizedBox(height: Gap.md),
          TextField(
            controller: _purpose,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Agent purpose'),
          ),
          const SizedBox(height: Gap.md),
          TextField(
            controller: _personality,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Personality & behavioral style',
            ),
          ),
          const SizedBox(height: Gap.md),
          TextField(
            controller: _instructions,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'System instructions'),
          ),
          const SizedBox(height: Gap.lg),
          Align(
            alignment: Alignment.centerRight,
            child: AnticButton(
              label: 'Save Soul',
              onPressed: () => widget.onSave(
                widget.soul.copyWith(
                  purpose: _purpose.text,
                  personality: _personality.text,
                  systemInstructions: _instructions.text,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrainSection extends StatefulWidget {
  const _BrainSection({required this.brain, required this.onSave});

  final AgentBrain brain;
  final Future<void> Function(AgentBrain) onSave;

  @override
  State<_BrainSection> createState() => _BrainSectionState();
}

class _BrainSectionState extends State<_BrainSection> {
  late String _reasoning = widget.brain.reasoningMode;
  late double _temp = widget.brain.temperature;
  late final _fallback = TextEditingController(text: widget.brain.fallbackModel);

  @override
  void dispose() {
    _fallback.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnticPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Brain / Reasoning',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AnticColors.marble,
            ),
          ),
          const SizedBox(height: Gap.md),
          DropdownButtonFormField<String>(
            initialValue: const {'Fast', 'Balanced', 'Deep'}.contains(_reasoning)
                ? _reasoning
                : 'Balanced',
            dropdownColor: AnticColors.obsidian,
            decoration: const InputDecoration(labelText: 'Reasoning mode'),
            items: const [
              DropdownMenuItem(value: 'Fast', child: Text('Fast')),
              DropdownMenuItem(value: 'Balanced', child: Text('Balanced')),
              DropdownMenuItem(value: 'Deep', child: Text('Deep')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _reasoning = v);
            },
          ),
          const SizedBox(height: Gap.md),
          Text(
            'Temperature: ${_temp.clamp(0.0, 1.5).toStringAsFixed(2)}',
            style: TextStyle(fontSize: 13, color: AnticColors.textSecondary),
          ),
          Slider(
            value: _temp.clamp(0.0, 1.5),
            min: 0,
            max: 1.5,
            activeColor: AnticColors.gold,
            onChanged: (v) => setState(() => _temp = v),
          ),
          const SizedBox(height: Gap.sm),
          TextField(
            controller: _fallback,
            decoration: const InputDecoration(labelText: 'Fallback model'),
          ),
          const SizedBox(height: Gap.lg),
          Align(
            alignment: Alignment.centerRight,
            child: AnticButton(
              label: 'Save Brain',
              onPressed: () => widget.onSave(
                widget.brain.copyWith(
                  reasoningMode: _reasoning,
                  temperature: _temp,
                  fallbackModel: _fallback.text.trim(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MemorySection extends StatefulWidget {
  const _MemorySection({
    required this.agentId,
    required this.items,
    required this.onAdd,
    required this.onDelete,
  });

  final String agentId;
  final List<AgentMemoryItem> items;
  final Future<void> Function(String title, String content, String cat) onAdd;
  final Future<void> Function(String id) onDelete;

  @override
  State<_MemorySection> createState() => _MemorySectionState();
}

class _MemorySectionState extends State<_MemorySection> {
  final _search = TextEditingController();
  final _title = TextEditingController();
  final _content = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final filtered = widget.items.where(
      (m) =>
          q.isEmpty ||
          m.title.toLowerCase().contains(q) ||
          m.content.toLowerCase().contains(q),
    );

    return AnticPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Persistent Memory',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AnticColors.marble,
            ),
          ),
          const SizedBox(height: Gap.md),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Search agent memories…',
              prefixIcon: Icon(Icons.search_rounded, size: 18),
            ),
          ),
          const SizedBox(height: Gap.md),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'Memory title'),
                ),
              ),
              const SizedBox(width: Gap.sm),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _content,
                  decoration: const InputDecoration(labelText: 'Record content'),
                ),
              ),
              const SizedBox(width: Gap.sm),
              AnticButton(
                label: 'Add',
                onPressed: () async {
                  if (_title.text.trim().isEmpty) return;
                  await widget.onAdd(
                    _title.text.trim(),
                    _content.text.trim(),
                    'Fact',
                  );
                  _title.clear();
                  _content.clear();
                },
              ),
            ],
          ),
          const SizedBox(height: Gap.md),
          if (filtered.isEmpty)
            Text(
              'No memories stored for this agent.',
              style: TextStyle(color: AnticColors.textMuted, fontSize: 13),
            )
          else
            for (final m in filtered)
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(m.title),
                  subtitle: Text(
                    m.content,
                    style: TextStyle(color: AnticColors.textSecondary),
                  ),
                  trailing: IconButton(
                    tooltip: 'Delete memory',
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    color: AnticColors.danger,
                    onPressed: () => widget.onDelete(m.id),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _ListToggleSection<T> extends StatefulWidget {
  const _ListToggleSection({
    required this.title,
    required this.emptyText,
    required this.items,
    required this.nameOf,
    required this.descOf,
    required this.enabledOf,
    required this.onToggle,
    required this.onAdd,
    required this.onDelete,
  });

  final String title;
  final String emptyText;
  final List<T> items;
  final String Function(T) nameOf;
  final String Function(T) descOf;
  final bool Function(T) enabledOf;
  final Future<void> Function(T, bool) onToggle;
  final Future<void> Function(String name, String desc) onAdd;
  final Future<void> Function(T) onDelete;

  @override
  State<_ListToggleSection<T>> createState() => _ListToggleSectionState<T>();
}

class _ListToggleSectionState<T> extends State<_ListToggleSection<T>> {
  final _name = TextEditingController();
  final _desc = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnticPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AnticColors.marble,
            ),
          ),
          const SizedBox(height: Gap.md),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  decoration: InputDecoration(labelText: 'Add ${widget.title}'),
                ),
              ),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: TextField(
                  controller: _desc,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
              ),
              const SizedBox(width: Gap.sm),
              AnticButton(
                label: 'Add',
                onPressed: () async {
                  if (_name.text.trim().isEmpty) return;
                  await widget.onAdd(_name.text.trim(), _desc.text.trim());
                  _name.clear();
                  _desc.clear();
                },
              ),
            ],
          ),
          const SizedBox(height: Gap.md),
          if (widget.items.isEmpty)
            Text(
              widget.emptyText,
              style: TextStyle(color: AnticColors.textMuted),
            )
          else
            for (final item in widget.items)
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(widget.nameOf(item)),
                subtitle: Text(
                  widget.descOf(item),
                  style: TextStyle(color: AnticColors.textSecondary),
                ),
                value: widget.enabledOf(item),
                onChanged: (v) => widget.onToggle(item, v),
                secondary: IconButton(
                  tooltip: 'Delete item',
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  color: AnticColors.danger,
                  onPressed: () => widget.onDelete(item),
                ),
              ),
        ],
      ),
    );
  }
}

class _McpSection extends StatefulWidget {
  const _McpSection({
    required this.agentId,
    required this.servers,
    required this.onAdd,
    required this.onDelete,
  });

  final String agentId;
  final List<AgentMcpServer> servers;
  final Future<void> Function(String name, String endpoint) onAdd;
  final Future<void> Function(String id) onDelete;

  @override
  State<_McpSection> createState() => _McpSectionState();
}

class _McpSectionState extends State<_McpSection> {
  final _name = TextEditingController();
  final _endpoint = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _endpoint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnticPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'MCP Servers',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AnticColors.marble,
            ),
          ),
          const SizedBox(height: Gap.md),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Server name'),
                ),
              ),
              const SizedBox(width: Gap.sm),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _endpoint,
                  decoration: const InputDecoration(
                    labelText: 'Endpoint (stdio:// or https://)',
                  ),
                ),
              ),
              const SizedBox(width: Gap.sm),
              AnticButton(
                label: 'Add',
                onPressed: () async {
                  if (_name.text.trim().isEmpty ||
                      _endpoint.text.trim().isEmpty) {
                    return;
                  }
                  await widget.onAdd(_name.text.trim(), _endpoint.text.trim());
                  _name.clear();
                  _endpoint.clear();
                },
              ),
            ],
          ),
          const SizedBox(height: Gap.md),
          if (widget.servers.isEmpty)
            Text(
              'No MCP servers connected to this agent.',
              style: TextStyle(color: AnticColors.textMuted),
            )
          else
            for (final s in widget.servers)
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${s.name}  ·  ${s.status}'),
                  subtitle: Text(
                    s.endpoint,
                    style: TextStyle(color: AnticColors.textSecondary),
                  ),
                  trailing: IconButton(
                    tooltip: 'Delete MCP server',
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    color: AnticColors.danger,
                    onPressed: () => widget.onDelete(s.id),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _KnowledgeSection extends StatefulWidget {
  const _KnowledgeSection({
    required this.agentId,
    required this.files,
    required this.onAdd,
    required this.onDelete,
  });

  final String agentId;
  final List<AgentKnowledgeFile> files;
  final Future<void> Function(String name, String type) onAdd;
  final Future<void> Function(String id) onDelete;

  @override
  State<_KnowledgeSection> createState() => _KnowledgeSectionState();
}

class _KnowledgeSectionState extends State<_KnowledgeSection> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnticPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Knowledge & Files',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AnticColors.marble,
            ),
          ),
          const SizedBox(height: Gap.md),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Document or source path',
                  ),
                ),
              ),
              const SizedBox(width: Gap.sm),
              AnticButton(
                label: 'Attach',
                onPressed: () async {
                  if (_name.text.trim().isEmpty) return;
                  await widget.onAdd(_name.text.trim(), 'Document');
                  _name.clear();
                },
              ),
            ],
          ),
          const SizedBox(height: Gap.md),
          if (widget.files.isEmpty)
            Text(
              'No agent-specific knowledge files attached.',
              style: TextStyle(color: AnticColors.textMuted),
            )
          else
            for (final f in widget.files)
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.description_outlined,
                    color: AnticColors.gold,
                  ),
                  title: Text(f.name),
                  subtitle: Text('${f.sourceType} · ${f.sizeLabel}'),
                  trailing: IconButton(
                    tooltip: 'Delete knowledge source',
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    color: AnticColors.danger,
                    onPressed: () => widget.onDelete(f.id),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _ModelsSection extends StatefulWidget {
  const _ModelsSection({required this.brain, required this.onSave});

  final AgentBrain brain;
  final Future<void> Function(AgentBrain) onSave;

  @override
  State<_ModelsSection> createState() => _ModelsSectionState();
}

class _ModelsSectionState extends State<_ModelsSection> {
  late bool _local = widget.brain.isLocalModel;
  late final _provider = TextEditingController(text: widget.brain.provider);
  late final _model = TextEditingController(text: widget.brain.modelName);
  late final _cred = TextEditingController(text: widget.brain.apiCredentialRef);

  @override
  void dispose() {
    _provider.dispose();
    _model.dispose();
    _cred.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnticPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Models & Provider Credentials',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AnticColors.marble,
            ),
          ),
          const SizedBox(height: Gap.sm),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Use built-in local model runtime (GGUF / ONNX)'),
            value: _local,
            onChanged: (v) => setState(() => _local = v),
          ),
          TextField(
            controller: _provider,
            decoration: const InputDecoration(labelText: 'Model provider'),
          ),
          const SizedBox(height: Gap.md),
          TextField(
            controller: _model,
            decoration: const InputDecoration(labelText: 'Model identifier'),
          ),
          if (!_local) ...[
            const SizedBox(height: Gap.md),
            AnticSecretField(
              controller: _cred,
              decoration: const InputDecoration(
                labelText: 'Model API credential reference',
              ),
            ),
          ],
          const SizedBox(height: Gap.lg),
          Align(
            alignment: Alignment.centerRight,
            child: AnticButton(
              label: 'Save Model Config',
              onPressed: () => widget.onSave(
                widget.brain.copyWith(
                  isLocalModel: _local,
                  provider: _provider.text.trim(),
                  modelName: _model.text.trim(),
                  apiCredentialRef: _cred.text.trim(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionsSection extends StatelessWidget {
  const _PermissionsSection({required this.permissions, required this.onSave});

  final AgentPermissions permissions;
  final Future<void> Function(AgentPermissions) onSave;

  @override
  Widget build(BuildContext context) {
    final p = permissions;
    return AnticPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Permissions & Communication Boundaries',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AnticColors.marble,
            ),
          ),
          const SizedBox(height: Gap.sm),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Read agent knowledge & files'),
            value: p.readKnowledge,
            onChanged: (v) => onSave(p.copyWith(readKnowledge: v)),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Execute configured tools'),
            value: p.executeTools,
            onChanged: (v) => onSave(p.copyWith(executeTools: v)),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Delegate tasks to child agents'),
            value: p.canDelegate,
            onChanged: (v) => onSave(p.copyWith(canDelegate: v)),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Communicate with peer agents'),
            subtitle: Text(
              'Parent-child hierarchy does not grant communication without this permission.',
              style: TextStyle(fontSize: 12, color: AnticColors.textSecondary),
            ),
            value: p.canCommunicate,
            onChanged: (v) => onSave(p.copyWith(canCommunicate: v)),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Allow external network access'),
            value: p.allowExternalNetwork,
            onChanged: (v) => onSave(p.copyWith(allowExternalNetwork: v)),
          ),
        ],
      ),
    );
  }
}

/// Shared Drift-backed Conversations view inside the Dedicated Agent Workspace
/// (reads & writes the exact same agent conversation history as the Quick Panel).
class _DedicatedAgentConversations extends StatefulWidget {
  const _DedicatedAgentConversations({
    required this.agentId,
    required this.conversations,
    required this.repo,
    required this.onChanged,
  });

  final String agentId;
  final List<AgentConversation> conversations;
  final AgentRepository repo;
  final VoidCallback onChanged;

  @override
  State<_DedicatedAgentConversations> createState() =>
      _DedicatedAgentConversationsState();
}

class _DedicatedAgentConversationsState
    extends State<_DedicatedAgentConversations> {
  static const _uuid = Uuid();
  String? _activeId;
  List<AgentMessage> _messages = const [];
  final _draft = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.conversations.isNotEmpty) {
      _select(widget.conversations.first.id);
    }
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _select(String id) async {
    final msgs = await widget.repo.listMessages(id);
    if (mounted) {
      setState(() {
        _activeId = id;
        _messages = msgs;
      });
    }
  }

  Future<void> _newConv() async {
    final id = _uuid.v4();
    await widget.repo.saveConversation(
      AgentConversation(
        id: id,
        agentId: widget.agentId,
        title: 'Session ${widget.conversations.length + 1}',
        updatedAt: DateTime.now(),
      ),
    );
    widget.onChanged();
    await _select(id);
  }

  Future<void> _send() async {
    final id = _activeId;
    final text = _draft.text.trim();
    if (id == null || text.isEmpty) return;
    await widget.repo.addMessage(
      AgentMessage(
        id: _uuid.v4(),
        conversationId: id,
        role: 'user',
        content: text,
        createdAt: DateTime.now(),
      ),
    );
    _draft.clear();
    await _select(id);
  }

  @override
  Widget build(BuildContext context) {
    return AnticPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Agent Conversations',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.marble,
                ),
              ),
              const Spacer(),
              AnticButton(
                label: 'New Conversation',
                icon: Icons.add_rounded,
                variant: AnticButtonVariant.outline,
                onPressed: _newConv,
              ),
            ],
          ),
          const SizedBox(height: Gap.md),
          if (widget.conversations.isEmpty)
            Text(
              'No conversations yet. Start one above or in the Quick Agent Panel.',
              style: TextStyle(color: AnticColors.textMuted),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in widget.conversations)
                  ChoiceChip(
                    label: Text(c.title),
                    selected: c.id == _activeId,
                    onSelected: (_) => _select(c.id),
                  ),
              ],
            ),
            const SizedBox(height: Gap.md),
            const Divider(height: 1),
            const SizedBox(height: Gap.md),
            for (final m in _messages)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.sm),
                child: Align(
                  alignment: m.role == 'user'
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    width: m.role == 'user' ? null : double.infinity,
                    padding: const EdgeInsets.all(Gap.md),
                    decoration: BoxDecoration(
                      color: m.role == 'user'
                          ? AnticColors.mutedEmerald.withValues(alpha: 0.35)
                          : AnticColors.surfaceRaised,
                      borderRadius: BorderRadius.circular(AnticRadii.control),
                      border: Border.all(color: AnticColors.hairline),
                    ),
                    child: Text(m.content, style: const TextStyle(fontSize: 13.5)),
                  ),
                ),
              ),
            const SizedBox(height: Gap.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _draft,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: 'Message this agent…',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                AnticButton(label: 'Send', onPressed: _send),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
