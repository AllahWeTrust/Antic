import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../application/agent/agent_execution_layer.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/antic_rich_text_editor.dart';
import '../../../core/widgets/antic_undo_redo.dart';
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
  void didUpdateWidget(covariant AgentSoulSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final agentChanged = oldWidget.soul.agentId != widget.soul.agentId;
    if (agentChanged ||
        (!_dirty &&
            (oldWidget.soul.purpose != widget.soul.purpose ||
                oldWidget.soul.personality != widget.soul.personality ||
                oldWidget.soul.systemInstructions !=
                    widget.soul.systemInstructions ||
                oldWidget.soul.behavioralPrinciples !=
                    widget.soul.behavioralPrinciples ||
                oldWidget.soul.constraints != widget.soul.constraints))) {
      _purpose.text = widget.soul.purpose;
      _personality.text = widget.soul.personality;
      _instructions.text = widget.soul.systemInstructions;
      _principles.text = widget.soul.behavioralPrinciples;
      _constraints.text = widget.soul.constraints;
      if (agentChanged) _dirty = false;
    }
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
        AnticRichTextEditor(
          controller: _purpose,
          label: 'Purpose',
          hintText: 'Why this agent exists and what it is responsible for…',
          minLines: 3,
          maxLines: 10,
          onChanged: (_) => _markDirty(),
        ),
        const SizedBox(height: Gap.sm),
        AnticRichTextEditor(
          controller: _personality,
          label: 'Personality & Communication Style',
          hintText: 'Tone, temperament, and interaction style…',
          minLines: 3,
          maxLines: 10,
          onChanged: (_) => _markDirty(),
        ),
        const SizedBox(height: Gap.sm),
        AnticRichTextEditor(
          controller: _instructions,
          label: 'System Instructions',
          hintText: 'Persistent instructions prepended to every invocation…',
          minLines: 7,
          maxLines: 18,
          onChanged: (_) => _markDirty(),
        ),
        const SizedBox(height: Gap.sm),
        AnticRichTextEditor(
          controller: _principles,
          label: 'Behavioral Principles',
          hintText: 'Priorities, decision rules, and quality standards…',
          minLines: 4,
          maxLines: 12,
          onChanged: (_) => _markDirty(),
        ),
        const SizedBox(height: Gap.sm),
        AnticRichTextEditor(
          controller: _constraints,
          label: 'Constraints & Boundaries',
          hintText: 'Topics, actions, or outputs this agent must avoid…',
          minLines: 4,
          maxLines: 12,
          onChanged: (_) => _markDirty(),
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
    this.registeredModels = const [],
    this.providers = const [],
    this.canDelegatePermission = true,
    this.onOpenModels,
  });

  final AgentBrain brain;
  final Future<void> Function(AgentBrain brain) onSave;
  final List<WorkspaceModel> registeredModels;
  final List<ProviderConnection> providers;
  final bool canDelegatePermission;
  final VoidCallback? onOpenModels;

  @override
  State<AgentBrainSection> createState() => _AgentBrainSectionState();
}

class _AgentBrainSectionState extends State<AgentBrainSection> {
  static const _autonomyModes = ['Assistive', 'Adaptive', 'Autonomous'];
  static const _delegationModes = [
    'Disabled',
    'Ask before delegating',
    'Automatic',
  ];
  static const _planningModes = [
    'Adaptive',
    'Direct',
    'Outline-first',
    'Step-by-step',
  ];
  static const _decompModes = [
    'Automatic',
    'Single-step',
    'Subtask list',
    'Recursive',
  ];
  static const _contextModes = [
    'Adaptive',
    'Summary + recent',
    'Sliding window',
    'Full thread',
  ];
  static const _decisionModes = [
    'Adaptive',
    'Deterministic',
    'Exploratory',
    'Conservative',
  ];
  static const _responseStyles = [
    'Match Soul',
    'Concise',
    'Structured',
    'Detailed',
  ];
  static const _errorModes = [
    'Retry + Fallback',
    'Retry once',
    'Fallback model',
    'Surface error',
  ];

