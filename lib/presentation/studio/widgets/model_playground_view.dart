import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/agent/studio_controller.dart';
import '../../../application/app_prefs_provider.dart';
import '../../../application/chat/chat_draft_persistence.dart';
import '../../../application/chat/slash_command_expander.dart';
import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../application/server/host_panel_sync_controller.dart';
import '../../../application/server/remote_proxy_resolver.dart';
import '../../../application/speech/workspace_speech_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/antic_segmented.dart';
import '../../../core/widgets/antic_toast.dart';
import '../../../core/widgets/provider_logo.dart';
import '../../../domain/agent/agent.dart';
import '../../../domain/agent/agent_types.dart';
import '../../../domain/media/media_generation.dart';
import '../../../domain/model/model_capabilities.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_specification.dart';
import '../../../domain/model/model_types.dart';
import '../../../domain/playground/playground_tools.dart';
import '../../../domain/runtime/model_compatibility_registry.dart';
import '../../../domain/usage/usage_entities.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/workspace.dart';
import '../../../infrastructure/model/attachment_processor.dart';
import '../../../infrastructure/platform/clipboard_image_service.dart';
import 'antic_activity_and_diff_viewer.dart';
import 'antic_media_widgets.dart';
import 'live_voice_bar.dart';
import 'media_generation_view.dart';
import 'model_info_panel.dart';
import 'remote_aware_image.dart';
import 'rich_message_renderer.dart';
import 'shared_chat_widgets.dart';
import 'usage_widgets.dart';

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
  static const double _defaultHistoryWidth = 230.0;
  double _historyWidth = _defaultHistoryWidth;
  PlaygroundAttachment? _fullscreenImage;
  final _draftCtrl = AnticSlashTextEditingController();
  late final ChatDraftPersistence _draftStore;
  bool _restoringDraft = false;

  String get _draftScopeKey =>
      'playground_${widget.workspace.id}_${_activeConversation?.id ?? 'new'}';

  String get _sysPromptScopeKey =>
      'playground_sys_${widget.workspace.id}_${_activeConversation?.id ?? 'new'}';

  void _onDraftChanged() {
    if (_restoringDraft) return;
    _draftStore.saveDraftDebounced(_draftScopeKey, _draftCtrl.text);
  }

  void _onSysPromptChanged() {
    if (_restoringDraft) return;
    _draftStore.saveDraftDebounced(_sysPromptScopeKey, _sysPromptCtrl.text);
  }

  Future<void> _restoreDraftFor(String? convId) async {
    final scopeKey = 'playground_${widget.workspace.id}_${convId ?? 'new'}';
    final sysKey = 'playground_sys_${widget.workspace.id}_${convId ?? 'new'}';
    final saved = await _draftStore.loadDraft(scopeKey);
    final savedSys = await _draftStore.loadDraft(sysKey);
    final savedAtts = await _draftStore.loadAttachments(scopeKey);
    if (!mounted || (_activeConversation?.id) != convId) return;
    if (saved.isNotEmpty && _draftCtrl.text.isEmpty) {
      _restoringDraft = true;
      _draftCtrl.text = saved;
      _draftCtrl.selection = TextSelection.collapsed(offset: saved.length);
      _restoringDraft = false;
    }
    if (savedSys.isNotEmpty && _sysPromptCtrl.text != savedSys) {
      _restoringDraft = true;
      _sysPromptCtrl.text = savedSys;
      _restoringDraft = false;
    }
    if (savedAtts.isNotEmpty && _stagedAttachments.isEmpty) {
      setState(() => _stagedAttachments.addAll(savedAtts));
    }
  }
  late final FocusNode _draftFocusNode = FocusNode(
    onKeyEvent: (node, event) {
      if (event is KeyDownEvent) {
        if ((event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
            !HardwareKeyboard.instance.isShiftPressed) {
          if (_activeModel != null) {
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
  PlaygroundMode _mode = PlaygroundMode.agentic;

  // Model-adaptive image-generation settings (used ONLY when an image model is active)
  String _imgAspect = '1:1 (1024×1024)';
  int _imgSteps = 20;
  double _imgCfg = 7.0;
  int _imgBatchSize = 1;
  double _imgDenoise = 0.75;
  final _imgNegPromptCtrl = TextEditingController();
  final _imgSeedCtrl = TextEditingController();
  final _chatSearchCtrl = TextEditingController();
  final _chatScrollCtrl = ScrollController();
  final Set<String> _expandedImageIds = {};
  bool _queueExpanded = true;
  List<AnticChangeDiff>? _openDiffs;
  String? _focusedDiffId;

  void _openDiffViewer(
    List<AnticChangeDiff> diffs, {
    String? focusedDiffId,
  }) {
    if (!mounted || diffs.isEmpty) return;
    setState(() {
      _openDiffs = diffs;
      _focusedDiffId = focusedDiffId;
    });
  }

  ModelCompatibilitySpec _imageSpecFor(WorkspaceModel m) =>
      ModelCompatibilityRegistry.resolveImageSpecForModel(
        repoOrId: m.sourceRepo.isNotEmpty ? m.sourceRepo : m.modelIdentifier,
        architecture: m.architecture,
      );

  void _syncImageDefaultsForModel(WorkspaceModel m) {
    final spec = _imageSpecFor(m);
    _imgSteps = spec.defaultSteps.clamp(spec.minSteps, spec.maxSteps);
    _imgCfg = spec.defaultGuidanceScale.clamp(0.0, spec.maxGuidanceScale);
    _imgAspect = spec.supportedResolutions.isNotEmpty
        ? spec.supportedResolutions.first.$1
        : (spec.defaultWidth >= 1024 ? '1:1 (1024×1024)' : '1:1 (512×512)');
  }

  @override
  void initState() {
    super.initState();
    _selectedModelId = widget.initialModelId;
    final conv = _activeConversation;
    if (widget.initialModelId != null &&
        conv != null &&
        conv.modelId != widget.initialModelId) {
      // Never let a stale conversation from another model hijack the model the
      // user explicitly opened in Playground.
      _syncDefaultsForActiveModel();
      final match = widget.hub.playgroundConversations
          .where((c) => c.modelId == widget.initialModelId)
          .firstOrNull;
      Future.microtask(() {
        if (!mounted) return;
        if (match != null) {
          widget.controller.selectPlaygroundConversation(match.id);
        } else {
          widget.controller.clearActivePlaygroundConversation();
        }
      });
    } else {
      _syncFromActiveConversation();
    }
    _draftStore = ChatDraftPersistence(ref.read(appPrefsStoreProvider));
    _draftCtrl.addListener(_onDraftChanged);
    _sysPromptCtrl.addListener(_onSysPromptChanged);
    unawaited(_restoreDraftFor(_activeConversation?.id));
    unawaited(_restoreHistoryWidth());
  }

  Future<void> _restoreHistoryWidth() async {
    try {
      final raw = await ref
          .read(appPrefsStoreProvider)
          .read('playground_chat_history_width');
      final parsed = double.tryParse((raw ?? '').trim());
      if (mounted && parsed != null && parsed >= 170.0 && parsed <= 420.0) {
        setState(() => _historyWidth = parsed);
      }
    } catch (_) {}
  }

  void _persistHistoryWidth() {
    unawaited(
      ref
          .read(appPrefsStoreProvider)
          .write(
            'playground_chat_history_width',
            _historyWidth.toStringAsFixed(1),
          ),
    );
  }

  void _syncDefaultsForActiveModel() {
    final model = _activeModel;
    if (model == null) return;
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

  @override
  void didUpdateWidget(covariant ModelPlaygroundView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialModelId != widget.initialModelId &&
        widget.initialModelId != null) {
      _selectedModelId = widget.initialModelId;
    }
    final oldConv = oldWidget.hub.playgroundConversations
        .where((c) => c.id == oldWidget.hub.activePlaygroundConvId)
        .firstOrNull;
    final newConv = _activeConversation;
    final convSettingsChanged = oldConv != null &&
        newConv != null &&
        oldConv.id == newConv.id &&
        (oldConv.modelId != newConv.modelId ||
            oldConv.temperature != newConv.temperature ||
            oldConv.topP != newConv.topP ||
            oldConv.maxTokens != newConv.maxTokens ||
            oldConv.reasoningEffort != newConv.reasoningEffort ||
            oldConv.mode != newConv.mode ||
            oldConv.systemPrompt != newConv.systemPrompt);
    if (oldWidget.hub.activePlaygroundConvId !=
            widget.hub.activePlaygroundConvId ||
        (oldWidget.hub.models.isEmpty && widget.hub.models.isNotEmpty) ||
        convSettingsChanged) {
      _syncFromActiveConversation();
      if (oldWidget.hub.activePlaygroundConvId !=
          widget.hub.activePlaygroundConvId) {
        _restoringDraft = true;
        _draftCtrl.clear();
        _restoringDraft = false;
        unawaited(_restoreDraftFor(widget.hub.activePlaygroundConvId));
      }
    }
  }

  void _syncFromActiveConversation() {
    final conv = _activeConversation;
    if (conv == null) {
      _syncDefaultsForActiveModel();
      _draftCtrl.setEnabled(_mode == PlaygroundMode.agentic);
      return;
    }
    final modelChanged = _selectedModelId != conv.modelId;
    _selectedModelId = conv.modelId;
    _temperature = conv.temperature;
    _topP = conv.topP;
    _maxTokens = conv.maxTokens;
    _reasoningEffort = conv.reasoningEffort;
    _mode = conv.mode;
    _draftCtrl.setEnabled(_mode == PlaygroundMode.agentic);
    if (_sysPromptCtrl.text != conv.systemPrompt) {
      _sysPromptCtrl.text = conv.systemPrompt;
    }
    final model = _activeModel;
    if (model != null && modelChanged) _syncImageDefaultsForModel(model);
  }

  @override
  void dispose() {
    _draftCtrl.removeListener(_onDraftChanged);
    _sysPromptCtrl.removeListener(_onSysPromptChanged);
    _draftStore.dispose();
    _draftFocusNode.dispose();
    _draftCtrl.dispose();
    _sysPromptCtrl.dispose();
    _imgNegPromptCtrl.dispose();
    _imgSeedCtrl.dispose();
    _chatSearchCtrl.dispose();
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
      unawaited(_draftStore.saveAttachments(_draftScopeKey, _stagedAttachments));
    } catch (e) {
      if (mounted) {
        setState(
          () => _attachmentError = e.toString().replaceFirst('Exception: ', ''),
        );
      }
    }
  }

  Future<void> _attachFolderContext() async {
    final hostSync = ref.read(hostPanelSyncProvider);
    final prefsStore = ref.read(appPrefsStoreProvider);
    final origin = hostSync.isActive
        ? hostSync.serverRoot
        : (Uri.tryParse(widget.workspace.location.trim())?.origin ?? '');
    final tok = await RemoteProxyResolver.resolveAuthToken(
      prefsStore: prefsStore,
      workspace: widget.workspace,
      serverOrigin: origin,
    );
    if (!mounted) return;
    final picked = await showAnticFolderContextPicker(
      context: context,
      filePicker: ref.read(nativeFilePickerProvider),
      hostOrigin: origin,
      authToken: tok,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _stagedAttachments.add(
        PlaygroundAttachment(
          id: 'folder-${DateTime.now().microsecondsSinceEpoch}',
          name: '${picked.name}/',
          path: picked.path,
          mimeType: 'text/plain',
          kind: PlaygroundAttachmentKind.document,
          sizeBytes: picked.summary.length,
          extractedText: picked.summary,
        ),
      );
    });
  }

  Future<void> _attachWebContext() async {
    final hostSync = ref.read(hostPanelSyncProvider);
    final prefsStore = ref.read(appPrefsStoreProvider);
    final origin = hostSync.isActive
        ? hostSync.serverRoot
        : (Uri.tryParse(widget.workspace.location.trim())?.origin ?? '');
    final tok = await RemoteProxyResolver.resolveAuthToken(
      prefsStore: prefsStore,
      workspace: widget.workspace,
      serverOrigin: origin,
    );
    if (!mounted) return;
    final res = await showAnticWebContextDialog(
      context: context,
      hostOrigin: origin,
      authToken: tok,
    );
    if (res == null || !mounted) return;
    if (res.insertWebCommand) {
      final cur = _draftCtrl.text;
      final sep = cur.isNotEmpty && !cur.endsWith(' ') ? ' ' : '';
      final next = '$cur$sep/web ';
      _draftCtrl.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
      _draftFocusNode.requestFocus();
      return;
    }
    setState(() {
      _stagedAttachments.add(
        PlaygroundAttachment(
          id: 'web-${DateTime.now().microsecondsSinceEpoch}',
          name: res.title.isNotEmpty ? '${res.title} (Web)' : res.url,
          path: res.url,
          mimeType: 'text/plain',
          kind: PlaygroundAttachmentKind.document,
          sizeBytes: res.text.length,
          extractedText: 'Source URL: ${res.url}\nTitle: ${res.title}\n\n${res.text}',
        ),
      );
    });
  }

  Future<void> _openMcpQuickDialog() async {
    final agentRepo = ref.read(agentRepositoryProvider);
    final agents = await agentRepo.listByWorkspace(widget.workspace.id);
    final rootAgent = agents
            .where((a) => a.type == AgentType.rootOrchestrator)
            .firstOrNull ??
        agents.firstOrNull;
    if (!mounted) return;
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AnticColors.obsidian,
        title: Text(
          'Connect MCP Server',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: AnticColors.textPrimary,
          ),
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                rootAgent != null
                    ? 'Save an MCP server to "${rootAgent.name}" so agents can discover and invoke its tools.'
                    : 'Create an agent in Agent Studio first to bind MCP servers.',
                style: TextStyle(fontSize: 12, color: AnticColors.textMuted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Server name',
                  hintText: 'e.g. GitHub MCP or Google Drive MCP',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(
                  labelText: 'Endpoint URL',
                  hintText: 'http://127.0.0.1:3001/mcp',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: rootAgent == null
                ? null
                : () async {
                    final n = nameCtrl.text.trim();
                    final u = urlCtrl.text.trim();
                    if (n.isEmpty || u.isEmpty) return;
                    await agentRepo.saveMcpServer(
                      AgentMcpServer(
                        id: 'mcp-${DateTime.now().microsecondsSinceEpoch}',
                        agentId: rootAgent.id,
                        name: n,
                        endpoint: u,
                        transport: 'streamable_http',
                        status: 'disconnected',
                        toolsSummary: 'Pending discovery',
                        enabled: true,
                      ),
                    );
                    if (mounted) {
                      ref.invalidate(agentResourcesProvider(rootAgent.id));
                    }
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
            child: const Text('Save MCP'),
          ),
        ],
      ),
    );
    nameCtrl.dispose();
    urlCtrl.dispose();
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
          bytes: f.bytes,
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
    unawaited(_draftStore.saveAttachments(_draftScopeKey, _stagedAttachments));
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

  Future<void> _send({String? overridePrompt}) async {
    final model = _activeModel;
    final text = (overridePrompt ?? _draftCtrl.text).trim();
    if (model == null || (text.isEmpty && _stagedAttachments.isEmpty)) return;

    final toSend = overridePrompt != null
        ? const <PlaygroundAttachment>[]
        : List<PlaygroundAttachment>.from(_stagedAttachments);

    if (overridePrompt == null) {
      _restoringDraft = true;
      _draftCtrl.clear();
      _restoringDraft = false;
      unawaited(_draftStore.clearDraft(_draftScopeKey));
      unawaited(_draftStore.saveAttachments(_draftScopeKey, const []));
      setState(() {
        _stagedAttachments.clear();
        _attachmentError = null;
        _showSettingsPopup = false;
      });
    }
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

    final activeUserName = ref.read(appPrefsProvider).displayName;
    final openingGreeting = widget.hub.activePlaygroundMessages.isEmpty
        ? AnticChatWelcomeView.cachedGreetingText(
            cacheKey:
                'pg:${widget.workspace.id}:${model.id}:${widget.hub.activePlaygroundConvId ?? 'new'}',
            userName: activeUserName,
          )
        : null;
    AnticChatWelcomeView.invalidateCachePrefix('pg:${widget.workspace.id}:');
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
      userName: activeUserName,
      workspaceName: widget.workspace.name,
      imageParams: imgParams,
      openingGreeting: openingGreeting,
    );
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
    ref.listen<String?>(
      workspaceSpeechControllerProvider(widget.workspace.id)
          .select((s) => s.lastError),
      (prev, next) {
        if (next != null && next.trim().isNotEmpty && next != prev && mounted) {
          final spCtrl = ref.read(
            workspaceSpeechControllerProvider(widget.workspace.id).notifier,
          );
          AnticToast.showError(
            context,
            next,
            title: 'Voice & Speech',
            onDismiss: spCtrl.clearError,
          );
        }
      },
    );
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

    final searchQuery = _chatSearchCtrl.text.trim().toLowerCase();
    final convs = searchQuery.isEmpty
        ? widget.hub.playgroundConversations
        : widget.hub.playgroundConversations
              .where((c) => c.title.toLowerCase().contains(searchQuery))
              .toList(growable: false);

    final isImageModel =
        caps.supports(ModelModalityCapability.imageGeneration);
    final isVideoOnlyModel =
        !isImageModel &&
        (caps.supports(ModelModalityCapability.textToVideo) ||
            caps.supports(ModelModalityCapability.imageToVideo));
    final activeImageSpec =
        model != null && isImageModel ? _imageSpecFor(model) : null;

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (event.logicalKey == LogicalKeyboardKey.escape) {
          if (_fullscreenImage != null) {
            setState(() => _fullscreenImage = null);
            return KeyEventResult.handled;
          }
          if (_showSettingsPopup) {
            setState(() => _showSettingsPopup = false);
            return KeyEventResult.handled;
          }
          if (_openDiffs != null && _openDiffs!.isNotEmpty) {
            setState(() {
              _openDiffs = null;
              _focusedDiffId = null;
            });
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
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
                    _draftCtrl.setEnabled(next == PlaygroundMode.agentic);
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
              const SizedBox(width: 6),
              AnticCopyChatButton(
                enabled: widget.hub.activePlaygroundMessages.isNotEmpty,
                buildTranscript: () => widget.hub.activePlaygroundMessages
                    .where((m) => m.role != 'error')
                    .map((m) {
                      final text = splitThinkTags(m.content).body.trim();
                      if (text.isEmpty) return '';
                      return '${m.role.toUpperCase()}:\n$text';
                    })
                    .where((s) => s.isNotEmpty)
                    .join('\n\n'),
              ),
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
              : LayoutBuilder(
                  builder: (context, splitBox) {
                    final maxHistoryW = (splitBox.maxWidth * 0.45).clamp(
                      170.0,
                      420.0,
                    );
                    final clampedHistoryW = _historyWidth.clamp(
                      170.0,
                      maxHistoryW,
                    );
                    return Row(
      children: [
        // 1. Conversation Sidebar (resizable + search + adjacent New Chat button)
        SizedBox(
          width: clampedHistoryW,
          child: Material(
            color: AnticColors.surfaceInput,
            child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(Gap.sm, Gap.sm, Gap.sm, Gap.xs),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Model Chats',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.sm, 0, Gap.sm, Gap.xs),
                child: AnticChatSearchAndNewRow(
                  searchKey: const ValueKey('model-chats-search'),
                  newChatKey: const ValueKey('playground-new-chat'),
                  controller: _chatSearchCtrl,
                  onChanged: (_) => setState(() {}),
                  fontSize: 12,
                  onNewChat: model == null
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
              ),
              const Divider(height: 1),
              Expanded(
                child: convs.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(Gap.md),
                          child: Text(
                            searchQuery.isEmpty
                                ? 'No chats yet.'
                                : 'No matching chats.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: AnticColors.textMuted,
                            ),
                          ),
                        ),
                      )
                    : Material(
                        type: MaterialType.transparency,
                        child: AnticInfiniteScrollList(
                          key: const ValueKey('model-previous-chats-list'),
                          itemCount: convs.length,
                          pageSize: 25,
                          cacheExtent: 160,
                          resetKey: '${model?.id ?? 'all'}::$searchQuery',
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
              ),
            ],
          ),
          ),
        ),
        AnticResizablePaneDivider(
          key: const ValueKey('playground-chat-history-resizer'),
          onDelta: (dx) => setState(() {
            _historyWidth = (_historyWidth + dx).clamp(170.0, maxHistoryW);
          }),
          onDragEnd: _persistHistoryWidth,
          onReset: () {
            setState(() => _historyWidth = _defaultHistoryWidth);
            _persistHistoryWidth();
          },
        ),

        // 2. Main Chat Area + Antigravity-style Composer & Model Popup
        Expanded(
          child: AnticChatWithDockableDiff(
            activeDiffs: _openDiffs,
            focusedDiffId: _focusedDiffId,
            onCloseDiffs: () => setState(() {
              _openDiffs = null;
              _focusedDiffId = null;
            }),
            child: Stack(
            children: [
              Column(
                children: [
                  if (widget.hub.activePlaygroundConvId != null)
                    AnticTaskUsageHeader(
                      taskId: widget.hub.activePlaygroundConvId!,
                      fallbackTitle: widget.hub.playgroundConversations
                              .where(
                                (c) => c.id == widget.hub.activePlaygroundConvId,
                              )
                              .firstOrNull
                              ?.title ??
                          (model?.name ?? 'Model Playground'),
                    ),
                  // Inline Tool Approval Prompt (only when destructive/privileged/network action needs approval)
                  if (widget.hub.pendingApproval != null)
                    _ToolApprovalBanner(
                      request: widget.hub.pendingApproval!,
                    ),

                  // Attachment/Model Compatibility Warnings & Ephemeral Connection Notices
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
                  if (widget.hub.playgroundError != null &&
                      widget.hub.playgroundError!.trim().isNotEmpty)
                    Container(
                      margin: const EdgeInsets.fromLTRB(
                        Gap.md,
                        Gap.sm,
                        Gap.md,
                        0,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AnticColors.heritageGold.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AnticColors.heritageGold.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.wifi_off_rounded,
                            size: 15,
                            color: AnticColors.heritageGold,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.hub.playgroundError!,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AnticColors.textPrimary,
                              ),
                            ),
                          ),
                          Tooltip(
                            message: 'Dismiss error',
                            child: InkWell(
                              onTap: widget.controller.clearPlaygroundError,
                              borderRadius: BorderRadius.circular(4),
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 14,
                                  color: AnticColors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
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

                  // Message History (Single unified DRY AnticChatConversationView)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final msgs = widget.hub.activePlaygroundMessages;
                        final isStreaming = widget.hub.isSendingPlayground;
                        final streamingText =
                            widget.hub.streamingPlaygroundText;
                        final speech = ref.watch(
                          workspaceSpeechControllerProvider(
                            widget.workspace.id,
                          ),
                        );
                        final speechCtrl = ref.read(
                          workspaceSpeechControllerProvider(
                            widget.workspace.id,
                          ).notifier,
                        );
                        final activeCid = widget.hub.activePlaygroundConvId;
                        final taskUsage = activeCid == null
                            ? null
                            : ref
                                .watch(
                                  taskUsageSummaryProvider((
                                    taskId: activeCid,
                                    fallbackTitle:
                                        model?.name ?? 'Model Playground',
                                  )),
                                )
                                .asData
                                ?.value;
                        final usageByMsgId = <String, List<AiUsageRecord>>{};
                        if (taskUsage != null) {
                          for (final rec in taskUsage.records) {
                            final mid = rec.messageId;
                            if (mid != null && mid.isNotEmpty) {
                              (usageByMsgId[mid] ??= []).add(rec);
                            }
                          }
                        }
                        final items = <AnticChatMessageItem>[
                          for (final m in msgs)
                            AnticChatMessageItem(
                              id: m.id,
                              role: m.role,
                              content: m.content,
                              modelLabel: m.modelRef,
                              explicitThinking: m.reasoningText,
                              usageWidget:
                                  (usageByMsgId[m.id]?.isNotEmpty ?? false)
                                      ? AnticMessageUsageBadge(
                                          records: usageByMsgId[m.id]!,
                                        )
                                      : null,
                              isSpeaking:
                                  speech.activeSpeakingMessageId == m.id &&
                                      speech.isSpeaking,
                              isSynthesizing:
                                  speech.activeSpeakingMessageId == m.id &&
                                      speech.isSynthesizing,
                              playbackDebugMeta:
                                  speech.routingConfig.showPlaybackDebugTag &&
                                          speech.activePlaybackMeta?.messageId ==
                                              m.id
                                      ? speech.activePlaybackMeta
                                      : null,
                              ttsTooltip:
                                  'Read aloud (${speech.defaultTtsConnection?.name ?? 'Adaptive TTS'})',
                              onSpeak: speech.isVoiceEnabled
                                  ? () => speechCtrl.speakMessage(
                                        messageId: m.id,
                                        text: m.content,
                                      )
                                  : null,
                              onStopSpeaking: speechCtrl.stopSpeaking,
                              userTopWidget: m.role == 'user' && m.attachments.isNotEmpty
                                  ? AnticMessageAttachmentsStrip(
                                      attachments: m.attachments,
                                      workspace: widget.workspace,
                                      onTapFile: (a) =>
                                          RemoteAwareImage.saveOrDownloadFile(
                                        ref: ref,
                                        workspace: widget.workspace,
                                        path: a.path,
                                        suggestedName: a.name,
                                      ),
                                    )
                                  : null,
                              assistantTopWidget: m.toolEvents.isNotEmpty
                                  ? AnticTurnActivityBlock(
                                      records: m.toolEvents,
                                      onOpenDiff: _openDiffViewer,
                                      showPlanCard: false,
                                      showChangesCard: false,
                                    )
                                  : null,
                              assistantBottomWidget: () {
                                final diffs = AnticChangeDiffEngine.extractDiffs(
                                  m.toolEvents,
                                );
                                if (diffs.isEmpty && m.attachments.isEmpty) {
                                  return null;
                                }
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (m.attachments.isNotEmpty)
                                      _buildGeneratedAttachmentsWrap(m),
                                    if (diffs.isNotEmpty) ...[
                                      if (m.attachments.isNotEmpty)
                                        const SizedBox(height: 8),
                                      AnticModifiedChangesCard(
                                        diffs: diffs,
                                        onOpenDiff: _openDiffViewer,
                                      ),
                                    ],
                                  ],
                                );
                              }(),
                            ),
                        ];
                        return AnticChatConversationView(
                          scrollController: _chatScrollCtrl,
                          messages: items,
                          emptyText:
                              'Direct human-to-model Playground. Switch models anytime — history stays preserved.',
                          emptyWidget: AnticChatWelcomeView(
                            cacheKey:
                                'pg:${widget.workspace.id}:${model?.id ?? 'none'}:${widget.hub.activePlaygroundConvId ?? 'new'}',
                            userName: ref
                                .watch(appPrefsProvider)
                                .displayName,
                            modelLabel: model?.name,
                            recentConversationTitles: [
                              for (final c
                                  in widget.hub.playgroundConversations)
                                c.title,
                            ],
                            onGenerateGreeting: model != null
                                ? (cancel, onUpdate) =>
                                    widget.controller.generateWelcomeGreeting(
                                      preferredModel: model,
                                      userName: ref
                                          .read(appPrefsProvider)
                                          .displayName,
                                      recentTitles: [
                                        for (final c in widget
                                            .hub.playgroundConversations)
                                          c.title,
                                      ],
                                      cancelToken: cancel,
                                      onStreamUpdate: onUpdate,
                                    )
                                : null,
                          ),
                          isStreaming: isStreaming,
                          streamingModelLabel: model?.name ?? '',
                          streamingText: streamingText,
                          streamingThinking:
                              widget.hub.streamingPlaygroundReasoning,
                          streamingStartedAt:
                              widget.hub.activeThinkingStartedAt,
                          customStreamingBody:
                              (isImageModel ||
                                      isVideoOnlyModel ||
                                      widget.hub.liveToolTimeline.isNotEmpty ||
                                      widget.hub.streamingMediaStatus != null)
                                  ? _buildStreamingBubble(
                                      streamingText,
                                      model?.name ?? '',
                                      isImageModel: isImageModel,
                                      isVideoModel: isVideoOnlyModel,
                                    )
                                  : null,
                          onAction: (ev) => _send(
                            overridePrompt: ev.toFollowUpMessage(),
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
                      const pgVoiceKey = 'playground';
                      if (sp.isVoiceSessionActive &&
                          sp.voiceSessionTargetKey == pgVoiceKey) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(
                            Gap.md,
                            Gap.xs,
                            Gap.md,
                            Gap.md,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 760),
                              child: AnticLiveVoiceDock(
                                phase: sp.voiceSessionPhase,
                                muted: sp.voiceSessionMuted,
                                liveTranscript: sp.liveTranscript,
                                detectedLanguage: sp.detectedSttLanguage,
                                playbackDebugMeta:
                                    sp.routingConfig.showPlaybackDebugTag
                                        ? sp.activePlaybackMeta
                                        : null,
                                sttDebugMeta:
                                    sp.routingConfig.showPlaybackDebugTag
                                        ? sp.activeSttMeta
                                        : null,
                                audioLevels: sp.audioLevels,
                                controller: _draftCtrl,
                                onAttach: _pickAttachments,
                                onToggleMute: spCtrl.toggleVoiceSessionMute,
                                onEndSession: spCtrl.stopVoiceSession,
                                onSendTyped: () {
                                  spCtrl.markVoiceSessionThinking(pgVoiceKey);
                                  unawaited(_send());
                                },
                              ),
                            ),
                          ),
                        );
                      }
                      if (sp.isTranscribing) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(
                            Gap.md,
                            Gap.xs,
                            Gap.md,
                            Gap.md,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 760),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: AnticColors.surfaceRaised,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: AnticColors.emeraldLine,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AnticColors.emerald,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            'Transcribing…',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: AnticColors.textPrimary,
                                            ),
                                          ),
                                          if (sp
                                                  .routingConfig
                                                  .showPlaybackDebugTag &&
                                              sp.activeSttMeta != null)
                                            AnticSttDebugTag(
                                              meta: sp.activeSttMeta!,
                                              isActive: true,
                                            ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Cancel transcription',
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                      ),
                                      onPressed: spCtrl.cancelTranscription,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }
                      if (sp.isRecording) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(
                            Gap.md,
                            Gap.xs,
                            Gap.md,
                            Gap.md,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 760),
                              child: LiveVoiceBar(
                                liveTranscript: sp.liveTranscript,
                                confirmedTranscript: sp.confirmedTranscript,
                                interimTranscript: sp.interimTranscript,
                                detectedLanguage: sp.detectedSttLanguage,
                                sttDebugMeta:
                                    sp.routingConfig.showPlaybackDebugTag
                                        ? sp.activeSttMeta
                                        : null,
                                audioLevels: sp.audioLevels,
                                onCancel: spCtrl.cancelRecording,
                                onStop: () async {
                                  final text = await spCtrl.stopAndTranscribe();
                                  if (text != null &&
                                      text.isNotEmpty &&
                                      mounted) {
                                    final cur = _draftCtrl.text.trim();
                                    _draftCtrl.text =
                                        cur.isEmpty ? text : '$cur $text';
                                  }
                                },
                                onSend: () async {
                                  final text = await spCtrl.stopAndTranscribe();
                                  if (text != null &&
                                      text.isNotEmpty &&
                                      mounted) {
                                    final cur = _draftCtrl.text.trim();
                                    _draftCtrl.text =
                                        cur.isEmpty ? text : '$cur $text';
                                    await _send();
                                  }
                                },
                              ),
                            ),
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
                                    if (sp.routingConfig.showPlaybackDebugTag &&
                                        sp.activeSttMeta != null &&
                                        sp.lastTranscription.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 6,
                                        ),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: AnticSttDebugTag(
                                            meta: sp.activeSttMeta!,
                                            isActive: false,
                                          ),
                                        ),
                                      ),
                                    AnticChatComposer(
                                      inputKey: const ValueKey(
                                        'playground-input',
                                      ),
                                      attachKey: const ValueKey(
                                        'playground-attach',
                                      ),
                                      micKey: const ValueKey('playground-mic'),
                                      voiceSessionKey: const ValueKey(
                                        'playground-voice-mode',
                                      ),
                                      stopKey: const ValueKey(
                                        'playground-stop',
                                      ),
                                      sendKey: const ValueKey(
                                        'playground-send',
                                      ),
                                      queueKey: const ValueKey(
                                        'playground-queue',
                                      ),
                                      controller: _draftCtrl,
                                      focusNode: _draftFocusNode,
                                      enabled: model != null,
                                      isSending: widget.hub.isSendingPlayground,
                                      isTranscribing: sp.isTranscribing,
                                      isRecording: sp.isRecording,
                                      commandItems: () {
                                        final isAgentic =
                                            _mode == PlaygroundMode.agentic;
                                        if (!isAgentic) {
                                          return const <AnticChatCommandItem>[];
                                        }
                                        final studio = ref.watch(
                                          studioControllerProvider(
                                            widget.workspace.id,
                                          ),
                                        );
                                        final rootAgent = studio.agents
                                                .where(
                                                  (a) =>
                                                      a.type ==
                                                      AgentType
                                                          .rootOrchestrator,
                                                )
                                                .firstOrNull ??
                                            studio.agents.firstOrNull;
                                        final rootRes = rootAgent == null
                                            ? null
                                            : ref
                                                .watch(
                                                  agentResourcesProvider(
                                                    rootAgent.id,
                                                  ),
                                                )
                                                .asData
                                                ?.value;
                                        final mentionRefs = <AnticChatMentionRef>[
                                          for (final a in studio.agents)
                                            AnticChatMentionRef(
                                              slug: AnticSlashCommandExpander
                                                  .slugify(a.name),
                                              kind: 'Agent',
                                              label: a.name,
                                              summary:
                                                  '${a.type.name} (${a.id})${a.description?.isNotEmpty == true ? ' — ${a.description}' : ''}',
                                            ),
                                          for (final m in widget.hub.models)
                                            AnticChatMentionRef(
                                              slug: AnticSlashCommandExpander
                                                  .slugify(m.name),
                                              kind: 'Model',
                                              label: m.name,
                                              summary:
                                                  '${m.modelIdentifier} (${m.category.wireName})',
                                            ),
                                          if (rootRes != null) ...[
                                            for (final k
                                                in rootRes.knowledgeFiles)
                                              AnticChatMentionRef(
                                                slug: AnticSlashCommandExpander
                                                    .slugify(k.name),
                                                kind: 'Knowledge',
                                                label: k.name,
                                                summary: k.contentExcerpt
                                                        .trim()
                                                        .isNotEmpty
                                                    ? k.contentExcerpt.trim()
                                                    : (k.filePath.isNotEmpty
                                                        ? k.filePath
                                                        : k.sourceType),
                                              ),
                                            for (final s in rootRes.mcpServers)
                                              AnticChatMentionRef(
                                                slug: AnticSlashCommandExpander
                                                    .slugify(s.name),
                                                kind: 'MCP',
                                                label: s.name,
                                                summary:
                                                    '${s.endpoint} (${s.status})',
                                              ),
                                          ],
                                        ];
                                        _draftCtrl.updateMentionSlugs(
                                          mentionRefs.map((r) => r.slug),
                                        );
                                        if (rootRes != null) {
                                          _draftCtrl.updateSkillSlugs(
                                            rootRes.skills
                                                .where((s) => s.enabled)
                                                .map(
                                                  (s) =>
                                                      AnticSlashCommandExpander
                                                          .slugify(s.name),
                                                ),
                                          );
                                        }
                                        if (isImageModel || isVideoOnlyModel) {
                                          return const <AnticChatCommandItem>[];
                                        }
                                        return [
                                          ...buildAnticChatCommands(
                                            skills: [
                                              for (final s
                                                  in rootRes?.skills ??
                                                      const <AgentSkill>[])
                                                if (s.enabled)
                                                  (
                                                    id: s.id,
                                                    name: s.name,
                                                    description: s.description,
                                                  ),
                                            ],
                                            onNewChat: model == null
                                                ? null
                                                : () => unawaited(
                                                      widget.controller
                                                          .createPlaygroundConversation(
                                                            modelId: model.id,
                                                            mode: _mode,
                                                          ),
                                                    ),
                                            onToggleMode: isImageModel ||
                                                    isVideoOnlyModel
                                                ? null
                                                : () {
                                                    final next = _mode ==
                                                            PlaygroundMode
                                                                .agentic
                                                        ? PlaygroundMode
                                                            .rawModel
                                                        : PlaygroundMode
                                                            .agentic;
                                                    setState(() => _mode = next);
                                                    _draftCtrl.setEnabled(
                                                      next ==
                                                          PlaygroundMode.agentic,
                                                    );
                                                    final cid = widget
                                                        .hub
                                                        .activePlaygroundConvId;
                                                    if (cid != null) {
                                                      unawaited(
                                                        widget.controller
                                                            .setConversationMode(
                                                              cid,
                                                              next,
                                                            ),
                                                      );
                                                    }
                                                  },
                                            toggleModeDescription:
                                                'Switch to Raw Model mode.',
                                            onOpenPermissions: isImageModel ||
                                                    isVideoOnlyModel
                                                ? null
                                                : _showToolPermissionsDialog,
                                          ),
                                          ...buildAnticMentionItems(mentionRefs),
                                        ];
                                      }(),
                                      onAttachFolder:
                                          _mode == PlaygroundMode.agentic &&
                                                  !isImageModel &&
                                                  !isVideoOnlyModel &&
                                                  !widget.hub.isSendingPlayground
                                              ? _attachFolderContext
                                              : null,
                                      onOpenWebContext:
                                          _mode == PlaygroundMode.agentic &&
                                                  !isImageModel &&
                                                  !isVideoOnlyModel &&
                                                  !widget.hub.isSendingPlayground
                                              ? _attachWebContext
                                              : null,
                                      onOpenMcpSetup:
                                          _mode == PlaygroundMode.agentic &&
                                                  !isImageModel &&
                                                  !isVideoOnlyModel &&
                                                  !widget.hub.isSendingPlayground
                                              ? _openMcpQuickDialog
                                              : null,
                                      mcpStatusLabel: () {
                                        final studio = ref.watch(
                                          studioControllerProvider(
                                            widget.workspace.id,
                                          ),
                                        );
                                        final rootAgent = studio.agents
                                                .where(
                                                  (a) =>
                                                      a.type ==
                                                      AgentType
                                                          .rootOrchestrator,
                                                )
                                                .firstOrNull ??
                                            studio.agents.firstOrNull;
                                        final mcps = rootAgent == null
                                            ? const <AgentMcpServer>[]
                                            : (ref
                                                    .watch(
                                                      agentResourcesProvider(
                                                        rootAgent.id,
                                                      ),
                                                    )
                                                    .asData
                                                    ?.value
                                                    .mcpServers ??
                                                const <AgentMcpServer>[]);
                                        return mcps.isEmpty
                                            ? 'Set up'
                                            : '${formatCompactCount(mcps.length)} active';
                                      }(),
                                      hintText: model == null
                                          ? 'Register a model in Model Hub first…'
                                          : isImageModel
                                              ? 'Describe the image to generate with ${model.name}…'
                                              : 'Ask ${model.name} anything…',
                                      showAttach: model != null &&
                                          !isVideoOnlyModel &&
                                          (!isImageModel ||
                                              imageInputRole ==
                                                  ModelImageInputRole
                                                      .imageToImage),
                                      attachTooltip: isImageModel
                                          ? 'Attach reference image for image-to-image'
                                          : caps.supportsVision
                                              ? (caps.supportsAudio
                                                  ? 'Attach images, documents, or audio'
                                                  : 'Attach images or documents')
                                              : (caps.supportsAudio
                                                  ? 'Attach documents or audio'
                                                  : 'Attach text documents'),
                                      onAttach: widget.hub.isSendingPlayground
                                          ? null
                                          : _pickAttachments,
                                      onMicPressed: model == null ||
                                              widget.hub.isSendingPlayground ||
                                              sp.isTranscribing
                                          ? null
                                          : spCtrl.startRecording,
                                      onVoiceSessionPressed: model == null ||
                                              isImageModel ||
                                              isVideoOnlyModel ||
                                              sp.isTranscribing
                                          ? null
                                          : () => unawaited(
                                                spCtrl.startVoiceSession(
                                                  targetKey: pgVoiceKey,
                                                  onUtterance: (spoken) =>
                                                      _send(
                                                        overridePrompt: spoken,
                                                      ),
                                                  onInterrupt: widget
                                                      .controller
                                                      .cancelPlaygroundStream,
                                                ),
                                              ),
                                      onStopPressed: widget
                                          .controller
                                          .cancelPlaygroundStream,
                                      onSend: model == null ? null : _send,
                                      topSlot: (_attachmentError != null ||
                                              _stagedAttachments.isNotEmpty)
                                          ? Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (_attachmentError !=
                                                    null) ...[
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          bottom: 6,
                                                        ),
                                                    child: InlineMessage.error(
                                                      _attachmentError!,
                                                    ),
                                                  ),
                                                ],
                                                if (_stagedAttachments
                                                    .isNotEmpty) ...[
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.fromLTRB(
                                                          2,
                                                          4,
                                                          2,
                                                          6,
                                                        ),
                                                    child: Wrap(
                                                      spacing: 8,
                                                      runSpacing: 8,
                                                      children: [
                                                        for (final att
                                                            in _stagedAttachments)
                                                          AnticAttachmentChip(
                                                            attachment: att,
                                                            workspace:
                                                                widget.workspace,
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
                                                            onRemove: () =>
                                                                setState(
                                                                  () => _stagedAttachments
                                                                      .removeWhere(
                                                                        (a) =>
                                                                            a.id ==
                                                                            att.id,
                                                                      ),
                                                                ),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            )
                                          : null,
                                      leadingTrigger: model == null
                                          ? null
                                          : Tooltip(
                                              message: widget
                                                      .hub
                                                      .isSendingPlayground
                                                  ? 'Switch thinking effort, temperature & model (applies to next turn)'
                                                  : 'Switch model, thinking effort & temperature',
                                              child: InkWell(
                                                key: const ValueKey(
                                                  'playground-settings-trigger',
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                onTap: () => setState(
                                                  () => _showSettingsPopup =
                                                      !_showSettingsPopup,
                                                ),
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 5,
                                                      ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      ProviderLogo(
                                                        kind: conn?.kind ??
                                                            (model.format ==
                                                                    ModelFormat
                                                                        .ollamaBlob
                                                                ? ProviderKind
                                                                    .ollama
                                                                : ProviderKind
                                                                    .openaiCompatible),
                                                        size: 14,
                                                      ),
                                                      const SizedBox(
                                                        width: 6,
                                                      ),
                                                      ConstrainedBox(
                                                        constraints:
                                                            const BoxConstraints(
                                                              maxWidth: 160,
                                                            ),
                                                        child: Text(
                                                          model.name,
                                                          maxLines: 1,
                                                          overflow:
                                                              TextOverflow
                                                                  .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w500,
                                                            color: AnticColors
                                                                .textPrimary,
                                                          ),
                                                        ),
                                                      ),
                                                      if (isImageModel) ...[
                                                        const SizedBox(
                                                          width: 6,
                                                        ),
                                                        Text(
                                                          '$_imgAspect · ${_imgSteps}st',
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            color: AnticColors
                                                                .textMuted,
                                                          ),
                                                        ),
                                                      ] else if (caps
                                                              .supportsReasoning &&
                                                          _reasoningEffort
                                                              .isNotEmpty &&
                                                          _reasoningEffort !=
                                                              'Off') ...[
                                                        const SizedBox(
                                                          width: 5,
                                                        ),
                                                        Text(
                                                          _reasoningEffort,
                                                          style: TextStyle(
                                                            fontSize: 11.5,
                                                            color: AnticColors
                                                                .textMuted,
                                                          ),
                                                        ),
                                                      ],
                                                      const SizedBox(
                                                        width: 3,
                                                      ),
                                                      Icon(
                                                        _showSettingsPopup
                                                            ? Icons
                                                                .keyboard_arrow_up_rounded
                                                            : Icons
                                                                .keyboard_arrow_down_rounded,
                                                        size: 15,
                                                        color: AnticColors
                                                            .textMuted,
                                                      ),
                                                    ],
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
                        },
                      );
                    },
                  ),
                ],
              ),

              // Compact Antigravity-Style Model, Effort & Temperature Popup
              // Anchored directly above the centered composer's model selector.
              if (_showSettingsPopup && model != null)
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
        ),
      ],
    );
                  },
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildGeneratedAttachmentsWrap(ModelPlaygroundMessage m) {
    final images = m.attachments
        .where((a) => a.kind == PlaygroundAttachmentKind.image)
        .toList();
    final others = m.attachments
        .where((a) => a.kind != PlaygroundAttachmentKind.image)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (images.isNotEmpty) _buildGeneratedImagesWrap(m),
        if (others.isNotEmpty) ...[
          if (images.isNotEmpty) const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final att in others)
                Container(
                  constraints: const BoxConstraints(maxWidth: 320),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AnticColors.surfaceInput,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AnticColors.hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        att.mimeType.startsWith('video/')
                            ? Icons.movie_outlined
                            : att.kind == PlaygroundAttachmentKind.audio
                                ? Icons.audiotrack_rounded
                                : Icons.description_outlined,
                        size: 18,
                        color: AnticColors.emerald,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          att.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Download ${att.name}',
                        constraints: const BoxConstraints(),
                        padding: const EdgeInsets.all(4),
                        icon: Icon(
                          Icons.download_rounded,
                          size: 16,
                          color: AnticColors.emerald,
                        ),
                        onPressed: () async {
                          await RemoteAwareImage.saveOrDownloadFile(
                            ref: ref,
                            workspace: widget.workspace,
                            path: att.path,
                            suggestedName: att.name,
                          );
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildGeneratedImagesWrap(ModelPlaygroundMessage m) {
    return Wrap(
      spacing: 10,
                runSpacing: 10,
                children: [
                  for (final att in m.attachments.where(
                    (a) => a.kind == PlaygroundAttachmentKind.image,
                  ))
                    Builder(
                      builder: (context) {
                        final expanded = _expandedImageIds.contains(att.id);
                        final hasFile = RemoteAwareImage.canDisplay(
                          att.path,
                          widget.workspace,
                        );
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
                                            child: RemoteAwareImage(
                                              path: att.path,
                                              workspace: widget.workspace,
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
                                        await RemoteAwareImage.saveOrDownloadFile(
                                          ref: ref,
                                          workspace: widget.workspace,
                                          path: att.path,
                                          suggestedName: att.name,
                                        );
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
                  child: RemoteAwareImage(
                    path: att.path,
                    workspace: widget.workspace,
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
                      await RemoteAwareImage.saveOrDownloadFile(
                        ref: ref,
                        workspace: widget.workspace,
                        path: att.path,
                        suggestedName: att.name,
                      );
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
    final llmMediaStatus = widget.hub.streamingMediaStatus;
    final llmMediaPartial = widget.hub.streamingMediaPartialBase64;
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
            if (isMediaGen)
              AnticMediaGenerationCard(
                statusText: text.isNotEmpty
                    ? text
                    : (isVideoModel
                          ? 'Generating video…'
                          : 'Generating image…'),
                isVideo: isVideoModel,
                aspectRatio: aspectSpec,
              )
            else ...[
              if (liveTools.isNotEmpty) ...[
                AnticTurnActivityBlock(
                  records: liveTools,
                  isLive: true,
                  onOpenDiff: _openDiffViewer,
                  showPlanCard: true,
                  showChangesCard: false,
                  liveTailWidget: text.trim().isEmpty &&
                          llmMediaStatus == null &&
                          widget.hub.pendingApproval == null &&
                          !liveTools.any(
                            (r) => r.status == ToolExecutionStatus.running,
                          )
                      ? AnticThinkingAccordion(
                          thinkingText: liveReasoning,
                          isStreaming: true,
                          startedAt: widget.hub.activeThinkingStartedAt,
                        )
                      : null,
                ),
                const SizedBox(height: 6),
              ],
              if (llmMediaStatus != null) ...[
                AnticMediaGenerationCard(
                  statusText: llmMediaStatus,
                  partialBase64: llmMediaPartial,
                ),
                const SizedBox(height: 8),
              ],
              if (liveReasoning.isNotEmpty && text.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: AnticThinkingAccordion(
                    thinkingText: liveReasoning,
                    isStreaming: false,
                    startedAt: widget.hub.activeThinkingStartedAt,
                  ),
                ),
              if (text.isNotEmpty)
                RichMessageRenderer(content: text),
            ],
          ],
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
                    subtitle: const Text('Read and search files'),
                    value: policy.allowFilesystemRead,
                    onChanged: (v) => setModal(
                      () => policy = policy.copyWith(allowFilesystemRead: v),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Allow Outside-Workspace Access'),
                    subtitle: const Text(
                      'Access Desktop, Documents, or other paths (with approval)',
                    ),
                    value: policy.allowOutsideWorkspaceAccess,
                    onChanged: (v) => setModal(
                      () => policy =
                          policy.copyWith(allowOutsideWorkspaceAccess: v),
                    ),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Require Approval Outside Workspace'),
                    subtitle: const Text(
                      'Prompt before reading or writing files outside workspace',
                    ),
                    value: policy.requireApprovalForOutsideWorkspace,
                    onChanged: (v) => setModal(
                      () => policy = policy.copyWith(
                        requireApprovalForOutsideWorkspace: v,
                      ),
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
                  Tooltip(
                    message: 'Close settings',
                    child: InkWell(
                      onTap: widget.onClose,
                      borderRadius: BorderRadius.circular(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: AnticColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: (widget.allModels.length * 46.0).clamp(46.0, 190.0),
                child: AnticInfiniteScrollList(
                  itemCount: widget.allModels.length,
                  pageSize: 25,
                  cacheExtent: 140,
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
            child: AnticThinkingEffortMenu(
              options: flyoutCaps.supportedReasoningEfforts,
              selectedOption: flyoutModel.id == widget.activeModel.id
                  ? (widget.reasoningEffort.isEmpty
                      ? 'Medium'
                      : widget.reasoningEffort)
                  : 'Medium',
              tooltipMessage:
                  'Controls how deeply ${flyoutModel.name} reasons before answering.',
              onSelected: (level) =>
                  widget.onSelectModelAndEffort(flyoutModel, level),
            ),
          ),
      ],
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
