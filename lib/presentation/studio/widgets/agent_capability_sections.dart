import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../application/agent/agent_execution_layer.dart';
import '../../../application/providers.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/antic_rich_text_editor.dart';
import '../../../domain/agent/agent.dart';
import '../../../domain/model/interaction_contract.dart';
import '../../../infrastructure/agent/knowledge_indexer.dart';
import 'agent_config_sections.dart';

// ─────────────────────────────────────────────────────────────────────────────
// 5. FULL SKILL MANAGEMENT (Instructions, Version, Source, Import, Validation)
// ─────────────────────────────────────────────────────────────────────────────

class AgentSkillsSection extends ConsumerStatefulWidget {
  const AgentSkillsSection({
    super.key,
    required this.agentId,
    required this.skills,
    required this.onSave,
    required this.onDelete,
  });

  final String agentId;
  final List<AgentSkill> skills;
  final Future<void> Function(AgentSkill skill) onSave;
  final Future<void> Function(String id) onDelete;

  @override
  ConsumerState<AgentSkillsSection> createState() => _AgentSkillsSectionState();
}

class _AgentSkillsSectionState extends ConsumerState<AgentSkillsSection> {
  static const _uuid = Uuid();
  final _searchCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _versionCtrl = TextEditingController(text: '1.0.0');
  final _instructionsCtrl = TextEditingController();
  String? _editingId;
  String? _notice;

  @override
  void didUpdateWidget(covariant AgentSkillsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.agentId != widget.agentId) {
      _editingId = null;
      _nameCtrl.clear();
      _descCtrl.clear();
      _versionCtrl.text = '1.0.0';
      _instructionsCtrl.clear();
      _notice = null;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _versionCtrl.dispose();
    _instructionsCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final existing = _editingId == null
        ? null
        : widget.skills.where((s) => s.id == _editingId).firstOrNull;
    await widget.onSave(
      AgentSkill(
        id: existing?.id ?? _uuid.v4(),
        agentId: widget.agentId,
        name: name,
        description: _descCtrl.text.trim(),
        enabled: existing?.enabled ?? true,
        instructions: _instructionsCtrl.text.trim(),
        version: _versionCtrl.text.trim().isEmpty
            ? '1.0.0'
            : _versionCtrl.text.trim(),
        source: existing?.source ?? 'Local',
        filesJson: existing?.filesJson ?? '[]',
      ),
    );
    _nameCtrl.clear();
    _descCtrl.clear();
    _instructionsCtrl.clear();
    _versionCtrl.text = '1.0.0';
    if (mounted) {
      setState(() {
        _editingId = null;
        _notice = 'Skill "$name" saved and active in execution context.';
      });
    }
  }

