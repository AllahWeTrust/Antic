import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:file_selector/file_selector.dart';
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
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/antic_segmented.dart';
import '../../../core/widgets/provider_logo.dart';
import '../../../domain/media/media_generation.dart';
import '../../../domain/model/model_capabilities.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_specification.dart';
import '../../../domain/model/model_types.dart';
import '../../../domain/platform/tts_service.dart';
import '../../../domain/playground/playground_tools.dart';
import '../../../domain/runtime/model_compatibility_registry.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/workspace.dart';
import '../../../infrastructure/model/attachment_processor.dart';
import '../../../infrastructure/platform/clipboard_image_service.dart';
import 'live_voice_bar.dart';
import 'media_generation_view.dart';
import 'model_info_panel.dart';
import 'rich_message_renderer.dart';
import 'shared_chat_widgets.dart';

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
    this.onBack,
  });

  final Workspace workspace;
  final ModelHubState hub;
  final ModelHubController controller;
  final String? initialModelId;
  final VoidCallback? onBack;

  @override
  ConsumerState<ModelPlaygroundView> createState() =>
      _ModelPlaygroundViewState();
}

class _ModelPlaygroundViewState extends ConsumerState<ModelPlaygroundView> {
  String? _selectedModelId;
  PlaygroundAttachment? _fullscreenImage;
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
  PlaygroundMode _mode = PlaygroundMode.rawModel;

  // Model-adaptive image-generation settings (used ONLY when an image model is active)
  String _imgAspect = '1:1 (1024×1024)';
  int _imgSteps = 20;
  double _imgCfg = 7.0;
  int _imgBatchSize = 1;
  double _imgDenoise = 0.75;
  final _imgNegPromptCtrl = TextEditingController();
  final _imgSeedCtrl = TextEditingController();
  final _chatScrollCtrl = ScrollController();
  final Set<String> _expandedImageIds = {};
  bool _queueExpanded = true;

  ModelCompatibilitySpec _imageSpecFor(WorkspaceModel m) =>
      ModelCompatibilityRegistry.resolveImageSpecForModel(
        repoOrId: m.sourceRepo.isNotEmpty ? m.sourceRepo : m.modelIdentifier,
        architecture: m.architecture,
      );

  void _pageScrollChat(int direction) {
    if (!_chatScrollCtrl.hasClients) return;
    final pos = _chatScrollCtrl.position;
    final delta = pos.viewportDimension * 0.85 * direction;
    final target = (pos.pixels + delta).clamp(
      pos.minScrollExtent,
      pos.maxScrollExtent,
    );
    _chatScrollCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }

