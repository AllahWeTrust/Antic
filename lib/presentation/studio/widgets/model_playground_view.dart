import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../application/speech/workspace_speech_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../core/widgets/provider_logo.dart';
import '../../../domain/model/model_capabilities.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_types.dart';
import '../../../domain/platform/tts_service.dart';
import '../../../domain/workspace/workspace.dart';
import '../../../infrastructure/model/attachment_processor.dart';
import '../../../infrastructure/platform/clipboard_image_service.dart';
import 'live_voice_bar.dart';

/// Full-featured Model Playground chat view (strictly isolated from Agent Studio):
/// - Model switching mid-conversation preserving history & recording per-message modelRef
/// - Image / Document / Audio attachments with validation, previews & capability checks
/// - Native platform TTS (Play / Pause / Resume / Stop / Voice / Speed) per assistant reply
/// - Antigravity-style bottom-right Model, Reasoning Effort & Generation Settings popup
class ModelPlaygroundView extends ConsumerStatefulWidget {
  const ModelPlaygroundView({
    super.key,
    required this.workspace,
    required this.hub,
    required this.controller,
    this.initialModelId,
  });

  final Workspace workspace;
  final ModelHubState hub;
  final ModelHubController controller;
  final String? initialModelId;

  @override
  ConsumerState<ModelPlaygroundView> createState() =>
      _ModelPlaygroundViewState();
}

class _ModelPlaygroundViewState extends ConsumerState<ModelPlaygroundView> {
  String? _selectedModelId;
  String? _sidebarModelFilterId;
  final _draftCtrl = TextEditingController();
  late final FocusNode _draftFocusNode = FocusNode(
    onKeyEvent: (node, event) {
      if (event is KeyDownEvent) {
        if ((event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
            !HardwareKeyboard.instance.isShiftPressed) {
          if (_activeModel != null && !widget.hub.isSendingPlayground) {
            unawaited(_send());
          }
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.keyV &&
            (HardwareKeyboard.instance.isControlPressed ||
                HardwareKeyboard.instance.isMetaPressed)) {
          unawaited(_tryAttachClipboardImage());
          return KeyEventResult.ignored;
        }
      }
      return KeyEventResult.ignored;
    },
  );
  final _sysPromptCtrl = TextEditingController();
  double _temperature = 0.7;
  double _topP = 0.95;
  int _maxTokens = 2048;
  String _reasoningEffort = '';

  final List<PlaygroundAttachment> _stagedAttachments = [];
  String? _attachmentError;
  bool _showSettingsPopup = false;

  // TTS state (decoupled from LLM generation settings)
  StreamSubscription<TtsPlaybackState>? _ttsSub;
  TtsPlaybackState _ttsState = const TtsPlaybackState();
  List<TtsVoice> _voices = const [];
  String? _selectedVoiceId;
  double _ttsRate = 1.0;

  @override
  void initState() {
    super.initState();
    _selectedModelId = widget.initialModelId;
    _syncFromActiveConversation();

    final tts = ref.read(ttsServiceProvider);
    _ttsState = tts.state;
    _ttsSub = tts.stateStream.listen((s) {
      if (mounted) setState(() => _ttsState = s);
    });
    unawaited(_loadVoices());
  }

  Future<void> _loadVoices() async {
    final voices = await ref.read(ttsServiceProvider).listVoices();
    if (!mounted) return;
    setState(() {
      _voices = voices;
      if (_selectedVoiceId == null && voices.isNotEmpty) {
        _selectedVoiceId = voices.first.id;
      }
    });
  }

  @override
  void didUpdateWidget(covariant ModelPlaygroundView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hub.activePlaygroundConvId !=
        widget.hub.activePlaygroundConvId) {
      _syncFromActiveConversation();
    }
  }

  void _syncFromActiveConversation() {
    final conv = _activeConversation;
    if (conv == null) {
      final model = _activeModel;
      if (model != null) {
        final caps = ModelCapabilitiesResolver.resolve(
          model,
          connection: _connectionFor(model),
        );
        _temperature = caps.defaultTemperature;
        _topP = caps.defaultTopP;
        _maxTokens = caps.defaultMaxTokens;
        _reasoningEffort = caps.defaultReasoningEffort;
      }
      return;
    }
    _selectedModelId = conv.modelId;
    _temperature = conv.temperature;
    _topP = conv.topP;
    _maxTokens = conv.maxTokens;
    _reasoningEffort = conv.reasoningEffort;
    _sysPromptCtrl.text = conv.systemPrompt;
  }

