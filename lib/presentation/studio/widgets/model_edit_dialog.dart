import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/model/model_hub_controller.dart';
import '../../../application/providers.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_rich_text_editor.dart';
import '../../../domain/model/model_entities.dart';
import '../../../domain/model/model_types.dart';

/// Opens the Edit Model & Storage Relocation dialog for [model].
Future<void> showEditModelDialog({
  required BuildContext context,
  required String workspaceId,
  required WorkspaceModel model,
}) => showDialog<void>(
  context: context,
  barrierColor: AnticColors.barrier,
  builder: (_) => _EditModelDialog(workspaceId: workspaceId, model: model),
);

class _EditModelDialog extends ConsumerStatefulWidget {
  const _EditModelDialog({
    required this.workspaceId,
    required this.model,
  });

  final String workspaceId;
  final WorkspaceModel model;

  @override
  ConsumerState<_EditModelDialog> createState() => _EditModelDialogState();
}

class _EditModelDialogState extends ConsumerState<_EditModelDialog> {
  late WorkspaceModel _current = widget.model;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _idCtrl;
  late final TextEditingController _archCtrl;
  late final TextEditingController _paramsCtrl;
  late final TextEditingController _quantCtrl;
  late final TextEditingController _variantCtrl;
  late final TextEditingController _revCtrl;
  late final TextEditingController _licenseCtrl;
  late final TextEditingController _notesCtrl;
  late ModelFormat _format;
  String? _providerId;
  bool _saving = false;
  bool _moving = false;
  bool _pathExistsOnDisk = false;
  String? _statusMsg;
  bool _isError = false;

  Future<void> _refreshPathExists() async {
    final trimmed = _current.localPath.trim();
    if (kIsWeb || trimmed.isEmpty) {
      if (mounted && _pathExistsOnDisk) {
        setState(() => _pathExistsOnDisk = false);
      }
      return;
    }
    final exists =
        await FileSystemEntity.type(trimmed) != FileSystemEntityType.notFound;
    if (mounted && exists != _pathExistsOnDisk) {
      setState(() => _pathExistsOnDisk = exists);
    }
  }

