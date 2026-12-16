import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../core/widgets/antic_segmented.dart';
import '../../../core/widgets/provider_logo.dart';
import '../../../domain/model/interaction_contract.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_types.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/workspace.dart';
import '../../../infrastructure/model/provider_request_templates.dart';
import 'request_inspector_dialog.dart';

enum _ModelsSectionTab { local, cloud }

/// Dedicated workspace-scoped **Models** sidebar destination:
/// - **Local**: local runtimes (Ollama, LM Studio, local servers), Hugging Face,
///   GitHub Releases, Direct URL, Local Import, and local registered models.
/// - **Cloud**: third-party API providers (OpenAI, Anthropic, Google Gemini,
///   OpenRouter, Custom Endpoint) with vector logos and cloud registered models.
/// - **Model Playground**: opened on-demand when prompting a specific model.
class ModelsHubView extends ConsumerStatefulWidget {
  const ModelsHubView({super.key, required this.workspace});

  final Workspace workspace;

  @override
  ConsumerState<ModelsHubView> createState() => _ModelsHubViewState();
}

class _ModelsHubViewState extends ConsumerState<ModelsHubView> {
  _ModelsSectionTab _tab = _ModelsSectionTab.local;
  String? _playgroundModelId;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final hub = ref.watch(modelHubControllerProvider(widget.workspace.id));
    final ctrl = ref.read(
      modelHubControllerProvider(widget.workspace.id).notifier,
    );
    final activePlaygroundModel = _playgroundModelId == null
        ? null
        : hub.models.where((m) => m.id == _playgroundModelId).firstOrNull;