  @override
  void dispose() {
    _ttsSub?.cancel();
    _draftFocusNode.dispose();
    _draftCtrl.dispose();
    _sysPromptCtrl.dispose();
    super.dispose();
  }

  ModelPlaygroundConversation? get _activeConversation {
    final id = widget.hub.activePlaygroundConvId;
    if (id == null) return null;
    return widget.hub.playgroundConversations
        .where((c) => c.id == id)
        .firstOrNull;
  }

  WorkspaceModel? get _activeModel {
    if (widget.hub.models.isEmpty) return null;
    return widget.hub.models
            .where((m) => m.id == _selectedModelId)
            .firstOrNull ??
        widget.hub.models.first;
  }

  ProviderConnection? _connectionFor(WorkspaceModel? model) {
    if (model == null || model.providerConnectionId == null) return null;
    return widget.hub.providers
        .where((p) => p.id == model.providerConnectionId)
        .firstOrNull;
  }

  Future<void> _persistSettings() async {
    final convId = widget.hub.activePlaygroundConvId;
    final model = _activeModel;
    if (convId == null || model == null) return;
    await widget.controller.updatePlaygroundConversationSettings(
      convId: convId,
      modelId: model.id,
      systemPrompt: _sysPromptCtrl.text,
      temperature: _temperature,
      topP: _topP,
      maxTokens: _maxTokens,
      reasoningEffort: _reasoningEffort,
    );
  }

  void _switchModel(WorkspaceModel nextModel) {
    final caps = ModelCapabilitiesResolver.resolve(
      nextModel,
      connection: _connectionFor(nextModel),
    );
    setState(() {
      _selectedModelId = nextModel.id;
      _temperature = caps.defaultTemperature;
      _topP = caps.defaultTopP;
      _maxTokens = caps.defaultMaxTokens;
      _reasoningEffort = caps.defaultReasoningEffort;
    });
    unawaited(_persistSettings());
  }

  void _resetToModelDefaults(WorkspaceModel model) {
    final caps = ModelCapabilitiesResolver.resolve(
      model,
      connection: _connectionFor(model),
    );
    setState(() {
      _temperature = caps.defaultTemperature;
      _topP = caps.defaultTopP;
      _maxTokens = caps.defaultMaxTokens;
      _reasoningEffort = caps.defaultReasoningEffort;
      _sysPromptCtrl.clear();
    });
    unawaited(_persistSettings());
  }

