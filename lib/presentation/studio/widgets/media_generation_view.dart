import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/utils/antic_number_format.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../core/widgets/antic_toast.dart';
import '../../../domain/media/media_generation.dart';
import '../../../domain/runtime/managed_runtime.dart';
import '../../../domain/runtime/model_compatibility_registry.dart';
import '../../../domain/workspace/workspace.dart';
import 'remote_aware_image.dart';

/// Unified Image & Video Generation interface powered by dedicated media
/// runtimes (ComfyUI workflow API). Strictly separate from text-generation
/// models and never forces image/video generation through Ollama's text API.
class MediaGenerationView extends ConsumerStatefulWidget {
  const MediaGenerationView({
    super.key,
    required this.workspace,
    required this.hub,
    required this.controller,
  });

  final Workspace workspace;
  final ModelHubState hub;
  final ModelHubController controller;

  @override
  ConsumerState<MediaGenerationView> createState() =>
      _MediaGenerationViewState();
}

class _MediaGenerationViewState extends ConsumerState<MediaGenerationView> {
  MediaGenerationBackendKind _backend =
      MediaGenerationBackendKind.anticManagedDiffusers;
  MediaGenerationTask _task = MediaGenerationTask.textToImage;
  final _endpointCtrl = TextEditingController(text: 'http://127.0.0.1:8188');
  final _promptCtrl = TextEditingController();
  final _negPromptCtrl = TextEditingController();
  final _checkpointCtrl = TextEditingController();
  final _seedCtrl = TextEditingController();

  List<String> _checkpoints = const [];
  bool _checking = false;
  bool _connected = false;
  String? _statusMsg;
  String? _inputImagePath;

  String _aspect = '1:1 (512×512)';
  int _steps = 20;
  double _cfg = 7.0;
  int _batchSize = 1;
  double _denoise = 0.75;
  int _durationSec = 2;
  int _fps = 8;

  static const _aspectSizes = <String, (int, int)>{
    '1:1 (512×512)': (512, 512),
    '1:1 (1024×1024)': (1024, 1024),
    '16:9 (1024×576)': (1024, 576),
    '9:16 (576×1024)': (576, 1024),
    '4:3 (768×576)': (768, 576),
  };

  @override
  void dispose() {
    _endpointCtrl.dispose();
    _promptCtrl.dispose();
    _negPromptCtrl.dispose();
    _checkpointCtrl.dispose();
    _seedCtrl.dispose();
    super.dispose();
  }

