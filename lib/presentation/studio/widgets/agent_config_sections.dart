import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/provider_logo.dart';
import '../../../domain/agent/agent.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_types.dart';

/// Shared compact section header for Agent Configuration tabs.
class AgentConfigHeader extends StatelessWidget {
  const AgentConfigHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AnticColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. SOUL SECTION (Purpose, Personality, System Instructions, Principles, Constraints)
// ─────────────────────────────────────────────────────────────────────────────

class AgentSoulSection extends StatefulWidget {
  const AgentSoulSection({
    super.key,
    required this.soul,
    required this.onSave,
  });

  final AgentSoul soul;
  final Future<void> Function(AgentSoul soul) onSave;

  @override
  State<AgentSoulSection> createState() => _AgentSoulSectionState();
}

class _AgentSoulSectionState extends State<AgentSoulSection> {
  late final TextEditingController _purpose;
  late final TextEditingController _personality;
  late final TextEditingController _instructions;
  late final TextEditingController _principles;
  late final TextEditingController _constraints;
  bool _dirty = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _purpose = TextEditingController(text: widget.soul.purpose);
    _personality = TextEditingController(text: widget.soul.personality);
    _instructions = TextEditingController(text: widget.soul.systemInstructions);
    _principles = TextEditingController(text: widget.soul.behavioralPrinciples);
    _constraints = TextEditingController(text: widget.soul.constraints);
  }