  Future<void> _tryAttachClipboardImage() async {
    final path = await ClipboardImageService.readImageToTempFile();
    if (path == null || !mounted) return;
    try {
      final att = await AttachmentProcessor.processFile(filePath: path);
      if (!mounted) return;
      setState(() {
        _stagedAttachments.add(att);
        _attachmentError = null;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _attachmentError = e.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _pickAttachments() async {
    setState(() => _attachmentError = null);
    final picked = await ref.read(nativeFilePickerProvider).pickFiles(
          allowMultiple: true,
          allowedExtensions: AttachmentProcessor.allAllowedExtensions,
        );
    if (picked.isEmpty || !mounted) return;
    final errors = <String>[];
    final added = <PlaygroundAttachment>[];
    for (final f in picked) {
      try {
        final att = await AttachmentProcessor.processFile(
          filePath: f.path,
          fileName: f.name,
        );
        added.add(att);
      } catch (e) {
        errors.add(e.toString().replaceFirst('Exception: ', ''));
      }
    }
    if (!mounted) return;
    setState(() {
      _stagedAttachments.addAll(added);
      if (errors.isNotEmpty) _attachmentError = errors.join(' ');
    });
  }

  Future<void> _renameConversationDialog(ModelPlaygroundConversation conv) async {
    final ctrl = TextEditingController(text: conv.title);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AnticColors.obsidian,
        title: const Text('Rename Chat', style: TextStyle(fontSize: 15)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
          decoration: const InputDecoration(labelText: 'Chat title'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          AnticButton(
            label: 'Save',
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result != null && result.trim().isNotEmpty) {
      await widget.controller.renamePlaygroundConversation(conv.id, result);
    }
  }

  Future<void> _send() async {
    final model = _activeModel;
    final text = _draftCtrl.text.trim();
    if (model == null || (text.isEmpty && _stagedAttachments.isEmpty)) return;

    final toSend = List<PlaygroundAttachment>.from(_stagedAttachments);

    _draftCtrl.clear();
    setState(() {
      _stagedAttachments.clear();
      _attachmentError = null;
      _showSettingsPopup = false;
    });
    await widget.controller.sendPlaygroundPrompt(
      model: model,
      prompt: text,
      systemPrompt: _sysPromptCtrl.text,
      temperature: _temperature,
      topP: _topP,
      maxTokens: _maxTokens,
      reasoningEffort: _reasoningEffort,
      attachments: toSend,
    );
    if (!mounted) return;
    final speechState = ref.read(
      workspaceSpeechControllerProvider(widget.workspace.id),
    );
    if (speechState.settings.autoSpeakResponses) {
      final msgs = ref
          .read(modelHubControllerProvider(widget.workspace.id))
          .activePlaygroundMessages;
      final last = msgs.lastOrNull;
      if (last != null && last.role == 'assistant' && last.content.isNotEmpty) {
        unawaited(
          ref
              .read(
                workspaceSpeechControllerProvider(widget.workspace.id).notifier,
              )
              .speakMessage(messageId: last.id, text: last.content),
        );
      }
    }
  }

  List<String> _compatibilityWarnings(WorkspaceModel? model) {
    if (model == null) return const [];
    final conn = _connectionFor(model);
    final allAtts = <PlaygroundAttachment>[
      ..._stagedAttachments,
      for (final m in widget.hub.activePlaygroundMessages) ...m.attachments,
    ];
    return ModelCapabilitiesResolver.checkAttachmentCompatibility(
      model: model,
      attachments: allAtts,
      connection: conn,
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = _activeModel;
    final conn = _connectionFor(model);
    final caps = model == null
        ? const ModelCapabilities()
        : ModelCapabilitiesResolver.resolve(model, connection: conn);
    final warnings = _compatibilityWarnings(model);
    final allAttsForCheck = <PlaygroundAttachment>[
      ..._stagedAttachments,
      for (final m in widget.hub.activePlaygroundMessages) ...m.attachments,
    ];
    final compatibleAlternatives = warnings.isEmpty
        ? const <WorkspaceModel>[]
        : ModelCapabilitiesResolver.findCompatibleModels(
            allModels: widget.hub.models,
            attachments: allAttsForCheck,
            providers: widget.hub.providers,
          );

    final filteredConvs = _sidebarModelFilterId == null
        ? widget.hub.playgroundConversations
        : widget.hub.playgroundConversations
            .where((c) => c.modelId == _sidebarModelFilterId)
            .toList(growable: false);

    return Row(
      children: [
        // 1. Conversation Sidebar (with optional model filter, never forcibly isolated)
        Container(
          width: 230,
          color: AnticColors.surfaceInput,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(Gap.sm),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Model Chats',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    AnticButton(
                      key: const ValueKey('playground-new-chat'),
                      label: 'New',
                      icon: Icons.add_rounded,
                      variant: AnticButtonVariant.outline,
                      onPressed: model == null
                          ? null
                          : () {
                              setState(() {
                                _stagedAttachments.clear();
                                _attachmentError = null;
                                _temperature = caps.defaultTemperature;
                                _topP = caps.defaultTopP;
                                _maxTokens = caps.defaultMaxTokens;
                                _reasoningEffort = caps.defaultReasoningEffort;
                              });
                              widget.controller.createPlaygroundConversation(
                                modelId: model.id,
                                temperature: caps.defaultTemperature,
                                topP: caps.defaultTopP,
                                maxTokens: caps.defaultMaxTokens,
                                reasoningEffort: caps.defaultReasoningEffort,
                                systemPrompt: _sysPromptCtrl.text,
                              );
                            },
                    ),
                  ],
                ),
              ),
              if (widget.hub.models.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Gap.sm,
                    0,
                    Gap.sm,
                    Gap.sm,
                  ),
                  child: DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: _sidebarModelFilterId,
                    dropdownColor: AnticColors.obsidian,
                    decoration: const InputDecoration(
                      labelText: 'Filter by model',
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('All Models', style: TextStyle(fontSize: 11.5)),
                      ),
                      for (final m in widget.hub.models)
                        DropdownMenuItem<String?>(
                          value: m.id,
                          child: Text(
                            m.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _sidebarModelFilterId = v),
                  ),
                ),
              const Divider(height: 1),
              Expanded(
                child: filteredConvs.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(Gap.md),
                          child: Text(
                            'No Model Playground chats yet.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: AnticColors.textMuted,
                            ),
                          ),
                        ),
                      )
                    : ListView.builder(
                        scrollCacheExtent: const ScrollCacheExtent.pixels(160),
                        itemCount: filteredConvs.length,
                        itemBuilder: (context, i) {
                          final c = filteredConvs[i];
                          final active =
                              c.id == widget.hub.activePlaygroundConvId;
                          final convModel = widget.hub.models
                              .where((m) => m.id == c.modelId)
                              .firstOrNull;
                          return ListTile(
                            dense: true,
                            selected: active,
                            title: Text(
                              c.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                            subtitle: convModel == null
                                ? null
                                : Text(
                                    convModel.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: AnticColors.textMuted,
                                    ),
                                  ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Rename chat',
                                  constraints: const BoxConstraints(),
                                  padding: const EdgeInsets.all(4),
                                  icon: Icon(
                                    Icons.edit_outlined,
                                    size: 14,
                                    color: AnticColors.textMuted,
                                  ),
                                  onPressed: () => _renameConversationDialog(c),
                                ),
                                IconButton(
                                  tooltip: 'Delete chat',
                                  constraints: const BoxConstraints(),
                                  padding: const EdgeInsets.all(4),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 15,
                                    color: AnticColors.textMuted,
                                  ),
                                  onPressed: () async {
                                    final ok = await confirmAnticDelete(
                                      context,
                                      title: 'Delete Chat?',
                                      message:
                                          'Permanently delete "${c.title}" and all its messages?',
                                    );
                                    if (ok) {
                                      await widget.controller
                                          .deletePlaygroundConversation(c.id);
                                    }
                                  },
                                ),
                              ],
                            ),
                            onTap: () => widget.controller
                                .selectPlaygroundConversation(c.id),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
        const VerticalDivider(width: 1),

        // 2. Main Chat Area + Antigravity-style Composer & Model Popup
        Expanded(
          child: Stack(
            children: [
              Column(
                children: [
                  // Attachment/Model Compatibility Warnings (chat errors spawn inline below the user's message)
                  if (_attachmentError != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Gap.md,
                        Gap.sm,
                        Gap.md,
                        0,
                      ),
                      child: InlineMessage.error(_attachmentError!),
                    ),
                  if (warnings.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.fromLTRB(
                        Gap.md,
                        Gap.sm,
                        Gap.md,
                        0,
                      ),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AnticColors.heritageGold.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AnticColors.heritageGold.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            warnings.join(' '),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AnticColors.textPrimary,
                            ),
                          ),
                          if (compatibleAlternatives.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final alt in compatibleAlternatives.take(4))
                                  ActionChip(
                                    label: Text(
                                      'Switch to ${alt.name}',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    onPressed: () => _switchModel(alt),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),

                  // Message History
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, paneBox) {
                        final maxHumanW =
                            (paneBox.maxWidth - Gap.lg * 2) * 0.77;
                        final msgs = widget.hub.activePlaygroundMessages;
                        final isStreaming = widget.hub.isSendingPlayground;
                        final streamingText =
                            widget.hub.streamingPlaygroundText;
                        if (msgs.isEmpty && !isStreaming) {
                          return Center(
                            child: Text(
                              'Direct human-to-model Playground. Switch models anytime — history stays preserved.',
                              style: TextStyle(
                                fontSize: 13,
                                color: AnticColors.textMuted,
                              ),
                            ),
                          );
                        }
                        return SelectionArea(
                          child: ListView.builder(
                            padding: const EdgeInsets.all(Gap.lg),
                            scrollCacheExtent: const ScrollCacheExtent.pixels(220),
                            itemCount: msgs.length + (isStreaming ? 1 : 0),
                            itemBuilder: (context, i) {
                              if (i == msgs.length && isStreaming) {
                                return _buildStreamingBubble(
                                  streamingText,
                                  model?.name ?? '',
                                );
                              }
                              final m = msgs[i];
                              if (m.role == 'user') {
                                return _buildHumanBubble(m, maxHumanW);
                              }
                              if (m.role == 'error') {
                                return _buildErrorBubble(m);
                              }
                              return _buildAssistantBubble(m);
                            },
                          ),
                        );
                      },
                    ),
                  ),

                  // Visible attachment validation error banner (e.g. file > 25 MB or unsupported ext)
                  if (_attachmentError != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Gap.md, 4, Gap.md, 4),
                      child: InlineMessage.error(_attachmentError!),
                    ),

                  // Staged Attachment Previews above Composer
                  if (_stagedAttachments.isNotEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: Gap.md,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AnticColors.surfaceInput,
                        border: Border(
                          top: BorderSide(color: AnticColors.hairline),
                        ),
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final att in _stagedAttachments)
                            _AttachmentChip(
                              attachment: att,
                              onRemove: () => setState(
                                () => _stagedAttachments.removeWhere(
                                  (a) => a.id == att.id,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                  // Bottom Composer Row (shows ChatGPT-style LiveVoiceBar while recording)
                  Builder(
                    builder: (context) {
                      final sp = ref.watch(
                        workspaceSpeechControllerProvider(widget.workspace.id),
                      );
                      final spCtrl = ref.read(
                        workspaceSpeechControllerProvider(
                          widget.workspace.id,
                        ).notifier,
                      );
                      if (sp.isRecording) {
                        return Container(
                          padding: const EdgeInsets.all(Gap.sm),
                          decoration: BoxDecoration(
                            color: AnticColors.surfaceRaised,
                            border: Border(
                              top: BorderSide(color: AnticColors.hairline),
                            ),
                          ),
                          child: LiveVoiceBar(
                            liveTranscript: sp.liveTranscript,
                            audioLevels: sp.audioLevels,
                            onCancel: spCtrl.cancelRecording,
                            onStop: () async {
                              final text = await spCtrl.stopAndTranscribe();
                              if (text != null && text.isNotEmpty && mounted) {
                                final cur = _draftCtrl.text.trim();
                                _draftCtrl.text =
                                    cur.isEmpty ? text : '$cur $text';
                              }
                            },
                            onSend: () async {
                              final text = await spCtrl.stopAndTranscribe();
                              if (text != null && text.isNotEmpty && mounted) {
                                final cur = _draftCtrl.text.trim();
                                _draftCtrl.text =
                                    cur.isEmpty ? text : '$cur $text';
                                await _send();
                              }
                            },
                          ),
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Gap.md,
                          Gap.xs,
                          Gap.md,
                          Gap.md,
                        ),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 6, 10, 8),
                          decoration: BoxDecoration(
                            color: AnticColors.surfaceRaised,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AnticColors.hairline),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextField(
                                key: const ValueKey('playground-input'),
                                controller: _draftCtrl,
                                focusNode: _draftFocusNode,
                                enabled: model != null &&
                                    !widget.hub.isSendingPlayground,
                                onSubmitted: (_) => _send(),
                                minLines: 1,
                                maxLines: 4,
                                decoration: InputDecoration(
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  filled: false,
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 8,
                                  ),
                                  hintText: model == null
                                      ? 'Register a model in Model Hub first…'
                                      : 'Ask ${model.name} anything…',
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  IconButton(
                                    key: const ValueKey('playground-attach'),
                                    tooltip: 'Attach files (images, docs, audio)',
                                    constraints: const BoxConstraints(),
                                    padding: const EdgeInsets.all(6),
                                    icon: Icon(
                                      Icons.add_rounded,
                                      size: 19,
                                      color: AnticColors.textSecondary,
                                    ),
                                    onPressed: model == null ||
                                            widget.hub.isSendingPlayground
                                        ? null
                                        : _pickAttachments,
                                  ),
                                  const SizedBox(width: 4),
                                  if (model != null)
                                    InkWell(
                                      key: const ValueKey(
                                        'playground-settings-trigger',
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () => setState(
                                        () => _showSettingsPopup =
                                            !_showSettingsPopup,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 5,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            ProviderLogo(
                                              kind: conn?.kind ??
                                                  (model.format ==
                                                          ModelFormat.ollamaBlob
                                                      ? ProviderKind.ollama
                                                      : ProviderKind
                                                          .openaiCompatible),
                                              size: 14,
                                            ),
                                            const SizedBox(width: 6),
                                            ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxWidth: 160,
                                              ),
                                              child: Text(
                                                model.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w500,
                                                  color: AnticColors.textPrimary,
                                                ),
                                              ),
                                            ),
                                            if (caps.supportsReasoning &&
                                                _reasoningEffort.isNotEmpty &&
                                                _reasoningEffort != 'Off') ...[
                                              const SizedBox(width: 5),
                                              Text(
                                                _reasoningEffort,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: AnticColors.textMuted,
                                                ),
                                              ),
                                            ],
                                            const SizedBox(width: 3),
                                            Icon(
                                              _showSettingsPopup
                                                  ? Icons
                                                      .keyboard_arrow_up_rounded
                                                  : Icons
                                                      .keyboard_arrow_down_rounded,
                                              size: 15,
                                              color: AnticColors.textMuted,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  const Spacer(),
                                  IconButton(
                                    key: const ValueKey('playground-mic'),
                                    tooltip: sp.isTranscribing
                                        ? 'Transcribing speech…'
                                        : 'Voice input',
                                    constraints: const BoxConstraints(),
                                    padding: const EdgeInsets.all(6),
                                    icon: sp.isTranscribing
                                        ? SizedBox(
                                            width: 15,
                                            height: 15,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: AnticColors.emerald,
                                            ),
                                          )
                                        : Icon(
                                            Icons.mic_none_rounded,
                                            size: 18,
                                            color: AnticColors.textSecondary,
                                          ),
                                    onPressed: model == null ||
                                            widget.hub.isSendingPlayground ||
                                            sp.isTranscribing
                                        ? null
                                        : spCtrl.startRecording,
                                  ),
                                  const SizedBox(width: 6),
                                  if (widget.hub.isSendingPlayground)
                                    InkWell(
                                      key: const ValueKey('playground-stop'),
                                      onTap: widget
                                          .controller
                                          .cancelPlaygroundStream,
                                      borderRadius: BorderRadius.circular(
                                        AnticRadii.pill,
                                      ),
                                      child: Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: AnticColors.surfaceInput,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: AnticColors.emeraldLine,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Icons.stop_rounded,
                                          size: 16,
                                          color: AnticColors.textPrimary,
                                        ),
                                      ),
                                    )
                                  else
                                    InkWell(
                                      key: const ValueKey('playground-send'),
                                      onTap: model == null ? null : _send,
                                      borderRadius: BorderRadius.circular(
                                        AnticRadii.pill,
                                      ),
                                      child: Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: model == null
                                              ? AnticColors.surfaceInput
                                              : AnticColors.emerald,
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Icons.arrow_forward_rounded,
                                          size: 17,
                                          color: model == null
                                              ? AnticColors.textMuted
                                              : AnticColors.onPrimary,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),

              // Compact Antigravity-Style Model, Effort & Temperature Popup
              if (_showSettingsPopup && model != null)
                Positioned(
                  left: Gap.md,
                  bottom: 98,
                  child: _BottomRightModelSettingsPopup(
                    activeModel: model,
                    allModels: widget.hub.models,
                    providers: widget.hub.providers,
                    capabilities: caps,
                    temperature: _temperature,
                    reasoningEffort: _reasoningEffort,
                    onSelectModel: _switchModel,
                    onTemperatureChanged: (v) {
                      setState(() => _temperature = v);
                      unawaited(_persistSettings());
                    },
                    onReasoningEffortChanged: (v) {
                      setState(() => _reasoningEffort = v);
                      unawaited(_persistSettings());
                    },
                    onResetDefaults: () => _resetToModelDefaults(model),
                    onClose: () => setState(() => _showSettingsPopup = false),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHumanBubble(ModelPlaygroundMessage m, double maxHumanW) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxHumanW),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: AnticColors.mutedEmerald.withValues(alpha: 0.38),
              border: Border.all(color: AnticColors.emeraldLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (m.attachments.isNotEmpty) ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final att in m.attachments)
                        _AttachmentChip(attachment: att),
                    ],
                  ),
                  if (m.content.isNotEmpty) const SizedBox(height: 6),
                ],
                if (m.content.isNotEmpty) Text(m.content),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBubble(ModelPlaygroundMessage m) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: AnticColors.danger.withValues(alpha: 0.10),
          border: Border.all(color: AnticColors.danger.withValues(alpha: 0.50)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.error_outline_rounded,
                size: 15,
                color: AnticColors.danger,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                m.content,
                style: TextStyle(
                  fontSize: 13,
                  color: AnticColors.danger,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAssistantBubble(ModelPlaygroundMessage m) {
    final speech = ref.watch(
      workspaceSpeechControllerProvider(widget.workspace.id),
    );
    final speechCtrl = ref.read(
      workspaceSpeechControllerProvider(widget.workspace.id).notifier,
    );
    final tts = ref.read(ttsServiceProvider);
    final isThisMsg = speech.activeSpeakingMessageId == m.id;
    final isPlaying = isThisMsg && speech.isSpeaking && !speech.isPaused;
    final isPaused = isThisMsg && speech.isPaused;
    final hasTts = speech.defaultTtsConnection != null || tts.isSupported;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Responding model label + Copy & Workspace TTS controls
            SelectionContainer.disabled(
              child: Row(
                children: [
                  if (m.modelRef.isNotEmpty) ...[
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 12,
                      color: AnticColors.emerald,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      m.modelRef,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.emerald,
                      ),
                    ),
                  ],
                  const Spacer(),
                  IconButton(
                    tooltip: 'Copy message',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    icon: Icon(
                      Icons.copy_rounded,
                      size: 14,
                      color: AnticColors.textSecondary,
                    ),
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: m.content)),
                  ),
                  const SizedBox(width: 2),
                if (isPlaying)
                  IconButton(
                    tooltip: 'Pause speech',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    icon: Icon(
                      Icons.pause_rounded,
                      size: 16,
                      color: AnticColors.emerald,
                    ),
                    onPressed: speechCtrl.pauseSpeaking,
                  )
                else if (isPaused)
                  IconButton(
                    tooltip: 'Resume speech',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    icon: Icon(
                      Icons.play_arrow_rounded,
                      size: 16,
                      color: AnticColors.emerald,
                    ),
                    onPressed: speechCtrl.resumeSpeaking,
                  )
                else
                  IconButton(
                    key: ValueKey('tts-play-${m.id}'),
                    tooltip: hasTts
                        ? 'Read aloud (${speech.defaultTtsConnection?.name ?? 'TTS'})'
                        : 'Configure TTS in Workspace → Voice & Speech',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    icon: Icon(
                      Icons.volume_up_outlined,
                      size: 16,
                      color: hasTts
                          ? AnticColors.textSecondary
                          : AnticColors.textMuted,
                    ),
                    onPressed: hasTts
                        ? () => speechCtrl.speakMessage(
                            messageId: m.id,
                            text: m.content,
                            overrideVoiceId: _selectedVoiceId,
                            overrideSpeed: _ttsRate,
                          )
                        : null,
                  ),
                if (isPlaying || isPaused) ...[
                  const SizedBox(width: 2),
                  IconButton(
                    tooltip: 'Stop speech',
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(4),
                    icon: Icon(
                      Icons.stop_rounded,
                      size: 16,
                      color: AnticColors.danger,
                    ),
                    onPressed: speechCtrl.stopSpeaking,
                  ),
                ],
                if (tts.isSupported)
                  PopupMenuButton<String>(
                    tooltip: 'TTS voice & speed',
                    icon: Icon(
                      Icons.record_voice_over_outlined,
                      size: 14,
                      color: AnticColors.textMuted,
                    ),
                    color: AnticColors.obsidian,
                    onSelected: (val) {
                      if (val.startsWith('rate:')) {
                        setState(
                          () => _ttsRate = double.parse(val.substring(5)),
                        );
                      } else if (val.startsWith('voice:')) {
                        setState(() => _selectedVoiceId = val.substring(6));
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem<String>(
                        enabled: false,
                        child: Text(
                          'Playback Speed',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                      for (final r in const [0.75, 1.0, 1.25, 1.5, 2.0])
                        PopupMenuItem<String>(
                          value: 'rate:$r',
                          child: Text(
                            '${r}x${(_ttsRate - r).abs() < 0.01 ? ' ✓' : ''}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      if (_voices.isNotEmpty) ...[
                        const PopupMenuDivider(),
                        const PopupMenuItem<String>(
                          enabled: false,
                          child: Text('Voice', style: TextStyle(fontSize: 11)),
                        ),
                        for (final v in _voices.take(10))
                          PopupMenuItem<String>(
                            value: 'voice:${v.id}',
                            child: Text(
                              '${v.name}${v.id == _selectedVoiceId ? ' ✓' : ''}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                      ],
                    ],
                  ),
              ],
            ),
            ),
            if (isThisMsg && _ttsState.errorMessage != null) ...[
              const SizedBox(height: 4),
              Text(
                _ttsState.errorMessage!,
                style: TextStyle(fontSize: 11, color: AnticColors.danger),
              ),
            ],
            if (m.reasoningText.isNotEmpty) ...[
              const SizedBox(height: 6),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  'Reasoning Trace',
                  style: TextStyle(
                    fontSize: 11,
                    color: AnticColors.emerald,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      m.reasoningText,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Text(m.content),
          ],
        ),
      ),
    );
  }

  Widget _buildStreamingBubble(String text, String modelName) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (modelName.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_awesome_rounded,
                      size: 12,
                      color: AnticColors.emerald,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      modelName,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.emerald,
                      ),
                    ),
                  ],
                ),
              ),
            if (text.isEmpty)
              Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AnticColors.emerald,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Generating response…',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AnticColors.textMuted,
                    ),
                  ),
                ],
              )
            else
              Text(text),
          ],
        ),
      ),
    );
  }
}