    return Column(
      children: [
        if (_playgroundModelId != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(76, Gap.md, Gap.lg, Gap.sm),
            child: Row(
              children: [
                AnticButton(
                  label: 'Back to Models',
                  icon: Icons.arrow_back_rounded,
                  variant: AnticButtonVariant.outline,
                  onPressed: () => setState(() => _playgroundModelId = null),
                ),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Text(
                    activePlaygroundModel?.name ?? 'Model Playground',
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
                Tooltip(
                  message: 'Inspect constructed model requests',
                  child: AnticButton(
                    key: const ValueKey('playground-request-inspector'),
                    label: 'Request Inspector',
                    icon: Icons.http_rounded,
                    variant: AnticButtonVariant.outline,
                    onPressed: () => showRequestInspectorDialog(
                      context,
                      records: ref
                          .read(modelProviderGatewayProvider)
                          .recentInspections,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
        ],
        Expanded(
          child: hub.isLoading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : _playgroundModelId != null
              ? _ModelPlaygroundTab(
                  workspace: widget.workspace,
                  hub: hub,
                  controller: ctrl,
                  initialModelId: _playgroundModelId,
                )
              : _ModelHubTab(
                  workspace: widget.workspace,
                  hub: hub,
                  controller: ctrl,
                  activeTab: _tab,
                  onTabChanged: (t) => setState(() => _tab = t),
                  onOpenPlayground: (modelId) =>
                      setState(() => _playgroundModelId = modelId),
                ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 1. UNIFIED MODELS HUB (Card 1: Local | Cloud Switch; Card 2: All Models)
// ─────────────────────────────────────────────────────────────────────────────

enum _AcquireMode { huggingFace, ollama, github, directUrl, localImport }

class _ModelHubTab extends ConsumerStatefulWidget {
  const _ModelHubTab({
    required this.workspace,
    required this.hub,
    required this.controller,
    required this.activeTab,
    required this.onTabChanged,
    required this.onOpenPlayground,
  });

  final Workspace workspace;
  final ModelHubState hub;
  final ModelHubController controller;
  final _ModelsSectionTab activeTab;
  final ValueChanged<_ModelsSectionTab> onTabChanged;
  final ValueChanged<String> onOpenPlayground;

  @override
  ConsumerState<_ModelHubTab> createState() => _ModelHubTabState();
}

class _ModelHubTabState extends ConsumerState<_ModelHubTab> {
  _AcquireMode _mode = _AcquireMode.huggingFace;
  final _storageDirCtrl = TextEditingController();

  // Hugging Face
  final _hfQueryCtrl = TextEditingController();
  final _hfRevisionCtrl = TextEditingController(text: 'main');
  final _hfTokenCtrl = TextEditingController();
  List<RemoteRepoSummary> _hfRepos = const [];
  List<RemoteModelArtifact> _hfFiles = const [];
  final Set<String> _hfSelectedPaths = {};
  HfRepoMetadata? _hfMeta;
  String? _hfSelectedRepo;
  bool _hfLoading = false;
  String? _hfError;
  int? _freeDiskBytes;
  String? _importNotice;
  bool _importIsError = false;
  String? _directUrlError;

  // Ollama
  final _ollamaEndpointCtrl = TextEditingController(
    text: 'http://127.0.0.1:11434',
  );
  final _ollamaModelCtrl = TextEditingController();
  OllamaModelInspection? _ollamaInspection;
  bool _ollamaLoading = false;
  String? _ollamaError;
  bool _showOllamaEndpoint = false;

  // GitHub
  final _ghRepoCtrl = TextEditingController();
  List<RemoteModelArtifact> _ghAssets = const [];
  bool _ghLoading = false;
  String? _ghError;

  // Direct URL
  final _directUrlCtrl = TextEditingController();
  final _directNameCtrl = TextEditingController();
  final _directShaCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _initDefaultDir();
  }

  Future<void> _initDefaultDir() async {
    final acq = ref.read(modelAcquisitionServiceProvider);
    final dir = await acq.defaultModelsDirectory(widget.workspace);
    final free = widget.workspace.deployment == DeploymentType.local
        ? await acq.checkAvailableDiskBytes(dir)
        : null;
    if (mounted) {
      setState(() {
        _storageDirCtrl.text = dir;
        _freeDiskBytes = free;
      });
    }
  }

  @override
  void dispose() {
    _storageDirCtrl.dispose();
    _hfQueryCtrl.dispose();
    _hfRevisionCtrl.dispose();
    _hfTokenCtrl.dispose();
    _ollamaEndpointCtrl.dispose();
    _ollamaModelCtrl.dispose();
    _ghRepoCtrl.dispose();
    _directUrlCtrl.dispose();
    _directNameCtrl.dispose();
    _directShaCtrl.dispose();
    super.dispose();
  }

  Future<void> _searchHf() async {
    final q = _hfQueryCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _hfLoading = true;
      _hfError = null;
      _hfFiles = const [];
    });
    try {
      final acq = ref.read(modelAcquisitionServiceProvider);
      if (q.contains('/')) {
        // Direct repo ID entered — inspect its metadata and files immediately.
        final results = await Future.wait([
          acq.listHuggingFaceFiles(
            q,
            revision: _hfRevisionCtrl.text,
            token: _hfTokenCtrl.text,
          ),
          acq
              .inspectHuggingFaceRepo(q, token: _hfTokenCtrl.text)
              .catchError((_) => HfRepoMetadata(repoId: q)),
        ]);
        final files = results[0] as List<RemoteModelArtifact>;
        final meta = results[1] as HfRepoMetadata;
        if (!mounted) return;
        setState(() {
          _hfSelectedRepo = q;
          _hfFiles = files;
          _hfMeta = meta;
          _hfSelectedPaths.clear();
          _hfRepos = const [];
          _hfLoading = false;
        });
      } else {
        final repos = await acq.searchHuggingFace(
          q,
          token: _hfTokenCtrl.text,
        );
        if (!mounted) return;
        setState(() {
          _hfRepos = repos;
          _hfSelectedRepo = null;
          _hfLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hfError = '$e';
        _hfLoading = false;
      });
    }
  }

  Future<void> _inspectHfRepo(String repoId) async {
    setState(() {
      _hfLoading = true;
      _hfError = null;
      _hfSelectedRepo = repoId;
    });
    try {
      final acq = ref.read(modelAcquisitionServiceProvider);
      final results = await Future.wait([
        acq.listHuggingFaceFiles(
          repoId,
          revision: _hfRevisionCtrl.text,
          token: _hfTokenCtrl.text,
        ),
        acq
            .inspectHuggingFaceRepo(repoId, token: _hfTokenCtrl.text)
            .catchError((_) => HfRepoMetadata(repoId: repoId)),
      ]);
      final files = results[0] as List<RemoteModelArtifact>;
      final meta = results[1] as HfRepoMetadata;
      if (!mounted) return;
      setState(() {
        _hfFiles = files;
        _hfMeta = meta;
        _hfSelectedPaths.clear();
        _hfLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hfError = '$e';
        _hfLoading = false;
      });
    }
  }

  Future<void> _inspectOllama() async {
    final q = _ollamaModelCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _ollamaLoading = true;
      _ollamaError = null;
      _ollamaInspection = null;
    });
    try {
      final info = await ref
          .read(modelAcquisitionServiceProvider)
          .inspectOllamaModel(q, endpointUrl: _ollamaEndpointCtrl.text);
      if (!mounted) return;
      setState(() {
        _ollamaInspection = info;
        _ollamaLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ollamaError = e.toString().replaceFirst('Exception: ', '');
        _ollamaLoading = false;
      });
    }
  }

  Future<void> _inspectGitHub() async {
    final repo = _ghRepoCtrl.text.trim();
    if (repo.isEmpty) return;
    setState(() {
      _ghLoading = true;
      _ghError = null;
    });
    try {
      final assets = await ref
          .read(modelAcquisitionServiceProvider)
          .listGitHubReleaseAssets(repo);
      if (!mounted) return;
      setState(() {
        _ghAssets = assets;
        _ghLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ghError = '$e';
        _ghLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLocalWs = widget.workspace.deployment == DeploymentType.local;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(76, Gap.lg, Gap.xxl, Gap.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Host placement banner
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: AnticColors.surfaceRaised,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AnticColors.hairline),
                ),
                child: Row(
                  children: [
                    Icon(
                      isLocalWs ? Icons.computer_rounded : Icons.dns_outlined,
                      size: 16,
                      color: AnticColors.emerald,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isLocalWs
                            ? 'Local Workspace Host — downloaded model weights are saved directly on this machine.'
                                '${_freeDiskBytes != null ? ' Available disk: ${(_freeDiskBytes! / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB.' : ''}'
                            : 'Self-Hosted Workspace (${widget.workspace.location}) — model downloads target the workspace server, never this client machine.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AnticColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Gap.lg),

              // 1. Acquire / Connect Model (Local | Cloud switch tied to this card)
              AnticPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.activeTab == _ModelsSectionTab.local
                                ? 'Local Models & Runtimes'
                                : 'Cloud API Providers',
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: Gap.sm),
                        AnticSegmented<_ModelsSectionTab>(
                          keyPrefix: 'models-tab',
                          selected: widget.activeTab,
                          onChanged: widget.onTabChanged,
                          segments: const [
                            AnticSegment(
                              value: _ModelsSectionTab.local,
                              label: 'Local',
                              icon: Icons.memory_rounded,
                            ),
                            AnticSegment(
                              value: _ModelsSectionTab.cloud,
                              label: 'Cloud',
                              icon: Icons.cloud_outlined,
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (widget.activeTab == _ModelsSectionTab.cloud)
                      _ProvidersTab(
                        workspace: widget.workspace,
                        hub: widget.hub,
                        controller: widget.controller,
                        embedded: true,
                      )
                    else ...[
                      Text(
                        'Pull models via Ollama, download GGUF/Safetensors/ONNX weights from Hugging Face, GitHub, or Direct URL, or import files from disk.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: Gap.md),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final (m, label, icon) in const [
                            (_AcquireMode.ollama, 'Ollama', Icons.terminal_rounded),
                            (_AcquireMode.huggingFace, 'Hugging Face', Icons.hub_outlined),
                            (_AcquireMode.github, 'GitHub', Icons.code_rounded),
                            (_AcquireMode.directUrl, 'Direct URL', Icons.link_rounded),
                            (_AcquireMode.localImport, 'Local Import', Icons.upload_file_rounded),
                          ])
                            ChoiceChip(
                              key: ValueKey('acquire-${m.name}'),
                              avatar: Icon(icon, size: 15),
                              label: Text(label),
                              selected: _mode == m,
                              onSelected: (_) => setState(() => _mode = m),
                            ),
                        ],
                      ),
                      const SizedBox(height: Gap.md),
                      if (_mode != _AcquireMode.ollama &&
                          _mode != _AcquireMode.localImport &&
                          isLocalWs) ...[
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _storageDirCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Host storage directory',
                                  prefixIcon: Icon(
                                    Icons.folder_outlined,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: Gap.sm),
                            AnticButton(
                              label: 'Choose',
                              variant: AnticButtonVariant.outline,
                              onPressed: () async {
                                final dir = await ref
                                    .read(nativeFilePickerProvider)
                                    .pickDirectory(
                                      initialDirectory: _storageDirCtrl.text,
                                    );
                                if (dir != null && mounted) {
                                  _storageDirCtrl.text = dir;
                                }
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: Gap.md),
                      ],
                      _buildAcquisitionBody(isLocalWs),
                    ],
                  ],
                ),
              ),

              // 2. Active & Recent Downloads
              if (widget.hub.downloads.isNotEmpty) ...[
                const SizedBox(height: Gap.lg),
                AnticPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Downloads & Pulls',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: Gap.md),
                      for (final t in widget.hub.downloads)
                        _DownloadTaskTile(
                          task: t,
                          onCancel: () =>
                              widget.controller.cancelDownload(t.id),
                          onRetry: () => widget.controller.retryDownload(
                            widget.workspace,
                            t,
                          ),
                        ),
                    ],
                  ),
                ),
              ],

              // 3. Registered Workspace Models
              const SizedBox(height: Gap.lg),
              AnticPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Workspace Model Registry',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${widget.hub.models.length} registered',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.md),
                    if (widget.hub.models.isEmpty)
                      Text(
                        'No models registered in this workspace yet. Download a local model above or connect a provider under Providers.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AnticColors.textMuted,
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 360),
                        child: ListView.builder(
                          shrinkWrap: true,
                          scrollCacheExtent: const ScrollCacheExtent.pixels(180),
                          itemCount: widget.hub.models.length,
                          itemBuilder: (context, i) {
                            final m = widget.hub.models[i];
                            return _RegisteredModelTile(
                              model: m,
                              onPrompt: () => widget.onOpenPlayground(m.id),
                              onInspect: () => _showModelDetailsDialog(m),
                              onDelete: () =>
                                  widget.controller.deleteModel(m.id),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAcquisitionBody(bool isLocalWs) {
    switch (_mode) {
      case _AcquireMode.huggingFace:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: const ValueKey('hf-search-input'),
                    controller: _hfQueryCtrl,
                    onSubmitted: (_) => _searchHf(),
                    decoration: const InputDecoration(
                      labelText: 'Search Hugging Face or enter owner/repo',
                      hintText: 'bartowski/Llama-3.2-3B-Instruct-GGUF',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: TextField(
                    controller: _hfRevisionCtrl,
                    decoration: const InputDecoration(labelText: 'Revision'),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                AnticButton(
                  label: 'Inspect',
                  busy: _hfLoading,
                  onPressed: _searchHf,
                ),
              ],
            ),
            const SizedBox(height: Gap.sm),
            TextField(
              controller: _hfTokenCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Hugging Face token (optional, for gated repos)',
              ),
            ),
            if (_hfError != null) ...[
              const SizedBox(height: Gap.sm),
              InlineMessage.error(_hfError!),
            ],
            if (_hfRepos.isNotEmpty) ...[
              const SizedBox(height: Gap.md),
              for (final r in _hfRepos.take(6))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(r.repoId),
                  subtitle: Text(
                    '${r.pipelineTag.isEmpty ? 'Model' : r.pipelineTag} · ${r.downloads} downloads',
                  ),
                  trailing: AnticButton(
                    label: 'Files',
                    variant: AnticButtonVariant.outline,
                    onPressed: () => _inspectHfRepo(r.repoId),
                  ),
                ),
            ],
            if (_hfFiles.isNotEmpty) ...[
              const SizedBox(height: Gap.md),
              if (_hfMeta != null) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (_hfMeta!.architecture.isNotEmpty)
                      Chip(label: Text('Arch: ${_hfMeta!.architecture}')),
                    if (_hfMeta!.parameterCount.isNotEmpty)
                      Chip(label: Text('Params: ${_hfMeta!.parameterCount}')),
                    if (_hfMeta!.license.isNotEmpty)
                      Chip(label: Text('License: ${_hfMeta!.license}')),
                    if (_hfMeta!.gated)
                      Chip(
                        label: Text(
                          'Gated repo (HF token required)',
                          style: TextStyle(color: AnticColors.heritageGold),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Repository files in ${_hfSelectedRepo ?? ''} (${_hfFiles.length}):',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (_hfSelectedPaths.isNotEmpty)
                    AnticButton(
                      label: 'Download Selected (${_hfSelectedPaths.length})',
                      icon: Icons.download_rounded,
                      onPressed: () {
                        final chosen = _hfFiles
                            .where((f) => _hfSelectedPaths.contains(f.path))
                            .toList(growable: false);
                        for (final f in chosen) {
                          widget.controller.startArtifactDownload(
                            workspace: widget.workspace,
                            source: ModelAcquisitionSource.huggingFace,
                            repoId: _hfSelectedRepo ?? _hfQueryCtrl.text.trim(),
                            modelName: f.name,
                            variant: f.name,
                            format: f.format,
                            quantization: f.quantization,
                            downloadUrl: f.downloadUrl,
                            targetDirectory: _storageDirCtrl.text.trim(),
                            totalBytes: f.sizeBytes,
                            expectedSha256: f.sha256,
                            revision: _hfRevisionCtrl.text.trim(),
                            architecture: _hfMeta?.architecture ?? '',
                            parameterCount: _hfMeta?.parameterCount ?? '',
                            license: _hfMeta?.license ?? '',
                            metadataVerified: _hfMeta?.verified ?? false,
                            authToken: _hfTokenCtrl.text.trim(),
                          );
                        }
                        setState(() => _hfSelectedPaths.clear());
                      },
                    ),
                ],
              ),
              const SizedBox(height: 6),
              for (final f in _hfFiles.take(20))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Checkbox(
                    value: _hfSelectedPaths.contains(f.path),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _hfSelectedPaths.add(f.path);
                      } else {
                        _hfSelectedPaths.remove(f.path);
                      }
                    }),
                  ),
                  title: Text(
                    f.name,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  subtitle: Text(
                    '${f.isCompanion ? 'Config / Tokenizer' : f.format.label}'
                    '${f.quantization.isEmpty ? '' : ' · ${f.quantization}'}'
                    ' · ${f.formattedSize}'
                    '${f.sha256.isEmpty ? '' : ' · SHA-256 verified'}',
                  ),
                  trailing: AnticButton(
                    label: 'Download',
                    icon: Icons.download_rounded,
                    variant: AnticButtonVariant.outline,
                    onPressed: () => widget.controller.startArtifactDownload(
                      workspace: widget.workspace,
                      source: ModelAcquisitionSource.huggingFace,
                      repoId: _hfSelectedRepo ?? _hfQueryCtrl.text.trim(),
                      modelName: f.name,
                      variant: f.name,
                      format: f.format,
                      quantization: f.quantization,
                      downloadUrl: f.downloadUrl,
                      targetDirectory: _storageDirCtrl.text.trim(),
                      totalBytes: f.sizeBytes,
                      expectedSha256: f.sha256,
                      revision: _hfRevisionCtrl.text.trim(),
                      architecture: _hfMeta?.architecture ?? '',
                      parameterCount: _hfMeta?.parameterCount ?? '',
                      license: _hfMeta?.license ?? '',
                      metadataVerified: _hfMeta?.verified ?? false,
                      authToken: _hfTokenCtrl.text.trim(),
                    ),
                  ),
                ),
            ],
          ],
        );

      case _AcquireMode.ollama:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('ollama-model-input'),
                    controller: _ollamaModelCtrl,
                    onSubmitted: (_) => _inspectOllama(),
                    decoration: const InputDecoration(
                      labelText: 'Search or enter Ollama Library model',
                      hintText: 'llama3.2:3b, qwen2.5-coder:7b, mistral',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                AnticButton(
                  label: 'Inspect',
                  busy: _ollamaLoading,
                  onPressed: _inspectOllama,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  'Native Ollama pull (storage managed internally by Ollama)',
                  style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => setState(
                    () => _showOllamaEndpoint = !_showOllamaEndpoint,
                  ),
                  child: Text(
                    _showOllamaEndpoint ? 'Hide endpoint' : 'Endpoint',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
            if (_showOllamaEndpoint) ...[
              const SizedBox(height: 4),
              TextField(
                controller: _ollamaEndpointCtrl,
                decoration: const InputDecoration(
                  labelText: 'Ollama host endpoint',
                  hintText: 'http://127.0.0.1:11434',
                ),
              ),
            ],
            if (_ollamaError != null) ...[
              const SizedBox(height: Gap.sm),
              InlineMessage.error(_ollamaError!),
            ],
            if (_ollamaInspection != null) ...[
              const SizedBox(height: Gap.md),
              if (_ollamaInspection!.note.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: Gap.sm),
                  child: _ollamaInspection!.endpointReachable
                      ? InlineMessage.info(_ollamaInspection!.note)
                      : InlineMessage.error(_ollamaInspection!.note),
                ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  Chip(label: Text('Model: ${_ollamaInspection!.modelName}')),
                  if (_ollamaInspection!.architecture.isNotEmpty)
                    Chip(
                      label: Text('Arch: ${_ollamaInspection!.architecture}'),
                    ),
                  if (_ollamaInspection!.parameterCount.isNotEmpty)
                    Chip(
                      label: Text(
                        'Params: ${_ollamaInspection!.parameterCount}',
                      ),
                    ),
                  const Chip(label: Text('Storage: Ollama-managed')),
                ],
              ),
              const SizedBox(height: Gap.sm),
              for (final v in _ollamaInspection!.variants)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    v.fullTag,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  subtitle: Text(
                    '${v.formattedSize}'
                    '${v.quantization.isEmpty ? '' : ' · ${v.quantization}'}'
                    '${v.alreadyInstalled ? ' · Already in Ollama' : ''}'
                    '${v.digest.isNotEmpty ? ' · ${v.digest.substring(0, v.digest.length.clamp(0, 19))}' : ''}',
                  ),
                  trailing: AnticButton(
                    label: v.alreadyInstalled ? 'Sync & Register' : 'Pull',
                    icon: Icons.download_rounded,
                    variant: AnticButtonVariant.outline,
                    onPressed: () => widget.controller.startOllamaPull(
                      workspace: widget.workspace,
                      endpointUrl: _ollamaInspection!.endpointUrl,
                      modelIdentifier: v.fullTag,
                      architecture: _ollamaInspection!.architecture,
                      parameterCount: _ollamaInspection!.parameterCount,
                      quantization: v.quantization,
                      expectedBytes: v.sizeBytes,
                    ),
                  ),
                ),
            ],
          ],
        );

      case _AcquireMode.github:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ghRepoCtrl,
                    onSubmitted: (_) => _inspectGitHub(),
                    decoration: const InputDecoration(
                      labelText: 'GitHub owner/repo (Release assets only)',
                      hintText: 'ggerganov/llama.cpp',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                AnticButton(
                  label: 'List Releases',
                  busy: _ghLoading,
                  onPressed: _inspectGitHub,
                ),
              ],
            ),
            if (_ghError != null) ...[
              const SizedBox(height: Gap.sm),
              InlineMessage.error(_ghError!),
            ],
            for (final a in _ghAssets.take(10))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(a.name),
                subtitle: Text('${a.format.label} · ${a.formattedSize}'),
                trailing: AnticButton(
                  label: 'Download',
                  icon: Icons.download_rounded,
                  onPressed: () => widget.controller.startArtifactDownload(
                    workspace: widget.workspace,
                    source: ModelAcquisitionSource.github,
                    repoId: _ghRepoCtrl.text.trim(),
                    modelName: a.name,
                    variant: a.name,
                    format: a.format,
                    quantization: a.quantization,
                    downloadUrl: a.downloadUrl,
                    targetDirectory: _storageDirCtrl.text.trim(),
                    totalBytes: a.sizeBytes,
                  ),
                ),
              ),
          ],
        );

