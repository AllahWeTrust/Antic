import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../core/widgets/antic_segmented.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_types.dart';
import '../../../domain/workspace/deployment.dart';
import '../../../domain/workspace/workspace.dart';

enum _ModelsSectionTab { hub, playground, providers }

/// Dedicated workspace-scoped **Models** sidebar destination:
/// - **Model Hub**: registered models, downloads, HF / Ollama / GitHub / Direct URL / Local Import.
/// - **Model Playground**: direct human-to-model chat (strictly isolated from Agent conversations).
/// - **Provider Connections**: API credentials, endpoints, verification & remote model registration.
class ModelsHubView extends ConsumerStatefulWidget {
  const ModelsHubView({super.key, required this.workspace});

  final Workspace workspace;

  @override
  ConsumerState<ModelsHubView> createState() => _ModelsHubViewState();
}

class _ModelsHubViewState extends ConsumerState<ModelsHubView> {
  _ModelsSectionTab _tab = _ModelsSectionTab.hub;

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final hub = ref.watch(modelHubControllerProvider(widget.workspace.id));
    final ctrl = ref.read(
      modelHubControllerProvider(widget.workspace.id).notifier,
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(76, Gap.md, Gap.lg, Gap.sm),
          child: Row(
            children: [
              Text(
                'Models',
                style: TextStyle(
                  fontFamily: AnticTheme.displayFont,
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: AnticColors.textPrimary,
                ),
              ),
              const SizedBox(width: Gap.md),
              Flexible(
                child: AnticSegmented<_ModelsSectionTab>(
                  keyPrefix: 'models-tab',
                  selected: _tab,
                  onChanged: (t) => setState(() => _tab = t),
                  segments: const [
                    AnticSegment(
                      value: _ModelsSectionTab.hub,
                      label: 'Model Hub',
                      icon: Icons.hub_outlined,
                    ),
                    AnticSegment(
                      value: _ModelsSectionTab.playground,
                      label: 'Playground',
                      icon: Icons.chat_bubble_outline_rounded,
                    ),
                    AnticSegment(
                      value: _ModelsSectionTab.providers,
                      label: 'Providers',
                      icon: Icons.key_outlined,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: hub.isLoading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : switch (_tab) {
                  _ModelsSectionTab.hub => _ModelHubTab(
                    workspace: widget.workspace,
                    hub: hub,
                    controller: ctrl,
                  ),
                  _ModelsSectionTab.playground => _ModelPlaygroundTab(
                    workspace: widget.workspace,
                    hub: hub,
                    controller: ctrl,
                  ),
                  _ModelsSectionTab.providers => _ProvidersTab(
                    workspace: widget.workspace,
                    hub: hub,
                    controller: ctrl,
                  ),
                },
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 1. MODEL HUB TAB (Acquisition + Active Downloads + Workspace Registry)
// ─────────────────────────────────────────────────────────────────────────────

enum _AcquireMode { huggingFace, ollama, github, directUrl, localImport }

class _ModelHubTab extends ConsumerStatefulWidget {
  const _ModelHubTab({
    required this.workspace,
    required this.hub,
    required this.controller,
  });

  final Workspace workspace;
  final ModelHubState hub;
  final ModelHubController controller;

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
  String? _hfSelectedRepo;
  bool _hfLoading = false;
  String? _hfError;

  // Ollama
  final _ollamaEndpointCtrl = TextEditingController(
    text: 'http://127.0.0.1:11434',
  );
  final _ollamaModelCtrl = TextEditingController(text: 'llama3.2:3b');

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
    final dir = await ref
        .read(modelAcquisitionServiceProvider)
        .defaultModelsDirectory(widget.workspace);
    if (mounted) _storageDirCtrl.text = dir;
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
        // Direct repo ID entered — inspect its files immediately.
        final files = await acq.listHuggingFaceFiles(
          q,
          revision: _hfRevisionCtrl.text,
          token: _hfTokenCtrl.text,
        );
        if (!mounted) return;
        setState(() {
          _hfSelectedRepo = q;
          _hfFiles = files;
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
      final files = await ref
          .read(modelAcquisitionServiceProvider)
          .listHuggingFaceFiles(
            repoId,
            revision: _hfRevisionCtrl.text,
            token: _hfTokenCtrl.text,
          );
      if (!mounted) return;
      setState(() {
        _hfFiles = files;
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

              // 1. Acquire / Download Model
              AnticPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Acquire or Import Model',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Download GGUF, Safetensors, or ONNX weights from Hugging Face, GitHub Releases, Direct URL, pull via Ollama, or import local files. Hosted API models (OpenAI, Anthropic, Gemini) are registered under Providers.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: Gap.md),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final (m, label, icon) in const [
                          (_AcquireMode.huggingFace, 'Hugging Face', Icons.hub_outlined),
                          (_AcquireMode.ollama, 'Ollama Library', Icons.terminal_rounded),
                          (_AcquireMode.github, 'GitHub Releases', Icons.code_rounded),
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
                      for (final m in widget.hub.models)
                        _RegisteredModelTile(
                          model: m,
                          onDelete: () => widget.controller.deleteModel(m.id),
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
              Text(
                'Repository files in ${_hfSelectedRepo ?? ''}:',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              for (final f in _hfFiles.take(15))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(f.name, style: const TextStyle(fontSize: 12.5)),
                  subtitle: Text(
                    '${f.format.label}'
                    '${f.quantization.isEmpty ? '' : ' · ${f.quantization}'}'
                    ' · ${f.formattedSize}'
                    '${f.sha256.isEmpty ? '' : ' · SHA-256 available'}',
                  ),
                  trailing: AnticButton(
                    label: 'Download',
                    icon: Icons.download_rounded,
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
                    controller: _ollamaEndpointCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Ollama API endpoint',
                      hintText: 'http://127.0.0.1:11434',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: TextField(
                    key: const ValueKey('ollama-model-input'),
                    controller: _ollamaModelCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Ollama model tag',
                      hintText: 'llama3.2:3b or qwen2.5-coder:7b',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                AnticButton(
                  label: 'Pull',
                  icon: Icons.download_rounded,
                  onPressed: () {
                    final tag = _ollamaModelCtrl.text.trim();
                    if (tag.isEmpty) return;
                    widget.controller.startOllamaPull(
                      workspace: widget.workspace,
                      endpointUrl: _ollamaEndpointCtrl.text.trim(),
                      modelIdentifier: tag,
                    );
                  },
                ),
              ],
            ),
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
                  onPressed: () {
                    final url = _directUrlCtrl.text.trim();
                    if (url.isEmpty) return;
                    final fallbackName =
                        Uri.tryParse(url)?.pathSegments.lastOrNull ?? 'model.gguf';
                    final name = _directNameCtrl.text.trim().isEmpty
                        ? fallbackName
                        : _directNameCtrl.text.trim();
                    widget.controller.startArtifactDownload(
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
                  },
                ),
              ],
            ),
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
            else
              Align(
                alignment: Alignment.centerLeft,
                child: AnticButton(
                  key: const ValueKey('models-local-import-btn'),
                  label: 'Select Model Files (GGUF / Safetensors / ONNX)',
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
                  },
                ),
              ),
          ],
        );
    }
  }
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
  const _RegisteredModelTile({required this.model, required this.onDelete});

  final WorkspaceModel model;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final badgeColor = switch (model.category) {
      ModelCategory.remoteApi => AnticColors.heritageGold,
      ModelCategory.localArtifact => AnticColors.emerald,
      ModelCategory.endpointExposed => AnticColors.softEmerald,
    };

    return Container(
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
            tooltip: 'Remove from workspace registry',
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 17,
              color: AnticColors.danger,
            ),
            onPressed: onDelete,
          ),
        ],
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
  });

  final Workspace workspace;
  final ModelHubState hub;
  final ModelHubController controller;

  @override
  State<_ModelPlaygroundTab> createState() => _ModelPlaygroundTabState();
}

class _ModelPlaygroundTabState extends State<_ModelPlaygroundTab> {
  String? _selectedModelId;
  final _draftCtrl = TextEditingController();
  final _sysPromptCtrl = TextEditingController();
  double _temperature = 0.7;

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
  });

  final Workspace workspace;
  final ModelHubState hub;
  final ModelHubController controller;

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
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(76, Gap.lg, Gap.xxl, Gap.xxl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnticPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Add Provider Connection',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Provider credentials are scoped strictly to this workspace. Hosted API keys register remote API models and never download proprietary weights.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: Gap.md),
                    DropdownButtonFormField<ProviderKind>(
                      isExpanded: true,
                      initialValue: _kind,
                      dropdownColor: AnticColors.obsidian,
                      decoration: const InputDecoration(
                        labelText: 'Provider Type',
                      ),
                      items: [
                        for (final k in ProviderKind.values)
                          DropdownMenuItem(value: k, child: Text(k.label)),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _kind = v;
                          _endpointCtrl.text = v.defaultEndpoint;
                        });
                      },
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
                  ],
                ),
              ),
              const SizedBox(height: Gap.lg),
              AnticPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Configured Providers',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: Gap.md),
                    if (widget.hub.providers.isEmpty)
                      Text(
                        'No provider connections configured for this workspace.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AnticColors.textMuted,
                        ),
                      )
                    else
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
                                  Icon(
                                    p.isConnected
                                        ? Icons.check_circle_outline_rounded
                                        : Icons.cable_rounded,
                                    size: 17,
                                    color: p.isConnected
                                        ? AnticColors.emerald
                                        : AnticColors.textSecondary,
                                  ),
                                  const SizedBox(width: 8),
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
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