  Future<void> _importSkillFile() async {
    final files = await ref
        .read(nativeFilePickerProvider)
        .pickFiles(allowMultiple: false, allowedExtensions: ['md', 'txt', 'json']);
    if (files.isEmpty) return;
    final f = files.first;
    final String content;
    if (f.bytes != null) {
      content = utf8.decode(f.bytes!, allowMalformed: true);
    } else if (!kIsWeb && f.path.isNotEmpty) {
      content = await File(f.path).readAsString();
    } else {
      return;
    }
    final skillName = f.name.replaceAll(RegExp(r'\.(md|txt|json)$'), '');
    await widget.onSave(
      AgentSkill(
        id: _uuid.v4(),
        agentId: widget.agentId,
        name: skillName,
        description: 'Imported from ${f.name}',
        enabled: true,
        instructions: content.trim(),
        version: '1.0.0',
        source: f.path,
        filesJson: jsonEncode([f.name]),
      ),
    );
    if (mounted) {
      setState(() => _notice = 'Imported skill "$skillName" (${content.length} chars).');
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = widget.skills.where((s) {
      if (q.isEmpty) return true;
      return s.name.toLowerCase().contains(q) ||
          s.description.toLowerCase().contains(q) ||
          s.instructions.toLowerCase().contains(q);
    }).toList(growable: false);
    final activeCount = widget.skills.where((s) => s.enabled).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AgentConfigHeader(
          title:
              'Skills (${formatCompactCount(activeCount)} active / ${formatCompactCount(widget.skills.length)})',
          subtitle:
              'Enabled skills inject their instructions directly into the agent execution context.',
          trailing: AnticButton(
            label: 'Import Skill',
            icon: Icons.upload_file_rounded,
            variant: AnticButtonVariant.outline,
            onPressed: _importSkillFile,
          ),
        ),
        if (_notice != null) ...[
          InlineMessage.info(_notice!),
          const SizedBox(height: Gap.sm),
        ],
        Container(
          padding: const EdgeInsets.all(Gap.sm),
          decoration: BoxDecoration(
            color: AnticColors.surfaceInput,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AnticColors.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _nameCtrl,
                      decoration: InputDecoration(
                        labelText: _editingId == null
                            ? 'Skill name'
                            : 'Edit skill name',
                      ),
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: TextField(
                      controller: _versionCtrl,
                      decoration: const InputDecoration(labelText: 'Version'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.xs),
              TextField(
                controller: _descCtrl,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: Gap.xs),
              AnticRichTextEditor(
                controller: _instructionsCtrl,
                label: 'Skill instructions (injected when enabled)',
                hintText:
                    'Define exact procedures, constraints, or output format…',
                minLines: 6,
                maxLines: 16,
              ),
              const SizedBox(height: Gap.xs),
              Row(
                children: [
                  if (_editingId != null)
                    Padding(
                      padding: const EdgeInsets.only(right: Gap.xs),
                      child: AnticButton(
                        label: 'Cancel',
                        variant: AnticButtonVariant.ghost,
                        onPressed: () {
                          _nameCtrl.clear();
                          _descCtrl.clear();
                          _instructionsCtrl.clear();
                          setState(() => _editingId = null);
                        },
                      ),
                    ),
                  Expanded(
                    child: AnticButton(
                      label: _editingId == null ? 'Add Skill' : 'Update Skill',
                      variant: AnticButtonVariant.outline,
                      onPressed: _submit,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        TextField(
          controller: _searchCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Search skills…',
            prefixIcon: Icon(Icons.search_rounded, size: 16),
          ),
        ),
        const SizedBox(height: Gap.sm),
        if (filtered.isEmpty)
          Text(
            'No skills configured for this agent.',
            style: TextStyle(fontSize: 12, color: AnticColors.textMuted),
          )
        else
          AnticBoundedListContainer(
            itemCount: filtered.length,
            estimatedItemHeight: 94.0,
            maxHeight: 380.0,
            itemBuilder: (context, idx) {
              final s = filtered[idx];
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: s.enabled
                        ? AnticColors.emeraldLine
                        : AnticColors.hairline,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${s.name} · v${s.version}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Switch.adaptive(
                          value: s.enabled,
                          onChanged: (v) =>
                              widget.onSave(s.copyWith(enabled: v)),
                        ),
                        IconButton(
                          tooltip: 'Edit skill',
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 15,
                            color: AnticColors.textSecondary,
                          ),
                          onPressed: () => setState(() {
                            _editingId = s.id;
                            _nameCtrl.text = s.name;
                            _descCtrl.text = s.description;
                            _versionCtrl.text = s.version;
                            _instructionsCtrl.text = s.instructions;
                          }),
                        ),
                        IconButton(
                          tooltip: 'Remove skill',
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 15,
                            color: AnticColors.danger,
                          ),
                          onPressed: () => widget.onDelete(s.id),
                        ),
                      ],
                    ),
                    if (s.description.isNotEmpty)
                      Text(
                        s.description,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AnticColors.textSecondary,
                        ),
                      ),
                    if (s.instructions.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        s.instructions,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontFamily: 'monospace',
                          color: AnticColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 6. FUNCTIONAL TOOL REGISTRY (Schema, Permissions, Live Test & Last Result)
// ─────────────────────────────────────────────────────────────────────────────

class AgentToolsSection extends ConsumerStatefulWidget {
  const AgentToolsSection({
    super.key,
    required this.agentId,
    required this.workspaceId,
    required this.resources,
    required this.onSave,
    required this.onDelete,
  });

  final String agentId;
  final String workspaceId;
  final AgentResourcesBundle resources;
  final Future<void> Function(AgentTool tool) onSave;
  final Future<void> Function(String id) onDelete;

  @override
  ConsumerState<AgentToolsSection> createState() => _AgentToolsSectionState();
}

class _AgentToolsSectionState extends ConsumerState<AgentToolsSection> {
  static const _uuid = Uuid();
  static const _builtinCatalog = [
    (
      'read_agent_memory',
      'Search this agent’s persistent memory records.',
      'Standard',
      '{"type":"object","properties":{"query":{"type":"string"}}}',
    ),
    (
      'save_agent_memory',
      'Persist a new short-term memory record for this agent.',
      'Write',
      '{"type":"object","properties":{"title":{"type":"string"},"content":{"type":"string"}},"required":["title","content"]}',
    ),
    (
      'list_knowledge_files',
      'List knowledge documents attached to this agent.',
      'Standard',
      '{"type":"object","properties":{}}',
    ),
  ];

  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _schemaCtrl = TextEditingController(
    text: '{"type":"object","properties":{}}',
  );
  String _permLevel = 'Standard';
  AgentTool? _editingTool;
  String? _testOutput;
  bool _testIsError = false;

  @override
  void didUpdateWidget(covariant AgentToolsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.agentId != widget.agentId) {
      _editingTool = null;
      _nameCtrl.clear();
      _descCtrl.clear();
      _schemaCtrl.text = '{"type":"object","properties":{}}';
      _permLevel = 'Standard';
      _testOutput = null;
    }
  }

  void _startEditing(AgentTool tool) {
    setState(() {
      _editingTool = tool;
      _nameCtrl.text = tool.name;
      _descCtrl.text = tool.description;
      _schemaCtrl.text = tool.inputSchemaJson.isNotEmpty
          ? tool.inputSchemaJson
          : '{"type":"object","properties":{}}';
      _permLevel = const {'Standard', 'Write', 'Delete'}.contains(
            tool.permissionLevel,
          )
          ? tool.permissionLevel
          : 'Standard';
    });
  }

  void _cancelEditing() {
    setState(() {
      _editingTool = null;
      _nameCtrl.clear();
      _descCtrl.clear();
      _schemaCtrl.text = '{"type":"object","properties":{}}';
      _permLevel = 'Standard';
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _schemaCtrl.dispose();
    super.dispose();
  }

  Future<void> _testTool(AgentTool tool) async {
    try {
      final exec = BuiltinAgentToolExecutor(ref.read(agentRepositoryProvider));
      final out = await exec.execute(
        agentId: widget.agentId,
        workspaceId: widget.workspaceId,
        call: AnticToolCall(id: 'test', name: tool.name, arguments: const {}),
        resources: widget.resources,
      );
      await widget.onSave(
        tool.copyWith(
          lastResult: () => out.length > 220 ? '${out.substring(0, 220)}…' : out,
        ),
      );
      if (mounted) {
        setState(() {
          _testIsError = false;
          _testOutput = '${tool.name} → $out';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _testIsError = true;
          _testOutput = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tools = widget.resources.tools;
    final installedNames = {for (final t in tools) t.name};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AgentConfigHeader(
          title:
              'Functional Tool Registry (${formatCompactCount(tools.where((t) => t.enabled).length)} active / ${formatCompactCount(tools.length)})',
          subtitle:
              'Registered tools are exposed to the model with their JSON schema and validated against Permissions before execution.',
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (name, desc, perm, schema) in _builtinCatalog)
              if (!installedNames.contains(name))
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 14),
                  label: Text('Add $name ($perm)', style: const TextStyle(fontSize: 11)),
                  onPressed: () => widget.onSave(
                    AgentTool(
                      id: _uuid.v4(),
                      agentId: widget.agentId,
                      name: name,
                      description: desc,
                      enabled: true,
                      permissionLevel: perm,
                      inputSchemaJson: schema,
                      source: 'Builtin',
                    ),
                  ),
                ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        Container(
          padding: const EdgeInsets.all(Gap.sm),
          decoration: BoxDecoration(
            color: AnticColors.surfaceInput,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _editingTool != null
                  ? AnticColors.emeraldLine
                  : AnticColors.hairline,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_editingTool != null) ...[
                Row(
                  children: [
                    Icon(
                      Icons.edit_outlined,
                      size: 14,
                      color: AnticColors.emerald,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Editing tool: ${_editingTool!.name}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AnticColors.emerald,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('tool-edit-cancel'),
                      onPressed: _cancelEditing,
                      child: const Text('Cancel', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xs),
              ],
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      key: const ValueKey('tool-name-input'),
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Custom tool name',
                      ),
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('tool-perm-$_permLevel'),
                      isExpanded: true,
                      initialValue: _permLevel,
                      dropdownColor: AnticColors.obsidian,
                      decoration: const InputDecoration(
                        labelText: 'Permission',
                      ),
                      items: const [
                        DropdownMenuItem(value: 'Standard', child: Text('Read / Standard')),
                        DropdownMenuItem(value: 'Write', child: Text('Write')),
                        DropdownMenuItem(value: 'Delete', child: Text('Delete')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _permLevel = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.xs),
              TextField(
                key: const ValueKey('tool-desc-input'),
                controller: _descCtrl,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: Gap.xs),
              AnticRichTextEditor(
                controller: _schemaCtrl,
                label: 'Input JSON Schema',
                hintText: '{"type": "object", "properties": {}}',
                minLines: 4,
                maxLines: 12,
                monospace: true,
                showFormattingToolbar: false,
              ),
              const SizedBox(height: Gap.xs),
              Row(
                children: [
                  Expanded(
                    child: AnticButton(
                      key: const ValueKey('tool-submit-btn'),
                      label: _editingTool != null
                          ? 'Save Tool Changes'
                          : 'Register Tool',
                      variant: _editingTool != null
                          ? AnticButtonVariant.primary
                          : AnticButtonVariant.outline,
                      onPressed: () async {
                        final name = _nameCtrl.text.trim();
                        if (name.isEmpty) return;
                        final editing = _editingTool;
                        if (editing != null) {
                          await widget.onSave(
                            editing.copyWith(
                              name: name,
                              description: _descCtrl.text.trim(),
                              permissionLevel: _permLevel,
                              inputSchemaJson: _schemaCtrl.text.trim(),
                            ),
                          );
                          _cancelEditing();
                        } else {
                          await widget.onSave(
                            AgentTool(
                              id: _uuid.v4(),
                              agentId: widget.agentId,
                              name: name,
                              description: _descCtrl.text.trim(),
                              enabled: true,
                              permissionLevel: _permLevel,
                              inputSchemaJson: _schemaCtrl.text.trim(),
                              source: 'Custom',
                            ),
                          );
                          _nameCtrl.clear();
                          _descCtrl.clear();
                          _schemaCtrl.text = '{"type":"object","properties":{}}';
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_testOutput != null) ...[
          const SizedBox(height: Gap.sm),
          _testIsError
              ? InlineMessage.error(_testOutput!)
              : InlineMessage.info(_testOutput!),
        ],
        const SizedBox(height: Gap.md),
        if (tools.isEmpty)
          Text(
            'No tools registered. Add a built-in executable tool above or register a custom tool.',
            style: TextStyle(fontSize: 12, color: AnticColors.textMuted),
          )
        else
          AnticBoundedListContainer(
            itemCount: tools.length,
            estimatedItemHeight: 90.0,
            maxHeight: 380.0,
            itemBuilder: (context, idx) {
              final t = tools[idx];
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: t.enabled
                        ? AnticColors.emeraldLine
                        : AnticColors.hairline,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${t.name} · ${t.permissionLevel} · ${t.source}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _testTool(t),
                          child:
                              const Text('Test', style: TextStyle(fontSize: 11)),
                        ),
                        Switch.adaptive(
                          value: t.enabled,
                          onChanged: (v) =>
                              widget.onSave(t.copyWith(enabled: v)),
                        ),
                        IconButton(
                          key: ValueKey('tool-edit-${t.id}'),
                          tooltip: 'Edit tool',
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 15,
                            color: AnticColors.textSecondary,
                          ),
                          onPressed: () => _startEditing(t),
                        ),
                        IconButton(
                          tooltip: 'Delete tool',
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 15,
                            color: AnticColors.danger,
                          ),
                          onPressed: () {
                            if (_editingTool?.id == t.id) {
                              _cancelEditing();
                            }
                            widget.onDelete(t.id);
                          },
                        ),
                      ],
                    ),
                    if (t.description.isNotEmpty)
                      Text(
                        t.description,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AnticColors.textSecondary,
                        ),
                      ),
                    if (t.lastResult != null && t.lastResult!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Last result: ${t.lastResult}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontFamily: 'monospace',
                          color: AnticColors.emerald,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 7. MCP SERVER & REAL CAPABILITY DISCOVERY (HTTP + stdio)
// ─────────────────────────────────────────────────────────────────────────────

class AgentMcpSection extends ConsumerStatefulWidget {
  const AgentMcpSection({
    super.key,
    required this.agentId,
    required this.servers,
    required this.onSave,
    required this.onDelete,
  });

  final String agentId;
  final List<AgentMcpServer> servers;
  final Future<void> Function(AgentMcpServer server) onSave;
  final Future<void> Function(String id) onDelete;

  @override
  ConsumerState<AgentMcpSection> createState() => _AgentMcpSectionState();
}

class _AgentMcpSectionState extends ConsumerState<AgentMcpSection> {
  static const _uuid = Uuid();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _endpointCtrl = TextEditingController();
  final _argsCtrl = TextEditingController();
  final _authCtrl = TextEditingController();
  String _transport = 'streamable_http';
  AgentMcpServer? _editingServer;
  bool _showAuth = false;
  String? _testingId;

  @override
  void didUpdateWidget(covariant AgentMcpSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.agentId != widget.agentId) {
      _editingServer = null;
      _nameCtrl.clear();
      _descCtrl.clear();
      _endpointCtrl.clear();
      _argsCtrl.clear();
      _authCtrl.clear();
      _transport = 'streamable_http';
      _showAuth = false;
      _testingId = null;
    }
  }

  void _startEditing(AgentMcpServer s) {
    String argsText = '';
    try {
      final decoded = jsonDecode(s.argsJson);
      if (decoded is List) {
        argsText = decoded.map((e) => e.toString()).join(' ');
      }
    } catch (_) {}
    setState(() {
      _editingServer = s;
      _nameCtrl.text = s.name;
      _descCtrl.text = s.description;
      _endpointCtrl.text = s.endpoint;
      _argsCtrl.text = argsText;
      _authCtrl.text = s.authHeader;
      _transport = const {'streamable_http', 'stdio'}.contains(s.transport)
          ? s.transport
          : 'streamable_http';
    });
  }

  void _cancelEditing() {
    setState(() {
      _editingServer = null;
      _nameCtrl.clear();
      _descCtrl.clear();
      _endpointCtrl.clear();
      _argsCtrl.clear();
      _authCtrl.clear();
      _transport = 'streamable_http';
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _endpointCtrl.dispose();
    _argsCtrl.dispose();
    _authCtrl.dispose();
    super.dispose();
  }

  Future<void> _connectAndDiscover(AgentMcpServer s) async {
    setState(() => _testingId = s.id);
    try {
      final res = await ref.read(mcpClientServiceProvider).connectAndDiscover(s);
      await widget.onSave(
        s.copyWith(
          status: res.connected ? 'Connected' : 'Error',
          toolsSummary:
              '${res.tools.length} tools · ${res.resources.length} resources · ${res.prompts.length} prompts',
          discoveredToolsJson: jsonEncode(res.tools),
          discoveredResourcesJson: jsonEncode(res.resources),
          discoveredPromptsJson: jsonEncode(res.prompts),
          lastError: () => res.error,
          lastCheckedAt: () => DateTime.now(),
        ),
      );
    } finally {
      if (mounted) setState(() => _testingId = null);
    }
  }

  Future<void> _exportMcpConfig() async {
    dynamic safeDecodeArgs(String raw) {
      try {
        return jsonDecode(raw);
      } catch (_) {
        return const <dynamic>[];
      }
    }

    final payload = {
      'mcpServers': {
        for (final s in widget.servers)
          s.name: {
            'transport': s.transport,
            'endpoint': s.endpoint,
            'args': safeDecodeArgs(s.argsJson),
            'enabled': s.enabled,
          },
      },
    };
    await Clipboard.setData(
      ClipboardData(text: const JsonEncoder.withIndent('  ').convert(payload)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('MCP config JSON copied (credentials omitted).')),
    );
  }

  List<Map<String, dynamic>> _decodeList(String raw) {
    try {
      final d = jsonDecode(raw);
      if (d is List) return d.whereType<Map<String, dynamic>>().toList();
    } catch (_) {}
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AgentConfigHeader(
          title: 'MCP Servers (${formatCompactCount(widget.servers.length)})',
          subtitle:
              'Servers remain Disconnected until a real MCP initialize & capability discovery succeeds.',
          trailing: widget.servers.isNotEmpty
              ? AnticButton(
                  label: 'Export JSON',
                  variant: AnticButtonVariant.outline,
                  onPressed: _exportMcpConfig,
                )
              : null,
        ),
        Container(
          padding: const EdgeInsets.all(Gap.sm),
          decoration: BoxDecoration(
            color: AnticColors.surfaceInput,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: _editingServer != null
                  ? AnticColors.emeraldLine
                  : AnticColors.hairline,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_editingServer != null) ...[
                Row(
                  children: [
                    Icon(
                      Icons.edit_outlined,
                      size: 14,
                      color: AnticColors.emerald,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Editing MCP server: ${_editingServer!.name}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AnticColors.emerald,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('mcp-edit-cancel'),
                      onPressed: _cancelEditing,
                      child: const Text('Cancel', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xs),
              ],
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('mcp-name-input'),
                      controller: _nameCtrl,
                      decoration: const InputDecoration(labelText: 'Server name'),
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('mcp-transport-$_transport'),
                      isExpanded: true,
                      initialValue: _transport,
                      dropdownColor: AnticColors.obsidian,
                      decoration: const InputDecoration(labelText: 'Transport'),
                      items: const [
                        DropdownMenuItem(
                          value: 'streamable_http',
                          child: Text('Streamable HTTP'),
                        ),
                        DropdownMenuItem(value: 'stdio', child: Text('stdio (Local Process)')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _transport = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.xs),
              TextField(
                key: const ValueKey('mcp-endpoint-input'),
                controller: _endpointCtrl,
                decoration: InputDecoration(
                  labelText: _transport == 'stdio'
                      ? 'Command (e.g. npx or python)'
                      : 'MCP Endpoint URL (e.g. http://127.0.0.1:3001/mcp)',
                ),
              ),
              if (_transport == 'stdio') ...[
                const SizedBox(height: Gap.xs),
                TextField(
                  key: const ValueKey('mcp-args-input'),
                  controller: _argsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Arguments (space-separated)',
                    hintText: '-y @modelcontextprotocol/server-filesystem .',
                  ),
                ),
              ] else ...[
                const SizedBox(height: Gap.xs),
                TextField(
                  key: const ValueKey('mcp-auth-input'),
                  controller: _authCtrl,
                  obscureText: !_showAuth,
                  decoration: InputDecoration(
                    labelText: 'Bearer token / Auth header (optional)',
                    suffixIcon: IconButton(
                      tooltip: _showAuth ? 'Hide auth token' : 'Show auth token',
                      icon: Icon(
                        _showAuth
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 16,
                      ),
                      onPressed: () => setState(() => _showAuth = !_showAuth),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: Gap.xs),
              TextField(
                key: const ValueKey('mcp-desc-input'),
                controller: _descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                ),
              ),
              const SizedBox(height: Gap.xs),
              AnticButton(
                key: const ValueKey('mcp-submit-btn'),
                label: _editingServer != null
                    ? 'Save MCP Changes'
                    : 'Add MCP Server',
                variant: _editingServer != null
                    ? AnticButtonVariant.primary
                    : AnticButtonVariant.outline,
                onPressed: () async {
                  if (_nameCtrl.text.trim().isEmpty ||
                      _endpointCtrl.text.trim().isEmpty) {
                    return;
                  }
                  final args = _argsCtrl.text
                      .trim()
                      .split(RegExp(r'\s+'))
                      .where((s) => s.isNotEmpty)
                      .toList();
                  final editing = _editingServer;
                  if (editing != null) {
                    await widget.onSave(
                      editing.copyWith(
                        name: _nameCtrl.text.trim(),
                        endpoint: _endpointCtrl.text.trim(),
                        description: _descCtrl.text.trim(),
                        transport: _transport,
                        argsJson: jsonEncode(args),
                        authHeader: _authCtrl.text.trim(),
                      ),
                    );
                    _cancelEditing();
                  } else {
                    await widget.onSave(
                      AgentMcpServer(
                        id: _uuid.v4(),
                        agentId: widget.agentId,
                        name: _nameCtrl.text.trim(),
                        endpoint: _endpointCtrl.text.trim(),
                        description: _descCtrl.text.trim(),
                        transport: _transport,
                        argsJson: jsonEncode(args),
                        authHeader: _authCtrl.text.trim(),
                        status: 'Not verified',
                        toolsSummary: 'Click Connect & Discover',
                      ),
                    );
                    _nameCtrl.clear();
                    _descCtrl.clear();
                    _endpointCtrl.clear();
                    _argsCtrl.clear();
                    _authCtrl.clear();
                  }
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        if (widget.servers.isEmpty)
          Text(
            'No MCP servers attached to this agent.',
            style: TextStyle(fontSize: 12, color: AnticColors.textMuted),
          )
        else
          AnticBoundedListContainer(
            itemCount: widget.servers.length,
            estimatedItemHeight: 108.0,
            maxHeight: 380.0,
            itemBuilder: (context, idx) {
              final s = widget.servers[idx];
              final tools = _decodeList(s.discoveredToolsJson);
              final resources = _decodeList(s.discoveredResourcesJson);
              final prompts = _decodeList(s.discoveredPromptsJson);
              final ok = s.status.trim().toLowerCase() == 'connected';
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: ok ? AnticColors.emeraldLine : AnticColors.hairline,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: ok
                                ? AnticColors.emerald
                                : (s.lastError != null
                                      ? AnticColors.danger
                                      : AnticColors.textMuted),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            '${s.name} · ${s.transport}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        AnticButton(
                          label: 'Discover',
                          variant: AnticButtonVariant.outline,
                          busy: _testingId == s.id,
                          onPressed: () => _connectAndDiscover(s),
                        ),
                        IconButton(
                          key: ValueKey('mcp-edit-${s.id}'),
                          tooltip: 'Edit MCP server',
                          icon: Icon(
                            Icons.edit_outlined,
                            size: 15,
                            color: AnticColors.textSecondary,
                          ),
                          onPressed: () => _startEditing(s),
                        ),
                        IconButton(
                          tooltip: 'Delete MCP server',
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 15,
                            color: AnticColors.danger,
                          ),
                          onPressed: () {
                            if (_editingServer?.id == s.id) {
                              _cancelEditing();
                            }
                            widget.onDelete(s.id);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${s.endpoint} · ${s.status}',
                      style: TextStyle(
                        fontSize: 11,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                    if (s.lastError != null && s.lastError!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      InlineMessage.error(s.lastError!),
                    ],
                    if (tools.isNotEmpty ||
                        resources.isNotEmpty ||
                        prompts.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          for (final t in tools.take(8))
                            Chip(
                              label: Text(
                                'Tool: ${t['name'] ?? 'unnamed'}',
                                style: const TextStyle(fontSize: 10.5),
                              ),
                            ),
                          for (final r in resources.take(4))
                            Chip(
                              label: Text(
                                'Resource: ${r['name'] ?? r['uri'] ?? ''}',
                                style: const TextStyle(fontSize: 10.5),
                              ),
                            ),
                          for (final p in prompts.take(4))
                            Chip(
                              label: Text(
                                'Prompt: ${p['name'] ?? ''}',
                                style: const TextStyle(fontSize: 10.5),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 8. KNOWLEDGE MANAGEMENT (Real Local Text Indexing & Searchable Excerpts)
// ─────────────────────────────────────────────────────────────────────────────

class AgentKnowledgeSection extends ConsumerStatefulWidget {
  const AgentKnowledgeSection({
    super.key,
    required this.agentId,
    required this.files,
    required this.onSave,
    required this.onDelete,
  });

  final String agentId;
  final List<AgentKnowledgeFile> files;
  final Future<void> Function(AgentKnowledgeFile file) onSave;
  final Future<void> Function(String id) onDelete;

  @override
  ConsumerState<AgentKnowledgeSection> createState() =>
      _AgentKnowledgeSectionState();
}

class _AgentKnowledgeSectionState extends ConsumerState<AgentKnowledgeSection> {
  static const _uuid = Uuid();
  final _searchCtrl = TextEditingController();
  String? _expandedId;

  @override
  void didUpdateWidget(covariant AgentKnowledgeSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.agentId != widget.agentId) {
      _expandedId = null;
      _searchCtrl.clear();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _uploadAndIndex() async {
    final picked = await ref
        .read(nativeFilePickerProvider)
        .pickFiles(allowMultiple: true);
    if (picked.isEmpty || !mounted) return;
    for (final f in picked) {
      final result = await KnowledgeIndexer.indexFile(
        f.path,
        bytes: f.bytes,
        fileName: f.name,
      );
      if (!mounted) return;
      await widget.onSave(
        AgentKnowledgeFile(
          id: _uuid.v4(),
          agentId: widget.agentId,
          name: f.name,
          sourceType: f.extension,
          sizeLabel: f.formattedSize,
          indexed: result.indexed,
          filePath: f.path,
          contentExcerpt: result.excerpt,
          indexError: result.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = widget.files.where((f) {
      if (q.isEmpty) return true;
      return f.name.toLowerCase().contains(q) ||
          f.contentExcerpt.toLowerCase().contains(q);
    }).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AgentConfigHeader(
          title:
              'Knowledge & Indexed Files (${formatCompactCount(widget.files.length)})',
          subtitle:
              'Indexed text/markdown/code files are retrieved into context when "Read agent knowledge" is permitted.',
          trailing: AnticButton(
            label: 'Add & Index Files',
            icon: Icons.upload_file_rounded,
            variant: AnticButtonVariant.outline,
            onPressed: _uploadAndIndex,
          ),
        ),
        TextField(
          controller: _searchCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Search knowledge files and indexed content…',
            prefixIcon: Icon(Icons.search_rounded, size: 16),
          ),
        ),
        const SizedBox(height: Gap.sm),
        if (filtered.isEmpty)
          Text(
            'No knowledge sources attached to this agent.',
            style: TextStyle(fontSize: 12, color: AnticColors.textMuted),
          )
        else
          AnticBoundedListContainer(
            itemCount: filtered.length,
            estimatedItemHeight: 74.0,
            maxHeight: 380.0,
            itemBuilder: (context, idx) {
              final f = filtered[idx];
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceInput,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: f.indexed
                        ? AnticColors.emeraldLine
                        : AnticColors.hairline,
                  ),
                ),
                child: InkWell(
                  onTap: () => setState(
                    () => _expandedId = _expandedId == f.id ? null : f.id,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            f.indexed
                                ? Icons.check_circle_outline_rounded
                                : Icons.description_outlined,
                            size: 15,
                            color: f.indexed
                                ? AnticColors.emerald
                                : AnticColors.textMuted,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              f.name,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '${f.sourceType} · ${f.sizeLabel}',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AnticColors.textMuted,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Delete knowledge file',
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 15,
                              color: AnticColors.danger,
                            ),
                            onPressed: () => widget.onDelete(f.id),
                          ),
                        ],
                      ),
                      if (f.indexError != null && f.indexError!.isNotEmpty)
                        Text(
                          f.indexError!,
                          style: TextStyle(
                            fontSize: 11,
                            color: AnticColors.heritageGold,
                          ),
                        ),
                      if (_expandedId == f.id &&
                          f.contentExcerpt.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        const Divider(height: 1),
                        const SizedBox(height: 6),
                        Text(
                          f.contentExcerpt.length > 600
                              ? '${f.contentExcerpt.substring(0, 600)}…'
                              : f.contentExcerpt,
                          style: TextStyle(
                            fontSize: 11,
                            fontFamily: 'monospace',
                            color: AnticColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