  @override
  void initState() {
    super.initState();
    final m = widget.model;
    _nameCtrl = TextEditingController(text: m.name);
    _idCtrl = TextEditingController(text: m.modelIdentifier);
    _archCtrl = TextEditingController(text: m.architecture);
    _paramsCtrl = TextEditingController(text: m.parameterCount);
    _quantCtrl = TextEditingController(text: m.quantization);
    _variantCtrl = TextEditingController(text: m.variant);
    _revCtrl = TextEditingController(text: m.revision);
    _licenseCtrl = TextEditingController(text: m.license);
    _notesCtrl = TextEditingController(text: m.inferenceNotes);
    _format = m.format;
    _providerId = m.providerConnectionId;
    _refreshPathExists();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _idCtrl.dispose();
    _archCtrl.dispose();
    _paramsCtrl.dispose();
    _quantCtrl.dispose();
    _variantCtrl.dispose();
    _revCtrl.dispose();
    _licenseCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  bool get _canManageLocalFiles =>
      !kIsWeb &&
      _current.format != ModelFormat.ollamaBlob &&
      _current.category != ModelCategory.remoteApi;

  Future<void> _moveFiles() async {
    final destDir = await ref
        .read(nativeFilePickerProvider)
        .pickDirectory();
    if (destDir == null || destDir.trim().isEmpty) return;
    setState(() {
      _moving = true;
      _statusMsg = 'Moving model files to $destDir…';
      _isError = false;
    });
    try {
      final ctrl = ref.read(
        modelHubControllerProvider(widget.workspaceId).notifier,
      );
      final updated = await ctrl.relocateModelFiles(_current, destDir);
      if (mounted) {
        setState(() {
          _current = updated;
          _statusMsg = 'Moved model files to ${updated.localPath}';
          _isError = false;
        });
        await _refreshPathExists();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMsg = e.toString().replaceFirst('Exception: ', '');
          _isError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _moving = false);
    }
  }

  Future<void> _relinkFolder() async {
    final picked = await ref
        .read(nativeFilePickerProvider)
        .pickDirectory();
    if (picked == null || picked.trim().isEmpty) return;
    await _applyRelink(picked);
  }

  Future<void> _relinkFile() async {
    final files = await ref
        .read(nativeFilePickerProvider)
        .pickFiles(allowMultiple: false);
    if (files.isEmpty) return;
    await _applyRelink(files.first.path);
  }

  Future<void> _applyRelink(String path) async {
    setState(() {
      _moving = true;
      _statusMsg = null;
      _isError = false;
    });
    try {
      final ctrl = ref.read(
        modelHubControllerProvider(widget.workspaceId).notifier,
      );
      final updated = await ctrl.relinkModelPath(_current, path);
      if (mounted) {
        setState(() {
          _current = updated;
          _statusMsg = 'Re-linked path to ${updated.localPath}';
          _isError = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMsg = e.toString().replaceFirst('Exception: ', '');
          _isError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _moving = false);
    }
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final id = _idCtrl.text.trim();
    if (name.isEmpty || id.isEmpty) {
      setState(() {
        _statusMsg = 'Name and Model Identifier cannot be empty.';
        _isError = true;
      });
      return;
    }
    setState(() {
      _saving = true;
      _statusMsg = null;
    });
    try {
      final ctrl = ref.read(
        modelHubControllerProvider(widget.workspaceId).notifier,
      );
      final updated = _current.copyWith(
        name: name,
        modelIdentifier: id,
        architecture: _archCtrl.text.trim(),
        parameterCount: _paramsCtrl.text.trim(),
        quantization: _quantCtrl.text.trim(),
        variant: _variantCtrl.text.trim(),
        revision: _revCtrl.text.trim(),
        license: _licenseCtrl.text.trim(),
        inferenceNotes: _notesCtrl.text.trim(),
        format: _format,
        providerConnectionId: () => _providerId,
      );
      await ctrl.updateModelMetadata(updated);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _statusMsg = e.toString().replaceFirst('Exception: ', '');
          _isError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hub = ref.watch(modelHubControllerProvider(widget.workspaceId));
    final providers = hub.providers;

    return Dialog(
      backgroundColor: AnticColors.obsidian,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AnticRadii.panel),
        side: BorderSide(color: AnticColors.emeraldLine),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 700),
        child: Padding(
          padding: const EdgeInsets.all(Gap.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.tune_rounded,
                    size: 18,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Edit Model & Storage',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AnticColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 19),
                    color: AnticColors.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: Gap.sm),
              if (_statusMsg != null) ...[
                _isError
                    ? InlineMessage.error(_statusMsg!)
                    : InlineMessage.info(_statusMsg!),
                const SizedBox(height: Gap.sm),
              ],
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_canManageLocalFiles) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AnticColors.surfaceInput,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _pathExistsOnDisk
                                  ? AnticColors.emeraldLine
                                  : AnticColors.warning.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.storage_rounded,
                                    size: 14,
                                    color: AnticColors.emerald,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Local Storage Path',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AnticColors.textPrimary,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    _pathExistsOnDisk
                                        ? 'Found on disk'
                                        : 'Path missing',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: _pathExistsOnDisk
                                          ? AnticColors.emerald
                                          : AnticColors.warning,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              SelectableText(
                                _current.localPath.isEmpty
                                    ? 'Not linked'
                                    : _current.localPath,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  color: AnticColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  AnticButton(
                                    key: const ValueKey('model-edit-move'),
                                    label: 'Move Files…',
                                    icon: Icons.drive_file_move_outlined,
                                    variant: AnticButtonVariant.outline,
                                    busy: _moving,
                                    onPressed: _pathExistsOnDisk
                                        ? _moveFiles
                                        : null,
                                  ),
                                  AnticButton(
                                    key: const ValueKey(
                                      'model-edit-relink-folder',
                                    ),
                                    label: 'Re-link Folder…',
                                    icon: Icons.folder_open_rounded,
                                    variant: AnticButtonVariant.ghost,
                                    onPressed: _moving ? null : _relinkFolder,
                                  ),
                                  AnticButton(
                                    key: const ValueKey(
                                      'model-edit-relink-file',
                                    ),
                                    label: 'Re-link File…',
                                    icon: Icons.insert_drive_file_outlined,
                                    variant: AnticButtonVariant.ghost,
                                    onPressed: _moving ? null : _relinkFile,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: Gap.md),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('model-edit-name'),
                              controller: _nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Display name',
                              ),
                            ),
                          ),
                          const SizedBox(width: Gap.sm),
                          Expanded(
                            child: TextField(
                              key: const ValueKey('model-edit-identifier'),
                              controller: _idCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Model identifier',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Gap.sm),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String?>(
                              initialValue: providers.any(
                                    (p) => p.id == _providerId,
                                  )
                                  ? _providerId
                                  : null,
                              isExpanded: true,
                              dropdownColor: AnticColors.obsidian,
                              decoration: const InputDecoration(
                                labelText: 'Linked provider / engine',
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('None'),
                                ),
                                for (final p in providers)
                                  DropdownMenuItem<String?>(
                                    value: p.id,
                                    child: Text(
                                      p.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) => setState(() => _providerId = v),
                            ),
                          ),
                          const SizedBox(width: Gap.sm),
                          Expanded(
                            child: DropdownButtonFormField<ModelFormat>(
                              initialValue: _format,
                              isExpanded: true,
                              dropdownColor: AnticColors.obsidian,
                              decoration: const InputDecoration(
                                labelText: 'Format',
                              ),
                              items: [
                                for (final f in ModelFormat.values)
                                  DropdownMenuItem(
                                    value: f,
                                    child: Text(f.label),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => _format = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Gap.sm),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _archCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Architecture',
                                hintText: 'e.g. ZImagePipeline, Qwen3',
                              ),
                            ),
                          ),
                          const SizedBox(width: Gap.sm),
                          Expanded(
                            child: TextField(
                              controller: _paramsCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Parameters',
                                hintText: 'e.g. 4B, 8B',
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
                              controller: _quantCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Quantization',
                                hintText: 'e.g. Q4_K_M, BF16, NF4',
                              ),
                            ),
                          ),
                          const SizedBox(width: Gap.sm),
                          Expanded(
                            child: TextField(
                              controller: _variantCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Variant / tag',
                                hintText: 'e.g. turbo, instruct, fp8',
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
                              controller: _revCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Revision',
                              ),
                            ),
                          ),
                          const SizedBox(width: Gap.sm),
                          Expanded(
                            child: TextField(
                              controller: _licenseCtrl,
                              decoration: const InputDecoration(
                                labelText: 'License',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Gap.sm),
                      AnticRichTextEditor(
                        controller: _notesCtrl,
                        label: 'Model Notes',
                        hintText:
                            'Optional notes on prompt style, hardware tips, or usage…',
                        minLines: 3,
                        maxLines: 8,
                        showFormattingToolbar: false,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Gap.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AnticButton(
                    label: 'Cancel',
                    variant: AnticButtonVariant.ghost,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: Gap.sm),
                  AnticButton(
                    key: const ValueKey('model-edit-save'),
                    label: 'Save Changes',
                    busy: _saving,
                    onPressed: _save,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
