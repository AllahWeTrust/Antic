import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/antic_colors.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_keyboard_scroll.dart';

/// Descriptor for a downloadable local neural voice served by the Piper ONNX
/// fast TTS backend on port `18432`.
class LocalNeuralVoiceEntry {
  const LocalNeuralVoiceEntry({
    required this.id,
    required this.name,
    required this.language,
    required this.languageLabel,
    required this.gender,
    required this.quality,
    required this.sizeMb,
    required this.samplePhrase,
    required this.installed,
  });

  final String id;
  final String name;
  final String language;
  final String languageLabel;
  final String gender;
  final String quality;
  final int sizeMb;
  final String samplePhrase;
  final bool installed;

  LocalNeuralVoiceEntry copyWith({bool? installed}) => LocalNeuralVoiceEntry(
    id: id,
    name: name,
    language: language,
    languageLabel: languageLabel,
    gender: gender,
    quality: quality,
    sizeMb: sizeMb,
    samplePhrase: samplePhrase,
    installed: installed ?? this.installed,
  );

  factory LocalNeuralVoiceEntry.fromJson(Map<String, dynamic> j) =>
      LocalNeuralVoiceEntry(
        id: j['id']?.toString() ?? '',
        name: j['name']?.toString() ?? '',
        language: j['language']?.toString() ?? 'en-US',
        languageLabel: j['languageLabel']?.toString() ?? 'English',
        gender: j['gender']?.toString() ?? '',
        quality: j['quality']?.toString() ?? 'Medium',
        sizeMb: (j['sizeMb'] as num?)?.toInt() ?? 63,
        samplePhrase:
            j['samplePhrase']?.toString() ??
            'Hello from ANTIC local neural voice.',
        installed: j['installed'] == true,
      );
}

/// UI Pro Max–designed Local Neural Voice Browser & Downloader dialog:
/// - Reflowing language filter chips (`Wrap`, never clipped) + instant search
/// - Responsive 1/2-column voice cards with `ValueKey(v.id)` & `Semantics`
/// - Per-voice Download (with live spinner), Preview (`▶`), Use Voice, & Delete
class VoiceCatalogBrowserDialog extends StatefulWidget {
  const VoiceCatalogBrowserDialog({
    super.key,
    required this.endpointUrl,
    required this.activeVoiceId,
    required this.onSelectVoice,
    required this.onPreviewVoice,
    this.ensureWorkerReady,
  });

  final String endpointUrl;
  final String activeVoiceId;
  final ValueChanged<String> onSelectVoice;
  final Future<void> Function(String voiceId, String samplePhrase)
  onPreviewVoice;
  final Future<void> Function()? ensureWorkerReady;

  @override
  State<VoiceCatalogBrowserDialog> createState() =>
      _VoiceCatalogBrowserDialogState();
}