      case _AcquireMode.directUrl:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _directUrlCtrl,
              decoration: const InputDecoration(
                labelText: 'Direct downloadable artifact URL',
                hintText: 'https://example.com/models/model-Q4_K_M.gguf',
              ),
            ),
            const SizedBox(height: Gap.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _directNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Model filename / label',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: TextField(
                    controller: _directShaCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Expected SHA-256 (optional)',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                AnticButton(
                  label: 'Download',
                  icon: Icons.download_rounded,
                  onPressed: () async {
                    final url = _directUrlCtrl.text.trim();
                    if (url.isEmpty) return;
                    final fallbackName =
                        Uri.tryParse(url)?.pathSegments.lastOrNull ?? 'model.gguf';
                    final name = _directNameCtrl.text.trim().isEmpty
                        ? fallbackName
                        : _directNameCtrl.text.trim();
                    try {
                      setState(() => _directUrlError = null);
                      await widget.controller.startArtifactDownload(
                        workspace: widget.workspace,
                        source: ModelAcquisitionSource.directUrl,
                        repoId: url,
                        modelName: name,
                        variant: name,
                        format: ModelFormat.inferFromFilename(name),
                        quantization: '',
                        downloadUrl: url,
                        targetDirectory: _storageDirCtrl.text.trim(),
                        expectedSha256: _directShaCtrl.text.trim(),
                      );
                    } catch (e) {
                      if (mounted) {
                        setState(
                          () => _directUrlError =
                              e.toString().replaceFirst('Exception: ', ''),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
            if (_directUrlError != null) ...[
              const SizedBox(height: Gap.sm),
              InlineMessage.error(_directUrlError!),
            ],
          ],
        );

      case _AcquireMode.localImport:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!isLocalWs)
              const InlineMessage.info(
                'Local file import is only available on Local workspaces so self-hosted workspaces do not register client-side file paths.',
              )
            else ...[
              Wrap(
                spacing: Gap.sm,
                runSpacing: Gap.sm,
                children: [
                  AnticButton(
                    key: const ValueKey('models-local-import-btn'),
                    label: 'Import Model Files',
                    icon: Icons.upload_file_rounded,
                    onPressed: () async {
                      final files = await ref
                          .read(nativeFilePickerProvider)
                          .pickFiles(
                            allowMultiple: true,
                            allowedExtensions: ['gguf', 'safetensors', 'onnx', 'bin'],
                          );
                      if (files.isEmpty) return;
                      await widget.controller.registerLocalImport(
                        workspace: widget.workspace,
                        files: files,
                      );
                      if (mounted) {
                        setState(() {
                          _importIsError = false;
                          _importNotice =
                              'Registered ${files.length} local file(s) in-place (original files untouched).';
                        });
                      }
                    },
                  ),
                  AnticButton(
                    key: const ValueKey('models-local-folder-btn'),
                    label: 'Import Model Folder',
                    icon: Icons.folder_open_rounded,
                    variant: AnticButtonVariant.outline,
                    onPressed: () async {
                      final dir = await ref
                          .read(nativeFilePickerProvider)
                          .pickDirectory(
                            initialDirectory: _storageDirCtrl.text,
                          );
                      if (dir == null) return;
                      try {
                        final info = await widget.controller
                            .registerLocalDirectoryImport(
                              workspace: widget.workspace,
                              dirPath: dir,
                            );
                        if (mounted) {
                          setState(() {
                            _importIsError = false;
                            _importNotice = info.warnings.isEmpty
                                ? 'Imported "${info.name}" (${info.weightFiles.length} weights, ${info.companionFiles.length} config/tokenizer files).'
                                : 'Imported "${info.name}" with warnings: ${info.warnings.join(' ')}';
                          });
                        }
                      } catch (e) {
                        if (mounted) {
                          setState(() {
                            _importIsError = true;
                            _importNotice =
                                e.toString().replaceFirst('Exception: ', '');
                          });
                        }
                      }
                    },
                  ),
                ],
              ),
              if (_importNotice != null) ...[
                const SizedBox(height: Gap.sm),
                _importIsError
                    ? InlineMessage.error(_importNotice!)
                    : InlineMessage.info(_importNotice!),
              ],
            ],
          ],
        );
    }
  }

  Future<void> _showModelDetailsDialog(WorkspaceModel model) async {
    final renameCtrl = TextEditingController(text: model.name);
    List<String> manifest = const [];
    try {
      final decoded = jsonDecode(model.manifestJson);
      if (decoded is List) {
        manifest = decoded.map((e) => e.toString()).toList(growable: false);
      }
    } catch (_) {}

    await showDialog<void>(
      context: context,
      barrierColor: AnticColors.barrier,
      builder: (ctx) => Dialog(
        backgroundColor: AnticColors.obsidian,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AnticRadii.panel),
          side: BorderSide(color: AnticColors.emeraldLine),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 580),
          child: Padding(
            padding: const EdgeInsets.all(Gap.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        model.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const Divider(height: 1),
                const SizedBox(height: Gap.sm),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: renameCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Display name',
                                ),
                              ),
                            ),
                            const SizedBox(width: Gap.sm),
                            AnticButton(
                              label: 'Rename',
                              variant: AnticButtonVariant.outline,
                              onPressed: () async {
                                await widget.controller.renameModel(
                                  model,
                                  renameCtrl.text,
                                );
                                if (ctx.mounted) Navigator.of(ctx).pop();
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: Gap.md),
                        _metaRow('Identifier', model.modelIdentifier),
                        _metaRow('Category', model.category.label),
                        _metaRow('Source', model.source.label),
                        if (model.sourceRepo.isNotEmpty)
                          _metaRow('Repository', model.sourceRepo),
                        if (model.revision.isNotEmpty)
                          _metaRow('Revision', model.revision),
                        _metaRow(
                          'Architecture',
                          model.architecture.isEmpty
                              ? 'Unavailable'
                              : '${model.architecture}${model.metadataVerified ? ' (verified)' : ' (inferred)'}',
                        ),
                        if (model.parameterCount.isNotEmpty)
                          _metaRow('Parameters', model.parameterCount),
                        if (model.license.isNotEmpty)
                          _metaRow('License', model.license),
                        _metaRow(
                          'Format',
                          '${model.format.label}${model.quantization.isEmpty ? '' : ' · ${model.quantization}'}',
                        ),
                        _metaRow('Size', model.formattedSize),
                        if (model.localPath.isNotEmpty)
                          _metaRow('Host path', model.localPath),
                        if (model.checksumSha256.isNotEmpty)
                          _metaRow('SHA-256', model.checksumSha256),
                        _metaRow('Validation', model.validationStatus),
                        if (model.validationNotes.isNotEmpty)
                          _metaRow('Notes', model.validationNotes),
                        const SizedBox(height: Gap.sm),
                        const Divider(height: 1),
                        const SizedBox(height: Gap.sm),
                        _buildInferenceEngineSelector(ctx, model),
                        if (manifest.isNotEmpty) ...[
                          const SizedBox(height: Gap.sm),
                          Text(
                            'File Manifest (${manifest.length}):',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AnticColors.textSecondary,
                            ),
                          ),
                          for (final f in manifest.take(12))
                            Text(
                              '• $f',
                              style: TextStyle(
                                fontSize: 11,
                                color: AnticColors.textMuted,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: Gap.md),
                Wrap(
                  spacing: Gap.sm,
                  runSpacing: Gap.sm,
                  alignment: WrapAlignment.end,
                  children: [
                    AnticButton(
                      label: 'Unregister (Keep Files)',
                      variant: AnticButtonVariant.outline,
                      onPressed: () async {
                        await widget.controller.deleteModel(model.id);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                    ),
                    if (model.localPath.isNotEmpty)
                      AnticButton(
                        label: 'Delete Files & Unregister',
                        variant: AnticButtonVariant.ghost,
                        onPressed: () async {
                          final msg = await widget.controller
                              .deleteModelAndFiles(model);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (mounted) {
                            setState(() {
                              _importIsError = false;
                              _importNotice = msg;
                            });
                          }
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    renameCtrl.dispose();
  }

  Widget _buildInferenceEngineSelector(
    BuildContext dialogCtx,
    WorkspaceModel model,
  ) {
    final providers = widget.hub.providers;
    final compatible = providers.where((p) {
      return switch (model.format) {
        ModelFormat.ollamaBlob => p.kind == ProviderKind.ollama,
        ModelFormat.gguf =>
          p.kind == ProviderKind.ollama ||
              p.kind == ProviderKind.lmStudio ||
              p.kind == ProviderKind.openaiCompatible ||
              p.kind == ProviderKind.customEndpoint,
        ModelFormat.safetensors || ModelFormat.onnx =>
          p.kind == ProviderKind.openaiCompatible ||
              p.kind == ProviderKind.customEndpoint,
        ModelFormat.remoteApi => p.id == model.providerConnectionId,
        ModelFormat.other => !p.kind.isHostedApi,
      };
    }).toList(growable: false);

    final compatibilityNote = switch (model.format) {
      ModelFormat.ollamaBlob =>
        'Ollama-managed models run exclusively through an Ollama engine.',
      ModelFormat.gguf =>
        'Compatible with Ollama (creates its own managed representation without altering your file), LM Studio, or OpenAI-compatible local servers.',
      ModelFormat.safetensors || ModelFormat.onnx =>
        'Requires a compatible local inference server endpoint (Ollama does not natively execute raw ONNX/Safetensors files).',
      ModelFormat.remoteApi =>
        'Executed remotely by its connected Cloud API provider.',
      ModelFormat.other =>
        'Select a compatible inference engine once configured.',
    };

    final safeValue = compatible.any((p) => p.id == model.providerConnectionId)
        ? model.providerConnectionId
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Inference Engine (Post-Registration)',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AnticColors.emerald,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          compatibilityNote,
          style: TextStyle(fontSize: 11, color: AnticColors.textSecondary),
        ),
        const SizedBox(height: 6),
        if (compatible.isEmpty)
          Text(
            'No compatible engine connection configured yet. Add one under Cloud / Providers.',
            style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
          )
        else
          DropdownButtonFormField<String?>(
            isExpanded: true,
            initialValue: safeValue,
            dropdownColor: AnticColors.obsidian,
            decoration: const InputDecoration(labelText: 'Assigned engine'),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Unassigned (configure later)'),
              ),
              for (final p in compatible)
                DropdownMenuItem<String?>(
                  value: p.id,
                  child: Row(
                    children: [
                      ProviderLogo(kind: p.kind, size: 15),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${p.name} (${p.kind.label})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            onChanged: (id) async {
              await widget.controller.assignInferenceEngine(
                model: model,
                providerConnectionId: id,
              );
              if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
            },
          ),
      ],
    );
  }

  Widget _metaRow(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: TextStyle(fontSize: 11.5, color: AnticColors.textMuted),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(fontSize: 11.5, color: AnticColors.textPrimary),
          ),
        ),
      ],
    ),
  );
}