  Future<void> _connectAndDiscover() async {
    setState(() {
      _checking = true;
      _statusMsg = null;
    });
    final res = await widget.controller.checkComfyUiHealth(_endpointCtrl.text);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _connected = res.reachable;
      _checkpoints = res.checkpoints;
      if (res.checkpoints.isNotEmpty && _checkpointCtrl.text.trim().isEmpty) {
        _checkpointCtrl.text = res.checkpoints.first;
      }
      _statusMsg = res.reachable
          ? 'Connected to ComfyUI (${res.checkpoints.length} checkpoint(s) found).'
          : (res.error ?? 'Unable to reach ComfyUI.');
    });
  }

  Future<void> _pickInputImage() async {
    final files = await ref.read(nativeFilePickerProvider).pickFiles(
          allowMultiple: false,
          allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
        );
    if (files.isNotEmpty && mounted) {
      setState(() => _inputImagePath = files.first.path);
    }
  }

  Future<void> _generate() async {
    final prompt = _promptCtrl.text.trim();
    if (prompt.isEmpty) return;
    final (w, h) = _aspectSizes[_aspect] ?? (512, 512);
    final seed = int.tryParse(_seedCtrl.text.trim());
    final spec = ModelCompatibilityRegistry.findByRepoOrId(
      _checkpointCtrl.text.trim(),
    );
    final rt = ref.read(managedRuntimeManagerProvider).state;
    final eval = spec != null && rt.assessment != null
        ? ModelCompatibilityRegistry.evaluateForManagedRuntime(
            repoId: spec.repoId,
            hardware: rt.assessment!,
          )
        : null;
    await widget.controller.generateMedia(
      workspace: widget.workspace,
      modelId: _checkpointCtrl.text.trim(),
      request: MediaGenerationRequest(
        task: _task,
        backend: _backend,
        endpointUrl: _backend == MediaGenerationBackendKind.anticManagedDiffusers
            ? rt.endpointUrl
            : _endpointCtrl.text.trim(),
        checkpointName: _checkpointCtrl.text.trim(),
        prompt: prompt,
        negativePrompt: _negPromptCtrl.text.trim(),
        inputImagePath: _task.needsInputImage ? _inputImagePath : null,
        width: w,
        height: h,
        steps: _steps,
        cfgScale: _cfg,
        seed: seed,
        batchSize: _batchSize,
        denoiseStrength: _denoise,
        durationSeconds: _durationSec,
        fps: _fps,
        supportsNegativePrompt: spec?.supportsNegativePrompt ?? true,
        cpuOffload: eval?.requiresCpuOffload ?? false,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant MediaGenerationView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextErr = widget.hub.mediaError;
    if (nextErr != null &&
        nextErr.trim().isNotEmpty &&
        nextErr != oldWidget.hub.mediaError) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          AnticToast.showError(context, nextErr, title: 'Media Generation');
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hub = widget.hub;
    final managedRt = ref.watch(managedRuntimeStateProvider).asData?.value ??
        ref.read(managedRuntimeManagerProvider).state;
    final selectedSpec = ModelCompatibilityRegistry.findByRepoOrId(
      _checkpointCtrl.text.trim(),
    );
    final isManaged =
        _backend == MediaGenerationBackendKind.anticManagedDiffusers;
    final showNegPrompt = selectedSpec?.supportsNegativePrompt ?? true;
    final showGuidance = selectedSpec?.supportsGuidanceScale ?? true;

    return AnticKeyboardScrollScope(
      builder: (context, scrollCtrl) => SingleChildScrollView(
        controller: scrollCtrl,
        padding: const EdgeInsets.all(Gap.lg),
        child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Task & Runtime Configuration
              AnticPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _task.isVideo
                              ? Icons.videocam_outlined
                              : Icons.image_outlined,
                          size: 17,
                          color: AnticColors.emerald,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isManaged
                                ? 'Image Generation (ANTIC Managed Runtime)'
                                : 'Image & Video Generation (ComfyUI Runtime)',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.sm),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final b in MediaGenerationBackendKind.values)
                          ChoiceChip(
                            key: ValueKey('media-backend-${b.wireName}'),
                            label: Text(
                              b.label,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            selected: _backend == b,
                            onSelected: (_) => setState(() {
                              _backend = b;
                              if (b ==
                                      MediaGenerationBackendKind
                                          .anticManagedDiffusers &&
                                  _task.isVideo) {
                                _task = MediaGenerationTask.textToImage;
                              }
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: Gap.sm),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in MediaGenerationTask.values)
                          if (!isManaged || !t.isVideo)
                            ChoiceChip(
                              key: ValueKey('media-task-${t.wireName}'),
                              label: Text(
                                t.label,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              selected: _task == t,
                              onSelected: (_) => setState(() => _task = t),
                            ),
                      ],
                    ),
                    const SizedBox(height: Gap.md),
                    if (isManaged) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AnticColors.surfaceInput,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AnticColors.hairline),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Runtime: ${managedRt.status.label}'
                                '${managedRt.assessment != null ? " · ${managedRt.assessment!.summary}" : ""}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AnticColors.textSecondary,
                                ),
                              ),
                            ),
                            if (!managedRt.status.isInstalled &&
                                !managedRt.status.isBusy)
                              AnticButton(
                                label: 'Install Runtime',
                                variant: AnticButtonVariant.outline,
                                onPressed: () => ref
                                    .read(managedRuntimeManagerProvider)
                                    .installOrReuse(),
                              )
                            else if (managedRt.status ==
                                ManagedRuntimeStatus.installedStopped)
                              AnticButton(
                                label: 'Start',
                                variant: AnticButtonVariant.outline,
                                onPressed: () => ref
                                    .read(managedRuntimeManagerProvider)
                                    .start(),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: Gap.sm),
                      TextField(
                        controller: _checkpointCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Local Diffusers Model Path or Repo ID',
                          hintText:
                              'Tongyi-MAI/Z-Image-Turbo or local model folder',
                        ),
                      ),
                    ] else ...[
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: _endpointCtrl,
                              decoration: const InputDecoration(
                                labelText: 'ComfyUI Runtime Endpoint',
                                hintText: 'http://127.0.0.1:8188',
                              ),
                            ),
                          ),
                          const SizedBox(width: Gap.sm),
                          AnticButton(
                            label: 'Connect & Discover',
                            icon: Icons.refresh_rounded,
                            variant: AnticButtonVariant.outline,
                            busy: _checking,
                            onPressed: _connectAndDiscover,
                          ),
                        ],
                      ),
                      if (_statusMsg != null) ...[
                        const SizedBox(height: 6),
                        _connected
                            ? InlineMessage.info(_statusMsg!)
                            : InlineMessage.error(_statusMsg!),
                      ],
                      const SizedBox(height: Gap.sm),
                      if (_checkpoints.isNotEmpty)
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue:
                              _checkpoints.contains(_checkpointCtrl.text)
                                  ? _checkpointCtrl.text
                                  : _checkpoints.first,
                          dropdownColor: AnticColors.obsidian,
                          decoration: const InputDecoration(
                            labelText: 'Model Checkpoint',
                          ),
                          items: [
                            for (final ckpt in _checkpoints)
                              DropdownMenuItem(
                                value: ckpt,
                                child: Text(
                                  ckpt,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _checkpointCtrl.text = v);
                            }
                          },
                        )
                      else
                        TextField(
                          controller: _checkpointCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Checkpoint filename',
                            hintText: 'sd_xl_base_1.0.safetensors',
                          ),
                        ),
                    ],
                    const SizedBox(height: Gap.md),
                    TextField(
                      controller: _promptCtrl,
                      minLines: 2,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: 'Prompt (${_task.label})',
                        hintText: 'Describe the scene, style, and lighting…',
                      ),
                    ),
                    if (showNegPrompt) ...[
                      const SizedBox(height: Gap.sm),
                      TextField(
                        controller: _negPromptCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Negative prompt (optional)',
                          hintText: 'blurry, low quality, artifacts',
                        ),
                      ),
                    ],
                    if (_task.needsInputImage) ...[
                      const SizedBox(height: Gap.sm),
                      Row(
                        children: [
                          AnticButton(
                            label: 'Select Input Image',
                            icon: Icons.upload_file_rounded,
                            variant: AnticButtonVariant.outline,
                            onPressed: _pickInputImage,
                          ),
                          const SizedBox(width: Gap.sm),
                          Expanded(
                            child: Text(
                              _inputImagePath ?? 'No input image selected',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AnticColors.textMuted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: Gap.md),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 190,
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: _aspect,
                            dropdownColor: AnticColors.obsidian,
                            decoration: const InputDecoration(
                              labelText: 'Resolution / Aspect',
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            items: [
                              for (final k in _aspectSizes.keys)
                                DropdownMenuItem(
                                  value: k,
                                  child: Text(
                                    k,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _aspect = v);
                            },
                          ),
                        ),
                        SizedBox(
                          width: 160,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Steps: $_steps',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              Slider(
                                value: _steps.toDouble(),
                                min: 4,
                                max: 60,
                                divisions: 28,
                                onChanged: (v) =>
                                    setState(() => _steps = v.round()),
                              ),
                            ],
                          ),
                        ),
                        if (showGuidance)
                          SizedBox(
                            width: 160,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'CFG: ${_cfg.toStringAsFixed(1)}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                Slider(
                                  value: _cfg,
                                  min: 1.0,
                                  max: 15.0,
                                  divisions: 28,
                                  onChanged: (v) => setState(() => _cfg = v),
                                ),
                              ],
                            ),
                          ),
                        SizedBox(
                          width: 120,
                          child: TextField(
                            controller: _seedCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Seed (optional)',
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                          ),
                        ),
                        if (isManaged)
                          SizedBox(
                            width: 130,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Batch: $_batchSize',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                Slider(
                                  value: _batchSize.toDouble(),
                                  min: 1,
                                  max: 4,
                                  divisions: 3,
                                  onChanged: (v) =>
                                      setState(() => _batchSize = v.round()),
                                ),
                              ],
                            ),
                          ),
                        if (_task.needsInputImage)
                          SizedBox(
                            width: 160,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Denoise: ${_denoise.toStringAsFixed(2)}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                Slider(
                                  value: _denoise,
                                  min: 0.1,
                                  max: 1.0,
                                  divisions: 18,
                                  onChanged: (v) =>
                                      setState(() => _denoise = v),
                                ),
                              ],
                            ),
                          ),
                        if (_task.isVideo) ...[
                          SizedBox(
                            width: 140,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Duration: ${_durationSec}s',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                Slider(
                                  value: _durationSec.toDouble(),
                                  min: 1,
                                  max: 8,
                                  divisions: 7,
                                  onChanged: (v) =>
                                      setState(() => _durationSec = v.round()),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 140,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'FPS: $_fps',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                Slider(
                                  value: _fps.toDouble(),
                                  min: 4,
                                  max: 24,
                                  divisions: 10,
                                  onChanged: (v) =>
                                      setState(() => _fps = v.round()),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: Gap.md),
                    if (hub.mediaError != null) ...[
                      InlineMessage.error(hub.mediaError!),
                      const SizedBox(height: Gap.sm),
                    ],
                    if (hub.isGeneratingMedia && hub.mediaProgress != null) ...[
                      LinearProgressIndicator(
                        value: hub.mediaProgress!.progress,
                        color: AnticColors.emerald,
                        backgroundColor: AnticColors.surfaceInput,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              hub.mediaProgress!.stage,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AnticColors.textSecondary,
                              ),
                            ),
                          ),
                          AnticButton(
                            label: 'Cancel',
                            icon: Icons.stop_rounded,
                            variant: AnticButtonVariant.outline,
                            onPressed: widget.controller.cancelMediaGeneration,
                          ),
                        ],
                      ),
                    ] else
                      Align(
                        alignment: Alignment.centerRight,
                        child: AnticButton(
                          key: const ValueKey('media-generate-btn'),
                          label: 'Generate ${_task.isVideo ? 'Video' : 'Image'}',
                          icon: Icons.auto_awesome_rounded,
                          onPressed: _generate,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: Gap.lg),

              // 2. Workspace Generated Media Gallery
              AnticPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Workspace Media Gallery',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${formatCompactCount(hub.generatedMedia.length)} asset(s)',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AnticColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.sm),
                    if (hub.generatedMedia.isEmpty)
                      Text(
                        'Generated images and videos saved to this workspace appear here.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AnticColors.textMuted,
                        ),
                      )
                    else
                      LayoutBuilder(
                        builder: (context, gBox) {
                          final cols = (gBox.maxWidth / 222).floor().clamp(1, 4);
                          final rows = (hub.generatedMedia.length / cols).ceil();
                          final gridH = (rows * 238.0).clamp(238.0, 540.0);
                          return SizedBox(
                            height: gridH,
                            child: AnticInfiniteGridView(
                              pageSize: 24,
                              cacheExtent: 260,
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                mainAxisExtent: 226,
                              ),
                              itemCount: hub.generatedMedia.length,
                              itemBuilder: (context, idx) {
                                final item = hub.generatedMedia[idx];
                                return Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: AnticColors.surfaceInput,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: AnticColors.hairline,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: SizedBox(
                                          height: 130,
                                          child: !item.mimeType.startsWith(
                                                    'video/',
                                                  ) &&
                                                  RemoteAwareImage.canDisplay(
                                                    item.filePath,
                                                    widget.workspace,
                                                  )
                                              ? RemoteAwareImage(
                                                  path: item.filePath,
                                                  workspace: widget.workspace,
                                                  fit: BoxFit.cover,
                                                  height: 130,
                                                )
                                              : Container(
                                                  color:
                                                      AnticColors.surfaceRaised,
                                                  alignment: Alignment.center,
                                                  child: Icon(
                                                    item.isVideo
                                                        ? Icons.movie_outlined
                                                        : Icons.image_outlined,
                                                    size: 32,
                                                    color: AnticColors.emerald,
                                                  ),
                                                ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Expanded(
                                        child: Text(
                                          item.prompt,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 11.5),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${item.task.label} · ${item.width}×${item.height}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: AnticColors.textMuted,
                                              ),
                                            ),
                                          ),
                                          IconButton(
                                            tooltip:
                                                'Download ${item.isVideo ? 'video' : 'image'}',
                                            constraints: const BoxConstraints(),
                                            padding: const EdgeInsets.all(3),
                                            icon: Icon(
                                              Icons.download_rounded,
                                              size: 14,
                                              color: AnticColors.emerald,
                                            ),
                                            onPressed: () async {
                                              final name = item.filePath
                                                  .split(RegExp(r'[/\\]'))
                                                  .last;
                                              await RemoteAwareImage
                                                  .saveOrDownloadFile(
                                                ref: ref,
                                                workspace: widget.workspace,
                                                path: item.filePath,
                                                suggestedName: name.isEmpty
                                                    ? (item.isVideo
                                                        ? 'video.mp4'
                                                        : 'image.png')
                                                    : name,
                                              );
                                            },
                                          ),
                                          IconButton(
                                            tooltip: 'Delete asset',
                                            constraints: const BoxConstraints(),
                                            padding: const EdgeInsets.all(3),
                                            icon: Icon(
                                              Icons.delete_outline_rounded,
                                              size: 14,
                                              color: AnticColors.danger,
                                            ),
                                            onPressed: () async {
                                              final ok =
                                                  await confirmAnticDelete(
                                                context,
                                                title:
                                                    'Delete Generated Media?',
                                                message:
                                                    'Delete this generated ${item.isVideo ? 'video' : 'image'} from workspace storage?',
                                              );
                                              if (ok) {
                                                await widget.controller
                                                    .deleteGeneratedMedia(item);
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