  void _syncImageDefaultsForModel(WorkspaceModel m) {
    final spec = _imageSpecFor(m);
    _imgSteps = spec.defaultSteps.clamp(spec.minSteps, spec.maxSteps);
    _imgCfg = spec.defaultGuidanceScale.clamp(0.0, spec.maxGuidanceScale);
    _imgAspect = spec.supportedResolutions.isNotEmpty
        ? spec.supportedResolutions.first.$1
        : (spec.defaultWidth >= 1024 ? '1:1 (1024×1024)' : '1:1 (512×512)');
  }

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
            widget.hub.activePlaygroundConvId ||
        (oldWidget.hub.models.isEmpty && widget.hub.models.isNotEmpty)) {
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
        _syncImageDefaultsForModel(model);
      }
      return;
    }
    _selectedModelId = conv.modelId;
    _temperature = conv.temperature;
    _topP = conv.topP;
    _maxTokens = conv.maxTokens;
    _reasoningEffort = conv.reasoningEffort;
    _mode = conv.mode;
    _sysPromptCtrl.text = conv.systemPrompt;
    final model = _activeModel;
    if (model != null) _syncImageDefaultsForModel(model);
  }

  @override
  void dispose() {
    _ttsSub?.cancel();
    _draftFocusNode.dispose();
    _draftCtrl.dispose();
    _sysPromptCtrl.dispose();
    _imgNegPromptCtrl.dispose();
    _imgSeedCtrl.dispose();
    _chatScrollCtrl.dispose();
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
    if (widget.hub.isSendingPlayground) return;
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
      _syncImageDefaultsForModel(nextModel);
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
    final wsRoot = widget.workspace.deployment == DeploymentType.local &&
            widget.workspace.location.trim().isNotEmpty
        ? widget.workspace.location.trim()
        : null;
    final caps = ModelCapabilitiesResolver.resolve(
      model,
      connection: _connectionFor(model),
    );
    final isImageModel = caps.supports(ModelModalityCapability.imageGeneration);
    PlaygroundImageParams? imgParams;
    if (isImageModel) {
      final spec = _imageSpecFor(model);
      final matchedRes = spec.supportedResolutions
          .where((r) => r.$1 == _imgAspect)
          .firstOrNull;
      final w = matchedRes?.$2 ?? spec.defaultWidth;
      final h = matchedRes?.$3 ?? spec.defaultHeight;
      imgParams = PlaygroundImageParams(
        negativePrompt: _imgNegPromptCtrl.text.trim(),
        width: w,
        height: h,
        steps: _imgSteps,
        cfgScale: spec.supportsGuidanceScale ? _imgCfg : 0.0,
        seed: int.tryParse(_imgSeedCtrl.text.trim()),
        batchSize: _imgBatchSize,
        denoiseStrength: _imgDenoise,
        supportsNegativePrompt: spec.supportsNegativePrompt,
      );
    }
    // If the model is currently working in this conversation, enqueue the
    // message (Antigravity-style) so it runs automatically next or can be
    // reordered / steered immediately.
    final activeConvId = widget.hub.activePlaygroundConvId;
    if (widget.hub.isSendingPlayground && activeConvId != null) {
      widget.controller.enqueuePlaygroundMessage(
        conversationId: activeConvId,
        model: model,
        prompt: text,
        systemPrompt: _sysPromptCtrl.text,
        temperature: _temperature,
        topP: _topP,
        maxTokens: _maxTokens,
        reasoningEffort: _reasoningEffort,
        attachments: toSend,
        mode: _mode,
        workspaceRootPath: wsRoot ?? '',
        imageParams: imgParams,
      );
      return;
    }

    await widget.controller.sendPlaygroundPrompt(
      model: model,
      prompt: text,
      systemPrompt: _sysPromptCtrl.text,
      temperature: _temperature,
      topP: _topP,
      maxTokens: _maxTokens,
      reasoningEffort: _reasoningEffort,
      attachments: toSend,
      mode: _mode,
      workspaceRootPath: wsRoot,
      imageParams: imgParams,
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

  List<PlaygroundAttachment> _relevantInputAttachments(WorkspaceModel? model) {
    if (model == null) return _stagedAttachments;
    final conn = _connectionFor(model);
    final caps = ModelCapabilitiesResolver.resolve(model, connection: conn);
    if (caps.supports(ModelModalityCapability.imageGeneration)) {
      // Image-generation pipelines are stateless per turn: only staged
      // attachments are sent as conditioning inputs for the next generation.
      return List<PlaygroundAttachment>.from(_stagedAttachments);
    }
    return <PlaygroundAttachment>[
      ..._stagedAttachments,
      for (final m in widget.hub.activePlaygroundMessages)
        if (m.role == 'user') ...m.attachments,
    ];
  }

  List<String> _compatibilityWarnings(WorkspaceModel? model) {
    if (model == null) return const [];
    final conn = _connectionFor(model);
    final relevant = _relevantInputAttachments(model);
    return ModelCapabilitiesResolver.checkAttachmentCompatibility(
      model: model,
      attachments: relevant,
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
    final allAttsForCheck = _relevantInputAttachments(model);
    final imageInputRole = model == null
        ? ModelImageInputRole.unsupported
        : ModelCapabilitiesResolver.resolveImageInputRole(
            model: model,
            connection: conn,
          );
    final compatibleAlternatives = warnings.isEmpty
        ? const <WorkspaceModel>[]
        : ModelCapabilitiesResolver.findCompatibleModels(
            allModels: widget.hub.models,
            attachments: allAttsForCheck,
            providers: widget.hub.providers,
          );

    final convs = widget.hub.playgroundConversations;

    final isImageModel =
        caps.supports(ModelModalityCapability.imageGeneration);
    final isVideoOnlyModel =
        !isImageModel &&
        (caps.supports(ModelModalityCapability.textToVideo) ||
            caps.supports(ModelModalityCapability.imageToVideo));
    final activeImageSpec =
        model != null && isImageModel ? _imageSpecFor(model) : null;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.pageUp): () =>
            _pageScrollChat(-1),
        const SingleActivator(LogicalKeyboardKey.pageDown): () =>
            _pageScrollChat(1),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_fullscreenImage != null) {
            setState(() => _fullscreenImage = null);
          } else if (_showSettingsPopup) {
            setState(() => _showSettingsPopup = false);
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Column(
          children: [
        // Single unified header bar: Back + Model Name + Raw/Agentic Switch + Permissions
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.sm),
          child: Row(
            children: [
              if (widget.onBack != null) ...[
                AnticButton(
                  label: 'Back to Models',
                  icon: Icons.arrow_back_rounded,
                  variant: AnticButtonVariant.outline,
                  onPressed: widget.onBack,
                ),
                const SizedBox(width: Gap.md),
              ],
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        model?.name ?? 'Model Playground',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AnticTheme.displayFont,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: AnticColors.textPrimary,
                        ),
                      ),
                    ),
                    if (model != null) ...[
                      const SizedBox(width: 4),
                      IconButton(
                        key: const ValueKey('pg-model-info-btn'),
                        tooltip: ModelSpecificationResolver.resolve(
                          model,
                          connection: conn,
                        ).shortHoverSummary,
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(4),
                        icon: Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: AnticColors.emerald,
                        ),
                        onPressed: () => showModelInfoPanel(
                          context,
                          model: model,
                          connection: conn,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isImageModel) ...[
                Container(
                  key: const ValueKey('pg-image-mode-badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AnticColors.emerald.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AnticRadii.pill),
                    border: Border.all(color: AnticColors.emeraldLine),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.image_outlined,
                        size: 13,
                        color: AnticColors.emerald,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Image Generation',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AnticColors.emerald,
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (!isVideoOnlyModel) ...[
                const SizedBox(width: Gap.sm),
                AnticSegmented<PlaygroundMode>(
                  keyPrefix: 'pg-mode',
                  selected: _mode,
                  onChanged: (next) {
                    setState(() => _mode = next);
                    final cid = widget.hub.activePlaygroundConvId;
                    if (cid != null) {
                      unawaited(
                        widget.controller.setConversationMode(cid, next),
                      );
                    }
                  },
                  segments: const [
                    AnticSegment(
                      value: PlaygroundMode.rawModel,
                      label: 'Raw Model',
                    ),
                    AnticSegment(
                      value: PlaygroundMode.agentic,
                      label: 'Agentic Mode',
                      icon: Icons.terminal_rounded,
                    ),
                  ],
                ),
                if (_mode == PlaygroundMode.agentic) ...[
                  const SizedBox(width: Gap.sm),
                  Tooltip(
                    message: caps.supportsNativeTools
                        ? 'Model supports native tool calling'
                        : 'Using structured JSON fallback for tool calling',
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AnticColors.emerald.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AnticRadii.pill),
                        border: Border.all(color: AnticColors.emeraldLine),
                      ),
                      child: Text(
                        caps.supportsNativeTools ? 'Tools · Native' : 'Tools · Fallback',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: AnticColors.emerald,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnticButton(
                    key: const ValueKey('pg-permissions-btn'),
                    label: 'Permissions',
                    icon: Icons.shield_outlined,
                    variant: AnticButtonVariant.outline,
                    onPressed: _showToolPermissionsDialog,
                  ),
                ],
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: isVideoOnlyModel
              ? MediaGenerationView(
                  workspace: widget.workspace,
                  hub: widget.hub,
                  controller: widget.controller,
                )
              : Row(
      children: [
        // 1. Conversation Sidebar (with optional model filter, never forcibly isolated)
        SizedBox(
          width: 230,
          child: Material(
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
              const Divider(height: 1),
              Expanded(
                child: convs.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(Gap.md),
                          child: Text(
                            'No chats yet.',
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
                        itemCount: convs.length,
                        itemBuilder: (context, i) {
                          final c = convs[i];
                          final active =
                              c.id == widget.hub.activePlaygroundConvId;
                          final isThinking = widget.hub.sendingPlaygroundConvIds
                              .contains(c.id);
                          final hasNewReply = widget.hub.unreadPlaygroundConvIds
                              .contains(c.id);
                          return ListTile(
                            dense: true,
                            selected: active,
                            title: Row(
                              children: [
                                if (isThinking) ...[
                                  Tooltip(
                                    message: 'Model is thinking…',
                                    child: SizedBox(
                                      width: 11,
                                      height: 11,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.7,
                                        color: AnticColors.emerald,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ] else if (hasNewReply) ...[
                                  Tooltip(
                                    message: 'New response',
                                    child: Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: AnticColors.emerald,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Expanded(
                                  child: Text(
                                    c.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: (hasNewReply || isThinking)
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ),
                              ],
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
        ),
        const VerticalDivider(width: 1),

        // 2. Main Chat Area + Antigravity-style Composer & Model Popup
        Expanded(
          child: Stack(
            children: [
              Column(
                children: [
                  // Inline Tool Approval Prompt (only when destructive/privileged/network action needs approval)
                  if (widget.hub.pendingApproval != null)
                    _ToolApprovalBanner(
                      request: widget.hub.pendingApproval!,
                    ),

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
                        final contentMaxW = paneBox.maxWidth >= 900
                            ? (paneBox.maxWidth * 0.80).clamp(680.0, 960.0)
                            : paneBox.maxWidth;
                        final maxHumanW =
                            (contentMaxW - Gap.lg * 2) * 0.77;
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
                        return AnticKeyboardScrollScope(
                          controller: _chatScrollCtrl,
                          builder: (context, scrollCtrl) => SelectionArea(
                            child: ListView.builder(
                              controller: scrollCtrl,
                              padding: const EdgeInsets.symmetric(
                                horizontal: Gap.lg,
                                vertical: Gap.lg,
                              ),
                              scrollCacheExtent:
                                  const ScrollCacheExtent.pixels(220),
                              itemCount: msgs.length + (isStreaming ? 1 : 0),
                            itemBuilder: (context, i) {
                              final Widget item;
                              if (i == msgs.length && isStreaming) {
                                item = _buildStreamingBubble(
                                  streamingText,
                                  model?.name ?? '',
                                  isImageModel: isImageModel,
                                  isVideoModel: isVideoOnlyModel,
                                );
                              } else {
                                final m = msgs[i];
                                if (m.role == 'user') {
                                  item = _buildHumanBubble(m, maxHumanW);
                                } else if (m.role == 'error') {
                                  item = _buildErrorBubble(m);
                                } else {
                                  item = _buildAssistantBubble(m);
                                }
                              }
                              return Center(
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: contentMaxW,
                                  ),
                                  child: item,
                                ),
                              );
                            },
                          ),
                          ),
                        );
                      },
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
                      return LayoutBuilder(
                        builder: (context, composerBox) {
                          final maxComposerW = composerBox.maxWidth >= 900
                              ? (composerBox.maxWidth * 0.80).clamp(680.0, 960.0)
                              : composerBox.maxWidth;
                          return Center(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: maxComposerW),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  Gap.md,
                                  Gap.xs,
                                  Gap.md,
                                  Gap.md,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (widget.hub.activeQueuedMessages.isNotEmpty &&
                                        widget.hub.activePlaygroundConvId !=
                                            null) ...[
                                      _QueuedMessagesPanel(
                                        items: widget.hub.activeQueuedMessages,
                                        expanded: _queueExpanded,
                                        onToggleExpanded: () => setState(
                                          () => _queueExpanded = !_queueExpanded,
                                        ),
                                        onReorder: (oldIdx, newIdx) => widget
                                            .controller
                                            .reorderQueuedPlaygroundMessage(
                                              widget.hub.activePlaygroundConvId!,
                                              oldIdx,
                                              newIdx,
                                            ),
                                        onSteer: (msgId) => widget.controller
                                            .steerQueuedPlaygroundMessage(
                                              widget.hub.activePlaygroundConvId!,
                                              msgId,
                                            ),
                                        onEdit: (item) =>
                                            _editQueuedMessageDialog(item),
                                        onDelete: (msgId) => widget.controller
                                            .removeQueuedPlaygroundMessage(
                                              widget.hub.activePlaygroundConvId!,
                                              msgId,
                                            ),
                                      ),
                                      const SizedBox(height: 6),
                                    ],
                                    Container(
                          padding: const EdgeInsets.fromLTRB(12, 6, 10, 8),
                          decoration: BoxDecoration(
                            color: AnticColors.surfaceRaised,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AnticColors.hairline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_attachmentError != null) ...[
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: InlineMessage.error(_attachmentError!),
                                ),
                              ],
                              if (_stagedAttachments.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    2,
                                    4,
                                    2,
                                    6,
                                  ),
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (final att in _stagedAttachments)
                                        _AttachmentChip(
                                          attachment: att,
                                          roleBadgeLabel:
                                              att.kind ==
                                                      PlaygroundAttachmentKind
                                                          .image
                                                  ? switch (imageInputRole) {
                                                      ModelImageInputRole
                                                          .imageToImage =>
                                                        'Image-to-Image Input',
                                                      ModelImageInputRole
                                                          .imageUnderstanding =>
                                                        'Image Understanding',
                                                      ModelImageInputRole
                                                          .unsupported =>
                                                        'Unsupported by ${model?.name ?? 'model'}',
                                                    }
                                                  : null,
                                          isRoleUnsupported:
                                              att.kind ==
                                                  PlaygroundAttachmentKind
                                                      .image &&
                                              imageInputRole ==
                                                  ModelImageInputRole
                                                      .unsupported,
                                          onRemove: () => setState(
                                            () => _stagedAttachments.removeWhere(
                                              (a) => a.id == att.id,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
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
                                      : isImageModel
                                          ? 'Describe the image to generate with ${model.name}…'
                                          : 'Ask ${model.name} anything…',
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  if (model != null &&
                                      !isVideoOnlyModel &&
                                      (!isImageModel ||
                                          imageInputRole ==
                                              ModelImageInputRole.imageToImage))
                                    IconButton(
                                      key: const ValueKey('playground-attach'),
                                      tooltip: isImageModel
                                          ? 'Attach reference image for image-to-image'
                                          : caps.supportsVision
                                              ? (caps.supportsAudio
                                                  ? 'Attach images, documents, or audio'
                                                  : 'Attach images or documents')
                                              : (caps.supportsAudio
                                                  ? 'Attach documents or audio'
                                                  : 'Attach text documents'),
                                      constraints: const BoxConstraints(),
                                      padding: const EdgeInsets.all(6),
                                      icon: Icon(
                                        Icons.add_rounded,
                                        size: 19,
                                        color: AnticColors.textSecondary,
                                      ),
                                      onPressed: widget.hub.isSendingPlayground
                                          ? null
                                          : _pickAttachments,
                                    ),
                                  const SizedBox(width: 4),
                                  if (model != null)
                                    Tooltip(
                                      message: widget.hub.isSendingPlayground
                                          ? 'Wait for the current response to finish before switching models.'
                                          : 'Switch model, thinking effort & temperature',
                                      child: Opacity(
                                        opacity: widget.hub.isSendingPlayground
                                            ? 0.45
                                            : 1.0,
                                        child: InkWell(
                                          key: const ValueKey(
                                            'playground-settings-trigger',
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          onTap: widget.hub.isSendingPlayground
                                              ? null
                                              : () => setState(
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
                                                              ModelFormat
                                                                  .ollamaBlob
                                                          ? ProviderKind.ollama
                                                          : ProviderKind
                                                              .openaiCompatible),
                                                  size: 14,
                                                ),
                                                const SizedBox(width: 6),
                                                ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                    maxWidth: 160,
                                                  ),
                                                  child: Text(
                                                    model.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: AnticColors
                                                          .textPrimary,
                                                    ),
                                                  ),
                                                ),
                                                if (isImageModel) ...[
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    '$_imgAspect · ${_imgSteps}st',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color:
                                                          AnticColors.textMuted,
                                                    ),
                                                  ),
                                                ] else if (caps
                                                        .supportsReasoning &&
                                                    _reasoningEffort
                                                        .isNotEmpty &&
                                                    _reasoningEffort !=
                                                        'Off') ...[
                                                  const SizedBox(width: 5),
                                                  Text(
                                                    _reasoningEffort,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      color:
                                                          AnticColors.textMuted,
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
                                  if (widget.hub.isSendingPlayground) ...[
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
                                    ),
                                    const SizedBox(width: 6),
                                    Tooltip(
                                      message: 'Queue message (Enter)',
                                      child: InkWell(
                                        key: const ValueKey('playground-queue'),
                                        onTap: model == null ? null : _send,
                                        borderRadius: BorderRadius.circular(
                                          AnticRadii.pill,
                                        ),
                                        child: Container(
                                          width: 32,
                                          height: 32,
                                          decoration: BoxDecoration(
                                            color: AnticColors.emerald,
                                            shape: BoxShape.circle,
                                          ),
                                          alignment: Alignment.center,
                                          child: Icon(
                                            Icons.arrow_forward_rounded,
                                            size: 17,
                                            color: AnticColors.onPrimary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ] else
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
                                  ],
                                ),
                      ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),

              // Compact Antigravity-Style Model, Effort & Temperature Popup
              // Anchored directly above the centered composer's model selector.
              if (_showSettingsPopup &&
                  model != null &&
                  !widget.hub.isSendingPlayground)
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, stackBox) {
                      final maxComposerW = stackBox.maxWidth >= 900
                          ? (stackBox.maxWidth * 0.80).clamp(680.0, 960.0)
                          : stackBox.maxWidth;
                      final composerLeft =
                          ((stackBox.maxWidth - maxComposerW) / 2) + Gap.md;
                      final popupLeft = (composerLeft + 34).clamp(
                        Gap.md,
                        (stackBox.maxWidth - 296).clamp(Gap.md, 4000.0),
                      );
                      return Stack(
                        children: [
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () =>
                                  setState(() => _showSettingsPopup = false),
                              child: const ColoredBox(color: Colors.transparent),
                            ),
                          ),
                          Positioned(
                            left: popupLeft,
                            bottom: 98,
                            child: _BottomRightModelSettingsPopup(
                              activeModel: model,
                              allModels: widget.hub.models,
                              providers: widget.hub.providers,
                              capabilities: caps,
                              isImageModel: isImageModel,
                              imageSpec: activeImageSpec,
                              imgAspect:
                                  activeImageSpec != null &&
                                      activeImageSpec.supportedResolutions.any(
                                        (r) => r.$1 == _imgAspect,
                                      )
                                  ? _imgAspect
                                  : (activeImageSpec
                                            ?.supportedResolutions
                                            .firstOrNull
                                            ?.$1 ??
                                        _imgAspect),
                              imgAspectOptions:
                                  activeImageSpec?.supportedResolutions
                                      .map((r) => r.$1)
                                      .toList(growable: false) ??
                                  const ['1:1 (512×512)', '1:1 (1024×1024)'],
                              imgSteps: _imgSteps,
                              imgCfg: _imgCfg,
                              imgBatchSize: _imgBatchSize,
                              imgDenoise: _imgDenoise,
                              hasStagedReferenceImage: _stagedAttachments.any(
                                (a) => a.kind == PlaygroundAttachmentKind.image,
                              ),
                              imgNegPromptCtrl: _imgNegPromptCtrl,
                              imgSeedCtrl: _imgSeedCtrl,
                              onImgAspectChanged: (v) =>
                                  setState(() => _imgAspect = v),
                              onImgStepsChanged: (v) =>
                                  setState(() => _imgSteps = v),
                              onImgCfgChanged: (v) =>
                                  setState(() => _imgCfg = v),
                              onImgBatchChanged: (v) =>
                                  setState(() => _imgBatchSize = v),
                              onImgDenoiseChanged: (v) =>
                                  setState(() => _imgDenoise = v),
                              onRandomizeSeed: () => setState(
                                () => _imgSeedCtrl.text =
                                    '${Random().nextInt(1 << 30)}',
                              ),
                              temperature: _temperature,
                              reasoningEffort: _reasoningEffort,
                              onSelectModel: _switchModel,
                              onSelectModelAndEffort: (m, effort) {
                                if (m.id != model.id) {
                                  _switchModel(m);
                                }
                                setState(() => _reasoningEffort = effort);
                                unawaited(_persistSettings());
                              },
                              onTemperatureChanged: (v) {
                                setState(() => _temperature = v);
                                unawaited(_persistSettings());
                              },
                              onReasoningEffortChanged: (v) {
                                setState(() => _reasoningEffort = v);
                                unawaited(_persistSettings());
                              },
                              onResetDefaults: () =>
                                  _resetToModelDefaults(model),
                              onClose: () =>
                                  setState(() => _showSettingsPopup = false),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              if (_fullscreenImage != null)
                Positioned.fill(
                  child: _buildInChatFullscreenViewer(_fullscreenImage!),
                ),
            ],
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
            Row(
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
            if (isThisMsg && _ttsState.errorMessage != null) ...[
              const SizedBox(height: 4),
              Text(
                _ttsState.errorMessage!,
                style: TextStyle(fontSize: 11, color: AnticColors.danger),
              ),
            ],
            if (m.reasoningText.isNotEmpty) ...[
              const SizedBox(height: 4),
              AnticThinkingAccordion(thinkingText: m.reasoningText),
            ],
            if (m.toolEvents.isNotEmpty) ...[
              const SizedBox(height: 6),
              _ToolActivityTimeline(records: m.toolEvents),
            ],
            const SizedBox(height: 6),
            RichMessageRenderer(content: m.content),
            if (m.attachments
                .any((a) => a.kind == PlaygroundAttachmentKind.image)) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final att in m.attachments.where(
                    (a) => a.kind == PlaygroundAttachmentKind.image,
                  ))
                    Builder(
                      builder: (context) {
                        final expanded = _expandedImageIds.contains(att.id);
                        final hasFile = !kIsWeb && File(att.path).existsSync();
                        return AnimatedContainer(
                          key: ValueKey('generated-img-${att.id}'),
                          duration: AnticMotion.fast,
                          curve: AnticMotion.curve,
                          constraints: BoxConstraints(
                            maxWidth: expanded ? 680 : 360,
                          ),
                          decoration: BoxDecoration(
                            color: AnticColors.surfaceInput,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AnticColors.hairline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              GestureDetector(
                                onTap: hasFile
                                    ? () => _showImageLightbox(att)
                                    : null,
                                child: MouseRegion(
                                  cursor: hasFile
                                      ? SystemMouseCursors.click
                                      : SystemMouseCursors.basic,
                                  child: ClipRRect(
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(9),
                                    ),
                                    child: hasFile
                                        ? ConstrainedBox(
                                            constraints: BoxConstraints(
                                              maxHeight: expanded ? 640 : 340,
                                            ),
                                            child: Image.file(
                                              File(att.path),
                                              fit: BoxFit.contain,
                                            ),
                                          )
                                        : Container(
                                            height: 160,
                                            alignment: Alignment.center,
                                            child: Icon(
                                              Icons.image_outlined,
                                              size: 36,
                                              color: AnticColors.emerald,
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 5,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        att.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: AnticColors.textMuted,
                                        ),
                                      ),
                                    ),
                                    if (hasFile) ...[
                                      IconButton(
                                        key: ValueKey('img-expand-${att.id}'),
                                        tooltip: expanded
                                            ? 'Collapse image'
                                            : 'Expand image',
                                        constraints: const BoxConstraints(),
                                        padding: const EdgeInsets.all(4),
                                        icon: Icon(
                                          expanded
                                              ? Icons.close_fullscreen_rounded
                                              : Icons.open_in_full_rounded,
                                          size: 14,
                                          color: AnticColors.textSecondary,
                                        ),
                                        onPressed: () => setState(() {
                                          if (expanded) {
                                            _expandedImageIds.remove(att.id);
                                          } else {
                                            _expandedImageIds.add(att.id);
                                          }
                                        }),
                                      ),
                                      IconButton(
                                        tooltip: 'View full screen',
                                        constraints: const BoxConstraints(),
                                        padding: const EdgeInsets.all(4),
                                        icon: Icon(
                                          Icons.fullscreen_rounded,
                                          size: 16,
                                          color: AnticColors.textSecondary,
                                        ),
                                        onPressed: () =>
                                            _showImageLightbox(att),
                                      ),
                                    ],
                                    IconButton(
                                      tooltip: 'Save image as…',
                                      constraints: const BoxConstraints(),
                                      padding: const EdgeInsets.all(4),
                                      icon: Icon(
                                        Icons.download_rounded,
                                        size: 15,
                                        color: AnticColors.emerald,
                                      ),
                                      onPressed: () async {
                                        if (!hasFile) return;
                                        final loc = await getSaveLocation(
                                          suggestedName: att.name,
                                        );
                                        if (loc != null &&
                                            loc.path.isNotEmpty) {
                                          await File(att.path).copy(loc.path);
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _editQueuedMessageDialog(QueuedPlaygroundMessage item) async {
    final ctrl = TextEditingController(text: item.prompt);
    final result = await showDialog<String>(
      context: context,
      barrierColor: AnticColors.barrier,
      builder: (ctx) => AlertDialog(
        backgroundColor: AnticColors.obsidian,
        title: const Text(
          'Edit Queued Message',
          style: TextStyle(fontSize: 15),
        ),
        content: SizedBox(
          width: 440,
          child: TextField(
            controller: ctrl,
            autofocus: true,
            minLines: 2,
            maxLines: 6,
            decoration: const InputDecoration(
              labelText: 'Message',
            ),
          ),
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
    if (result != null) {
      widget.controller.editQueuedPlaygroundMessage(
        item.conversationId,
        item.id,
        result,
      );
    }
  }

  void _showImageLightbox(PlaygroundAttachment att) {
    setState(() => _fullscreenImage = att);
  }

  Widget _buildInChatFullscreenViewer(PlaygroundAttachment att) {
    return Container(
      key: const ValueKey('in-chat-fullscreen-image'),
      color: AnticColors.obsidian.withValues(alpha: 0.96),
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 6.0,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 56, 20, 20),
                  child: Image.file(
                    File(att.path),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AnticColors.obsidian.withValues(alpha: 0.92),
                    AnticColors.obsidian.withValues(alpha: 0.0),
                  ],
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.image_outlined,
                    size: 16,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      att.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Save image as…',
                    icon: Icon(
                      Icons.download_rounded,
                      size: 19,
                      color: AnticColors.emerald,
                    ),
                    onPressed: () async {
                      if (kIsWeb || !File(att.path).existsSync()) return;
                      final loc = await getSaveLocation(
                        suggestedName: att.name,
                      );
                      if (loc != null && loc.path.isNotEmpty) {
                        await File(att.path).copy(loc.path);
                      }
                    },
                  ),
                  IconButton(
                    key: const ValueKey('in-chat-fullscreen-close'),
                    tooltip: 'Exit full screen (Esc)',
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: AnticColors.textPrimary,
                    ),
                    onPressed: () => setState(() => _fullscreenImage = null),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStreamingBubble(
    String text,
    String modelName, {
    bool isImageModel = false,
    bool isVideoModel = false,
  }) {
    final liveTools = widget.hub.liveToolTimeline;
    final liveReasoning = widget.hub.streamingPlaygroundReasoning;
    final isMediaGen = isImageModel || isVideoModel;
    final aspectSpec = _imgAspect.contains('16:9')
        ? 16 / 9
        : _imgAspect.contains('9:16')
        ? 9 / 16
        : _imgAspect.contains('3:2')
        ? 3 / 2
        : _imgAspect.contains('2:3')
        ? 2 / 3
        : _imgAspect.contains('4:3')
        ? 4 / 3
        : 1.0;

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
            if (isMediaGen)
              _MediaGenerationPlaceholderCard(
                statusText: text.isNotEmpty
                    ? text
                    : (isVideoModel
                          ? 'Generating video…'
                          : 'Generating image…'),
                isVideo: isVideoModel,
                aspectRatio: aspectSpec,
              )
            else ...[
              if (liveReasoning.isNotEmpty ||
                  (text.isEmpty && liveTools.isEmpty))
                AnticThinkingAccordion(
                  thinkingText: liveReasoning,
                  isStreaming: true,
                ),
              if (liveTools.isNotEmpty) ...[
                _ToolActivityTimeline(
                  records: liveTools,
                  initiallyExpanded: true,
                ),
                const SizedBox(height: 6),
              ],
              if (text.isEmpty && liveTools.isNotEmpty)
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
                      'Executing tools…',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ],
                )
              else if (text.isNotEmpty)
                RichMessageRenderer(content: text),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showToolPermissionsDialog() async {
    var policy = widget.hub.toolPolicy;
    await showDialog<void>(
      context: context,
      barrierColor: AnticColors.barrier,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          backgroundColor: AnticColors.obsidian,
          title: const Text(
            'Agentic Mode Tool Permissions',
            style: TextStyle(fontSize: 15),
          ),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    dense: true,
                    title: const Text('Filesystem Read & Search'),
                    subtitle: const Text('Workspace-scoped only'),
                    value: policy.allowFilesystemRead,
                    onChanged: (v) => setModal(
                      () => policy = policy.copyWith(allowFilesystemRead: v),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Filesystem Create, Edit & Move'),
                    subtitle: const Text('Workspace-scoped only'),
                    value: policy.allowFilesystemWrite,
                    onChanged: (v) => setModal(
                      () => policy = policy.copyWith(allowFilesystemWrite: v),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Filesystem Delete (Always Approves)'),
                    value: policy.allowFilesystemDelete,
                    onChanged: (v) => setModal(
                      () => policy = policy.copyWith(allowFilesystemDelete: v),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Terminal & Process Execution'),
                    value: policy.allowTerminal,
                    onChanged: (v) => setModal(
                      () => policy = policy.copyWith(allowTerminal: v),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Development Tools (Tests & Build)'),
                    value: policy.allowDevTools,
                    onChanged: (v) => setModal(
                      () => policy = policy.copyWith(allowDevTools: v),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Conversation Recall Tools'),
                    subtitle: const Text('Explicit search/get tools only'),
                    value: policy.allowConversationRecall,
                    onChanged: (v) => setModal(
                      () => policy = policy.copyWith(allowConversationRecall: v),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('External Web Search'),
                    value: policy.allowWebSearch,
                    onChanged: (v) => setModal(
                      () => policy = policy.copyWith(allowWebSearch: v),
                    ),
                  ),
                  const Divider(),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Approve Destructive Commands'),
                    value: policy.requireApprovalForDestructive,
                    onChanged: (v) => setModal(
                      () => policy = policy.copyWith(
                        requireApprovalForDestructive: v,
                      ),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Approve Installs & Privileged Ops'),
                    value: policy.requireApprovalForInstallOrPrivileged,
                    onChanged: (v) => setModal(
                      () => policy = policy.copyWith(
                        requireApprovalForInstallOrPrivileged: v,
                      ),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Approve External Network Commands'),
                    value: policy.requireApprovalForNetwork,
                    onChanged: (v) => setModal(
                      () => policy = policy.copyWith(
                        requireApprovalForNetwork: v,
                      ),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Structured Tool Fallback'),
                    subtitle: const Text(
                      'For models without native tool calling',
                    ),
                    value: policy.enableStructuredToolFallback,
                    onChanged: (v) => setModal(
                      () => policy = policy.copyWith(
                        enableStructuredToolFallback: v,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            AnticButton(
              label: 'Save Policy',
              onPressed: () async {
                await widget.controller.updateToolPolicy(policy);
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolApprovalBanner extends StatelessWidget {
  const _ToolApprovalBanner({required this.request});

  final ToolApprovalRequest request;

  @override
  Widget build(BuildContext context) {
    final isDestructive = request.riskLevel == ToolRiskLevel.destructive;
    final accent = isDestructive ? AnticColors.danger : AnticColors.heritageGold;
    return Container(
      margin: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.65)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, size: 16, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Approval Required — ${request.summary}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AnticColors.surfaceInput,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${request.toolName}: ${request.detail}',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                color: AnticColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AnticButton(
                label: 'Deny',
                variant: AnticButtonVariant.outline,
                onPressed: request.deny,
              ),
              const SizedBox(width: 8),
              AnticButton(
                label: 'Approve & Run',
                icon: Icons.check_rounded,
                onPressed: request.approve,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ToolActivityTimeline extends StatelessWidget {
  const _ToolActivityTimeline({
    required this.records,
    this.initiallyExpanded = false,
  });

  final List<PlaygroundToolExecutionRecord> records;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    return Container(
        decoration: BoxDecoration(
          color: AnticColors.surfaceInput,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AnticColors.hairline),
        ),
        child: ExpansionTile(
          initiallyExpanded: initiallyExpanded,
          dense: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 10),
          title: Row(
            children: [
              Icon(
                Icons.terminal_rounded,
                size: 14,
                color: AnticColors.emerald,
              ),
              const SizedBox(width: 6),
              Text(
                'Tool Activity (${records.length})',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.textPrimary,
                ),
              ),
            ],
          ),
          children: [
            for (final r in records)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceRaised,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          r.toolName,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.emerald,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          r.status.label,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: r.status == ToolExecutionStatus.failed ||
                                    r.status == ToolExecutionStatus.denied
                                ? AnticColors.danger
                                : AnticColors.textMuted,
                          ),
                        ),
                        if (r.exitCode != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            'exit ${r.exitCode}',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: AnticColors.textMuted,
                            ),
                          ),
                        ],
                        const Spacer(),
                        if (r.durationMs > 0)
                          Text(
                            '${r.durationMs} ms',
                            style: TextStyle(
                              fontSize: 10,
                              color: AnticColors.textMuted,
                            ),
                          ),
                      ],
                    ),
                    if (r.output.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        r.output.length > 600
                            ? '${r.output.substring(0, 600)}…'
                            : r.output,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          color: AnticColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      );
  }
}

class _AttachmentChip extends StatelessWidget {
  const _AttachmentChip({
    required this.attachment,
    this.onRemove,
    this.roleBadgeLabel,
    this.isRoleUnsupported = false,
  });

  final PlaygroundAttachment attachment;
  final VoidCallback? onRemove;
  final String? roleBadgeLabel;
  final bool isRoleUnsupported;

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
        border: Border.all(
          color: isRoleUnsupported
              ? AnticColors.warning.withValues(alpha: 0.7)
              : AnticColors.hairline,
        ),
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
                  roleBadgeLabel != null
                      ? '${attachment.formattedSize} · $roleBadgeLabel'
                      : attachment.formattedSize,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: isRoleUnsupported
                        ? AnticColors.warning
                        : roleBadgeLabel != null
                            ? AnticColors.emerald
                            : AnticColors.textMuted,
                  ),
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
class _BottomRightModelSettingsPopup extends StatefulWidget {
  const _BottomRightModelSettingsPopup({
    required this.activeModel,
    required this.allModels,
    required this.providers,
    required this.capabilities,
    this.isImageModel = false,
    this.imageSpec,
    this.imgAspect = '1:1 (1024×1024)',
    this.imgAspectOptions = const ['1:1 (1024×1024)', '1:1 (512×512)'],
    this.imgSteps = 20,
    this.imgCfg = 7.0,
    this.imgBatchSize = 1,
    this.imgDenoise = 0.75,
    this.hasStagedReferenceImage = false,
    this.imgNegPromptCtrl,
    this.imgSeedCtrl,
    this.onImgAspectChanged,
    this.onImgStepsChanged,
    this.onImgCfgChanged,
    this.onImgBatchChanged,
    this.onImgDenoiseChanged,
    this.onRandomizeSeed,
    required this.temperature,
    required this.reasoningEffort,
    required this.onSelectModel,
    required this.onSelectModelAndEffort,
    required this.onTemperatureChanged,
    required this.onReasoningEffortChanged,
    required this.onResetDefaults,
    required this.onClose,
  });

  final WorkspaceModel activeModel;
  final List<WorkspaceModel> allModels;
  final List<ProviderConnection> providers;
  final ModelCapabilities capabilities;
  final bool isImageModel;
  final ModelCompatibilitySpec? imageSpec;
  final String imgAspect;
  final List<String> imgAspectOptions;
  final int imgSteps;
  final double imgCfg;
  final int imgBatchSize;
  final double imgDenoise;
  final bool hasStagedReferenceImage;
  final TextEditingController? imgNegPromptCtrl;
  final TextEditingController? imgSeedCtrl;
  final ValueChanged<String>? onImgAspectChanged;
  final ValueChanged<int>? onImgStepsChanged;
  final ValueChanged<double>? onImgCfgChanged;
  final ValueChanged<int>? onImgBatchChanged;
  final ValueChanged<double>? onImgDenoiseChanged;
  final VoidCallback? onRandomizeSeed;
  final double temperature;
  final String reasoningEffort;
  final ValueChanged<WorkspaceModel> onSelectModel;
  final void Function(WorkspaceModel model, String effort)
      onSelectModelAndEffort;
  final ValueChanged<double> onTemperatureChanged;
  final ValueChanged<String> onReasoningEffortChanged;
  final VoidCallback onResetDefaults;
  final VoidCallback onClose;

  @override
  State<_BottomRightModelSettingsPopup> createState() =>
      _BottomRightModelSettingsPopupState();
}

class _BottomRightModelSettingsPopupState
    extends State<_BottomRightModelSettingsPopup> {
  WorkspaceModel? _flyoutModel;
  ModelCapabilities? _flyoutCaps;

  @override
  Widget build(BuildContext context) {
    final mainCard = Material(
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
                    onTap: widget.onResetDefaults,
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
                    onTap: widget.onClose,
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
                constraints: const BoxConstraints(maxHeight: 190),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: widget.allModels.length,
                  itemBuilder: (ctx, i) {
                    final m = widget.allModels[i];
                    final selected = m.id == widget.activeModel.id;
                    final isHovered = _flyoutModel?.id == m.id;
                    final conn = widget.providers
                        .where((p) => p.id == m.providerConnectionId)
                        .firstOrNull;
                    final mCaps = ModelCapabilitiesResolver.resolve(
                      m,
                      connection: conn,
                    );
                    return MouseRegion(
                      onEnter: (_) {
                        if (mCaps.supportsReasoning) {
                          setState(() {
                            _flyoutModel = m;
                            _flyoutCaps = mCaps;
                          });
                        } else if (_flyoutModel != null) {
                          setState(() {
                            _flyoutModel = null;
                            _flyoutCaps = null;
                          });
                        }
                      },
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          widget.onSelectModel(m);
                          if (mCaps.supportsReasoning) {
                            setState(() {
                              _flyoutModel = m;
                              _flyoutCaps = mCaps;
                            });
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: selected
                                ? AnticColors.mutedEmerald.withValues(
                                    alpha: 0.35,
                                  )
                                : isHovered
                                    ? AnticColors.surfaceInput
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
                                    selected && widget.reasoningEffort.isNotEmpty
                                        ? widget.reasoningEffort
                                        : 'Medium',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: AnticColors.textMuted,
                                    ),
                                  ),
                                ),
                              Tooltip(
                                message: ModelSpecificationResolver.resolve(
                                  m,
                                  connection: conn,
                                ).shortHoverSummary,
                                child: InkWell(
                                  key: ValueKey('dropdown-model-info-${m.id}'),
                                  borderRadius: BorderRadius.circular(4),
                                  onTap: () => showModelInfoPanel(
                                    context,
                                    model: m,
                                    connection: conn,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: Icon(
                                      Icons.info_outline_rounded,
                                      size: 14,
                                      color: AnticColors.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                              if (selected && !isHovered)
                                Icon(
                                  Icons.check_rounded,
                                  size: 15,
                                  color: AnticColors.emerald,
                                )
                              else if (mCaps.supportsReasoning)
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 15,
                                  color: isHovered
                                      ? AnticColors.emerald
                                      : AnticColors.textMuted,
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const Divider(height: 14),
              if (widget.isImageModel) ...[
                KeyedSubtree(
                  key: const ValueKey('pg-image-controls'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Image Generation Settings',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AnticColors.emerald,
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue:
                            widget.imgAspectOptions.contains(widget.imgAspect)
                                ? widget.imgAspect
                                : widget.imgAspectOptions.first,
                        dropdownColor: AnticColors.obsidian,
                        decoration: const InputDecoration(
                          labelText: 'Aspect / Resolution',
                          isDense: true,
                        ),
                        items: [
                          for (final opt in widget.imgAspectOptions)
                            DropdownMenuItem(
                              value: opt,
                              child: Text(
                                opt,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) widget.onImgAspectChanged?.call(v);
                        },
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Text('Steps', style: TextStyle(fontSize: 11.5)),
                          if (widget.imageSpec != null) ...[
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '(default ${widget.imageSpec!.defaultSteps} · ${widget.imageSpec!.minSteps}–${widget.imageSpec!.maxSteps})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: AnticColors.textMuted,
                                ),
                              ),
                            ),
                          ] else
                            const Spacer(),
                          Text(
                            '${widget.imgSteps}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AnticColors.emerald,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: widget.imgSteps
                            .toDouble()
                            .clamp(
                              (widget.imageSpec?.minSteps ?? 1).toDouble(),
                              (widget.imageSpec?.maxSteps ?? 50).toDouble(),
                            ),
                        min: (widget.imageSpec?.minSteps ?? 1).toDouble(),
                        max: (widget.imageSpec?.maxSteps ?? 50).toDouble(),
                        divisions: ((widget.imageSpec?.maxSteps ?? 50) -
                                (widget.imageSpec?.minSteps ?? 1))
                            .clamp(1, 100),
                        onChanged: (v) =>
                            widget.onImgStepsChanged?.call(v.round()),
                      ),
                      if (widget.imageSpec?.supportsGuidanceScale ?? true) ...[
                        Row(
                          children: [
                            const Text(
                              'Guidance Scale',
                              style: TextStyle(fontSize: 11.5),
                            ),
                            if (widget.imageSpec != null) ...[
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '(default ${widget.imageSpec!.defaultGuidanceScale.toStringAsFixed(1)})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: AnticColors.textMuted,
                                  ),
                                ),
                              ),
                            ] else
                              const Spacer(),
                            Text(
                              widget.imgCfg.toStringAsFixed(1),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AnticColors.emerald,
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: widget.imgCfg.clamp(
                            0.0,
                            widget.imageSpec?.maxGuidanceScale ?? 15.0,
                          ),
                          min: 0.0,
                          max: widget.imageSpec?.maxGuidanceScale ?? 15.0,
                          divisions:
                              ((widget.imageSpec?.maxGuidanceScale ?? 15.0) * 2)
                                  .round()
                                  .clamp(2, 60),
                          onChanged: (v) => widget.onImgCfgChanged?.call(v),
                        ),
                      ],
                      if (widget.imageSpec?.supportsNegativePrompt ?? true) ...[
                        TextField(
                          controller: widget.imgNegPromptCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Negative prompt',
                            hintText: 'blurry, artifacts…',
                            isDense: true,
                          ),
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        const SizedBox(height: 6),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: widget.imgSeedCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Seed (random if blank)',
                                isDense: true,
                              ),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Random seed',
                            icon: Icon(
                              Icons.casino_outlined,
                              size: 16,
                              color: AnticColors.emerald,
                            ),
                            onPressed: widget.onRandomizeSeed,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Text('Batch', style: TextStyle(fontSize: 11.5)),
                          const Spacer(),
                          Text(
                            '${widget.imgBatchSize}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AnticColors.emerald,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: widget.imgBatchSize.toDouble().clamp(1, 4),
                        min: 1,
                        max: 4,
                        divisions: 3,
                        onChanged: (v) =>
                            widget.onImgBatchChanged?.call(v.round()),
                      ),
                      if (widget.hasStagedReferenceImage &&
                          (widget.imageSpec?.supportsImageToImage ?? false)) ...[
                        Row(
                          children: [
                            const Text(
                              'Image-to-Image Strength',
                              style: TextStyle(fontSize: 11.5),
                            ),
                            const Spacer(),
                            Text(
                              widget.imgDenoise.toStringAsFixed(2),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AnticColors.emerald,
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: widget.imgDenoise.clamp(0.1, 1.0),
                          min: 0.1,
                          max: 1.0,
                          divisions: 18,
                          onChanged: (v) =>
                              widget.onImgDenoiseChanged?.call(v),
                        ),
                      ],
                    ],
                  ),
                ),
              ] else ...[
                Row(
                  children: [
                    const Text('Temperature', style: TextStyle(fontSize: 11.5)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '(default ${widget.capabilities.defaultTemperature.toStringAsFixed(2)})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AnticColors.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.temperature.toStringAsFixed(2),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AnticColors.emerald,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: widget.temperature.clamp(
                    0.0,
                    widget.capabilities.maxTemperature,
                  ),
                  min: 0.0,
                  max: widget.capabilities.maxTemperature,
                  divisions: (widget.capabilities.maxTemperature * 20).round(),
                  onChanged: widget.onTemperatureChanged,
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final flyoutModel = _flyoutModel;
    final flyoutCaps = _flyoutCaps;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        mainCard,
        if (flyoutModel != null &&
            flyoutCaps != null &&
            flyoutCaps.supportsReasoning)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Material(
              color: AnticColors.obsidian,
              elevation: 14,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                key: const ValueKey('thinking-effort-flyout'),
                width: 168,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AnticColors.emeraldLine),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Thinking effort',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: AnticColors.textMuted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Tooltip(
                            message:
                                'Controls how deeply ${flyoutModel.name} reasons before answering.',
                            child: Icon(
                              Icons.info_outline_rounded,
                              size: 13,
                              color: AnticColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    for (final level in flyoutCaps.supportedReasoningEfforts)
                      Builder(
                        builder: (context) {
                          final isSelectedModel =
                              flyoutModel.id == widget.activeModel.id;
                          final currentEffort = isSelectedModel
                              ? (widget.reasoningEffort.isEmpty
                                  ? 'Medium'
                                  : widget.reasoningEffort)
                              : 'Medium';
                          final isCurrent =
                              currentEffort.toLowerCase() ==
                              level.toLowerCase();
                          return InkWell(
                            key: ValueKey(
                              'effort-option-${level.toLowerCase()}',
                            ),
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              widget.onSelectModelAndEffort(
                                flyoutModel,
                                level,
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                color: isCurrent
                                    ? AnticColors.mutedEmerald.withValues(
                                        alpha: 0.28,
                                      )
                                    : null,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      level,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: isCurrent
                                            ? FontWeight.w600
                                            : FontWeight.normal,
                                        color: AnticColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (isCurrent)
                                    Icon(
                                      Icons.check_rounded,
                                      size: 14,
                                      color: AnticColors.emerald,
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Animated shimmering aurora-gradient placeholder canvas displayed in chat
/// while an image or video is being generated.
class _MediaGenerationPlaceholderCard extends StatefulWidget {
  const _MediaGenerationPlaceholderCard({
    required this.statusText,
    required this.isVideo,
    required this.aspectRatio,
  });

  final String statusText;
  final bool isVideo;
  final double aspectRatio;

  @override
  State<_MediaGenerationPlaceholderCard> createState() =>
      _MediaGenerationPlaceholderCardState();
}

class _MediaGenerationPlaceholderCardState
    extends State<_MediaGenerationPlaceholderCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6500),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  double? _extractProgress(String text) {
    final m = RegExp(r'\((\d{1,3})%\)').firstMatch(text);
    if (m == null) return null;
    final pct = int.tryParse(m.group(1) ?? '');
    if (pct == null) return null;
    return (pct / 100.0).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final ratio = widget.aspectRatio.clamp(0.55, 1.85);
    final width = ratio >= 1.0 ? 340.0 : (340.0 * ratio).clamp(210.0, 340.0);
    final height = (width / ratio).clamp(190.0, 360.0);
    final progress = _extractProgress(widget.statusText);
    final cleanLabel = widget.statusText
        .replaceAll(RegExp(r'\s*\(\d{1,3}%\)'), '')
        .trim();

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        // Strictly two-color Google Flow–style ambient mist: dark obsidian
        // canvas + two soft circular emerald light lobes drifting seamlessly
        // on continuous periodic orbits (identical at t=0 and t=1).
        final theta = _ctrl.value * 2 * pi;
        final orb1 = Alignment(
          cos(theta) * 0.65,
          0.15 + sin(theta) * 0.55,
        );
        final orb2 = Alignment(
          cos(theta + pi) * 0.60,
          -0.10 + sin(theta + pi) * 0.50,
        );

        return Container(
          key: const ValueKey('media-generation-loading-canvas'),
          width: width,
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: AnticColors.obsidian,
            border: Border.all(
              color: AnticColors.hairline.withValues(alpha: 0.7),
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: orb1,
                      radius: 0.95,
                      colors: [
                        AnticColors.emerald.withValues(alpha: 0.36),
                        AnticColors.emerald.withValues(alpha: 0.12),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.50, 1.0],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: orb2,
                      radius: 0.85,
                      colors: [
                        AnticColors.emerald.withValues(alpha: 0.24),
                        AnticColors.emerald.withValues(alpha: 0.06),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.55, 1.0],
                    ),
                  ),
                ),
              ),
              // Subtle top-left media icon (Google Flow layout)
              Positioned(
                top: 12,
                left: 12,
                child: Icon(
                  widget.isVideo
                      ? Icons.movie_creation_outlined
                      : Icons.image_outlined,
                  size: 16,
                  color: AnticColors.textPrimary.withValues(alpha: 0.75),
                ),
              ),
              // Clean bottom-left percentage & stage (Google Flow layout)
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: Row(
                  children: [
                    if (progress != null)
                      Text(
                        '${(progress * 100).round()}%',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AnticColors.textPrimary,
                        ),
                      )
                    else
                      Expanded(
                        child: Text(
                          cleanLabel.isEmpty ? 'Queued' : cleanLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.textPrimary,
                          ),
                        ),
                      ),
                    if (progress != null && cleanLabel.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          cleanLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AnticColors.textSecondary.withValues(
                              alpha: 0.85,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Thin adapter delegating to the DRY [AnticQueuedMessagesPanel] shared with
/// Agent Chat.
class _QueuedMessagesPanel extends StatelessWidget {
  const _QueuedMessagesPanel({
    required this.items,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onReorder,
    required this.onSteer,
    required this.onEdit,
    required this.onDelete,
  });

  final List<QueuedPlaygroundMessage> items;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final void Function(int oldIndex, int newIndex) onReorder;
  final ValueChanged<String> onSteer;
  final ValueChanged<QueuedPlaygroundMessage> onEdit;
  final ValueChanged<String> onDelete;

  @override
  Widget build(BuildContext context) {
    return AnticQueuedMessagesPanel(
      items: [
        for (final item in items)
          AnticQueuedChatItem(
            id: item.id,
            prompt: item.prompt,
            attachmentCount: item.attachments.length,
          ),
      ],
      expanded: expanded,
      subtitle: 'Sends after model finishes working · Drag to reorder',
      onToggleExpanded: onToggleExpanded,
      onReorder: onReorder,
      onSteer: onSteer,
      onEdit: (q) {
        final match = items.where((i) => i.id == q.id).firstOrNull;
        if (match != null) onEdit(match);
      },
      onDelete: onDelete,
    );
  }
}
