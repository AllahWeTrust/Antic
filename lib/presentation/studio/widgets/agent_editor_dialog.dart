import 'package:material_ui/material_ui.dart';

import '../../../application/agent/studio_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/agent_icons.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_rich_text_editor.dart';
import '../../../domain/agent/agent.dart';
import '../../../domain/agent/agent_types.dart';
import 'icon_picker_dialog.dart';

/// Result returned by [showAgentEditorDialog].
class AgentEditorResult {
  const AgentEditorResult({
    required this.input,
    this.existingAgent,
  });

  final CreateAgentInput input;
  final AgentEntity? existingAgent;
}

/// Create or edit an agent: Name, Description, Icon Picker, Agent Type,
/// Parent Agent (cycle-safe), Model Configuration, and Initial Permissions.
Future<AgentEditorResult?> showAgentEditorDialog(
  BuildContext context, {
  required List<AgentEntity> allAgents,
  required List<WorkspaceModelEntry> workspaceModels,
  AgentEntity? editing,
  String? initialParentId,
  required bool Function(String agentId, String? candidateParentId)
  wouldCreateCycle,
}) => showDialog<AgentEditorResult>(
  context: context,
  barrierColor: AnticColors.barrier,
  builder: (_) => _AgentEditorDialog(
    allAgents: allAgents,
    workspaceModels: workspaceModels,
    editing: editing,
    initialParentId: initialParentId,
    wouldCreateCycle: wouldCreateCycle,
  ),
);

class _AgentEditorDialog extends StatefulWidget {
  const _AgentEditorDialog({
    required this.allAgents,
    required this.workspaceModels,
    required this.editing,
    required this.initialParentId,
    required this.wouldCreateCycle,
  });

  final List<AgentEntity> allAgents;
  final List<WorkspaceModelEntry> workspaceModels;
  final AgentEntity? editing;
  final String? initialParentId;
  final bool Function(String agentId, String? candidateParentId)
  wouldCreateCycle;

  @override
  State<_AgentEditorDialog> createState() => _AgentEditorDialogState();
}

