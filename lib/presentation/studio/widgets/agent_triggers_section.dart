import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../application/agent/agent_execution_layer.dart';
import '../../../application/agent/agent_trigger_engine.dart';
import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../application/server/workspace_sync_bus.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_rich_text_editor.dart';
import '../../../domain/agent/agent.dart';
import '../../../domain/agent/agent_trigger.dart';
import '../../../domain/model/interaction_contract.dart';
import 'agent_config_sections.dart';

/// Dedicated Triggers configuration & execution-history section in Agent Studio.
/// Shows only fields relevant to the chosen [TriggerCategory], persists via
/// [AgentTriggerStore], and executes real test activations via [AgentTriggerEngine].
class AgentTriggersSection extends ConsumerStatefulWidget {
  const AgentTriggersSection({
    super.key,
    required this.workspaceId,
    required this.agent,
    required this.permissions,
  });

  final String workspaceId;
  final AgentEntity agent;
  final AgentPermissions permissions;

  @override
  ConsumerState<AgentTriggersSection> createState() =>
      _AgentTriggersSectionState();
}

class _AgentTriggersSectionState extends ConsumerState<AgentTriggersSection> {
  static const _uuid = Uuid();
  static const _timezones = [
    'UTC',
    'UTC+1',
    'UTC+2',
    'UTC-5',
    'UTC-8',
    'America/New_York',
    'Europe/Paris',
    'Asia/Tokyo',
  ];

  List<AgentTrigger> _triggers = const [];
  List<TriggerActivationRecord> _history = const [];
  bool _loading = true;
  bool _showForm = false;
  bool _showPolicy = false;
  String? _editingId;
  String? _firingTriggerId;
  String? _notice;

  // Form state
  final _nameCtrl = TextEditingController();
  final _topicCtrl = TextEditingController();
  final _scheduleCtrl = TextEditingController();
  final _condFieldCtrl = TextEditingController();
  final _condValCtrl = TextEditingController();
  final _templateCtrl = TextEditingController();
  TriggerCategory _category = TriggerCategory.eventBased;
  TriggerEventSource _source = TriggerEventSource.webhookReceived;
  String _timezone = 'UTC';
  String _condOp = '>=';
  int _maxRetries = 1;
  int _maxConcurrent = 1;
  int _cooldownSec = 0;

  AgentTriggerStore get _store => ref.read(agentTriggerStoreProvider);
  StreamSubscription<String>? _remoteSyncSub;

  @override
  void initState() {
    super.initState();
    _load();
    _remoteSyncSub = WorkspaceSyncBus.instance.remoteAppliedStream.listen((
      wsId,
    ) {
      if (wsId == widget.workspaceId && mounted) {
        _load();
      }
    });
  }

