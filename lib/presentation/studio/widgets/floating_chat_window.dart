import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../application/agent/studio_controller.dart';
import '../../../application/app_prefs_provider.dart';
import '../../../application/providers.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/agent_icons.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../domain/agent/agent.dart';
import '../../../domain/agent/agent_repository.dart';
import '../../../domain/agent/agent_types.dart';
import 'shared_chat_widgets.dart';

/// Floating, draggable, resizable & dockable per-agent Chat Window.
///
/// Multiple agent windows can be opened simultaneously, moved freely, resized
/// from the bottom-right corner, or docked to the left, right, or bottom edge.
/// Supports Mixed / Human / Agent conversation filters, retention settings,
/// and orchestrator-to-child delegation (new or resumed thread).
class FloatingChatWindow extends ConsumerStatefulWidget {
  const FloatingChatWindow({
    super.key,
    required this.workspaceId,
    required this.agent,
    required this.allAgents,
    required this.windowState,
    required this.canvasSize,
    required this.onFocus,
    required this.onClose,
    required this.onUpdateWindow,
    required this.onDelegateToChild,
    required this.onPromptSent,
  });

  final String workspaceId;
  final AgentEntity agent;
  final List<AgentEntity> allAgents;
  final ChatWindowState windowState;
  final Size canvasSize;
  final VoidCallback onFocus;
  final VoidCallback onClose;
  final void Function({Offset? offset, Size? size, ChatWindowDock? dock})
  onUpdateWindow;
  final Future<String> Function({
    required String toAgentId,
    required String prompt,
    String? resumeConversationId,
  })
  onDelegateToChild;
  final VoidCallback onPromptSent;

  @override
  ConsumerState<FloatingChatWindow> createState() => _FloatingChatWindowState();
}

class _FloatingChatWindowState extends ConsumerState<FloatingChatWindow> {
  static const _uuid = Uuid();

  ConversationFilter _filter = ConversationFilter.mixed;
  bool _showHistory = true;
  bool _showSettings = false;
  bool _showDelegateBar = false;
  String? _activeConvId;
  List<AgentMessage> _messages = const [];
  String _retention = 'unlimited';

  // Delegation controls
  String? _delegateTargetId;
  String? _delegateResumeConvId;
  List<AgentConversation> _targetConversations = const [];

  final _searchCtrl = TextEditingController();
  final _draftCtrl = TextEditingController();

  AgentRepository get _repo => ref.read(agentRepositoryProvider);

  List<AgentEntity> get _children => widget.allAgents
      .where((a) => a.parentId == widget.agent.id)
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _loadRetention();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _draftCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRetention() async {
    final saved = await _repo.readStudioPref(
      widget.workspaceId,
      'retention_${widget.agent.id}',
    );
    if (saved != null && mounted) {
      setState(() => _retention = saved);
    }
  }

  Future<void> _saveRetention(String val) async {
    setState(() => _retention = val);
    await _repo.writeStudioPref(
      widget.workspaceId,
      'retention_${widget.agent.id}',
      val,
    );
  }

  Future<void> _selectConversation(String id) async {
    final msgs = await _repo.listMessages(id);
    if (mounted) {
      setState(() {
        _activeConvId = id;
        _messages = msgs;
      });
    }
  }

  Future<void> _createNewChat() async {
    final id = _uuid.v4();
    await _repo.saveConversation(
      AgentConversation(
        id: id,
        agentId: widget.agent.id,
        title: 'Chat ${DateTime.now().hour}:${DateTime.now().minute.toString().padLeft(2, '0')}',
        channel: ConversationChannel.human,
        updatedAt: DateTime.now(),
      ),
    );
    ref.invalidate(agentResourcesProvider(widget.agent.id));
    await _selectConversation(id);
  }

  Future<void> _loadTargetConversations(String childId) async {
    final res = await _repo.loadResources(childId);
    if (mounted) {
      setState(() {
        _delegateTargetId = childId;
        _targetConversations = res.conversations
            .where((c) => c.channel == ConversationChannel.agent)
            .toList(growable: false);
        _delegateResumeConvId = null;
      });
    }
  }

