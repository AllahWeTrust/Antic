import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../application/agent/agent_execution_layer.dart';
import '../../../application/agent/agent_trigger_engine.dart';
import '../../../application/agent/studio_controller.dart';
import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../application/server/workspace_sync_bus.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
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
  final _formKey = GlobalKey<FormState>();
  bool _submittedOnce = false;
  bool _saving = false;
  String? _formError;
  final _nameCtrl = TextEditingController();
  final _topicCtrl = TextEditingController();
  final _scheduleCtrl = TextEditingController();
  final _condFieldCtrl = TextEditingController();
  final _condValCtrl = TextEditingController();
  final _templateCtrl = TextEditingController();
  TriggerCategory _category = TriggerCategory.scheduled;
  TriggerEventSource _source = TriggerEventSource.recurringInterval;
  String _timezone = 'UTC';
  String _condOp = '>=';
  int _maxRetries = 1;
  int _maxConcurrent = 1;
  int _cooldownSec = 0;

  // Structured visual schedule builder state (synced <-> _scheduleCtrl)
  DateTime _oneTimeDate = DateTime.now().add(const Duration(hours: 1));
  TimeOfDay _schedTime = const TimeOfDay(hour: 9, minute: 0);
  int _intervalValue = 15;
  String _intervalUnit = 'm';
  String _weeklyDay = 'MON';
  int _monthlyDay = 1;

  AgentTriggerStore get _store => ref.read(agentTriggerStoreProvider);
  StreamSubscription<String>? _remoteSyncSub;

  @override
  void initState() {
    super.initState();
    _syncScheduleCtrlFromBuilder();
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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_load());
      });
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
    if (!mounted) return;
    final requestedAgentId = widget.agent.id;
    setState(() => _loading = true);
    final triggers = await _store.listForAgent(
      widget.workspaceId,
      requestedAgentId,
    );
    final history = await _store.listHistory(
      widget.workspaceId,
      requestedAgentId,
    );
    if (!mounted || widget.agent.id != requestedAgentId) return;
    setState(() {
      _triggers = triggers;
      _history = history;
      _loading = false;
    });
    ref.invalidate(
      agentTriggersProvider((
        workspaceId: widget.workspaceId,
        agentId: requestedAgentId,
      )),
    );
  }

  void _syncScheduleCtrlFromBuilder() {
    String pad2(int n) => n.toString().padLeft(2, '0');
    final hhmm = '${pad2(_schedTime.hour)}:${pad2(_schedTime.minute)}';
    _scheduleCtrl.text = switch (_source) {
      TriggerEventSource.oneTime =>
        '${_oneTimeDate.year}-${pad2(_oneTimeDate.month)}-${pad2(_oneTimeDate.day)} $hhmm',
      TriggerEventSource.recurringInterval => '$_intervalValue$_intervalUnit',
      TriggerEventSource.dailySchedule => hhmm,
      TriggerEventSource.weeklySchedule => '$_weeklyDay $hhmm',
      TriggerEventSource.monthlySchedule => '$_monthlyDay $hhmm',
      _ => _scheduleCtrl.text,
    };
  }

  void _hydrateScheduleBuilderFromExpr(String expr, TriggerEventSource src) {
    final trimmed = expr.trim();
    if (trimmed.isEmpty) {
      _syncScheduleCtrlFromBuilder();
      return;
    }
    switch (src) {
      case TriggerEventSource.oneTime:
        final dt = DateTime.tryParse(trimmed.replaceFirst(' ', 'T'));
        if (dt != null) {
          _oneTimeDate = DateTime(dt.year, dt.month, dt.day);
          _schedTime = TimeOfDay(hour: dt.hour, minute: dt.minute);
        }
      case TriggerEventSource.recurringInterval:
        final m = RegExp(r'^(\d+)\s*(s|m|h|d)$', caseSensitive: false)
            .firstMatch(trimmed);
        if (m != null) {
          _intervalValue = (int.tryParse(m.group(1)!) ?? 15).clamp(1, 999);
          _intervalUnit = m.group(2)!.toLowerCase();
        }
      case TriggerEventSource.dailySchedule:
        final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(trimmed);
        if (m != null) {
          _schedTime = TimeOfDay(
            hour: (int.tryParse(m.group(1)!) ?? 9).clamp(0, 23),
            minute: (int.tryParse(m.group(2)!) ?? 0).clamp(0, 59),
          );
        }
      case TriggerEventSource.weeklySchedule:
        final parts = trimmed.split(RegExp(r'\s+'));
        if (parts.length >= 2) {
          final day = parts[0].toUpperCase();
          if (const ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN']
              .contains(day)) {
            _weeklyDay = day;
          }
          final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(parts[1]);
          if (m != null) {
            _schedTime = TimeOfDay(
              hour: (int.tryParse(m.group(1)!) ?? 9).clamp(0, 23),
              minute: (int.tryParse(m.group(2)!) ?? 0).clamp(0, 59),
            );
          }
        }
      case TriggerEventSource.monthlySchedule:
        final parts = trimmed.split(RegExp(r'\s+'));
        if (parts.length >= 2) {
          _monthlyDay = (int.tryParse(parts[0]) ?? 1).clamp(1, 31);
          final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(parts[1]);
          if (m != null) {
            _schedTime = TimeOfDay(
              hour: (int.tryParse(m.group(1)!) ?? 9).clamp(0, 23),
              minute: (int.tryParse(m.group(2)!) ?? 0).clamp(0, 59),
            );
          }
        }
      default:
        break;
    }
  }

  String _humanScheduleSummary() {
    String pad2(int n) => n.toString().padLeft(2, '0');
    final hhmm = '${pad2(_schedTime.hour)}:${pad2(_schedTime.minute)}';
    return switch (_source) {
      TriggerEventSource.oneTime =>
        'Runs once on ${_oneTimeDate.year}-${pad2(_oneTimeDate.month)}-${pad2(_oneTimeDate.day)} at $hhmm ($_timezone)',
      TriggerEventSource.recurringInterval =>
        'Runs every $_intervalValue ${{
          's': _intervalValue == 1 ? 'second' : 'seconds',
          'm': _intervalValue == 1 ? 'minute' : 'minutes',
          'h': _intervalValue == 1 ? 'hour' : 'hours',
          'd': _intervalValue == 1 ? 'day' : 'days',
        }[_intervalUnit]} ($_timezone)',
      TriggerEventSource.dailySchedule => 'Runs every day at $hhmm ($_timezone)',
      TriggerEventSource.weeklySchedule =>
        'Runs every $_weeklyDay at $hhmm ($_timezone)',
      TriggerEventSource.monthlySchedule =>
        'Runs on day $_monthlyDay of every month at $hhmm ($_timezone)',
      _ => '',
    };
  }

  String? _validateScheduleExpr(String? raw) {
    if (_category != TriggerCategory.scheduled) return null;
    final expr = (raw ?? '').trim();
    if (expr.isEmpty) return 'Configure a schedule before saving.';
    switch (_source) {
      case TriggerEventSource.oneTime:
        if (DateTime.tryParse(expr.replaceFirst(' ', 'T')) == null) {
          return 'Use a valid date & time (YYYY-MM-DD HH:MM).';
        }
      case TriggerEventSource.recurringInterval:
        if (!RegExp(r'^(\d+)\s*(s|m|h|d)?$', caseSensitive: false)
            .hasMatch(expr)) {
          return 'Interval must look like 30s, 15m, 1h, or 1d (use One-time for a specific date).';
        }
      case TriggerEventSource.dailySchedule:
        if (!RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$').hasMatch(expr)) {
          return 'Daily schedule must be 24h HH:MM (e.g. 09:00).';
        }
      case TriggerEventSource.weeklySchedule:
        if (!RegExp(
          r'^(MON|TUE|WED|THU|FRI|SAT|SUN)\s+([01]?\d|2[0-3]):[0-5]\d$',
          caseSensitive: false,
        ).hasMatch(expr)) {
          return 'Weekly schedule must be DAY HH:MM (e.g. MON 09:00).';
        }
      case TriggerEventSource.monthlySchedule:
        if (!RegExp(r'^([1-9]|[12]\d|3[01])\s+([01]?\d|2[0-3]):[0-5]\d$')
            .hasMatch(expr)) {
          return 'Monthly schedule must be DAY(1-31) HH:MM (e.g. 1 09:00).';
        }
      default:
        break;
    }
    return null;
  }

  void _applyQuickPreset({
    required String name,
    required TriggerCategory category,
    required TriggerEventSource source,
    String topic = '',
    String schedule = '',
    String condField = '',
    String condOp = '>=',
    String condVal = '',
    String template = '',
  }) {
    setState(() {
      _formError = null;
      _nameCtrl.text = name;
      _category = category;
      _source = source;
      _topicCtrl.text = topic;
      _condFieldCtrl.text = condField;
      _condOp = condOp;
      _condValCtrl.text = condVal;
      _templateCtrl.text = template;
      if (category == TriggerCategory.scheduled) {
        _scheduleCtrl.text = schedule;
        _hydrateScheduleBuilderFromExpr(schedule, source);
      } else {
        _scheduleCtrl.clear();
      }
    });
  }

  void _insertTemplateVar(String token) {
    final sel = _templateCtrl.selection;
    final text = _templateCtrl.text;
    final pos = sel.isValid ? sel.start : text.length;
    final next = '${text.substring(0, pos)}$token${text.substring(pos)}';
    _templateCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: pos + token.length),
    );
  }

  void _resetForm() {
    _editingId = null;
    _submittedOnce = false;
    _formError = null;
    _nameCtrl.clear();
    _topicCtrl.clear();
    _condFieldCtrl.clear();
    _condValCtrl.clear();
    _templateCtrl.clear();
    _category = TriggerCategory.scheduled;
    _source = TriggerEventSource.recurringInterval;
    _timezone = 'UTC';
    _condOp = '>=';
    _oneTimeDate = DateTime.now().add(const Duration(hours: 1));
    _schedTime = const TimeOfDay(hour: 9, minute: 0);
    _intervalValue = 15;
    _intervalUnit = 'm';
    _weeklyDay = 'MON';
    _monthlyDay = 1;
    _syncScheduleCtrlFromBuilder();
    _maxRetries = 1;
    _maxConcurrent = 1;
    _cooldownSec = 0;
    _showPolicy = false;
  }

  void _startEdit(AgentTrigger t) {
    setState(() {
      _editingId = t.id;
      _submittedOnce = false;
      _formError = null;
      _nameCtrl.text = t.name;
      _topicCtrl.text = t.eventTopic;
      _scheduleCtrl.text = t.scheduleExpression;
      _condFieldCtrl.text = t.condition?.field ?? '';
      _condOp = TriggerCondition.supportedOperators
              .contains(t.condition?.operator)
          ? t.condition!.operator
          : '>=';
      _condValCtrl.text = t.condition?.value ?? '';
      _templateCtrl.text = t.inputPayloadTemplate;
      _category = t.category;
      _source = t.eventSource;
      _timezone = _timezones.contains(t.timezone) ? t.timezone : 'UTC';
      _maxRetries = const [0, 1, 2, 3].contains(t.executionPolicy.maxRetries)
          ? t.executionPolicy.maxRetries
          : 1;
      _maxConcurrent = const [1, 2, 4].contains(t.executionPolicy.maxConcurrent)
          ? t.executionPolicy.maxConcurrent
          : 1;
      _cooldownSec =
          const [0, 10, 60, 300].contains(t.executionPolicy.cooldownSeconds)
          ? t.executionPolicy.cooldownSeconds
          : 0;
      if (t.category == TriggerCategory.scheduled) {
        _hydrateScheduleBuilderFromExpr(t.scheduleExpression, t.eventSource);
      }
      _showForm = true;
    });
  }

  Future<void> _saveTrigger() async {
    if (_saving) return;
    setState(() {
      _submittedOnce = true;
      _formError = null;
    });
    if (_category == TriggerCategory.scheduled &&
        _scheduleCtrl.text.trim().isEmpty) {
      _syncScheduleCtrlFromBuilder();
    }
    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid) {
      setState(() {
        _formError = 'Fix the highlighted field(s) above before saving.';
      });
      return;
    }
    final name = _nameCtrl.text.trim();
    setState(() => _saving = true);
    try {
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
    } catch (e) {
      if (mounted) {
        setState(() {
          _formError = 'Could not save trigger: $e';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
            executionType: switch (trigger.category) {
              TriggerCategory.manual => ExecutionType.humanChat,
              TriggerCategory.scheduled => ExecutionType.scheduled,
              TriggerCategory.agentToAgent => ExecutionType.agentDelegation,
              TriggerCategory.eventBased ||
              TriggerCategory.conditional => ExecutionType.event,
            },
            cancelToken: cancelToken,
          );
          return turn.finalResponse.text;
        },
      );

      try {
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
        if (mounted) {
          final first = recs.firstOrNull;
          setState(() {
            _notice = first == null
                ? 'Trigger did not match (check enabled state or filters).'
                : 'Test activation: ${first.status.label}'
                    '${first.error != null ? ' — ${first.error}' : ''}';
          });
        }
      } finally {
        engine.dispose();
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
          title:
              'Triggers (${formatCompactCount(enabledCount)} active / ${formatCompactCount(_triggers.length)})',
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
          Form(
            key: _formKey,
            autovalidateMode: _submittedOnce
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AnticColors.surfaceInput,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AnticColors.emeraldLine),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header + Quick Templates (create mode)
                  Row(
                    children: [
                      Icon(
                        Icons.bolt_rounded,
                        size: 16,
                        color: AnticColors.emerald,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _editingId == null
                              ? 'Create Trigger'
                              : 'Edit Trigger',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_editingId == null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Quick templates',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _QuickTemplateChip(
                          icon: Icons.schedule_rounded,
                          label: 'Every 15 min',
                          onTap: () => _applyQuickPreset(
                            name: '15-Minute Check',
                            category: TriggerCategory.scheduled,
                            source: TriggerEventSource.recurringInterval,
                            schedule: '15m',
                            template: 'Run periodic workspace health check.',
                          ),
                        ),
                        _QuickTemplateChip(
                          icon: Icons.wb_sunny_outlined,
                          label: 'Daily Digest',
                          onTap: () => _applyQuickPreset(
                            name: 'Daily Morning Digest',
                            category: TriggerCategory.scheduled,
                            source: TriggerEventSource.dailySchedule,
                            schedule: '09:00',
                            template: 'Summarize priorities and recent updates.',
                          ),
                        ),
                        _QuickTemplateChip(
                          icon: Icons.event_available_rounded,
                          label: 'One-time Run',
                          onTap: () {
                            final soon = DateTime.now().add(
                              const Duration(hours: 1),
                            );
                            String p2(int n) => n.toString().padLeft(2, '0');
                            _applyQuickPreset(
                              name: 'Scheduled One-time Task',
                              category: TriggerCategory.scheduled,
                              source: TriggerEventSource.oneTime,
                              schedule:
                                  '${soon.year}-${p2(soon.month)}-${p2(soon.day)} ${p2(soon.hour)}:${p2(soon.minute)}',
                            );
                          },
                        ),
                        _QuickTemplateChip(
                          icon: Icons.webhook_rounded,
                          label: 'Webhook',
                          onTap: () => _applyQuickPreset(
                            name: 'Incoming Webhook',
                            category: TriggerCategory.eventBased,
                            source: TriggerEventSource.webhookReceived,
                            topic: 'webhook.incoming',
                            template:
                                'Handle webhook {{event.topic}}: {{payload.summary}}',
                          ),
                        ),
                        _QuickTemplateChip(
                          icon: Icons.tune_rounded,
                          label: 'Metric Alert',
                          onTap: () => _applyQuickPreset(
                            name: 'High Usage Alert',
                            category: TriggerCategory.conditional,
                            source: TriggerEventSource.thresholdCrossed,
                            topic: 'metrics.usage',
                            condField: 'usage_pct',
                            condOp: '>=',
                            condVal: '80',
                            template:
                                'Investigate usage spike ({{payload.usage_pct}}%).',
                          ),
                        ),
                        _QuickTemplateChip(
                          icon: Icons.hub_outlined,
                          label: 'Sub-Agent Done',
                          onTap: () => _applyQuickPreset(
                            name: 'On Task Completed',
                            category: TriggerCategory.agentToAgent,
                            source: TriggerEventSource.taskCompleted,
                            topic: 'agent.task_completed',
                            template:
                                'Review completed output from {{payload.source_agent_name}}: {{payload.output}}',
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: Gap.md),

                  // Step 1: Trigger Name (required, inline validated)
                  TextFormField(
                    key: const ValueKey('trigger-name-input'),
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: '1. Trigger name *',
                      hintText: 'e.g. Daily Digest, Stripe Webhook, High CPU Alert…',
                    ),
                    validator: (v) {
                      if ((v ?? '').trim().isEmpty) {
                        return 'Trigger name is required.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: Gap.md),

                  // Step 2: Visual Category Cards
                  Text(
                    '2. When should this agent wake up?',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AnticColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final cat in TriggerCategory.values)
                        _CategorySelectChip(
                          category: cat,
                          selected: _category == cat,
                          icon: switch (cat) {
                            TriggerCategory.scheduled => Icons.schedule_rounded,
                            TriggerCategory.eventBased => Icons.bolt_rounded,
                            TriggerCategory.conditional => Icons.tune_rounded,
                            TriggerCategory.agentToAgent => Icons.hub_outlined,
                            TriggerCategory.manual => Icons.play_arrow_rounded,
                          },
                          onTap: () => setState(() {
                            _category = cat;
                            _source = TriggerEventSource.forCategory(cat).first;
                            if (cat == TriggerCategory.scheduled) {
                              _syncScheduleCtrlFromBuilder();
                            }
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: Gap.sm),

                  // Source pills for chosen category
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final src in sourcesForCat)
                        ChoiceChip(
                          label: Text(
                            src.label,
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: _source == src,
                          onSelected: (_) => setState(() {
                            _source = src;
                            if (_category == TriggerCategory.scheduled) {
                              _syncScheduleCtrlFromBuilder();
                            }
                          }),
                        ),
                    ],
                  ),

                  // Step 3: Category-specific structured configuration
                  if (_category == TriggerCategory.scheduled) ...[
                    const SizedBox(height: Gap.md),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AnticColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AnticColors.hairline),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_source == TriggerEventSource.oneTime) ...[
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                AnticButton(
                                  label:
                                      'Date: ${_oneTimeDate.year}-${_oneTimeDate.month.toString().padLeft(2, '0')}-${_oneTimeDate.day.toString().padLeft(2, '0')}',
                                  icon: Icons.calendar_today_rounded,
                                  variant: AnticButtonVariant.outline,
                                  onPressed: () async {
                                    final picked = await showDatePicker(
                                      context: context,
                                      initialDate: _oneTimeDate,
                                      firstDate: DateTime(2024),
                                      lastDate: DateTime(2035),
                                    );
                                    if (picked != null && mounted) {
                                      setState(() {
                                        _oneTimeDate = picked;
                                        _syncScheduleCtrlFromBuilder();
                                      });
                                    }
                                  },
                                ),
                                AnticButton(
                                  label:
                                      'Time: ${_schedTime.hour.toString().padLeft(2, '0')}:${_schedTime.minute.toString().padLeft(2, '0')}',
                                  icon: Icons.access_time_rounded,
                                  variant: AnticButtonVariant.outline,
                                  onPressed: () async {
                                    final picked = await showTimePicker(
                                      context: context,
                                      initialTime: _schedTime,
                                    );
                                    if (picked != null && mounted) {
                                      setState(() {
                                        _schedTime = picked;
                                        _syncScheduleCtrlFromBuilder();
                                      });
                                    }
                                  },
                                ),
                              ],
                            ),
                          ] else if (_source ==
                              TriggerEventSource.recurringInterval) ...[
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final preset in const [
                                  (30, 's', '30s'),
                                  (5, 'm', '5m'),
                                  (15, 'm', '15m'),
                                  (1, 'h', '1h'),
                                  (6, 'h', '6h'),
                                  (1, 'd', '1d'),
                                ])
                                  ChoiceChip(
                                    label: Text(
                                      'Every ${preset.$3}',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected:
                                        _intervalValue == preset.$1 &&
                                        _intervalUnit == preset.$2,
                                    onSelected: (_) => setState(() {
                                      _intervalValue = preset.$1;
                                      _intervalUnit = preset.$2;
                                      _syncScheduleCtrlFromBuilder();
                                    }),
                                  ),
                              ],
                            ),
                          ] else if (_source ==
                              TriggerEventSource.dailySchedule) ...[
                            Align(
                              alignment: Alignment.centerLeft,
                              child: AnticButton(
                                label:
                                    'Run daily at ${_schedTime.hour.toString().padLeft(2, '0')}:${_schedTime.minute.toString().padLeft(2, '0')}',
                                icon: Icons.access_time_rounded,
                                variant: AnticButtonVariant.outline,
                                onPressed: () async {
                                  final picked = await showTimePicker(
                                    context: context,
                                    initialTime: _schedTime,
                                  );
                                  if (picked != null && mounted) {
                                    setState(() {
                                      _schedTime = picked;
                                      _syncScheduleCtrlFromBuilder();
                                    });
                                  }
                                },
                              ),
                            ),
                          ] else if (_source ==
                              TriggerEventSource.weeklySchedule) ...[
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final d in const [
                                  'MON',
                                  'TUE',
                                  'WED',
                                  'THU',
                                  'FRI',
                                  'SAT',
                                  'SUN',
                                ])
                                  ChoiceChip(
                                    label: Text(
                                      d,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: _weeklyDay == d,
                                    onSelected: (_) => setState(() {
                                      _weeklyDay = d;
                                      _syncScheduleCtrlFromBuilder();
                                    }),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: AnticButton(
                                label:
                                    'At ${_schedTime.hour.toString().padLeft(2, '0')}:${_schedTime.minute.toString().padLeft(2, '0')}',
                                icon: Icons.access_time_rounded,
                                variant: AnticButtonVariant.outline,
                                onPressed: () async {
                                  final picked = await showTimePicker(
                                    context: context,
                                    initialTime: _schedTime,
                                  );
                                  if (picked != null && mounted) {
                                    setState(() {
                                      _schedTime = picked;
                                      _syncScheduleCtrlFromBuilder();
                                    });
                                  }
                                },
                              ),
                            ),
                          ] else if (_source ==
                              TriggerEventSource.monthlySchedule) ...[
                            Row(
                              children: [
                                SizedBox(
                                  width: 115,
                                  child: DropdownButtonFormField<int>(
                                    initialValue: _monthlyDay,
                                    dropdownColor: AnticColors.obsidian,
                                    decoration: const InputDecoration(
                                      labelText: 'Day of month',
                                      isDense: true,
                                    ),
                                    items: [
                                      for (var d = 1; d <= 31; d++)
                                        DropdownMenuItem(
                                          value: d,
                                          child: Text('Day $d'),
                                        ),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(() {
                                          _monthlyDay = v;
                                          _syncScheduleCtrlFromBuilder();
                                        });
                                      }
                                    },
                                  ),
                                ),
                                const SizedBox(width: Gap.sm),
                                AnticButton(
                                  label:
                                      'At ${_schedTime.hour.toString().padLeft(2, '0')}:${_schedTime.minute.toString().padLeft(2, '0')}',
                                  icon: Icons.access_time_rounded,
                                  variant: AnticButtonVariant.outline,
                                  onPressed: () async {
                                    final picked = await showTimePicker(
                                      context: context,
                                      initialTime: _schedTime,
                                    );
                                    if (picked != null && mounted) {
                                      setState(() {
                                        _schedTime = picked;
                                        _syncScheduleCtrlFromBuilder();
                                      });
                                    }
                                  },
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: Gap.sm),
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  key: const ValueKey('trigger-schedule-input'),
                                  controller: _scheduleCtrl,
                                  decoration: InputDecoration(
                                    labelText: 'Schedule expression',
                                    hintText: _scheduleHint(_source),
                                    isDense: true,
                                  ),
                                  validator: _validateScheduleExpr,
                                  onChanged: (v) {
                                    setState(() {
                                      _hydrateScheduleBuilderFromExpr(
                                        v,
                                        _source,
                                      );
                                    });
                                  },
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
                                    isDense: true,
                                  ),
                                  items: [
                                    for (final tz in _timezones)
                                      DropdownMenuItem(
                                        value: tz,
                                        child: Text(tz),
                                      ),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _timezone = v);
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AnticColors.emerald.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: AnticColors.emeraldLine,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.check_circle_outline_rounded,
                                  size: 14,
                                  color: AnticColors.emerald,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    _humanScheduleSummary(),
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
                      ),
                    ),
                  ],

                  if (_category == TriggerCategory.eventBased ||
                      _category == TriggerCategory.conditional ||
                      _category == TriggerCategory.agentToAgent) ...[
                    const SizedBox(height: Gap.sm),
                    TextFormField(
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

                  if (_category == TriggerCategory.conditional) ...[
                    const SizedBox(height: Gap.sm),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            key: const ValueKey('trigger-cond-field'),
                            controller: _condFieldCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Data field *',
                              hintText: 'e.g. usage_pct',
                            ),
                            validator: (v) {
                              if (_category == TriggerCategory.conditional &&
                                  (v ?? '').trim().isEmpty) {
                                return 'Enter a field name.';
                              }
                              return null;
                            },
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
                          child: TextFormField(
                            key: const ValueKey('trigger-cond-value'),
                            controller: _condValCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Threshold *',
                              hintText: '80',
                            ),
                            validator: (v) {
                              if (_category == TriggerCategory.conditional &&
                                  (v ?? '').trim().isEmpty) {
                                return 'Required';
                              }
                              return null;
                            },
                          ),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: Gap.md),
                  AnticRichTextEditor(
                    controller: _templateCtrl,
                    label: '3. Prompt / payload mapping (optional)',
                    hintText:
                        'Tell the agent what to do when triggered, e.g. Handle {{event.topic}}: {{payload.summary}}',
                    minLines: 3,
                    maxLines: 7,
                    showFormattingToolbar: false,
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final tok in const [
                        '{{event.topic}}',
                        '{{payload.prompt}}',
                        '{{payload.summary}}',
                        '{{event.timestamp}}',
                      ])
                        ActionChip(
                          label: Text(
                            tok,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontFamily: 'monospace',
                            ),
                          ),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _insertTemplateVar(tok),
                        ),
                    ],
                  ),
                  const SizedBox(height: Gap.xs),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () =>
                          setState(() => _showPolicy = !_showPolicy),
                      icon: Icon(
                        _showPolicy
                            ? Icons.expand_less_rounded
                            : Icons.shield_outlined,
                        size: 14,
                      ),
                      label: Text(
                        _showPolicy
                            ? 'Hide Execution Policy'
                            : 'Execution Policy (Retries: $_maxRetries, Concurrency: $_maxConcurrent, Cooldown: ${_cooldownSec == 0 ? 'None' : '${_cooldownSec}s'})',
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
                              if (v != null) {
                                setState(() => _maxConcurrent = v);
                              }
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
                  if (_formError != null) ...[
                    InlineMessage.error(_formError!),
                    const SizedBox(height: Gap.sm),
                  ],
                  AnticButton(
                    key: const ValueKey('trigger-save-btn'),
                    label: _saving
                        ? 'Saving…'
                        : (_editingId == null
                              ? 'Save Trigger'
                              : 'Update Trigger'),
                    icon: _saving ? null : Icons.check_rounded,
                    onPressed: _saving ? null : _saveTrigger,
                  ),
                ],
              ),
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
          AnticBoundedListContainer(
            itemCount: _triggers.length,
            estimatedItemHeight: 112.0,
            maxHeight: 380.0,
            itemBuilder: (context, idx) {
              final t = _triggers[idx];
              return Container(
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
                          'Runs: ${formatCompactCount(t.activationCount)}'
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
                            final ok = await confirmAnticDelete(
                              context,
                              title: 'Delete Trigger?',
                              message: 'Delete trigger "${t.name}"?',
                              confirmLabel: 'Delete',
                            );
                            if (!ok || !mounted) return;
                            await _store.deleteTrigger(
                              widget.workspaceId,
                              widget.agent.id,
                              t.id,
                            );
                            if (mounted) await _load();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ],
        if (_history.isNotEmpty) ...[
          const SizedBox(height: Gap.md),
          Text(
            'Recent Trigger Activations (${formatCompactCount(_history.length)})',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AnticColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          AnticBoundedListContainer(
            itemCount: _history.length,
            estimatedItemHeight: 58.0,
            maxHeight: 280.0,
            itemBuilder: (context, idx) {
              final h = _history[idx];
              return Container(
                margin: const EdgeInsets.only(bottom: 5),
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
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
                          '${h.status.label} · ${formatCompactCount(h.attempts)}x · ${h.durationMs}ms',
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
              );
            },
          ),
        ],
      ],
    );
  }
}

class _QuickTemplateChip extends StatelessWidget {
  const _QuickTemplateChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: AnticColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AnticColors.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: AnticColors.emerald),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AnticColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategorySelectChip extends StatelessWidget {
  const _CategorySelectChip({
    required this.category,
    required this.selected,
    required this.icon,
    required this.onTap,
  });

  final TriggerCategory category;
  final bool selected;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: ValueKey('trigger-cat-${category.wireName}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? AnticColors.emerald.withValues(alpha: 0.16)
              : AnticColors.surface,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected ? AnticColors.emerald : AnticColors.hairline,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected
                  ? AnticColors.emerald
                  : AnticColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              category.label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected
                    ? AnticColors.textPrimary
                    : AnticColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