class _VoiceCatalogBrowserDialogState extends State<VoiceCatalogBrowserDialog> {
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(minutes: 4),
    ),
  );
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  List<LocalNeuralVoiceEntry> _voices = const [];
  bool _loading = true;
  String? _error;
  String _selectedFilter = 'All';
  final Set<String> _downloadingIds = {};
  final Set<String> _deletingIds = {};
  String? _previewingId;
  late String _selectedVoiceId = widget.activeVoiceId;

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _dio.close(force: true);
    super.dispose();
  }

  String get _baseUrl => widget.endpointUrl.replaceAll(RegExp(r'/+$'), '');

  Future<void> _loadCatalog() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (widget.ensureWorkerReady != null) {
        await widget.ensureWorkerReady!();
      }
      final res = await _dio.get<Map<String, dynamic>>(
        '$_baseUrl/v1/piper/voices',
      );
      final raw = res.data?['voices'] as List<dynamic>? ?? const [];
      final parsed = raw
          .whereType<Map>()
          .map(
            (m) => LocalNeuralVoiceEntry.fromJson(
              Map<String, dynamic>.from(m),
            ),
          )
          .where((v) => v.id.isNotEmpty)
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _voices = parsed;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'Could not reach local voice catalog at $_baseUrl: ${e.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  Future<void> _downloadVoice(LocalNeuralVoiceEntry v) async {
    if (_downloadingIds.contains(v.id)) return;
    setState(() {
      _downloadingIds.add(v.id);
      _error = null;
    });
    try {
      await _dio.post<Map<String, dynamic>>(
        '$_baseUrl/v1/piper/voices/download',
        data: {'voice_id': v.id},
      );
      if (!mounted) return;
      setState(() {
        _downloadingIds.remove(v.id);
        _voices = [
          for (final item in _voices)
            item.id == v.id ? item.copyWith(installed: true) : item,
        ];
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloadingIds.remove(v.id);
        _error = 'Download failed for ${v.name}: $e';
      });
    }
  }

  Future<void> _deleteVoice(LocalNeuralVoiceEntry v) async {
    if (_deletingIds.contains(v.id)) return;
    setState(() {
      _deletingIds.add(v.id);
      _error = null;
    });
    try {
      await _dio.post<Map<String, dynamic>>(
        '$_baseUrl/v1/piper/voices/delete',
        data: {'voice_id': v.id},
      );
      if (!mounted) return;
      setState(() {
        _deletingIds.remove(v.id);
        _voices = [
          for (final item in _voices)
            item.id == v.id ? item.copyWith(installed: false) : item,
        ];
        if (_selectedVoiceId == v.id) {
          _selectedVoiceId = '';
          widget.onSelectVoice('');
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _deletingIds.remove(v.id);
        _error = 'Could not remove ${v.name}: $e';
      });
    }
  }

  Future<void> _previewVoice(LocalNeuralVoiceEntry v) async {
    if (_previewingId != null) return;
    setState(() => _previewingId = v.id);
    try {
      await widget.onPreviewVoice(v.id, v.samplePhrase);
    } finally {
      if (mounted) setState(() => _previewingId = null);
    }
  }

  List<String> get _filterOptions {
    final langs = <String>{};
    for (final v in _voices) {
      final shortLang = v.languageLabel.split(' ').first;
      langs.add(shortLang);
    }
    return ['All', 'Installed', ...langs];
  }

  List<LocalNeuralVoiceEntry> get _filteredVoices {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _voices.where((v) {
      if (_selectedFilter == 'Installed' && !v.installed) return false;
      if (_selectedFilter != 'All' &&
          _selectedFilter != 'Installed' &&
          !v.languageLabel.startsWith(_selectedFilter)) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay =
            '${v.name} ${v.id} ${v.languageLabel} ${v.language} ${v.gender}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final installedCount = _voices.where((v) => v.installed).length;
    final filtered = _filteredVoices;

    return Dialog(
      backgroundColor: AnticColors.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AnticColors.hairline),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AnticColors.emerald.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AnticColors.emerald.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(
                      Icons.record_voice_over_rounded,
                      size: 18,
                      color: AnticColors.emerald,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Local Neural Voice Catalog',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AnticColors.textPrimary,
                          ),
                        ),
                        Text(
                          '$installedCount of ${_voices.length} voices downloaded · Piper ONNX (<0.3s, offline)',
                          style: TextStyle(
                            fontSize: 12,
                            color: AnticColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Refresh voice catalog',
                    child: IconButton(
                      tooltip: 'Refresh catalog',
                      icon: Icon(
                        Icons.refresh_rounded,
                        size: 18,
                        color: AnticColors.textSecondary,
                      ),
                      onPressed: _loading ? null : _loadCatalog,
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Close voice catalog',
                    child: IconButton(
                      tooltip: 'Close',
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: AnticColors.textSecondary,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Search input
              TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search voices by name, language, or gender…',
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 17,
                    color: AnticColors.textMuted,
                  ),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),

              // Reflowing filter chips (UI Pro Max: Wrap, never clipped)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in _filterOptions)
                    ChoiceChip(
                      key: ValueKey('voice-filter-$f'),
                      label: Text(f, style: const TextStyle(fontSize: 11.5)),
                      selected: _selectedFilter == f,
                      onSelected: (_) => setState(() => _selectedFilter = f),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),

              if (_error != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AnticColors.danger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AnticColors.danger.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(fontSize: 12, color: AnticColors.danger),
                  ),
                ),
              ],
              const SizedBox(height: 12),

              // Voice card list
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : filtered.isEmpty
                    ? Center(
                        child: Text(
                          'No voices match your filter.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AnticColors.textMuted,
                          ),
                        ),
                      )
                    : AnticHoverScrollbar(
                        controller: _scrollCtrl,
                        child: LayoutBuilder(
                          builder: (ctx, box) {
                            final cols = box.maxWidth >= 560 ? 2 : 1;
                            final cardW =
                                (box.maxWidth - (cols - 1) * 10 - 8) / cols;
                            return SingleChildScrollView(
                              controller: _scrollCtrl,
                              padding: const EdgeInsets.only(right: 8),
                              child: Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  for (final v in filtered)
                                    SizedBox(
                                      width: cardW,
                                      child: _VoiceCatalogCard(
                                        key: ValueKey(v.id),
                                        voice: v,
                                        isSelected: _selectedVoiceId == v.id,
                                        isDownloading: _downloadingIds.contains(
                                          v.id,
                                        ),
                                        isDeleting: _deletingIds.contains(v.id),
                                        isPreviewing: _previewingId == v.id,
                                        onDownload: () => _downloadVoice(v),
                                        onDelete: () => _deleteVoice(v),
                                        onPreview: () => _previewVoice(v),
                                        onSelect: () {
                                          setState(
                                            () => _selectedVoiceId = v.id,
                                          );
                                          widget.onSelectVoice(v.id);
                                        },
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VoiceCatalogCard extends StatelessWidget {
  const _VoiceCatalogCard({
    super.key,
    required this.voice,
    required this.isSelected,
    required this.isDownloading,
    required this.isDeleting,
    required this.isPreviewing,
    required this.onDownload,
    required this.onDelete,
    required this.onPreview,
    required this.onSelect,
  });

  final LocalNeuralVoiceEntry voice;
  final bool isSelected;
  final bool isDownloading;
  final bool isDeleting;
  final bool isPreviewing;
  final VoidCallback onDownload;
  final VoidCallback onDelete;
  final VoidCallback onPreview;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final borderColor = isSelected
        ? AnticColors.emerald
        : (voice.installed
              ? AnticColors.emerald.withValues(alpha: 0.35)
              : AnticColors.hairline);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isSelected
            ? AnticColors.emerald.withValues(alpha: 0.08)
            : AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: isSelected ? 1.4 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  voice.name,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AnticColors.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: voice.installed
                      ? AnticColors.emerald.withValues(alpha: 0.14)
                      : AnticColors.surfaceRaised,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: voice.installed
                        ? AnticColors.emerald.withValues(alpha: 0.4)
                        : AnticColors.hairline,
                  ),
                ),
                child: Text(
                  isSelected
                      ? 'Active'
                      : (voice.installed ? 'Installed' : '${voice.sizeMb} MB'),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: voice.installed
                        ? AnticColors.emerald
                        : AnticColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${voice.languageLabel} · ${voice.gender} · ${voice.quality}',
            style: TextStyle(fontSize: 11.5, color: AnticColors.textSecondary),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (!voice.installed)
                Expanded(
                  child: AnticButton(
                    label: isDownloading ? 'Downloading…' : 'Download',
                    icon: Icons.download_rounded,
                    busy: isDownloading,
                    onPressed: isDownloading ? null : onDownload,
                  ),
                )
              else ...[
                Semantics(
                  button: true,
                  label: 'Preview ${voice.name} voice',
                  child: AnticButton(
                    label: isPreviewing ? 'Playing…' : 'Preview',
                    icon: Icons.play_arrow_rounded,
                    variant: AnticButtonVariant.outline,
                    busy: isPreviewing,
                    onPressed: isPreviewing ? null : onPreview,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: AnticButton(
                    label: isSelected ? 'Selected' : 'Use Voice',
                    icon: isSelected ? Icons.check_rounded : null,
                    variant: isSelected
                        ? AnticButtonVariant.outline
                        : AnticButtonVariant.primary,
                    onPressed: isSelected ? null : onSelect,
                  ),
                ),
                const SizedBox(width: 4),
                Semantics(
                  button: true,
                  label: 'Delete ${voice.name} voice',
                  child: IconButton(
                    tooltip: 'Remove voice from disk',
                    icon: isDeleting
                        ? SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: AnticColors.danger,
                            ),
                          )
                        : Icon(
                            Icons.delete_outline_rounded,
                            size: 16,
                            color: AnticColors.textMuted,
                          ),
                    visualDensity: VisualDensity.compact,
                    onPressed: isDeleting ? null : onDelete,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