  Future<void> _send() async {
    final text = _draftCtrl.text.trim();
    if (text.isEmpty) return;

    if (_showDelegateBar && _delegateTargetId != null) {
      _draftCtrl.clear();
      await widget.onDelegateToChild(
        toAgentId: _delegateTargetId!,
        prompt: text,
        resumeConversationId: _delegateResumeConvId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Delegated prompt recorded & animated on canvas.'),
          ),
        );
      }
      return;
    }

    var convId = _activeConvId;
    if (convId == null) {
      convId = _uuid.v4();
      await _repo.saveConversation(
        AgentConversation(
          id: convId,
          agentId: widget.agent.id,
          title: text.length > 32 ? '${text.substring(0, 32)}…' : text,
          channel: ConversationChannel.human,
          updatedAt: DateTime.now(),
        ),
      );
      ref.invalidate(agentResourcesProvider(widget.agent.id));
    }

    await _repo.addMessage(
      AgentMessage(
        id: _uuid.v4(),
        conversationId: convId,
        role: 'user',
        content: text,
        createdAt: DateTime.now(),
      ),
    );
    _draftCtrl.clear();
    widget.onPromptSent();
    await _selectConversation(convId);
  }

  @override
  Widget build(BuildContext context) {
    final resourcesAsync = ref.watch(agentResourcesProvider(widget.agent.id));
    final w = widget.windowState;
    final cs = widget.canvasSize;

    // Compute exact window rectangle based on dock mode.
    const margin = 10.0;
    final double left;
    final double top;
    final double width;
    final double height;

    switch (w.dock) {
      case ChatWindowDock.floating:
        width = w.size.width.clamp(300.0, math.max(300.0, cs.width - 20));
        height = w.size.height.clamp(260.0, math.max(260.0, cs.height - 20));
        left = w.offset.dx.clamp(
          margin,
          math.max(margin, cs.width - width - margin),
        );
        top = w.offset.dy.clamp(
          margin,
          math.max(margin, cs.height - height - margin),
        );
      case ChatWindowDock.left:
        left = margin;
        top = margin;
        width = (cs.width * 0.36).clamp(300.0, 460.0);
        height = math.max(240.0, cs.height - margin * 2);
      case ChatWindowDock.right:
        width = (cs.width * 0.36).clamp(300.0, 460.0);
        height = math.max(240.0, cs.height - margin * 2);
        left = math.max(margin, cs.width - width - margin);
        top = margin;
      case ChatWindowDock.bottom:
        width = math.max(300.0, cs.width - margin * 2);
        height = (cs.height * 0.42).clamp(240.0, 380.0);
        left = margin;
        top = math.max(margin, cs.height - height - margin);
    }

    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: GestureDetector(
        onTapDown: (_) => widget.onFocus(),
        child: Material(
          key: ValueKey('chat-window-${widget.agent.id}'),
          color: AnticColors.obsidian.withValues(alpha: 0.98),
          elevation: 18,
          shadowColor: AnticColors.shadow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AnticRadii.panel - 4),
            side: BorderSide(color: AnticColors.emeraldLine),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Column(
                children: [
                  _buildTitleBar(w),
                  const Divider(height: 1),
                  if (_showSettings)
                    resourcesAsync.maybeWhen(
                      data: (res) => _buildSettingsStrip(res.brain),
                      orElse: () => const SizedBox.shrink(),
                    ),
                  Expanded(
                    child: resourcesAsync.when(
                      loading: () => const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      error: (e, _) => Center(child: Text('$e')),
                      data: (res) {
                        final conversations = _filterConversations(
                          res.conversations,
                        );
                        if (_activeConvId == null && conversations.isNotEmpty) {
                          Future.microtask(
                            () => _selectConversation(conversations.first.id),
                          );
                        }
                        return Row(
                          children: [
                            if (_showHistory && width >= 400) ...[
                              SizedBox(
                                width: 162,
                                child: _buildHistoryColumn(conversations),
                              ),
                              const VerticalDivider(width: 1),
                            ],
                            Expanded(
                              child: _buildChatArea(conversations),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
              if (w.dock == ChatWindowDock.floating) ..._buildResizeHandles(
                left: left,
                top: top,
                width: width,
                height: height,
                cs: cs,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 8-way resize handles (all 4 edges + all 4 corners) when floating.
  List<Widget> _buildResizeHandles({
    required double left,
    required double top,
    required double width,
    required double height,
    required Size cs,
  }) {
    const edge = 7.0;
    const corner = 14.0;
    const minW = 320.0;
    const minH = 260.0;

    void resize({
      double dLeft = 0,
      double dTop = 0,
      double dRight = 0,
      double dBottom = 0,
    }) {
      var newL = left;
      var newT = top;
      var newW = width + dRight - dLeft;
      var newH = height + dBottom - dTop;

      if (dLeft != 0) {
        final clampedW = newW.clamp(minW, cs.width - 20);
        newL = left + (width - clampedW);
        newW = clampedW;
      } else {
        newW = newW.clamp(minW, cs.width - left - 10);
      }

      if (dTop != 0) {
        final clampedH = newH.clamp(minH, cs.height - 20);
        newT = top + (height - clampedH);
        newH = clampedH;
      } else {
        newH = newH.clamp(minH, cs.height - top - 10);
      }

      widget.onUpdateWindow(
        offset: Offset(newL.clamp(8.0, cs.width - minW), newT.clamp(8.0, cs.height - minH)),
        size: Size(newW, newH),
      );
    }

    Widget handle({
      double? l,
      double? t,
      double? r,
      double? b,
      double? w,
      double? h,
      required MouseCursor cursor,
      required void Function(DragUpdateDetails) onDrag,
      Widget? child,
    }) => Positioned(
      left: l,
      top: t,
      right: r,
      bottom: b,
      width: w,
      height: h,
      child: MouseRegion(
        cursor: cursor,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onPanUpdate: onDrag,
          child: child ?? const SizedBox.expand(),
        ),
      ),
    );

    return [
      // 4 edges
      handle(l: corner, r: corner, t: 0, h: edge, cursor: SystemMouseCursors.resizeUpDown, onDrag: (d) => resize(dTop: d.delta.dy)),
      handle(l: corner, r: corner, b: 0, h: edge, cursor: SystemMouseCursors.resizeUpDown, onDrag: (d) => resize(dBottom: d.delta.dy)),
      handle(t: corner, b: corner, l: 0, w: edge, cursor: SystemMouseCursors.resizeLeftRight, onDrag: (d) => resize(dLeft: d.delta.dx)),
      handle(t: corner, b: corner, r: 0, w: edge, cursor: SystemMouseCursors.resizeLeftRight, onDrag: (d) => resize(dRight: d.delta.dx)),
      // 4 corners
      handle(l: 0, t: 0, w: corner, h: corner, cursor: SystemMouseCursors.resizeUpLeftDownRight, onDrag: (d) => resize(dLeft: d.delta.dx, dTop: d.delta.dy)),
      handle(r: 0, t: 0, w: corner, h: corner, cursor: SystemMouseCursors.resizeUpRightDownLeft, onDrag: (d) => resize(dRight: d.delta.dx, dTop: d.delta.dy)),
      handle(l: 0, b: 0, w: corner, h: corner, cursor: SystemMouseCursors.resizeUpRightDownLeft, onDrag: (d) => resize(dLeft: d.delta.dx, dBottom: d.delta.dy)),
      handle(
        r: 0,
        b: 0,
        w: corner + 4,
        h: corner + 4,
        cursor: SystemMouseCursors.resizeUpLeftDownRight,
        onDrag: (d) => resize(dRight: d.delta.dx, dBottom: d.delta.dy),
        child: Align(
          alignment: Alignment.bottomRight,
          child: Icon(
            Icons.drag_handle_rounded,
            size: 12,
            color: AnticColors.textMuted,
          ),
        ),
      ),
    ];
  }

  List<AgentConversation> _filterConversations(List<AgentConversation> all) {
    final q = _searchCtrl.text.trim().toLowerCase();
    return all.where((c) {
      if (_filter == ConversationFilter.human &&
          c.channel != ConversationChannel.human) {
        return false;
      }
      if (_filter == ConversationFilter.agent &&
          c.channel != ConversationChannel.agent) {
        return false;
      }
      return q.isEmpty || c.title.toLowerCase().contains(q);
    }).toList(growable: false);
  }

  Widget _buildTitleBar(ChatWindowState w) {
    return GestureDetector(
      onPanUpdate: (d) {
        widget.onFocus();
        if (w.dock != ChatWindowDock.floating) {
          widget.onUpdateWindow(
            dock: ChatWindowDock.floating,
            offset: const Offset(80, 60) + d.delta,
          );
        } else {
          widget.onUpdateWindow(offset: w.offset + d.delta);
        }
      },
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        color: AnticColors.surfaceRaised,
        child: Row(
          children: [
            Icon(
              AgentIconCatalog.resolve(widget.agent.iconKey),
              size: 16,
              color: AnticColors.emerald,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                widget.agent.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.textPrimary,
                ),
              ),
            ),
            _TitleIcon(
              tooltip: 'Conversation history',
              icon: Icons.forum_outlined,
              active: _showHistory,
              onTap: () => setState(() => _showHistory = !_showHistory),
            ),
            _TitleIcon(
              tooltip: 'Chat settings & retention',
              icon: Icons.tune_rounded,
              active: _showSettings,
              onTap: () => setState(() => _showSettings = !_showSettings),
            ),
            _TitleIcon(
              tooltip: 'Dock left',
              icon: Icons.align_horizontal_left_rounded,
              active: w.dock == ChatWindowDock.left,
              onTap: () => widget.onUpdateWindow(
                dock: w.dock == ChatWindowDock.left
                    ? ChatWindowDock.floating
                    : ChatWindowDock.left,
              ),
            ),
            _TitleIcon(
              tooltip: 'Dock bottom',
              icon: Icons.align_vertical_bottom_rounded,
              active: w.dock == ChatWindowDock.bottom,
              onTap: () => widget.onUpdateWindow(
                dock: w.dock == ChatWindowDock.bottom
                    ? ChatWindowDock.floating
                    : ChatWindowDock.bottom,
              ),
            ),
            _TitleIcon(
              tooltip: 'Dock right',
              icon: Icons.align_horizontal_right_rounded,
              active: w.dock == ChatWindowDock.right,
              onTap: () => widget.onUpdateWindow(
                dock: w.dock == ChatWindowDock.right
                    ? ChatWindowDock.floating
                    : ChatWindowDock.right,
              ),
            ),
            _TitleIcon(
              key: ValueKey('chat-close-${widget.agent.id}'),
              tooltip: 'Close chat window',
              icon: Icons.close_rounded,
              onTap: widget.onClose,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsStrip(AgentBrain brain) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        border: Border(bottom: BorderSide(color: AnticColors.hairline)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '${brain.provider} · ${brain.modelName} (T=${brain.temperature.toStringAsFixed(1)})',
            style: TextStyle(
              fontSize: 11.5,
              color: AnticColors.textSecondary,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Retention: ',
                style: TextStyle(fontSize: 11.5, color: AnticColors.textMuted),
              ),
              DropdownButton<String>(
                value: _retention,
                isDense: true,
                underline: const SizedBox.shrink(),
                dropdownColor: AnticColors.obsidian,
                style: TextStyle(
                  fontSize: 11.5,
                  color: AnticColors.emerald,
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'unlimited',
                    child: Text('Unlimited'),
                  ),
                  DropdownMenuItem(value: '50', child: Text('Last 50')),
                  DropdownMenuItem(value: '200', child: Text('Last 200')),
                ],
                onChanged: (v) {
                  if (v != null) _saveRetention(v);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryColumn(List<AgentConversation> conversations) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            children: [
              SizedBox(
                height: 30,
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: ValueKey('chat-new-${widget.agent.id}'),
                  onPressed: _createNewChat,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AnticColors.emerald,
                    side: BorderSide(color: AnticColors.mutedEmerald),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 14),
                  label: const Text('New Chat', style: TextStyle(fontSize: 11.5)),
                ),
              ),
              const SizedBox(height: 6),
              // Mixed / Human / Agent filter pills
              Row(
                children: [
                  for (final f in ConversationFilter.values)
                    Expanded(
                      child: InkWell(
                        key: ValueKey('chat-filter-${f.name}'),
                        onTap: () => setState(() => _filter = f),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            color: _filter == f
                                ? AnticColors.mutedEmerald
                                : Colors.transparent,
                          ),
                          child: Text(
                            f.label,
                            style: TextStyle(
                              fontSize: 10,
                              color: _filter == f
                                  ? AnticColors.textPrimary
                                  : AnticColors.textSecondary,
                              fontWeight: _filter == f
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: conversations.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      'No chats',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: conversations.length,
                  itemBuilder: (context, i) {
                    final c = conversations[i];
                    final active = c.id == _activeConvId;
                    final isAgent = c.channel == ConversationChannel.agent;
                    return InkWell(
                      onTap: () => _selectConversation(c.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 7,
                        ),
                        color: active
                            ? AnticColors.emerald.withValues(alpha: 0.12)
                            : Colors.transparent,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: active
                                    ? AnticColors.textPrimary
                                    : AnticColors.textSecondary,
                                fontWeight: active
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              isAgent
                                  ? 'Agent'
                                  : ref.watch(appPrefsProvider).displayName,
                              style: TextStyle(
                                fontSize: 9.5,
                                color: isAgent
                                    ? AnticColors.heritageGold
                                    : AnticColors.softEmerald,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildChatArea(List<AgentConversation> conversations) {
    final kids = _children;
    return Column(
      children: [
        Expanded(
          child: _messages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Gap.md),
                    child: Text(
                      'Start a conversation or delegate a task below.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ),
                )
              : AnticKeyboardScrollScope(
                  builder: (context, scrollCtrl) => SelectionArea(
                    child: ListView.builder(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.all(Gap.md),
                      itemCount: _messages.length,
                  itemBuilder: (context, i) {
                    final m = _messages[i];
                    final isUser = m.role == 'user';
                    final isDelegator = m.role == 'delegator';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: isUser
                              ? AnticColors.mutedEmerald.withValues(alpha: 0.35)
                              : isDelegator
                              ? AnticColors.heritageGold.withValues(alpha: 0.10)
                              : AnticColors.surfaceRaised,
                          border: Border.all(
                            color: isDelegator
                                ? AnticColors.heritageGold.withValues(
                                    alpha: 0.45,
                                  )
                                : AnticColors.hairline,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isUser
                                  ? ref
                                        .watch(appPrefsProvider)
                                        .displayName
                                        .toUpperCase()
                                  : isDelegator
                                  ? 'AGENT DELEGATION'
                                  : widget.agent.name.toUpperCase(),
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                color: isDelegator
                                    ? AnticColors.heritageGold
                                    : AnticColors.emerald,
                              ),
                            ),
                            const SizedBox(height: 3),
                            if (isUser)
                              Text(
                                m.content,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AnticColors.textPrimary,
                                  height: 1.35,
                                ),
                              )
                            else
                              AnticAssistantReplyBody(content: m.content),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
        ),
        if (kids.isNotEmpty && _showDelegateBar)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: AnticColors.surfaceInput,
              border: Border(top: BorderSide(color: AnticColors.hairline)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.alt_route_rounded,
                      size: 14,
                      color: AnticColors.heritageGold,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        isDense: true,
                        underline: const SizedBox.shrink(),
                        dropdownColor: AnticColors.obsidian,
                        hint: const Text(
                          'Select child agent to delegate…',
                          style: TextStyle(fontSize: 11.5),
                        ),
                        value: _delegateTargetId,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AnticColors.textPrimary,
                        ),
                        items: [
                          for (final c in kids)
                            DropdownMenuItem(value: c.id, child: Text(c.name)),
                        ],
                        onChanged: (v) {
                          if (v != null) _loadTargetConversations(v);
                        },
                      ),
                    ),
                  ],
                ),
                if (_delegateTargetId != null) ...[
                  const SizedBox(height: 4),
                  DropdownButton<String?>(
                    isExpanded: true,
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    dropdownColor: AnticColors.obsidian,
                    value: _delegateResumeConvId,
                    style: TextStyle(
                      fontSize: 11,
                      color: AnticColors.textSecondary,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Start new delegated thread'),
                      ),
                      for (final tc in _targetConversations)
                        DropdownMenuItem<String?>(
                          value: tc.id,
                          child: Text('Resume: ${tc.title}'),
                        ),
                    ],
                    onChanged: (v) =>
                        setState(() => _delegateResumeConvId = v),
                  ),
                ],
              ],
            ),
          ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              if (kids.isNotEmpty)
                Tooltip(
                  message: 'Delegate prompt to a child agent',
                  child: IconButton(
                    key: ValueKey('chat-delegate-toggle-${widget.agent.id}'),
                    onPressed: () {
                      setState(() => _showDelegateBar = !_showDelegateBar);
                      if (_showDelegateBar &&
                          _delegateTargetId == null &&
                          kids.isNotEmpty) {
                        _loadTargetConversations(kids.first.id);
                      }
                    },
                    icon: const Icon(Icons.alt_route_rounded, size: 17),
                    color: _showDelegateBar
                        ? AnticColors.heritageGold
                        : AnticColors.textSecondary,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              Expanded(
                child: TextField(
                  key: ValueKey('chat-input-${widget.agent.id}'),
                  controller: _draftCtrl,
                  onSubmitted: (_) => _send(),
                  style: const TextStyle(fontSize: 12.5),
                  decoration: InputDecoration(
                    hintText: _showDelegateBar
                        ? 'Delegate task prompt…'
                        : 'Message ${widget.agent.name}…',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                key: ValueKey('chat-send-${widget.agent.id}'),
                onPressed: _send,
                icon: const Icon(Icons.send_rounded, size: 17),
                color: AnticColors.emerald,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TitleIcon extends StatelessWidget {
  const _TitleIcon({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(
            icon,
            size: 15,
            color: active ? AnticColors.emerald : AnticColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