  late String? _selectedModelId;
  late String _autonomy;
  late String _delegation;
  late String _planning;
  late String _decomp;
  late String _context;
  late String _decision;
  late String _response;
  late String _errorHandling;
  bool _showAdvanced = false;
  bool _dirty = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _syncFromWidget();
  }

  @override
  void didUpdateWidget(covariant AgentBrainSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final agentChanged = oldWidget.brain.agentId != widget.brain.agentId;
    if (agentChanged ||
        (!_dirty &&
            (oldWidget.brain != widget.brain ||
                oldWidget.registeredModels.length !=
                    widget.registeredModels.length))) {
      _syncFromWidget();
      if (agentChanged) _dirty = false;
    }
  }

  void _syncFromWidget() {
    final matched = (widget.brain.primaryModelId != null
            ? widget.registeredModels
                .where((m) => m.id == widget.brain.primaryModelId)
                .firstOrNull
            : null) ??
        widget.registeredModels
            .where(
              (m) =>
                  m.modelIdentifier == widget.brain.modelName ||
                  m.name == widget.brain.modelName,
            )
            .firstOrNull;
    _selectedModelId = matched?.id;
    _autonomy = _pick(_autonomyModes, widget.brain.autonomyLevel);
    _delegation = AgentExecutionLayer.normalizeDelegationMode(
      widget.brain.delegationStrategy,
    );
    _planning = _pick(_planningModes, widget.brain.planningBehavior);
    _decomp = _pick(_decompModes, widget.brain.taskDecomposition);
    _context = _pick(_contextModes, widget.brain.contextManagement);
    _decision = _pick(_decisionModes, widget.brain.decisionStrategy);
    _response = _pick(_responseStyles, widget.brain.responseStyle);
    _errorHandling = _pick(_errorModes, widget.brain.errorHandling);
  }

  String _pick(List<String> options, String value) =>
      options.contains(value) ? value : options.first;

  ProviderConnection? _providerFor(WorkspaceModel m) =>
      m.providerConnectionId == null
          ? null
          : widget.providers
              .where((p) => p.id == m.providerConnectionId)
              .firstOrNull;

  Widget _drop(
    String label,
    String value,
    List<String> items,
    ValueChanged<String> onChanged, {
    String? helperText,
    Map<String, String>? optionTooltips,
    Key? fieldKey,
  }) {
    final activeTip = optionTooltips?[value] ?? helperText;
    final dropdown = DropdownButtonFormField<String>(
      key: ValueKey('${fieldKey ?? label}-$value'),
      isExpanded: true,
      initialValue: value,
      dropdownColor: AnticColors.obsidian,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: activeTip == null
            ? null
            : Tooltip(
                message: activeTip,
                waitDuration: const Duration(milliseconds: 220),
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 15,
                    color: AnticColors.textMuted,
                  ),
                ),
              ),
        suffixIconConstraints: const BoxConstraints(
          minWidth: 28,
          minHeight: 28,
        ),
      ),
      items: [
        for (final item in items)
          DropdownMenuItem(
            value: item,
            child: optionTooltips?[item] != null
                ? Tooltip(
                    message: optionTooltips![item]!,
                    waitDuration: const Duration(milliseconds: 220),
                    child: Text(item, overflow: TextOverflow.ellipsis),
                  )
                : Text(item, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v != null && v != value) {
          final prev = value;
          setState(() {
            onChanged(v);
            _dirty = true;
          });
          AnticParamUndoManager.instance.record(
            AnticUndoableAction(
              label: label,
              undo: () {
                if (!mounted) return;
                setState(() {
                  onChanged(prev);
                  _dirty = true;
                });
              },
              redo: () {
                if (!mounted) return;
                setState(() {
                  onChanged(v);
                  _dirty = true;
                });
              },
            ),
          );
        }
      },
    );
    if (fieldKey != null) {
      return KeyedSubtree(key: fieldKey, child: dropdown);
    }
    return dropdown;
  }

  Widget _optionCard({
    required Key cardKey,
    required String title,
    required String description,
    required bool selected,
    required VoidCallback onTap,
    String? badge,
  }) {
    return InkWell(
      key: cardKey,
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: selected
              ? AnticColors.emerald.withValues(alpha: 0.12)
              : AnticColors.surfaceInput,
          border: Border.all(
            color: selected ? AnticColors.emerald : AnticColors.hairline,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                size: 16,
                color: selected ? AnticColors.emerald : AnticColors.textMuted,
              ),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? AnticColors.emerald
                              : AnticColors.textPrimary,
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              AnticRadii.pill,
                            ),
                            color: AnticColors.emerald.withValues(alpha: 0.16),
                            border: Border.all(
                              color: AnticColors.emerald.withValues(
                                alpha: 0.45,
                              ),
                            ),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              color: AnticColors.emerald,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 11.2,
                      color: AnticColors.textSecondary,
                      height: 1.35,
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

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.onSave(
        widget.brain.copyWith(
          autonomyLevel: _autonomy,
          delegationStrategy: _delegation,
          planningBehavior: _planning,
          taskDecomposition: _decomp,
          contextManagement: _context,
          decisionStrategy: _decision,
          responseStyle: _response,
          errorHandling: _errorHandling,
        ),
      );
      if (mounted) setState(() => _dirty = false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeModel = _selectedModelId == null
        ? null
        : widget.registeredModels
            .where((m) => m.id == _selectedModelId)
            .firstOrNull;
    final activeProv = activeModel == null ? null : _providerFor(activeModel);
    final displayModelName = activeModel?.name ??
        (widget.brain.modelName.isNotEmpty
            ? widget.brain.modelName
            : 'No model assigned');
    final providerKind = activeProv?.kind ??
        (activeModel?.format == ModelFormat.ollamaBlob
            ? ProviderKind.ollama
            : ProviderKind.openaiCompatible);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AgentConfigHeader(
          title: 'Brain & Execution Strategy',
          subtitle:
              'Configure autonomy, delegation, and execution policies. Model selection lives in Models.',
        ),

        // ── 1. Read-only Reasoning Model Indicator (links to Models) ────────
        Container(
          key: const ValueKey('brain-reasoning-model'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AnticColors.surfaceInput,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AnticColors.hairline),
          ),
          child: Row(
            children: [
              ProviderLogo(kind: providerKind, size: 16),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reasoning model',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AnticColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      activeProv != null
                          ? '$displayModelName  ·  ${activeProv.name}'
                          : displayModelName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.onOpenModels != null)
                TextButton.icon(
                  onPressed: widget.onOpenModels,
                  style: TextButton.styleFrom(
                    foregroundColor: AnticColors.emerald,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.tune_rounded, size: 14),
                  label: const Text(
                    'Change in Models',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Gap.md),

        // ── 2. Primary: Autonomy ─────────────────────────────────────────────
        Text(
          'Autonomy',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AnticColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        _optionCard(
          cardKey: const ValueKey('brain-autonomy-Assistive'),
          title: 'Assistive',
          description:
              'Answers directly and proposes a plan before multi-step edits or delegations. Best for tight human oversight.',
          selected: _autonomy == 'Assistive',
          onTap: () => setState(() {
            _autonomy = 'Assistive';
            _dirty = true;
          }),
        ),
        const SizedBox(height: 6),
        _optionCard(
          cardKey: const ValueKey('brain-autonomy-Adaptive'),
          title: 'Adaptive',
          badge: 'Recommended',
          description:
              'Handles simple requests directly and automatically plans, uses tools, and decomposes complex tasks.',
          selected: _autonomy == 'Adaptive',
          onTap: () => setState(() {
            _autonomy = 'Adaptive';
            _dirty = true;
          }),
        ),
        const SizedBox(height: 6),
        _optionCard(
          cardKey: const ValueKey('brain-autonomy-Autonomous'),
          title: 'Autonomous',
          description:
              'Pursues goals end-to-end across authorized tools and sub-agents with minimal interruption.',
          selected: _autonomy == 'Autonomous',
          onTap: () => setState(() {
            _autonomy = 'Autonomous';
            _dirty = true;
          }),
        ),
        const SizedBox(height: Gap.md),

        // ── 3. Primary: Delegation ───────────────────────────────────────────
        _drop(
          'Delegation',
          _delegation,
          _delegationModes,
          (v) => _delegation = v,
          fieldKey: const ValueKey('brain-delegation-primary'),
          optionTooltips: const {
            'Disabled': 'This agent cannot delegate tasks to subordinate agents.',
            'Automatic':
                'Automatically delegates subtasks to specialized child agents when authorized.',
            'Ask first':
                'Asks for your confirmation before delegating a subtask to a child agent.',
          },
        ),
        if (!widget.canDelegatePermission && _delegation != 'Disabled') ...[
          const SizedBox(height: 6),
          Text(
            'Note: Delegation is currently blocked by Permissions → "Delegate to sub-agents".',
            style: TextStyle(fontSize: 11, color: AnticColors.warning),
          ),
        ],
        const SizedBox(height: Gap.sm),

        // ── 4. Collapsed: Advanced Execution Policies ────────────────────────
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('brain-advanced-toggle'),
            onPressed: () => setState(() => _showAdvanced = !_showAdvanced),
            icon: Icon(
              _showAdvanced ? Icons.expand_less_rounded : Icons.tune_rounded,
              size: 15,
            ),
            label: Text(
              _showAdvanced
                  ? 'Hide Advanced Execution Policies'
                  : 'Advanced Execution Policies',
              style: const TextStyle(fontSize: 11.5),
            ),
          ),
        ),
        if (_showAdvanced) ...[
          const SizedBox(height: Gap.xs),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AnticColors.surfaceInput,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AnticColors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _drop(
                  'Planning behavior',
                  _planning,
                  _planningModes,
                  (v) => _planning = v,
                  fieldKey: const ValueKey('brain-adv-planning'),
                  optionTooltips: const {
                    'Adaptive': 'Plans complex tasks; answers simple questions directly.',
                    'Direct': 'Executes immediately without upfront planning.',
                    'Outline-first': 'Creates a concise plan before executing multi-step work.',
                    'Step-by-step': 'Plans and confirms each step sequentially.',
                  },
                ),
                const SizedBox(height: Gap.sm),
                _drop(
                  'Task decomposition',
                  _decomp,
                  _decompModes,
                  (v) => _decomp = v,
                  fieldKey: const ValueKey('brain-adv-decomposition'),
                  optionTooltips: const {
                    'Automatic': 'Splits multi-part tasks only when subtasks help.',
                    'Always split': 'Breaks every task into explicit subtasks.',
                    'Single pass': 'Handles tasks in one continuous pass.',
                  },
                ),
                const SizedBox(height: Gap.sm),
                _drop(
                  'Delegation strategy',
                  _delegation,
                  _delegationModes,
                  (v) => _delegation = v,
                  fieldKey: const ValueKey('brain-adv-delegation'),
                  optionTooltips: const {
                    'Automatic': 'Delegates to child specialists when appropriate.',
                    'Ask first': 'Confirms before delegating to child agents.',
                    'Disabled': 'Never delegates; handles all work directly.',
                  },
                ),
                const SizedBox(height: Gap.sm),
                _drop(
                  'Context management',
                  _context,
                  _contextModes,
                  (v) => _context = v,
                  fieldKey: const ValueKey('brain-adv-context'),
                  optionTooltips: const {
                    'Adaptive': 'Keeps goal intact and summarizes older turns near limits.',
                    'Full history': 'Sends full conversation history up to context cap.',
                    'Sliding window': 'Retains only the most recent turns.',
                  },
                ),
                const SizedBox(height: Gap.sm),
                _drop(
                  'Decision strategy',
                  _decision,
                  _decisionModes,
                  (v) => _decision = v,
                  fieldKey: const ValueKey('brain-adv-decision'),
                  optionTooltips: const {
                    'Adaptive': 'Balances consistency and exploration per task.',
                    'Conservative': 'Prefers safe, deterministic actions.',
                    'Exploratory': 'Explores multiple approaches before deciding.',
                  },
                ),
                const SizedBox(height: Gap.sm),
                _drop(
                  'Error handling & recovery',
                  _errorHandling,
                  _errorModes,
                  (v) => _errorHandling = v,
                  fieldKey: const ValueKey('brain-adv-error'),
                  optionTooltips: const {
                    'Retry + Fallback': 'Retries recoverable errors, then tries fallback model.',
                    'Retry once': 'Retries a failed call once before reporting.',
                    'Fail fast': 'Stops immediately and reports the error.',
                  },
                ),
                const SizedBox(height: Gap.sm),
                _drop(
                  'Response & output style',
                  _response,
                  _responseStyles,
                  (v) => _response = v,
                  fieldKey: const ValueKey('brain-adv-response'),
                  optionTooltips: const {
                    'Match Soul': 'Defers tone and verbosity to the agent\'s Soul.',
                    'Concise': 'Short, direct answers with minimal filler.',
                    'Detailed': 'Thorough explanations with full context.',
                    'Structured': 'Organized with headings, lists, and tables.',
                  },
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: Gap.md),
        AnticButton(
          key: const ValueKey('brain-save-btn'),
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
    'Relevant Only',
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
  void didUpdateWidget(covariant AgentMemorySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.agentId != widget.agentId) {
      _editingId = null;
      _titleCtrl.clear();
      _contentCtrl.clear();
    }
  }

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
                key: ValueKey('mem-retrieval-$retrieval'),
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
                key: ValueKey('mem-retention-$retention'),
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
              AnticRichTextEditor(
                controller: _contentCtrl,
                label: 'Memory Content',
                hintText: 'Write facts, preferences, or context to remember…',
                minLines: 4,
                maxLines: 12,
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
              label: 'All (${formatCompactCount(widget.items.length)})',
              selected: _tierFilter == null,
              onTap: () => setState(() => _tierFilter = null),
            ),
            for (final t in MemoryTier.values)
              _FilterPill(
                label:
                    '${t.label} (${formatCompactCount(widget.items.where((m) => m.tier == t).length)})',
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
            hintText: 'Search memories or test retrieval query…',
            prefixIcon: Icon(Icons.search_rounded, size: 16),
          ),
        ),
        if (_searchCtrl.text.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          () {
            final preview = AgentExecutionLayer.selectMemories(
              all: widget.items,
              queryText: _searchCtrl.text.trim(),
              mode: retrieval,
            );
            return Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AnticColors.emerald.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AnticColors.emerald.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                preview.isEmpty
                    ? 'Retrieval preview ($retrieval): no memories would be injected.'
                    : 'Retrieval preview ($retrieval): '
                        '${preview.map((r) => '${r.memory.title} [${r.reason}]').join(' · ')}',
                style: TextStyle(fontSize: 11, color: AnticColors.textPrimary),
              ),
            );
          }(),
        ],
        const SizedBox(height: Gap.sm),
        if (filtered.isEmpty)
          Text(
            'No memory records match.',
            style: TextStyle(fontSize: 12, color: AnticColors.textMuted),
          )
        else
          AnticBoundedListContainer(
            itemCount: filtered.length,
            estimatedItemHeight: 88.0,
            maxHeight: 420.0,
            itemBuilder: (context, idx) {
                final m = filtered[idx];
                return Container(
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
                );
              },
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

  @override
  void didUpdateWidget(covariant AgentModelsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.brain.temperature != widget.brain.temperature ||
        oldWidget.brain.topP != widget.brain.topP ||
        oldWidget.brain.maxTokens != widget.brain.maxTokens ||
        oldWidget.brain.toolCallingEnabled != widget.brain.toolCallingEnabled) {
      _temp = widget.brain.temperature;
      _topP = widget.brain.topP;
      _maxTokens = widget.brain.maxTokens;
      _toolCalling = widget.brain.toolCallingEnabled;
    }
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
            key: ValueKey('agent-primary-model-${primary?.id}-${widget.registeredModels.length}'),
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
            key: ValueKey('agent-fallback-model-${fallback?.id}-${widget.registeredModels.length}'),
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
          onChanged: (v) {
            final prev = _temp;
            setState(() => _temp = v);
            if ((v - prev).abs() >= 0.01) {
              AnticParamUndoManager.instance.record(
                AnticUndoableAction(
                  label: 'Temperature',
                  undo: () {
                    if (mounted) setState(() => _temp = prev);
                  },
                  redo: () {
                    if (mounted) setState(() => _temp = v);
                  },
                ),
              );
            }
          },
        ),
        Slider(
          value: _topP.clamp(0.1, 1.0),
          min: 0.1,
          max: 1.0,
          divisions: 9,
          onChanged: (v) {
            final prev = _topP;
            setState(() => _topP = v);
            if ((v - prev).abs() >= 0.01) {
              AnticParamUndoManager.instance.record(
                AnticUndoableAction(
                  label: 'Top-p',
                  undo: () {
                    if (mounted) setState(() => _topP = prev);
                  },
                  redo: () {
                    if (mounted) setState(() => _topP = v);
                  },
                ),
              );
            }
          },
        ),
        const SizedBox(height: Gap.xs),
        DropdownButtonFormField<int>(
          key: ValueKey('agent-max-tokens-$_maxTokens'),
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
            if (v != null && v != _maxTokens) {
              final prev = _maxTokens;
              setState(() => _maxTokens = v);
              AnticParamUndoManager.instance.record(
                AnticUndoableAction(
                  label: 'Max output tokens',
                  undo: () {
                    if (mounted) setState(() => _maxTokens = prev);
                  },
                  redo: () {
                    if (mounted) setState(() => _maxTokens = v);
                  },
                ),
              );
            }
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
          onChanged: (v) {
            final prev = _toolCalling;
            setState(() => _toolCalling = v);
            AnticParamUndoManager.instance.record(
              AnticUndoableAction(
                label: 'Enable tool calling',
                undo: () {
                  if (mounted) setState(() => _toolCalling = prev);
                },
                redo: () {
                  if (mounted) setState(() => _toolCalling = v);
                },
              ),
            );
          },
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
      onChanged: (next) {
        final prev = value;
        onChanged(next);
        AnticParamUndoManager.instance.record(
          AnticUndoableAction(
            label: title,
            undo: () => onChanged(prev),
            redo: () => onChanged(next),
          ),
        );
      },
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
            'Enforced before every human chat prompt executes.',
            p.allowManualExecution,
            (v) => onSave(p.copyWith(allowManualExecution: v)),
          ),
          _toggle(
            'Scheduled execution (Triggers)',
            'Permit scheduled/cron triggers to activate this agent autonomously.',
            p.allowScheduledExecution,
            (v) => onSave(p.copyWith(allowScheduledExecution: v)),
          ),
          _toggle(
            'Event & webhook execution',
            'Permit external events, webhooks, and conditions to activate this agent.',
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
          SizedBox(
            height: (filtered.length * 76.0).clamp(76.0, 440.0),
            child: AnticInfiniteScrollList(
              pageSize: 25,
              cacheExtent: 220,
              itemCount: filtered.length,
              itemBuilder: (context, idx) => _buildLogTile(filtered[idx]),
            ),
          ),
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