class _AttachmentChip extends StatelessWidget {
  const _AttachmentChip({required this.attachment, this.onRemove});

  final PlaygroundAttachment attachment;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final isImage = attachment.kind == PlaygroundAttachmentKind.image;
    final canPreviewImage =
        isImage &&
        !kIsWeb &&
        attachment.path.isNotEmpty &&
        File(attachment.path).existsSync();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AnticColors.surfaceRaised,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (canPreviewImage)
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.file(
                File(attachment.path),
                width: 26,
                height: 26,
                fit: BoxFit.cover,
              ),
            )
          else
            Icon(
              switch (attachment.kind) {
                PlaygroundAttachmentKind.image => Icons.image_outlined,
                PlaygroundAttachmentKind.document => Icons.description_outlined,
                PlaygroundAttachmentKind.audio => Icons.audiotrack_rounded,
              },
              size: 16,
              color: AnticColors.emerald,
            ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  attachment.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
                Text(
                  attachment.formattedSize,
                  style: TextStyle(fontSize: 9.5, color: AnticColors.textMuted),
                ),
              ],
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            InkWell(
              onTap: onRemove,
              child: Icon(
                Icons.close_rounded,
                size: 14,
                color: AnticColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Compact Antigravity-style popup containing ONLY Model selection,
/// model-native Reasoning Effort (when supported), and Temperature.
class _BottomRightModelSettingsPopup extends StatelessWidget {
  const _BottomRightModelSettingsPopup({
    required this.activeModel,
    required this.allModels,
    required this.providers,
    required this.capabilities,
    required this.temperature,
    required this.reasoningEffort,
    required this.onSelectModel,
    required this.onTemperatureChanged,
    required this.onReasoningEffortChanged,
    required this.onResetDefaults,
    required this.onClose,
  });

  final WorkspaceModel activeModel;
  final List<WorkspaceModel> allModels;
  final List<ProviderConnection> providers;
  final ModelCapabilities capabilities;
  final double temperature;
  final String reasoningEffort;
  final ValueChanged<WorkspaceModel> onSelectModel;
  final ValueChanged<double> onTemperatureChanged;
  final ValueChanged<String> onReasoningEffortChanged;
  final VoidCallback onResetDefaults;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AnticColors.obsidian,
      elevation: 14,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        key: const ValueKey('playground-settings-popup'),
        width: 280,
        constraints: const BoxConstraints(maxHeight: 380),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AnticColors.emeraldLine),
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Text(
                    'Model',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AnticColors.textMuted,
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: onResetDefaults,
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AnticColors.textMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: onClose,
                    borderRadius: BorderRadius.circular(4),
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: AnticColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: allModels.length,
                  itemBuilder: (ctx, i) {
                    final m = allModels[i];
                    final selected = m.id == activeModel.id;
                    final conn = providers
                        .where((p) => p.id == m.providerConnectionId)
                        .firstOrNull;
                    final mCaps = ModelCapabilitiesResolver.resolve(
                      m,
                      connection: conn,
                    );
                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => onSelectModel(m),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: selected
                              ? AnticColors.mutedEmerald.withValues(alpha: 0.35)
                              : null,
                        ),
                        child: Row(
                          children: [
                            ProviderLogo(
                              kind: conn?.kind ??
                                  (m.format == ModelFormat.ollamaBlob
                                      ? ProviderKind.ollama
                                      : ProviderKind.openaiCompatible),
                              size: 14,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                m.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                            if (mCaps.supportsReasoning)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: Text(
                                  selected && reasoningEffort.isNotEmpty
                                      ? reasoningEffort
                                      : 'Medium',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: AnticColors.textMuted,
                                  ),
                                ),
                              ),
                            if (selected)
                              Icon(
                                Icons.check_rounded,
                                size: 15,
                                color: AnticColors.emerald,
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              if (capabilities.supportsReasoning) ...[
                const Divider(height: 14),
                Text(
                  'Thinking Effort',
                  style: TextStyle(
                    fontSize: 11,
                    color: AnticColors.textMuted,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final level in capabilities.supportedReasoningEfforts)
                      ChoiceChip(
                        label: Text(
                          level,
                          style: const TextStyle(fontSize: 11),
                        ),
                        selected:
                            (reasoningEffort.isEmpty ? 'Off' : reasoningEffort)
                                .toLowerCase() ==
                            level.toLowerCase(),
                        onSelected: (_) => onReasoningEffortChanged(level),
                      ),
                  ],
                ),
              ],
              const Divider(height: 14),
              Row(
                children: [
                  const Text('Temperature', style: TextStyle(fontSize: 11.5)),
                  const SizedBox(width: 6),
                  Text(
                    '(default ${capabilities.defaultTemperature.toStringAsFixed(2)})',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AnticColors.textMuted,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    temperature.toStringAsFixed(2),
                    style: TextStyle(fontSize: 11.5, color: AnticColors.emerald),
                  ),
                ],
              ),
              Slider(
                value: temperature.clamp(0.0, capabilities.maxTemperature),
                min: 0.0,
                max: capabilities.maxTemperature,
                divisions: (capabilities.maxTemperature * 20).round(),
                onChanged: onTemperatureChanged,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