  @override
  void dispose() {
    _purpose.dispose();
    _personality.dispose();
    _instructions.dispose();
    _principles.dispose();
    _constraints.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (!_dirty) setState(() => _dirty = true);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.onSave(
        widget.soul.copyWith(
          purpose: _purpose.text.trim(),
          personality: _personality.text.trim(),
          systemInstructions: _instructions.text.trim(),
          behavioralPrinciples: _principles.text.trim(),
          constraints: _constraints.text.trim(),
        ),
      );
      if (mounted) setState(() => _dirty = false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AgentConfigHeader(
          title: 'Soul & Identity',
          subtitle:
              'Defines who this agent is and how it behaves, independent of its technical reasoning strategy.',
          trailing: _dirty
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AnticRadii.pill),
                    color: AnticColors.heritageGold.withValues(alpha: 0.14),
                    border: Border.all(
                      color: AnticColors.heritageGold.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    'Unsaved',
                    style: TextStyle(
                      fontSize: 10,
                      color: AnticColors.heritageGold,
                    ),
                  ),
                )
              : null,
        ),
        TextField(
          controller: _purpose,
          maxLines: 2,
          onChanged: (_) => _markDirty(),
          decoration: const InputDecoration(
            labelText: 'Purpose',
            hintText: 'Why this agent exists and what it is responsible for…',
          ),
        ),
        const SizedBox(height: Gap.sm),
        TextField(
          controller: _personality,
          maxLines: 2,
          onChanged: (_) => _markDirty(),
          decoration: const InputDecoration(
            labelText: 'Personality & Communication Style',
            hintText: 'Tone, temperament, and interaction style…',
          ),
        ),
        const SizedBox(height: Gap.sm),
        TextField(
          controller: _instructions,
          maxLines: 4,
          onChanged: (_) => _markDirty(),
          decoration: const InputDecoration(
            labelText: 'System Instructions',
            hintText: 'Persistent instructions prepended to every invocation…',
          ),
        ),
        const SizedBox(height: Gap.sm),
        TextField(
          controller: _principles,
          maxLines: 3,
          onChanged: (_) => _markDirty(),
          decoration: const InputDecoration(
            labelText: 'Behavioral Principles',
            hintText: 'Priorities, decision rules, and quality standards…',
          ),
        ),
        const SizedBox(height: Gap.sm),
        TextField(
          controller: _constraints,
          maxLines: 3,
          onChanged: (_) => _markDirty(),
          decoration: const InputDecoration(
            labelText: 'Constraints & Boundaries',
            hintText: 'Topics, actions, or outputs this agent must avoid…',
          ),
        ),
        const SizedBox(height: Gap.md),
        Row(
          children: [
            if (_dirty)
              Padding(
                padding: const EdgeInsets.only(right: Gap.sm),
                child: AnticButton(
                  label: 'Discard',
                  variant: AnticButtonVariant.ghost,
                  onPressed: () {
                    _purpose.text = widget.soul.purpose;
                    _personality.text = widget.soul.personality;
                    _instructions.text = widget.soul.systemInstructions;
                    _principles.text = widget.soul.behavioralPrinciples;
                    _constraints.text = widget.soul.constraints;
                    setState(() => _dirty = false);
                  },
                ),
              ),
            Expanded(
              child: AnticButton(
                label: 'Save Soul',
                busy: _saving,
                onPressed: _save,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 3. BRAIN SECTION (Reasoning, Execution Strategy & Scheduling/Triggers)
// ─────────────────────────────────────────────────────────────────────────────

class AgentBrainSection extends StatefulWidget {
  const AgentBrainSection({
    super.key,
    required this.brain,
    required this.onSave,
  });

  final AgentBrain brain;
  final Future<void> Function(AgentBrain brain) onSave;

  @override
  State<AgentBrainSection> createState() => _AgentBrainSectionState();
}

class _AgentBrainSectionState extends State<AgentBrainSection> {
  static const _planningModes = ['Direct', 'Outline-first', 'Step-by-step'];
  static const _decompModes = ['Single-step', 'Subtask list', 'Recursive'];
  static const _contextModes = ['Sliding window', 'Summary + recent', 'Full thread'];
  static const _decisionModes = ['Deterministic', 'Exploratory', 'Conservative'];
  static const _responseStyles = ['Concise', 'Structured', 'Detailed'];
  static const _errorModes = ['Surface error', 'Retry once', 'Fallback model'];
  static const _delegationModes = ['Manual', 'Ask before delegating', 'Auto-delegate'];
  static const _scheduleModes = ['Manual', 'Scheduled (Cron)', 'Event-triggered'];

  late String _planning;
  late String _decomp;
  late String _context;
  late String _decision;
  late String _response;
  late String _errorHandling;
  late String _delegation;
  late String _scheduleMode;
  late final TextEditingController _scheduleExpr;
  bool _dirty = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _planning = _pick(_planningModes, widget.brain.planningBehavior);
    _decomp = _pick(_decompModes, widget.brain.taskDecomposition);
    _context = _pick(_contextModes, widget.brain.contextManagement);
    _decision = _pick(_decisionModes, widget.brain.decisionStrategy);
    _response = _pick(_responseStyles, widget.brain.responseStyle);
    _errorHandling = _pick(_errorModes, widget.brain.errorHandling);
    _delegation = _pick(_delegationModes, widget.brain.delegationStrategy);
    _scheduleMode = _pick(_scheduleModes, widget.brain.scheduleMode);
    _scheduleExpr = TextEditingController(text: widget.brain.scheduleExpression);
  }

  @override
  void dispose() {
    _scheduleExpr.dispose();
    super.dispose();
  }

  String _pick(List<String> options, String value) =>
      options.contains(value) ? value : options.first;

  Widget _drop(
    String label,
    String value,
    List<String> items,
    ValueChanged<String> onChanged,
  ) {
    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: value,
      dropdownColor: AnticColors.obsidian,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final item in items) DropdownMenuItem(value: item, child: Text(item)),
      ],
      onChanged: (v) {
        if (v != null) {
          setState(() {
            onChanged(v);
            _dirty = true;
          });
        }
      },
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.onSave(
        widget.brain.copyWith(
          planningBehavior: _planning,
          taskDecomposition: _decomp,
          contextManagement: _context,
          decisionStrategy: _decision,
          responseStyle: _response,
          errorHandling: _errorHandling,
          delegationStrategy: _delegation,
          scheduleMode: _scheduleMode,
          scheduleExpression: _scheduleExpr.text.trim(),
        ),
      );
      if (mounted) setState(() => _dirty = false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AgentConfigHeader(
          title: 'Brain & Execution Strategy',
          subtitle:
              'Execution preferences injected into prompts and error handling. Model-native reasoning effort is selected directly in Chat.',
        ),
        _drop('Planning behavior', _planning, _planningModes, (v) => _planning = v),
        const SizedBox(height: Gap.sm),
        _drop('Task decomposition', _decomp, _decompModes, (v) => _decomp = v),
        const SizedBox(height: Gap.sm),
        _drop('Context management', _context, _contextModes, (v) => _context = v),
        const SizedBox(height: Gap.sm),
        _drop('Decision strategy', _decision, _decisionModes, (v) => _decision = v),
        const SizedBox(height: Gap.sm),
        _drop('Response & output style', _response, _responseStyles, (v) => _response = v),
        const SizedBox(height: Gap.sm),
        _drop('Error handling & recovery', _errorHandling, _errorModes, (v) => _errorHandling = v),
        const SizedBox(height: Gap.sm),
        _drop('Delegation strategy', _delegation, _delegationModes, (v) => _delegation = v),
        const SizedBox(height: Gap.lg),
        const Divider(height: 1),
        const SizedBox(height: Gap.md),
        const AgentConfigHeader(
          title: 'Scheduling & Activation Triggers',
          subtitle:
              'Manual execution is live. Scheduled and event triggers save preferences for the upcoming background runner.',
        ),
        _drop('Activation mode', _scheduleMode, _scheduleModes, (v) => _scheduleMode = v),
        if (_scheduleMode != 'Manual') ...[
          const SizedBox(height: Gap.sm),
          TextField(
            controller: _scheduleExpr,
            onChanged: (_) => setState(() => _dirty = true),
            decoration: InputDecoration(
              labelText: _scheduleMode.startsWith('Scheduled')
                  ? 'Cron expression (e.g. 0 9 * * 1-5)'
                  : 'Event trigger name',
              helperText:
                  'Stored in workspace config; background execution runner is not yet enabled.',
            ),
          ),
        ],
        const SizedBox(height: Gap.md),
        AnticButton(
          label: _dirty ? 'Save Brain Configuration' : 'Save Brain',
          busy: _saving,
          onPressed: _save,
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 4. MEMORY SECTION (Working / Short-Term / Long-Term + Search + Policies)
// ─────────────────────────────────────────────────────────────────────────────

class AgentMemorySection extends StatefulWidget {
  const AgentMemorySection({
    super.key,
    required this.agentId,
    required this.brain,
    required this.items,
    required this.onSaveItem,
    required this.onDeleteItem,
    required this.onSavePolicy,
  });

  final String agentId;
  final AgentBrain brain;
  final List<AgentMemoryItem> items;
  final Future<void> Function(AgentMemoryItem item) onSaveItem;
  final Future<void> Function(String id) onDeleteItem;
  final Future<void> Function({
    required String retrievalMode,
    required String retentionPolicy,
  }) onSavePolicy;

  @override
  State<AgentMemorySection> createState() => _AgentMemorySectionState();
}

class _AgentMemorySectionState extends State<AgentMemorySection> {
  static const _uuid = Uuid();
  static const _retrievalModes = [
    'Recent + Relevant',
    'Recent Only',
    'Explicit Only',
    'Disabled',
  ];
  static const _retentionPolicies = [
    'Unlimited',
    'Last 30 days',
    'Last 90 days',
    'Session only (Working)',
  ];

  MemoryTier? _tierFilter;
  final _searchCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _contentCtrl = TextEditingController();
  MemoryTier _newTier = MemoryTier.longTerm;
  String? _editingId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitMemory() async {
    final title = _titleCtrl.text.trim();
    final content = _contentCtrl.text.trim();
    if (title.isEmpty || content.isEmpty) return;
    final now = DateTime.now();
    final existing = _editingId == null
        ? null
        : widget.items.where((m) => m.id == _editingId).firstOrNull;
    await widget.onSaveItem(
      AgentMemoryItem(
        id: existing?.id ?? _uuid.v4(),
        agentId: widget.agentId,
        title: title,
        content: content,
        category: existing?.category ?? 'Fact',
        tier: _newTier,
        source: existing?.source ?? 'Explicit',
        createdAt: existing?.createdAt ?? now,
        updatedAt: existing != null ? now : null,
      ),
    );
    _titleCtrl.clear();
    _contentCtrl.clear();
    if (mounted) setState(() => _editingId = null);
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = widget.items.where((m) {
      if (_tierFilter != null && m.tier != _tierFilter) return false;
      if (q.isNotEmpty &&
          !m.title.toLowerCase().contains(q) &&
          !m.content.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList(growable: false);

    final retrieval = _retrievalModes.contains(widget.brain.memoryRetrievalMode)
        ? widget.brain.memoryRetrievalMode
        : _retrievalModes.first;
    final retention =
        _retentionPolicies.contains(widget.brain.memoryRetentionPolicy)
        ? widget.brain.memoryRetentionPolicy
        : _retentionPolicies.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AgentConfigHeader(
          title: 'Agent Memory',
          subtitle:
              'Private to this agent. Organized into Working, Short-Term, and Long-Term memory.',
        ),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: retrieval,
                dropdownColor: AnticColors.obsidian,
                decoration: const InputDecoration(labelText: 'Retrieval'),
                items: [
                  for (final r in _retrievalModes)
                    DropdownMenuItem(value: r, child: Text(r)),
                ],
                onChanged: (v) {
                  if (v != null) {
                    widget.onSavePolicy(
                      retrievalMode: v,
                      retentionPolicy: retention,
                    );
                  }
                },
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: retention,
                dropdownColor: AnticColors.obsidian,
                decoration: const InputDecoration(labelText: 'Retention'),
                items: [
                  for (final p in _retentionPolicies)
                    DropdownMenuItem(value: p, child: Text(p)),
                ],
                onChanged: (v) {
                  if (v != null) {
                    widget.onSavePolicy(
                      retrievalMode: retrieval,
                      retentionPolicy: v,
                    );
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: Gap.md),
        // Add / Edit form
        Container(
          padding: const EdgeInsets.all(Gap.sm),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: AnticColors.surfaceInput,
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
                      controller: _titleCtrl,
                      decoration: InputDecoration(
                        labelText: _editingId == null
                            ? 'Memory title'
                            : 'Edit memory title',
                      ),
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: DropdownButtonFormField<MemoryTier>(
                      isExpanded: true,
                      initialValue: _newTier,
                      dropdownColor: AnticColors.obsidian,
                      decoration: const InputDecoration(labelText: 'Tier'),
                      items: [
                        for (final t in MemoryTier.values)
                          DropdownMenuItem(value: t, child: Text(t.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _newTier = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.xs),
              TextField(
                controller: _contentCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Content'),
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
                          _titleCtrl.clear();
                          _contentCtrl.clear();
                          setState(() => _editingId = null);
                        },
                      ),
                    ),
                  Expanded(
                    child: AnticButton(
                      label: _editingId == null ? 'Add Memory' : 'Update Memory',
                      variant: AnticButtonVariant.outline,
                      onPressed: _submitMemory,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),
        // Filter chips + search
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _FilterPill(
              label: 'All (${widget.items.length})',
              selected: _tierFilter == null,
              onTap: () => setState(() => _tierFilter = null),
            ),
            for (final t in MemoryTier.values)
              _FilterPill(
                label:
                    '${t.label} (${widget.items.where((m) => m.tier == t).length})',
                selected: _tierFilter == t,
                onTap: () => setState(() => _tierFilter = t),
              ),
          ],
        ),
        const SizedBox(height: Gap.xs),
        TextField(
          controller: _searchCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'Search memories…',
            prefixIcon: Icon(Icons.search_rounded, size: 16),
          ),
        ),
        const SizedBox(height: Gap.sm),
        if (filtered.isEmpty)
          Text(
            'No memory records match.',
            style: TextStyle(fontSize: 12, color: AnticColors.textMuted),
          )
        else
          for (final m in filtered)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AnticColors.surfaceInput,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AnticColors.hairline),
              ),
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
                                m.title,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            _TagChip(label: m.tier.label),
                            const SizedBox(width: 4),
                            _TagChip(label: m.source, muted: true),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          m.content,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AnticColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit memory',
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 15,
                      color: AnticColors.textSecondary,
                    ),
                    onPressed: () => setState(() {
                      _editingId = m.id;
                      _titleCtrl.text = m.title;
                      _contentCtrl.text = m.content;
                      _newTier = m.tier;
                    }),
                  ),
                  IconButton(
                    tooltip: 'Delete memory',
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 15,
                      color: AnticColors.danger,
                    ),
                    onPressed: () => widget.onDeleteItem(m.id),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 5. MODELS SECTION (Primary, Fallback, Parameters, Tool-Calling, Live Test)
// ─────────────────────────────────────────────────────────────────────────────

class AgentModelsSection extends StatefulWidget {
  const AgentModelsSection({
    super.key,
    required this.brain,
    required this.registeredModels,
    required this.providers,
    required this.onSaveBrain,
    required this.onTestModel,
    this.onOpenModelsHub,
  });

  final AgentBrain brain;
  final List<WorkspaceModel> registeredModels;
  final List<ProviderConnection> providers;
  final Future<void> Function(AgentBrain next) onSaveBrain;
  final Future<String> Function(WorkspaceModel model) onTestModel;
  final VoidCallback? onOpenModelsHub;

  @override
  State<AgentModelsSection> createState() => _AgentModelsSectionState();
}

class _AgentModelsSectionState extends State<AgentModelsSection> {
  late double _temp;
  late double _topP;
  late int _maxTokens;
  late bool _toolCalling;
  bool _testing = false;
  String? _testResult;
  bool _testError = false;

  @override
  void initState() {
    super.initState();
    _temp = widget.brain.temperature;
    _topP = widget.brain.topP;
    _maxTokens = widget.brain.maxTokens;
    _toolCalling = widget.brain.toolCallingEnabled;
  }

  WorkspaceModel? _resolveSelected(String? modelId, String fallbackName) {
    if (modelId != null) {
      final byId = widget.registeredModels
          .where((m) => m.id == modelId)
          .firstOrNull;
      if (byId != null) return byId;
    }
    if (fallbackName.isNotEmpty) {
      return widget.registeredModels
          .where(
            (m) =>
                m.modelIdentifier == fallbackName || m.name == fallbackName,
          )
          .firstOrNull;
    }
    return null;
  }

  ProviderKind? _providerKindOf(WorkspaceModel m) {
    if (m.providerConnectionId == null) return null;
    return widget.providers
        .where((p) => p.id == m.providerConnectionId)
        .firstOrNull
        ?.kind;
  }

  @override
  Widget build(BuildContext context) {
    final primary = _resolveSelected(
      widget.brain.primaryModelId,
      widget.brain.modelName,
    );
    final fallback = _resolveSelected(
      widget.brain.fallbackModelId,
      widget.brain.fallbackModel,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AgentConfigHeader(
          title: 'Model Assignment & Parameters',
          subtitle:
              'References models registered in the workspace Model Hub. Provider keys stay in Models → Providers.',
          trailing: widget.onOpenModelsHub != null
              ? AnticButton(
                  label: 'Models Hub',
                  icon: Icons.hub_outlined,
                  variant: AnticButtonVariant.outline,
                  onPressed: widget.onOpenModelsHub,
                )
              : null,
        ),
        if (widget.registeredModels.isEmpty)
          Container(
            padding: const EdgeInsets.all(Gap.md),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: AnticColors.surfaceInput,
              border: Border.all(color: AnticColors.hairline),
            ),
            child: Text(
              'No models registered in this workspace yet. Open Models → Providers to connect an API or download a local model.',
              style: TextStyle(fontSize: 12, color: AnticColors.textSecondary),
            ),
          )
        else ...[
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: primary?.id,
            dropdownColor: AnticColors.obsidian,
            decoration: const InputDecoration(labelText: 'Primary model'),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Unassigned'),
              ),
              for (final m in widget.registeredModels)
                DropdownMenuItem<String?>(
                  value: m.id,
                  child: Row(
                    children: [
                      if (_providerKindOf(m) != null) ...[
                        ProviderLogo(kind: _providerKindOf(m)!, size: 15),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          '${m.name} · ${m.category.label}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            onChanged: (id) {
              final m = widget.registeredModels
                  .where((x) => x.id == id)
                  .firstOrNull;
              widget.onSaveBrain(
                widget.brain.copyWith(
                  primaryModelId: () => m?.id,
                  modelName: m?.modelIdentifier ?? '',
                  provider: m?.source.label ?? '',
                  isLocalModel:
                      m != null && m.category != ModelCategory.remoteApi,
                ),
              );
            },
          ),
          const SizedBox(height: Gap.sm),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: fallback?.id,
            dropdownColor: AnticColors.obsidian,
            decoration: const InputDecoration(
              labelText: 'Fallback model (optional)',
            ),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('None')),
              for (final m in widget.registeredModels)
                DropdownMenuItem<String?>(
                  value: m.id,
                  child: Text(
                    '${m.name} · ${m.category.label}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) {
              final m = widget.registeredModels
                  .where((x) => x.id == id)
                  .firstOrNull;
              widget.onSaveBrain(
                widget.brain.copyWith(
                  fallbackModelId: () => m?.id,
                  fallbackModel: m?.modelIdentifier ?? '',
                ),
              );
            },
          ),
        ],
        const SizedBox(height: Gap.md),
        Row(
          children: [
            Text(
              'Temperature: ${_temp.toStringAsFixed(2)}',
              style: TextStyle(fontSize: 12, color: AnticColors.textSecondary),
            ),
            const Spacer(),
            Text(
              'Top-p: ${_topP.toStringAsFixed(2)}',
              style: TextStyle(fontSize: 12, color: AnticColors.textSecondary),
            ),
          ],
        ),
        Slider(
          value: _temp.clamp(0.0, 2.0),
          min: 0.0,
          max: 2.0,
          divisions: 20,
          onChanged: (v) => setState(() => _temp = v),
        ),
        Slider(
          value: _topP.clamp(0.1, 1.0),
          min: 0.1,
          max: 1.0,
          divisions: 9,
          onChanged: (v) => setState(() => _topP = v),
        ),
        const SizedBox(height: Gap.xs),
        DropdownButtonFormField<int>(
          isExpanded: true,
          initialValue: [1024, 2048, 4096, 8192, 16384, 32768].contains(_maxTokens)
              ? _maxTokens
              : 4096,
          dropdownColor: AnticColors.obsidian,
          decoration: const InputDecoration(labelText: 'Max output tokens'),
          items: const [
            DropdownMenuItem(value: 1024, child: Text('1,024')),
            DropdownMenuItem(value: 2048, child: Text('2,048')),
            DropdownMenuItem(value: 4096, child: Text('4,096')),
            DropdownMenuItem(value: 8192, child: Text('8,192')),
            DropdownMenuItem(value: 16384, child: Text('16,384')),
            DropdownMenuItem(value: 32768, child: Text('32,768')),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _maxTokens = v);
          },
        ),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Enable tool calling',
            style: TextStyle(fontSize: 12.5),
          ),
          subtitle: const Text(
            'Allow the model to request enabled tools (still subject to Permissions).',
            style: TextStyle(fontSize: 11),
          ),
          value: _toolCalling,
          onChanged: (v) => setState(() => _toolCalling = v),
        ),
        const SizedBox(height: Gap.sm),
        Row(
          children: [
            Expanded(
              child: AnticButton(
                label: 'Save Parameters',
                onPressed: () => widget.onSaveBrain(
                  widget.brain.copyWith(
                    temperature: _temp,
                    topP: _topP,
                    maxTokens: _maxTokens,
                    toolCallingEnabled: _toolCalling,
                  ),
                ),
              ),
            ),
            if (primary != null) ...[
              const SizedBox(width: Gap.sm),
              AnticButton(
                label: 'Test Model',
                icon: Icons.bolt_rounded,
                variant: AnticButtonVariant.outline,
                busy: _testing,
                onPressed: () async {
                  setState(() {
                    _testing = true;
                    _testResult = null;
                    _testError = false;
                  });
                  try {
                    final reply = await widget.onTestModel(primary);
                    if (mounted) {
                      setState(() {
                        _testResult = reply;
                        _testError = false;
                      });
                    }
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        _testResult = e.toString().replaceFirst('Exception: ', '');
                        _testError = true;
                      });
                    }
                  } finally {
                    if (mounted) setState(() => _testing = false);
                  }
                },
              ),
            ],
          ],
        ),
        if (_testResult != null) ...[
          const SizedBox(height: Gap.sm),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: (_testError ? AnticColors.danger : AnticColors.emerald)
                  .withValues(alpha: 0.10),
              border: Border.all(
                color: (_testError ? AnticColors.danger : AnticColors.emerald)
                    .withValues(alpha: 0.45),
              ),
            ),
            child: Text(
              _testResult!,
              style: TextStyle(
                fontSize: 11.5,
                color: _testError ? AnticColors.danger : AnticColors.textPrimary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 10. PERMISSIONS SECTION (4 Enforced Groups)
// ─────────────────────────────────────────────────────────────────────────────

class AgentPermissionsSection extends StatelessWidget {
  const AgentPermissionsSection({
    super.key,
    required this.permissions,
    required this.onSave,
  });

  final AgentPermissions permissions;
  final Future<void> Function(AgentPermissions next) onSave;

  Widget _group(String title, List<Widget> children) {
    return Container(
      margin: const EdgeInsets.only(bottom: Gap.sm),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: AnticColors.surfaceInput,
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AnticColors.emerald,
            ),
          ),
          const SizedBox(height: 2),
          ...children,
        ],
      ),
    );
  }

  Widget _toggle(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return SwitchListTile.adaptive(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: const TextStyle(fontSize: 12.5)),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 10.5, color: AnticColors.textMuted),
      ),
      value: value,
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = permissions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AgentConfigHeader(
          title: 'Permissions & Enforcement',
          subtitle:
              'Enforced at execution time before chat, delegation, or resource calls run.',
        ),
        _group('Agent Communication', [
          _toggle(
            'Communicate with peer agents',
            'Allow sending and receiving inter-agent messages.',
            p.canCommunicate,
            (v) => onSave(p.copyWith(canCommunicate: v)),
          ),
          _toggle(
            'Delegate tasks to child agents',
            'Required to delegate prompts down the hierarchy.',
            p.canDelegate,
            (v) => onSave(p.copyWith(canDelegate: v)),
          ),
          _toggle(
            'Allow inbound invocation',
            'Let parent or peer agents invoke this agent.',
            p.allowInboundInvocation,
            (v) => onSave(p.copyWith(allowInboundInvocation: v)),
          ),
          _toggle(
            'Restrict to direct hierarchy',
            'Limit communication strictly to parent and direct children.',
            p.restrictToHierarchy,
            (v) => onSave(p.copyWith(restrictToHierarchy: v)),
          ),
        ]),
        _group('Resource Access', [
          _toggle(
            'Read agent knowledge & files',
            'Allow reading attached agent knowledge sources.',
            p.readKnowledge,
            (v) => onSave(p.copyWith(readKnowledge: v)),
          ),
          _toggle(
            'Access shared workspace knowledge',
            'Allow reading explicitly shared workspace files.',
            p.accessSharedKnowledge,
            (v) => onSave(p.copyWith(accessSharedKnowledge: v)),
          ),
          _toggle(
            'Access persistent memory',
            'Allow retrieving and writing agent memory records.',
            p.accessMemory,
            (v) => onSave(p.copyWith(accessMemory: v)),
          ),
          _toggle(
            'Write workspace files',
            'Permit modifying files inside the workspace directory.',
            p.writeWorkspaceFiles,
            (v) => onSave(p.copyWith(writeWorkspaceFiles: v)),
          ),
          _toggle(
            'External network access',
            'Permit outbound HTTP/API calls beyond model providers.',
            p.allowExternalNetwork,
            (v) => onSave(p.copyWith(allowExternalNetwork: v)),
          ),
        ]),
        _group('Tool Permissions', [
          _toggle(
            'Execute assigned tools',
            'Master switch for all assigned tool invocations.',
            p.executeTools,
            (v) => onSave(p.copyWith(executeTools: v)),
          ),
          _toggle(
            'Permit write tool operations',
            'Allow tools that mutate state or files.',
            p.allowToolWrite,
            (v) => onSave(p.copyWith(allowToolWrite: v)),
          ),
          _toggle(
            'Permit destructive / delete operations',
            'Allow tools that delete records or files.',
            p.allowToolDelete,
            (v) => onSave(p.copyWith(allowToolDelete: v)),
          ),
        ]),
        _group('Execution Permissions', [
          _toggle(
            'Manual execution (Chat)',
            'Allow users to invoke this agent directly in Chat.',
            p.allowManualExecution,
            (v) => onSave(p.copyWith(allowManualExecution: v)),
          ),
          _toggle(
            'Scheduled execution',
            'Permit recurring scheduled invocations when runner is active.',
            p.allowScheduledExecution,
            (v) => onSave(p.copyWith(allowScheduledExecution: v)),
          ),
          _toggle(
            'Event-triggered execution',
            'Permit automated event-driven activations.',
            p.allowEventExecution,
            (v) => onSave(p.copyWith(allowEventExecution: v)),
          ),
        ]),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 11. ACTIVITY & EXECUTION HISTORY SECTION
// ─────────────────────────────────────────────────────────────────────────────

class AgentActivitySection extends StatefulWidget {
  const AgentActivitySection({
    super.key,
    required this.logs,
    required this.allAgents,
  });

  final List<AgentExecutionLog> logs;
  final List<AgentEntity> allAgents;

  @override
  State<AgentActivitySection> createState() => _AgentActivitySectionState();
}

class _AgentActivitySectionState extends State<AgentActivitySection> {
  ExecutionType? _typeFilter;
  ExecutionStatus? _statusFilter;
  String? _expandedId;

  String _formatTime(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}:${dt.second.toString().padLeft(2, '0')}';

  List<String> _parseEvents(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toList(growable: false);
      }
    } catch (_) {}
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.logs.where((log) {
      if (_typeFilter != null && log.executionType != _typeFilter) return false;
      if (_statusFilter != null && log.status != _statusFilter) return false;
      return true;
    }).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AgentConfigHeader(
          title: 'Activity & Execution History',
          subtitle:
              'Operational trace of chats, delegations, model calls, and permission blocks.',
        ),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            _FilterPill(
              label: 'All Types',
              selected: _typeFilter == null,
              onTap: () => setState(() => _typeFilter = null),
            ),
            for (final t in ExecutionType.values)
              _FilterPill(
                label: t.label,
                selected: _typeFilter == t,
                onTap: () => setState(() => _typeFilter = t),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            _FilterPill(
              label: 'Any Status',
              selected: _statusFilter == null,
              onTap: () => setState(() => _statusFilter = null),
            ),
            for (final s in ExecutionStatus.values)
              _FilterPill(
                label: s.label,
                selected: _statusFilter == s,
                onTap: () => setState(() => _statusFilter = s),
              ),
          ],
        ),
        const SizedBox(height: Gap.sm),
        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(Gap.md),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: AnticColors.surfaceInput,
              border: Border.all(color: AnticColors.hairline),
            ),
            child: Text(
              'No execution records yet. Send a chat message, test a model, or delegate a task to record activity.',
              style: TextStyle(fontSize: 12, color: AnticColors.textMuted),
            ),
          )
        else
          for (final log in filtered) _buildLogTile(log),
      ],
    );
  }

  Widget _buildLogTile(AgentExecutionLog log) {
    final expanded = _expandedId == log.id;
    final statusColor = switch (log.status) {
      ExecutionStatus.completed => AnticColors.emerald,
      ExecutionStatus.running => AnticColors.softEmerald,
      ExecutionStatus.failed => AnticColors.danger,
      ExecutionStatus.blocked => AnticColors.heritageGold,
    };
    final peerName = log.peerAgentId == null
        ? null
        : widget.allAgents
            .where((a) => a.id == log.peerAgentId)
            .firstOrNull
            ?.name;
    final events = _parseEvents(log.eventsJson);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: expanded
              ? statusColor.withValues(alpha: 0.5)
              : AnticColors.hairline,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _expandedId = expanded ? null : log.id),
        child: Padding(
          padding: const EdgeInsets.all(10),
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
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      log.summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _formatTime(log.startedAt),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AnticColors.textMuted,
                    ),
                  ),
                  if (log.durationMs != null) ...[
                    const SizedBox(width: 6),
                    Text(
                      '${log.durationMs}ms',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 5,
                runSpacing: 4,
                children: [
                  _TagChip(label: log.executionType.label),
                  _TagChip(label: log.status.label, color: statusColor),
                  if (log.modelRef != null && log.modelRef!.isNotEmpty)
                    _TagChip(label: log.modelRef!, muted: true),
                  if (peerName != null)
                    _TagChip(label: 'Peer: $peerName', muted: true),
                ],
              ),
              if (expanded) ...[
                const SizedBox(height: 8),
                const Divider(height: 1),
                const SizedBox(height: 6),
                if (log.errorDetail != null && log.errorDetail!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      log.errorDetail!,
                      style: TextStyle(fontSize: 11.5, color: AnticColors.danger),
                    ),
                  ),
                for (final ev in events)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      '• $ev',
                      style: TextStyle(
                        fontSize: 11,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AnticRadii.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AnticRadii.pill),
          color: selected
              ? AnticColors.emerald.withValues(alpha: 0.14)
              : Colors.transparent,
          border: Border.all(
            color: selected ? AnticColors.emeraldLine : AnticColors.hairline,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? AnticColors.emerald : AnticColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.label, this.muted = false, this.color});

  final String label;
  final bool muted;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? (muted ? AnticColors.textMuted : AnticColors.emerald);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AnticRadii.pill),
        border: Border.all(color: c.withValues(alpha: 0.4)),
      ),
      child: Text(label, style: TextStyle(fontSize: 9.5, color: c)),
    );
  }
}