class _AgentEditorDialogState extends State<_AgentEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _description;
  late String _iconKey;
  String? _parentId;
  WorkspaceModelEntry? _selectedModel;
  bool _readKnowledge = true;
  bool _executeTools = true;
  bool _canDelegate = false;
  bool _canCommunicate = true;
  String? _error;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _name = TextEditingController(text: e?.name ?? '');
    _description = TextEditingController(text: e?.description ?? '');
    _iconKey = e?.iconKey ?? 'intel.spark';
    _parentId = e != null
        ? e.parentId
        : (widget.initialParentId ?? widget.allAgents.firstOrNull?.id);
    _selectedModel = widget.workspaceModels.firstOrNull;
    _canDelegate = _parentId == null;
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_isEditing && widget.wouldCreateCycle(widget.editing!.id, _parentId)) {
      setState(
        () => _error =
            'Cannot assign this parent: it would create a circular hierarchy.',
      );
      return;
    }
    Navigator.of(context).pop(
      AgentEditorResult(
        existingAgent: widget.editing,
        input: CreateAgentInput(
          name: _name.text,
          description: _description.text,
          iconKey: _iconKey,
          parentId: _parentId,
          primaryModelId: _selectedModel?.id,
          modelProvider: _selectedModel?.source ?? '',
          modelName: _selectedModel?.name ?? '',
          readKnowledge: _readKnowledge,
          executeTools: _executeTools,
          canDelegate: _canDelegate,
          canCommunicate: _canCommunicate,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final validParents = widget.allAgents.where((a) {
      if (!_isEditing) return true;
      return !widget.wouldCreateCycle(widget.editing!.id, a.id);
    }).toList();

    return Dialog(
      backgroundColor: AnticColors.obsidian,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AnticRadii.panel),
        side: BorderSide(color: AnticColors.goldLine),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      _isEditing ? 'Edit Agent' : 'Create Agent',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.marble,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 19),
                      color: AnticColors.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: Gap.md),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            InkWell(
                              key: const ValueKey('agent-icon-picker-btn'),
                              onTap: () async {
                                final picked = await showAgentIconPicker(
                                  context,
                                  currentIconKey: _iconKey,
                                );
                                if (picked != null && mounted) {
                                  setState(() => _iconKey = picked);
                                }
                              },
                              borderRadius: BorderRadius.circular(
                                AnticRadii.control,
                              ),
                              child: Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    AnticRadii.control,
                                  ),
                                  color: AnticColors.gold.withValues(
                                    alpha: 0.14,
                                  ),
                                  border: Border.all(
                                    color: AnticColors.goldLine,
                                  ),
                                ),
                                child: Icon(
                                  AgentIconCatalog.resolve(_iconKey),
                                  color: AnticColors.gold,
                                  size: 24,
                                ),
                              ),
                            ),
                            const SizedBox(width: Gap.md),
                            Expanded(
                              child: TextFormField(
                                key: const ValueKey('agent-editor-name'),
                                controller: _name,
                                autofocus: true,
                                decoration: const InputDecoration(
                                  labelText: 'Agent name',
                                ),
                                validator: (v) => (v == null || v.trim().isEmpty)
                                    ? 'Enter an agent name.'
                                    : null,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: Gap.md),
                        AnticRichTextEditor(
                          key: const ValueKey('agent-editor-desc'),
                          controller: _description,
                          label: 'Description (optional)',
                          hintText:
                              'What this agent is responsible for and when it should be used…',
                          minLines: 4,
                          maxLines: 10,
                        ),
                        const SizedBox(height: Gap.md),
                        DropdownButtonFormField<String?>(
                          key: const ValueKey('agent-editor-parent'),
                          initialValue:
                              validParents.any((a) => a.id == _parentId)
                              ? _parentId
                              : null,
                          isExpanded: true,
                          dropdownColor: AnticColors.obsidian,
                          decoration: InputDecoration(
                            labelText: 'Parent agent',
                            suffixIcon: Tooltip(
                              message:
                                  'Role is derived automatically from hierarchy position.',
                              waitDuration: const Duration(milliseconds: 220),
                              child: Icon(
                                Icons.info_outline_rounded,
                                size: 15,
                                color: AnticColors.textMuted,
                              ),
                            ),
                            suffixIconConstraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('None (Top-level root)'),
                            ),
                            for (final a in validParents)
                              DropdownMenuItem<String?>(
                                value: a.id,
                                child: Text(a.name),
                              ),
                          ],
                          onChanged: (v) => setState(() {
                            _parentId = v;
                            if (v == null) _canDelegate = true;
                            _error = null;
                          }),
                        ),
                        if (!_isEditing) ...[
                          const SizedBox(height: Gap.md),
                          if (widget.workspaceModels.isNotEmpty)
                            DropdownButtonFormField<String>(
                              key: const ValueKey('agent-editor-model'),
                              initialValue: _selectedModel?.id,
                              isExpanded: true,
                              menuMaxHeight: 280,
                              dropdownColor: AnticColors.obsidian,
                              decoration: InputDecoration(
                                labelText: 'Registered workspace model',
                                suffixIcon: Tooltip(
                                  message:
                                      'Only models registered in this workspace.',
                                  waitDuration:
                                      const Duration(milliseconds: 220),
                                  child: Icon(
                                    Icons.info_outline_rounded,
                                    size: 15,
                                    color: AnticColors.textMuted,
                                  ),
                                ),
                                suffixIconConstraints: const BoxConstraints(
                                  minWidth: 28,
                                  minHeight: 28,
                                ),
                              ),
                              items: [
                                for (final m in widget.workspaceModels)
                                  DropdownMenuItem(
                                    value: m.id,
                                    child: Text(
                                      m.displayLabel,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (id) {
                                final match = widget.workspaceModels
                                    .where((m) => m.id == id)
                                    .firstOrNull;
                                if (match != null) {
                                  setState(() => _selectedModel = match);
                                }
                              },
                            )
                          else
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AnticColors.surfaceInput,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AnticColors.hairline),
                              ),
                              child: Text(
                                'No models registered in this workspace yet. You can assign a model later after adding one in Models Hub.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AnticColors.textSecondary,
                                ),
                              ),
                            ),
                          const SizedBox(height: Gap.md),
                          Text(
                            'Initial permissions',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AnticColors.gold,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          SwitchListTile.adaptive(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Read knowledge & files',
                              style: TextStyle(fontSize: 13),
                            ),
                            value: _readKnowledge,
                            onChanged: (v) =>
                                setState(() => _readKnowledge = v),
                          ),
                          SwitchListTile.adaptive(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Execute tools',
                              style: TextStyle(fontSize: 13),
                            ),
                            value: _executeTools,
                            onChanged: (v) => setState(() => _executeTools = v),
                          ),
                          SwitchListTile.adaptive(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Delegate to child agents',
                              style: TextStyle(fontSize: 13),
                            ),
                            value: _canDelegate,
                            onChanged: (v) => setState(() => _canDelegate = v),
                          ),
                          SwitchListTile.adaptive(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Communicate with peer agents',
                              style: TextStyle(fontSize: 13),
                            ),
                            value: _canCommunicate,
                            onChanged: (v) =>
                                setState(() => _canCommunicate = v),
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: Gap.sm),
                          InlineMessage.error(_error!),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Gap.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AnticButton(
                      label: 'Cancel',
                      variant: AnticButtonVariant.ghost,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: Gap.sm),
                    AnticButton(
                      key: const ValueKey('agent-editor-submit'),
                      label: _isEditing ? 'Save Agent' : 'Create Agent',
                      icon: Icons.check_rounded,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dialog for picking the relationship type when connecting two agents in Graph View.
Future<(RelationshipType, String)?> showRelationshipDialog(
  BuildContext context, {
  required String sourceName,
  required String targetName,
}) => showDialog<(RelationshipType, String)>(
  context: context,
  barrierColor: AnticColors.barrier,
  builder: (_) => _RelationshipDialog(
    sourceName: sourceName,
    targetName: targetName,
  ),
);

class _RelationshipDialog extends StatefulWidget {
  const _RelationshipDialog({
    required this.sourceName,
    required this.targetName,
  });

  final String sourceName;
  final String targetName;

  @override
  State<_RelationshipDialog> createState() => _RelationshipDialogState();
}

class _RelationshipDialogState extends State<_RelationshipDialog> {
  RelationshipType _type = RelationshipType.communication;
  final _label = TextEditingController();

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AnticColors.obsidian,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AnticRadii.panel),
        side: BorderSide(color: AnticColors.goldLine),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.all(Gap.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Connect Agents',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.marble,
                ),
              ),
              const SizedBox(height: Gap.xs),
              Text(
                '${widget.sourceName}  →  ${widget.targetName}',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AnticColors.patinaBright,
                ),
              ),
              const SizedBox(height: Gap.md),
              DropdownButtonFormField<RelationshipType>(
                initialValue: _type,
                isExpanded: true,
                dropdownColor: AnticColors.obsidian,
                decoration: const InputDecoration(
                  labelText: 'Relationship type',
                ),
                items: [
                  for (final t in RelationshipType.values)
                    DropdownMenuItem(value: t, child: Text(t.label)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _type = v);
                },
              ),
              const SizedBox(height: Gap.md),
              TextField(
                controller: _label,
                decoration: const InputDecoration(
                  labelText: 'Label (optional)',
                  hintText: 'e.g. Shares evidence',
                ),
              ),
              const SizedBox(height: Gap.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AnticButton(
                    label: 'Cancel',
                    variant: AnticButtonVariant.ghost,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: Gap.sm),
                  AnticButton(
                    key: const ValueKey('relationship-confirm'),
                    label: 'Connect',
                    icon: Icons.link_rounded,
                    onPressed: () =>
                        Navigator.of(context).pop((_type, _label.text)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