class _DownloadTaskTile extends StatelessWidget {
  const _DownloadTaskTile({
    required this.task,
    required this.onCancel,
    required this.onRetry,
  });

  final ModelDownloadTask task;
  final VoidCallback onCancel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final speedMb = task.speedBytesPerSec / (1024 * 1024);
    final eta = task.etaSeconds;
    return Container(
      margin: const EdgeInsets.only(bottom: Gap.sm),
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${task.modelName} (${task.source.label})',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                task.status.label,
                style: TextStyle(
                  fontSize: 11.5,
                  color: task.status == DownloadStatus.failed
                      ? AnticColors.danger
                      : task.status == DownloadStatus.completed
                      ? AnticColors.emerald
                      : AnticColors.heritageGold,
                ),
              ),
              if (task.status.isActive) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Cancel download',
                  icon: Icon(
                    Icons.cancel_outlined,
                    size: 17,
                    color: AnticColors.danger,
                  ),
                  onPressed: onCancel,
                ),
              ] else if (task.status == DownloadStatus.failed ||
                  task.status == DownloadStatus.cancelled) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: onRetry,
                  child: Text(task.canResume ? 'Resume' : 'Retry'),
                ),
              ],
            ],
          ),
          if (task.status.isActive) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(value: task.progress),
            const SizedBox(height: 4),
            Text(
              '${task.statusDetail}'
              '${speedMb > 0.05 ? ' · ${speedMb.toStringAsFixed(1)} MB/s' : ''}'
              '${eta != null ? ' · ETA ${eta}s' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (task.errorMessage != null) ...[
            const SizedBox(height: 6),
            InlineMessage.error(task.errorMessage!),
          ],
        ],
      ),
    );
  }
}