  @override
  void didUpdateWidget(covariant AgentTriggersSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.agent.id != widget.agent.id) {
      _resetForm();
      _load();
    }
  }

  @override
  void dispose() {
    unawaited(_remoteSyncSub?.cancel());
    _nameCtrl.dispose();
    _topicCtrl.dispose();
    _scheduleCtrl.dispose();
    _condFieldCtrl.dispose();
    _condValCtrl.dispose();
    _templateCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final triggers = await _store.listForAgent(
      widget.workspaceId,
      widget.agent.id,
    );
    final history = await _store.listHistory(
      widget.workspaceId,
      widget.agent.id,
    );
    if (!mounted) return;
    setState(() {
      _triggers = triggers;
      _history = history;
      _loading = false;
    });
  }

  void _resetForm() {
    _editingId = null;
    _nameCtrl.clear();
    _topicCtrl.clear();
    _scheduleCtrl.clear();
    _condFieldCtrl.clear();
    _condValCtrl.clear();
    _templateCtrl.clear();
    _category = TriggerCategory.eventBased;
    _source = TriggerEventSource.webhookReceived;
    _timezone = 'UTC';
    _condOp = '>=';
    _maxRetries = 1;
    _maxConcurrent = 1;
    _cooldownSec = 0;
    _showPolicy = false;
  }

  void _startEdit(AgentTrigger t) {
    setState(() {
      _editingId = t.id;
      _nameCtrl.text = t.name;
      _topicCtrl.text = t.eventTopic;
      _scheduleCtrl.text = t.scheduleExpression;
      _condFieldCtrl.text = t.condition?.field ?? '';
      _condOp = t.condition?.operator ?? '>=';
      _condValCtrl.text = t.condition?.value ?? '';
      _templateCtrl.text = t.inputPayloadTemplate;
      _category = t.category;
      _source = t.eventSource;
      _timezone = _timezones.contains(t.timezone) ? t.timezone : 'UTC';
      _maxRetries = t.executionPolicy.maxRetries;
      _maxConcurrent = t.executionPolicy.maxConcurrent;
      _cooldownSec = t.executionPolicy.cooldownSeconds;
      _showForm = true;
    });
  }

  Future<void> _saveTrigger() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    final existing = _editingId == null
        ? null
        : _triggers.where((t) => t.id == _editingId).firstOrNull;
    final hasCondition =
        _category == TriggerCategory.conditional &&
        _condFieldCtrl.text.trim().isNotEmpty;
    final trig = AgentTrigger(
      id: existing?.id ?? _uuid.v4(),
      agentId: widget.agent.id,
      workspaceId: widget.workspaceId,
      name: name,
      category: _category,
      eventSource: _source,
      eventTopic: _topicCtrl.text.trim(),
      enabled: existing?.enabled ?? true,
      condition: hasCondition
          ? TriggerCondition(
              field: _condFieldCtrl.text.trim(),
              operator: _condOp,
              value: _condValCtrl.text.trim(),
            )
          : null,
      inputPayloadTemplate: _templateCtrl.text.trim(),
      scheduleExpression: _category == TriggerCategory.scheduled
          ? _scheduleCtrl.text.trim()
          : '',
      timezone: _timezone,
      executionPolicy: TriggerExecutionPolicy(
        maxRetries: _maxRetries,
        maxConcurrent: _maxConcurrent,
        cooldownSeconds: _cooldownSec,
      ),
      lastActivatedAt: existing?.lastActivatedAt,
      lastStatus: existing?.lastStatus,
      lastError: existing?.lastError,
      activationCount: existing?.activationCount ?? 0,
    );
    await _store.saveTrigger(trig);
    _resetForm();
    if (mounted) {
      setState(() {
        _showForm = false;
        _notice = 'Saved trigger "${trig.name}".';
      });
    }
    await _load();
  }

  Future<void> _loadContextManagerPresets() async {
    final presets = AgentTriggerStore.defaultContextManagerTriggers(
      workspaceId: widget.workspaceId,
      agentId: widget.agent.id,
    );
    for (final p in presets) {
      await _store.saveTrigger(p);
    }
    if (mounted) {
      setState(() {
        _notice = 'Loaded ${presets.length} configurable Context Manager triggers.';
      });
    }
    await _load();
  }

  /// Executes a real activation through [AgentTriggerEngine] so users can
  /// verify trigger matching, permissions, and execution logs end-to-end.
  Future<void> _testFireTrigger(AgentTrigger trigger) async {
    setState(() {
      _firingTriggerId = trigger.id;
      _notice = null;
    });
    try {
      final repo = ref.read(agentRepositoryProvider);
      final gateway = ref.read(modelProviderGatewayProvider);
      final hub = ref.read(modelHubControllerProvider(widget.workspaceId));

      final engine = AgentTriggerEngine(
        repo: repo,
        store: _store,
        executor: ({
          required AgentEntity agent,
          required AgentTrigger trigger,
          required AgentEvent event,
          required String prompt,
          required CancelToken cancelToken,
        }) async {
          final res = await repo.loadResources(agent.id);
          final matchedModel = (res.brain.primaryModelId != null
                  ? hub.models
                      .where((m) => m.id == res.brain.primaryModelId)
                      .firstOrNull
                  : null) ??
              hub.models
                  .where(
                    (m) =>
                        m.modelIdentifier == res.brain.modelName ||
                        m.name == res.brain.modelName,
                  )
                  .firstOrNull;
          final provider = matchedModel?.providerConnectionId == null
              ? null
              : hub.providers
                  .where((p) => p.id == matchedModel!.providerConnectionId)
                  .firstOrNull;
          if (matchedModel == null || provider == null) {
            throw Exception(
              'No connected workspace model found for "${res.brain.modelName}".',
            );
          }
          final execLayer = AgentExecutionLayer(
            gateway: gateway,
            toolExecutor: BuiltinAgentToolExecutor(repo),
            repo: repo,
          );
          final turn = await execLayer.runTurn(
            agent: agent,
            model: matchedModel,
            provider: provider,
            resources: res,
            initialMessages: [AnticInteractionMessage.human(prompt)],
            cancelToken: cancelToken,
          );
          return turn.finalResponse.text;
        },
      );

      final testPayload = <String, dynamic>{
        'prompt': 'Test activation for trigger "${trigger.name}".',
        if (trigger.condition != null)
          trigger.condition!.field: trigger.condition!.value,
      };
      final recs = await engine.ingestEvent(
        AgentEvent(
          id: 'test:${_uuid.v4()}',
          workspaceId: widget.workspaceId,
          source: trigger.eventSource,
          topic: trigger.eventTopic,
          targetAgentId: widget.agent.id,
          payload: testPayload,
        ),
      );
      engine.dispose();
      if (mounted) {
        final first = recs.firstOrNull;
        setState(() {
          _notice = first == null
              ? 'Trigger did not match (check enabled state or filters).'
              : 'Test activation: ${first.status.label}'
                  '${first.error != null ? ' — ${first.error}' : ''}';
        });
      }
      await _load();
    } finally {
      if (mounted) setState(() => _firingTriggerId = null);
    }
  }

  String _scheduleHint(TriggerEventSource src) => switch (src) {
    TriggerEventSource.oneTime => 'ISO timestamp, e.g. 2026-12-20T09:00:00',
    TriggerEventSource.recurringInterval => 'Interval, e.g. 5m, 1h, or 300',
    TriggerEventSource.dailySchedule => '24h time, e.g. 09:00',
    TriggerEventSource.weeklySchedule => 'Day + time, e.g. MON 09:00',
    TriggerEventSource.monthlySchedule => 'Day-of-month + time, e.g. 1 09:00',
    _ => '',
  };

  bool get _isContextManager =>
      widget.agent.name.toLowerCase().contains('context');

  @override
  Widget build(BuildContext context) {
    final enabledCount = _triggers.where((t) => t.enabled).length;
    final sourcesForCat = TriggerEventSource.forCategory(_category);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AgentConfigHeader(
          title: 'Triggers ($enabledCount active / ${_triggers.length})',
          subtitle:
              'Executable event subscriptions, schedules, and activation rules that wake this agent.',
          trailing: AnticButton(
            key: const ValueKey('triggers-add-btn'),
            label: _showForm ? 'Close' : 'Add Trigger',
            icon: _showForm ? Icons.close_rounded : Icons.bolt_rounded,
            variant: AnticButtonVariant.outline,
            onPressed: () => setState(() {
              if (_showForm) _resetForm();
              _showForm = !_showForm;
            }),
          ),
        ),
        if (_notice != null) ...[
          InlineMessage.info(_notice!),
          const SizedBox(height: Gap.sm),
        ],
        if (_showForm) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AnticColors.surfaceInput,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AnticColors.emeraldLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const ValueKey('trigger-name-input'),
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    labelText: _editingId == null
                        ? 'Trigger name'
                        : 'Edit trigger name',
                    hintText: 'e.g. Stripe Payment Webhook, Daily Digest…',
                  ),
                ),
                const SizedBox(height: Gap.sm),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<TriggerCategory>(
                        key: const ValueKey('trigger-category-dropdown'),
                        initialValue: _category,
                        isExpanded: true,
                        dropdownColor: AnticColors.obsidian,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                        ),
                        items: [
                          for (final c in TriggerCategory.values)
                            DropdownMenuItem(value: c, child: Text(c.label)),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setState(() {
                              _category = v;
                              _source = TriggerEventSource.forCategory(v).first;
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: DropdownButtonFormField<TriggerEventSource>(
                        key: const ValueKey('trigger-source-dropdown'),
                        initialValue: sourcesForCat.contains(_source)
                            ? _source
                            : sourcesForCat.first,
                        isExpanded: true,
                        dropdownColor: AnticColors.obsidian,
                        decoration: const InputDecoration(
                          labelText: 'Event source',
                        ),
                        items: [
                          for (final s in sourcesForCat)
                            DropdownMenuItem(value: s, child: Text(s.label)),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _source = v);
                        },
                      ),
                    ),
                  ],
                ),
                if (_category == TriggerCategory.eventBased ||
                    _category == TriggerCategory.conditional ||
                    _category == TriggerCategory.agentToAgent) ...[
                  const SizedBox(height: Gap.sm),
                  TextField(
                    key: const ValueKey('trigger-topic-input'),
                    controller: _topicCtrl,
                    decoration: InputDecoration(
                      labelText: _source == TriggerEventSource.webhookReceived
                          ? 'Webhook route / topic'
                          : 'Event topic / subscription',
                      hintText: _category == TriggerCategory.agentToAgent
                          ? 'e.g. agent.task_completed or context.retrieval_requested'
                          : 'e.g. webhook.stripe.paid or context.usage',
                    ),
                  ),
                ],
                if (_category == TriggerCategory.scheduled) ...[
                  const SizedBox(height: Gap.sm),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          key: const ValueKey('trigger-schedule-input'),
                          controller: _scheduleCtrl,
                          decoration: InputDecoration(
                            labelText: 'Schedule expression',
                            hintText: _scheduleHint(_source),
                          ),
                        ),
                      ),
                      const SizedBox(width: Gap.sm),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _timezone,
                          isExpanded: true,
                          dropdownColor: AnticColors.obsidian,
                          decoration: const InputDecoration(
                            labelText: 'Timezone',
                          ),
                          items: [
                            for (final tz in _timezones)
                              DropdownMenuItem(value: tz, child: Text(tz)),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _timezone = v);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
                if (_category == TriggerCategory.conditional) ...[
                  const SizedBox(height: Gap.sm),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          key: const ValueKey('trigger-cond-field'),
                          controller: _condFieldCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Data field',
                            hintText: 'e.g. usage_pct',
                          ),
                        ),
                      ),
                      const SizedBox(width: Gap.xs),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _condOp,
                          isExpanded: true,
                          dropdownColor: AnticColors.obsidian,
                          decoration: const InputDecoration(labelText: 'Op'),
                          items: [
                            for (final op
                                in TriggerCondition.supportedOperators)
                              DropdownMenuItem(value: op, child: Text(op)),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _condOp = v);
                          },
                        ),
                      ),
                      const SizedBox(width: Gap.xs),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('trigger-cond-value'),
                          controller: _condValCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Threshold',
                            hintText: '80',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: Gap.sm),
                AnticRichTextEditor(
                  controller: _templateCtrl,
                  label: 'Input payload mapping (optional)',
                  hintText:
                      'Map event fields into prompt, e.g. Handle {{event.topic}}: {{payload.summary}}',
                  minLines: 3,
                  maxLines: 8,
                  showFormattingToolbar: false,
                ),
                const SizedBox(height: Gap.xs),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _showPolicy = !_showPolicy),
                    icon: Icon(
                      _showPolicy
                          ? Icons.expand_less_rounded
                          : Icons.shield_outlined,
                      size: 14,
                    ),
                    label: Text(
                      _showPolicy
                          ? 'Hide Execution Policy'
                          : 'Execution Policy (Retries: $_maxRetries, Concurrency: $_maxConcurrent)',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ),
                if (_showPolicy) ...[
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _maxRetries,
                          dropdownColor: AnticColors.obsidian,
                          decoration: const InputDecoration(
                            labelText: 'Retries',
                          ),
                          items: const [0, 1, 2, 3]
                              .map(
                                (n) => DropdownMenuItem(
                                  value: n,
                                  child: Text('$n'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _maxRetries = v);
                          },
                        ),
                      ),
                      const SizedBox(width: Gap.xs),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _maxConcurrent,
                          dropdownColor: AnticColors.obsidian,
                          decoration: const InputDecoration(
                            labelText: 'Max concurrent',
                          ),
                          items: const [1, 2, 4]
                              .map(
                                (n) => DropdownMenuItem(
                                  value: n,
                                  child: Text('$n'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _maxConcurrent = v);
                          },
                        ),
                      ),
                      const SizedBox(width: Gap.xs),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _cooldownSec,
                          dropdownColor: AnticColors.obsidian,
                          decoration: const InputDecoration(
                            labelText: 'Cooldown',
                          ),
                          items: const [0, 10, 60, 300]
                              .map(
                                (n) => DropdownMenuItem(
                                  value: n,
                                  child: Text(n == 0 ? 'None' : '${n}s'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _cooldownSec = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.sm),
                ],
                AnticButton(
                  key: const ValueKey('trigger-save-btn'),
                  label: _editingId == null ? 'Save Trigger' : 'Update Trigger',
                  onPressed: _saveTrigger,
                ),
              ],
            ),
          ),
          const SizedBox(height: Gap.md),
        ],
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (_triggers.isEmpty) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AnticColors.surfaceInput,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AnticColors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No triggers configured yet.',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Add manual, webhook, scheduled, conditional, or agent-to-agent triggers to define when ${widget.agent.name} activates.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AnticColors.textSecondary,
                  ),
                ),
                if (_isContextManager) ...[
                  const SizedBox(height: Gap.sm),
                  AnticButton(
                    key: const ValueKey('triggers-load-ctx-presets'),
                    label: 'Load Context Manager Triggers',
                    icon: Icons.auto_awesome_rounded,
                    variant: AnticButtonVariant.outline,
                    onPressed: _loadContextManagerPresets,
                  ),
                ],
              ],
            ),
          ),
        ] else ...[
          for (final t in _triggers)
            Container(
              key: ValueKey('trigger-card-${t.id}'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AnticColors.surfaceInput,
                borderRadius: BorderRadius.circular(10),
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
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AnticRadii.pill),
                          color: AnticColors.emerald.withValues(alpha: 0.14),
                        ),
                        child: Text(
                          t.category.label,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.emerald,
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          t.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.textPrimary,
                          ),
                        ),
                      ),
                      Switch(
                        value: t.enabled,
                        activeThumbColor: AnticColors.emerald,
                        onChanged: (v) async {
                          await _store.saveTrigger(t.copyWith(enabled: v));
                          await _load();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      t.eventSource.label,
                      if (t.eventTopic.isNotEmpty) 'topic: ${t.eventTopic}',
                      if (t.scheduleExpression.isNotEmpty)
                        '${t.scheduleExpression} (${t.timezone})',
                      if (t.condition != null)
                        'when ${t.condition!.field} ${t.condition!.operator} ${t.condition!.value}',
                    ].join(' · '),
                    style: TextStyle(
                      fontSize: 11,
                      color: AnticColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        'Runs: ${t.activationCount}'
                        '${t.lastStatus != null ? ' · Last: ${t.lastStatus}' : ''}',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: t.lastStatus == 'failed' ||
                                  t.lastStatus == 'blocked'
                              ? AnticColors.warning
                              : AnticColors.textMuted,
                        ),
                      ),
                      const Spacer(),
                      Tooltip(
                        message: 'Test fire trigger',
                        child: InkWell(
                          onTap: _firingTriggerId == t.id
                              ? null
                              : () => _testFireTrigger(t),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: _firingTriggerId == t.id
                                ? SizedBox(
                                    width: 13,
                                    height: 13,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.8,
                                      color: AnticColors.emerald,
                                    ),
                                  )
                                : Icon(
                                    Icons.play_arrow_rounded,
                                    size: 16,
                                    color: AnticColors.emerald,
                                  ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit trigger',
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(4),
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 14.5,
                          color: AnticColors.textMuted,
                        ),
                        onPressed: () => _startEdit(t),
                      ),
                      IconButton(
                        tooltip: 'Delete trigger',
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(4),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 14.5,
                          color: AnticColors.danger,
                        ),
                        onPressed: () async {
                          await _store.deleteTrigger(
                            widget.workspaceId,
                            widget.agent.id,
                            t.id,
                          );
                          await _load();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
        if (_history.isNotEmpty) ...[
          const SizedBox(height: Gap.md),
          Text(
            'Recent Trigger Activations (${_history.length})',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AnticColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          for (final h in _history.take(10))
            Container(
              margin: const EdgeInsets.only(bottom: 5),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              decoration: BoxDecoration(
                color: AnticColors.surfaceRaised,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AnticColors.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          h.triggerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        '${h.status.label} · ${h.attempts}x · ${h.durationMs}ms',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: h.status == TriggerActivationStatus.completed
                              ? AnticColors.emerald
                              : AnticColors.warning,
                        ),
                      ),
                    ],
                  ),
                  if (h.error != null && h.error!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      h.error!,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AnticColors.danger,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ],
    );
  }
}