class _RegisteredModelTile extends StatelessWidget {
  const _RegisteredModelTile({
    required this.model,
    required this.onPrompt,
    required this.onInspect,
    required this.onDelete,
  });

  final WorkspaceModel model;
  final VoidCallback onPrompt;
  final VoidCallback onInspect;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final badgeColor = switch (model.category) {
      ModelCategory.remoteApi => AnticColors.heritageGold,
      ModelCategory.localArtifact => AnticColors.emerald,
      ModelCategory.endpointExposed => AnticColors.softEmerald,
    };

    return InkWell(
      onTap: onPrompt,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AnticColors.surfaceInput,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AnticColors.hairline),
        ),
        child: Row(
          children: [
            Icon(
              model.category == ModelCategory.remoteApi
                  ? Icons.cloud_outlined
                  : Icons.memory_rounded,
              size: 18,
              color: badgeColor,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          model.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AnticRadii.pill),
                          border: Border.all(
                            color: badgeColor.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          model.category.label,
                          style: TextStyle(fontSize: 10, color: badgeColor),
                        ),
                      ),
                      if (model.validationStatus.isNotEmpty) ...[
                        const SizedBox(width: 5),
                        Text(
                          model.validationStatus,
                          style: TextStyle(
                            fontSize: 10,
                            color: model.validationStatus == 'warnings'
                                ? AnticColors.heritageGold
                                : AnticColors.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${model.format.label}'
                    '${model.quantization.isEmpty ? '' : ' · ${model.quantization}'}'
                    ' · ${model.source.label}'
                    '${model.sizeBytes != null ? ' · ${model.formattedSize}' : ''}'
                    '${model.localPath.isNotEmpty ? ' · ${model.localPath}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Prompt model in Playground',
              icon: Icon(
                Icons.chat_bubble_outline_rounded,
                size: 16,
                color: AnticColors.emerald,
              ),
              onPressed: onPrompt,
            ),
            IconButton(
              tooltip: 'Inspect details & manage files',
              icon: Icon(
                Icons.info_outline_rounded,
                size: 17,
                color: AnticColors.textSecondary,
              ),
              onPressed: onInspect,
            ),
            IconButton(
              tooltip: 'Unregister model (keeps files on disk)',
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 17,
                color: AnticColors.danger,
              ),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. MODEL PLAYGROUND TAB (Strictly isolated from Agent Conversations)
// ─────────────────────────────────────────────────────────────────────────────

class _ModelPlaygroundTab extends StatefulWidget {
  const _ModelPlaygroundTab({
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
  State<_ModelPlaygroundTab> createState() => _ModelPlaygroundTabState();
}

class _ModelPlaygroundTabState extends State<_ModelPlaygroundTab> {
  String? _selectedModelId;
  final _draftCtrl = TextEditingController();
  final _sysPromptCtrl = TextEditingController();
  double _temperature = 0.7;

  @override
  void initState() {
    super.initState();
    _selectedModelId = widget.initialModelId;
  }

  @override
  void dispose() {
    _draftCtrl.dispose();
    _sysPromptCtrl.dispose();
    super.dispose();
  }

  WorkspaceModel? get _activeModel {
    if (widget.hub.models.isEmpty) return null;
    return widget.hub.models
            .where((m) => m.id == _selectedModelId)
            .firstOrNull ??
        widget.hub.models.first;
  }

  Future<void> _send() async {
    final model = _activeModel;
    final text = _draftCtrl.text.trim();
    if (model == null || text.isEmpty) return;
    _draftCtrl.clear();
    await widget.controller.sendPlaygroundPrompt(
      model: model,
      prompt: text,
      systemPrompt: _sysPromptCtrl.text,
      temperature: _temperature,
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = _activeModel;

    return Padding(
      padding: const EdgeInsets.only(left: 68),
      child: Row(
        children: [
          // Playground conversation history (strictly Model-scoped)
          Container(
            width: 220,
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
                            : () => widget.controller
                                  .createPlaygroundConversation(
                                    modelId: model.id,
                                  ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: widget.hub.playgroundConversations.isEmpty
                      ? Center(
                          child: Text(
                            'No Model Playground chats yet.',
                            style: TextStyle(
                              fontSize: 12,
                              color: AnticColors.textMuted,
                            ),
                          ),
                        )
                      : ListView.builder(
                          scrollCacheExtent: const ScrollCacheExtent.pixels(160),
                          itemCount: widget.hub.playgroundConversations.length,
                          itemBuilder: (context, i) {
                            final c = widget.hub.playgroundConversations[i];
                            final active =
                                c.id == widget.hub.activePlaygroundConvId;
                            return ListTile(
                              dense: true,
                              selected: active,
                              title: Text(
                                c.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: IconButton(
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 15,
                                  color: AnticColors.danger,
                                ),
                                onPressed: () => widget.controller
                                    .deletePlaygroundConversation(c.id),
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
          // Playground chat area
          Expanded(
            child: Column(
              children: [
                // Model & temperature bar
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Gap.md,
                    vertical: 8,
                  ),
                  color: AnticColors.surfaceRaised,
                  child: Row(
                    children: [
                      Expanded(
                        child: widget.hub.models.isEmpty
                            ? Text(
                                'Register or download a model in Model Hub or Providers first.',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: AnticColors.textMuted,
                                ),
                              )
                            : DropdownButtonFormField<String>(
                                isExpanded: true,
                                initialValue: model?.id,
                                dropdownColor: AnticColors.obsidian,
                                decoration: const InputDecoration(
                                  labelText: 'Active Model',
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                ),
                                items: [
                                  for (final m in widget.hub.models)
                                    DropdownMenuItem(
                                      value: m.id,
                                      child: Text(
                                        '${m.name} (${m.category.label})',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _selectedModelId = v),
                              ),
                      ),
                      const SizedBox(width: Gap.md),
                      SizedBox(
                        width: 150,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Temp: ${_temperature.toStringAsFixed(1)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            Slider(
                              value: _temperature,
                              min: 0,
                              max: 1.5,
                              onChanged: (v) =>
                                  setState(() => _temperature = v),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                if (widget.hub.playgroundError != null)
                  Padding(
                    padding: const EdgeInsets.all(Gap.sm),
                    child: InlineMessage.error(widget.hub.playgroundError!),
                  ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, paneBox) {
                      final maxHumanW = (paneBox.maxWidth - Gap.lg * 2) * 0.77;
                      final msgs = widget.hub.activePlaygroundMessages;
                      if (msgs.isEmpty) {
                        return Center(
                          child: Text(
                            'Direct human-to-model Playground. Conversations here stay isolated from Agent history.',
                            style: TextStyle(
                              fontSize: 13,
                              color: AnticColors.textMuted,
                            ),
                          ),
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.all(Gap.lg),
                        scrollCacheExtent: const ScrollCacheExtent.pixels(220),
                        itemCount: msgs.length,
                        itemBuilder: (context, i) {
                          final m = msgs[i];
                          if (m.role == 'user') {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: maxHumanW,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      color: AnticColors.mutedEmerald
                                          .withValues(alpha: 0.38),
                                      border: Border.all(
                                        color: AnticColors.emeraldLine,
                                      ),
                                    ),
                                    child: Text(m.content),
                                  ),
                                ),
                              ),
                            );
                          }
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                color: AnticColors.surfaceRaised,
                                border: Border.all(color: AnticColors.hairline),
                              ),
                              child: Text(m.content),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(Gap.sm),
                  decoration: BoxDecoration(
                    color: AnticColors.surfaceRaised,
                    border: Border(top: BorderSide(color: AnticColors.hairline)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('playground-input'),
                          controller: _draftCtrl,
                          enabled: model != null && !widget.hub.isSendingPlayground,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            hintText: model == null
                                ? 'Select a model above first…'
                                : 'Prompt ${model.name} directly…',
                          ),
                        ),
                      ),
                      const SizedBox(width: Gap.sm),
                      AnticButton(
                        key: const ValueKey('playground-send'),
                        label: 'Send',
                        busy: widget.hub.isSendingPlayground,
                        onPressed: model == null ? null : _send,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 3. PROVIDER CONNECTIONS TAB
// ─────────────────────────────────────────────────────────────────────────────

class _ProvidersTab extends StatefulWidget {
  const _ProvidersTab({
    required this.workspace,
    required this.hub,
    required this.controller,
    this.embedded = false,
  });

  final Workspace workspace;
  final ModelHubState hub;
  final ModelHubController controller;
  final bool embedded;

  @override
  State<_ProvidersTab> createState() => _ProvidersTabState();
}

class _ProvidersTabState extends State<_ProvidersTab> {
  ProviderKind _kind = ProviderKind.openai;
  final _nameCtrl = TextEditingController();
  final _endpointCtrl = TextEditingController(
    text: ProviderKind.openai.defaultEndpoint,
  );
  final _apiKeyCtrl = TextEditingController();
  final _manualModelCtrl = TextEditingController();
  final Map<String, List<String>> _discoveredByProvider = {};
  String? _verifyingId;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _endpointCtrl.dispose();
    _apiKeyCtrl.dispose();
    _manualModelCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.embedded) ...[
          const Text(
            'Connect Cloud Provider',
            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
        ],
        Text(
          'Select a third-party API provider or any OpenAI-compatible endpoint. Credentials stay scoped to this workspace.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: Gap.md),
        Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final k in const [
                          ProviderKind.openai,
                          ProviderKind.anthropic,
                          ProviderKind.googleGemini,
                          ProviderKind.openRouter,
                          ProviderKind.openaiCompatible,
                          ProviderKind.customEndpoint,
                        ])
                          InkWell(
                            onTap: () => setState(() {
                              _kind = k;
                              _endpointCtrl.text = k.defaultEndpoint;
                            }),
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                color: _kind == k
                                    ? AnticColors.emerald.withValues(alpha: 0.14)
                                    : AnticColors.surfaceInput,
                                border: Border.all(
                                  color: _kind == k
                                      ? AnticColors.emeraldLine
                                      : AnticColors.hairline,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ProviderLogo(kind: k, size: 16),
                                  const SizedBox(width: 8),
                                  Text(
                                    k.label,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: _kind == k
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: _kind == k
                                          ? AnticColors.textPrimary
                                          : AnticColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: Gap.sm),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _nameCtrl,
                            decoration: InputDecoration(
                              labelText: 'Connection label',
                              hintText: _kind.label,
                            ),
                          ),
                        ),
                        const SizedBox(width: Gap.sm),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _endpointCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Endpoint URL',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.sm),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _apiKeyCtrl,
                            obscureText: true,
                            decoration: InputDecoration(
                              labelText: _kind.requiresApiKey
                                  ? 'API Key (required)'
                                  : 'API Key (optional)',
                            ),
                          ),
                        ),
                        const SizedBox(width: Gap.sm),
                        AnticButton(
                          key: const ValueKey('provider-save-btn'),
                          label: 'Save Connection',
                          onPressed: () async {
                            await widget.controller.saveProvider(
                              kind: _kind,
                              name: _nameCtrl.text,
                              endpointUrl: _endpointCtrl.text,
                              apiKey: _apiKeyCtrl.text,
                            );
                            _nameCtrl.clear();
                            _apiKeyCtrl.clear();
                          },
                        ),
                      ],
                    ),
        if (widget.hub.providers.isNotEmpty) ...[
          const SizedBox(height: Gap.lg),
          const Divider(height: 1),
          const SizedBox(height: Gap.md),
          const Text(
            'Configured Providers',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: Gap.sm),
          for (final p in widget.hub.providers)
                        Container(
                          margin: const EdgeInsets.only(bottom: Gap.md),
                          padding: const EdgeInsets.all(Gap.md),
                          decoration: BoxDecoration(
                            color: AnticColors.surfaceInput,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AnticColors.hairline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  ProviderLogo(
                                    kind: p.kind,
                                    size: 20,
                                    color: p.isConnected
                                        ? AnticColors.emerald
                                        : AnticColors.textSecondary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${p.name} · ${p.kind.label}',
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          p.endpointUrl,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  AnticButton(
                                    label: 'Verify',
                                    variant: AnticButtonVariant.outline,
                                    busy: _verifyingId == p.id,
                                    onPressed: () async {
                                      setState(() => _verifyingId = p.id);
                                      final res = await widget.controller
                                          .verifyProvider(p);
                                      if (!mounted) return;
                                      setState(() {
                                        _verifyingId = null;
                                        if (res.discoveredModels.isNotEmpty) {
                                          _discoveredByProvider[p.id] =
                                              res.discoveredModels;
                                        }
                                      });
                                    },
                                  ),
                                  const SizedBox(width: 6),
                                  IconButton(
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 17,
                                      color: AnticColors.danger,
                                    ),
                                    onPressed: () =>
                                        widget.controller.deleteProvider(p.id),
                                  ),
                                ],
                              ),
                              if (p.lastError != null) ...[
                                const SizedBox(height: 6),
                                InlineMessage.error(p.lastError!),
                              ],
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _manualModelCtrl,
                                      decoration: InputDecoration(
                                        labelText:
                                            'Register model ID for ${p.name}',
                                        hintText: p.kind.isHostedApi
                                            ? 'gpt-4.1 / claude-3.7-sonnet / gemini-2.5-pro'
                                            : 'llama3.2:3b',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: Gap.sm),
                                  AnticButton(
                                    label: 'Register',
                                    variant: AnticButtonVariant.outline,
                                    onPressed: () async {
                                      if (_manualModelCtrl.text.trim().isEmpty) {
                                        return;
                                      }
                                      await widget.controller
                                          .registerRemoteModel(
                                            provider: p,
                                            modelIdentifier:
                                                _manualModelCtrl.text,
                                          );
                                      _manualModelCtrl.clear();
                                    },
                                  ),
                                ],
                              ),
                              if ((_discoveredByProvider[p.id] ?? const [])
                                  .isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final m in _discoveredByProvider[p.id]!
                                        .take(12))
                                      ActionChip(
                                        avatar: const Icon(
                                          Icons.add_rounded,
                                          size: 14,
                                        ),
                                        label: Text(
                                          m,
                                          style: const TextStyle(fontSize: 11.5),
                                        ),
                                        onPressed: () => widget.controller
                                            .registerRemoteModel(
                                              provider: p,
                                              modelIdentifier: m,
                                            ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
        ],
      ],
    );
    if (widget.embedded) return content;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(76, Gap.lg, Gap.xxl, Gap.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: AnticPanel(child: content),
        ),
      ),
    );
  }
}
