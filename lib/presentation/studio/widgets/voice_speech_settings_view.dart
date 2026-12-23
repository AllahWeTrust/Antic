import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../application/speech/workspace_speech_controller.dart';
import '../../../core/theme/antic_colors.dart';
import '../../../core/theme/antic_theme.dart';
import '../../../core/widgets/antic_button.dart';
import '../../../core/widgets/antic_confirm_dialog.dart';
import '../../../core/widgets/antic_panel.dart';
import '../../../domain/speech/speech_entities.dart';
import '../../../domain/speech/speech_types.dart';
import 'live_voice_bar.dart';

/// Workspace-scoped **Voice & Speech** settings screen:
/// 1. Provider Connections (unified Local & Cloud directory with maturity badges)
/// 2. Text-to-Speech (default connection, live voice discovery, speed/pitch/volume, test playback)
/// 3. Speech-to-Text (default connection, language, auto-detect, microphone, test record & transcribe)
class VoiceSpeechSettingsView extends ConsumerStatefulWidget {
  const VoiceSpeechSettingsView({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  ConsumerState<VoiceSpeechSettingsView> createState() =>
      _VoiceSpeechSettingsViewState();
}

class _VoiceSpeechSettingsViewState
    extends ConsumerState<VoiceSpeechSettingsView> {
  final _testTextCtrl = TextEditingController(
    text: 'Hello from ANTIC Workspace Speech.',
  );
  final _voiceIdCtrl = TextEditingController();
  final _sttLangCtrl = TextEditingController();

  @override
  void dispose() {
    _testTextCtrl.dispose();
    _voiceIdCtrl.dispose();
    _sttLangCtrl.dispose();
    super.dispose();
  }

  void _syncController(TextEditingController ctrl, String value) {
    if (ctrl.text.trim() != value) {
      ctrl.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    AnticColors.of(context);
    final speech = ref.watch(
      workspaceSpeechControllerProvider(widget.workspaceId),
    );
    final ctrl = ref.read(
      workspaceSpeechControllerProvider(widget.workspaceId).notifier,
    );

    if (speech.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(Gap.xl),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    _syncController(_voiceIdCtrl, speech.settings.ttsVoiceId);
    _syncController(_sttLangCtrl, speech.settings.sttLanguage);

    final ttsConns = speech.connections
        .where((c) => c.kind.supportsTts)
        .toList(growable: false);
    final sttConns = speech.connections
        .where((c) => c.kind.supportsStt)
        .toList(growable: false);
    final activeTts = speech.defaultTtsConnection;
    final ttsDiscovery = activeTts == null
        ? null
        : speech.discoveries[activeTts.id];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (speech.lastError != null) ...[
          InlineMessage.error(speech.lastError!),
          const SizedBox(height: Gap.md),
        ],

        // 1. Unified Speech Provider Connections
        AnticPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.graphic_eq_rounded,
                    size: 18,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Voice & Speech — Provider Connections',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  AnticButton(
                    key: const ValueKey('speech-add-provider'),
                    label: 'Add Provider',
                    icon: Icons.add_rounded,
                    onPressed: () => _openConnectionDialog(context, ctrl),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Workspace-scoped STT & TTS providers. Independent from your LLM models; agents inherit these workspace defaults.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: Gap.md),
              if (speech.connections.isEmpty)
                Text(
                  'No speech providers configured yet.',
                  style: TextStyle(fontSize: 12.5, color: AnticColors.textMuted),
                )
              else
                for (final c in speech.connections)
                  _SpeechConnectionTile(
                    conn: c,
                    discovery: speech.discoveries[c.id],
                    onTest: () => ctrl.testAndDiscoverConnection(c),
                    onEdit: () =>
                        _openConnectionDialog(context, ctrl, existing: c),
                    onDelete: () async {
                      final ok = await confirmAnticDelete(
                        context,
                        title: 'Delete Speech Provider?',
                        message:
                            'Remove speech provider "${c.name}" (${c.kind.label}) from this workspace?',
                      );
                      if (ok) {
                        await ctrl.deleteConnection(c.id);
                      }
                    },
                  ),
            ],
          ),
        ),
        const SizedBox(height: Gap.lg),

        // 2. Text-to-Speech Configuration
        AnticPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.volume_up_rounded,
                    size: 18,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Text-to-Speech (TTS)',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (activeTts != null)
                    AnticButton(
                      label: 'Discover Voices',
                      icon: Icons.refresh_rounded,
                      variant: AnticButtonVariant.outline,
                      onPressed: () =>
                          ctrl.testAndDiscoverConnection(activeTts),
                    ),
                ],
              ),
              const SizedBox(height: Gap.md),
              if (ttsConns.isEmpty)
                Text(
                  'Add and enable a TTS provider above to configure Text-to-Speech.',
                  style: TextStyle(fontSize: 12, color: AnticColors.textMuted),
                )
              else ...[
                if (activeTts != null && !activeTts.kind.isLocal) ...[
                  InlineMessage.info(
                    'Cloud TTS active (${activeTts.name}): assistant text will be sent to ${activeTts.endpointUrl} for speech synthesis.',
                  ),
                  const SizedBox(height: Gap.sm),
                ],
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        key: ValueKey(
                          'tts-conn-${speech.settings.defaultTtsConnectionId}-${activeTts?.id}-${ttsConns.length}',
                        ),
                        isExpanded: true,
                        initialValue:
                            ttsConns.any(
                              (c) => c.id == speech.settings.defaultTtsConnectionId,
                            )
                            ? speech.settings.defaultTtsConnectionId
                            : activeTts?.id,
                        dropdownColor: AnticColors.obsidian,
                        decoration: const InputDecoration(
                          labelText: 'Default TTS Provider',
                        ),
                        items: [
                          for (final c in ttsConns)
                            DropdownMenuItem<String?>(
                              value: c.id,
                              child: Text(
                                '${c.name} (${c.kind.isLocal ? 'Local' : 'Cloud'})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (id) => ctrl.updateSettings(
                          (s) => s.copyWith(defaultTtsConnectionId: () => id),
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: (ttsDiscovery != null &&
                              ttsDiscovery.voices.isNotEmpty)
                          ? DropdownButtonFormField<String>(
                              key: ValueKey(
                                'tts-voice-${speech.settings.ttsVoiceId}-${ttsDiscovery.voices.length}',
                              ),
                              isExpanded: true,
                              initialValue:
                                  speech.settings.ttsVoiceId.isEmpty ||
                                      !ttsDiscovery.voices.any(
                                        (v) =>
                                            v.id == speech.settings.ttsVoiceId,
                                      )
                                  ? ''
                                  : speech.settings.ttsVoiceId,
                              dropdownColor: AnticColors.obsidian,
                              decoration: const InputDecoration(
                                labelText: 'Voice',
                              ),
                              items: [
                                const DropdownMenuItem<String>(
                                  value: '',
                                  child: Text(
                                    'Auto (Detect Text Language)',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                for (final v in ttsDiscovery.voices)
                                  DropdownMenuItem<String>(
                                    value: v.id,
                                    child: Text(
                                      '${v.name}${v.language.isNotEmpty ? ' (${v.language})' : ''}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  ctrl.updateSettings(
                                    (s) => s.copyWith(ttsVoiceId: v),
                                  );
                                }
                              },
                            )
                          : TextField(
                              controller: _voiceIdCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Voice ID (manual or click Discover)',
                              ),
                              onChanged: (v) => ctrl.updateSettings(
                                (s) => s.copyWith(ttsVoiceId: v.trim()),
                              ),
                            ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.md),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Speed: ${speech.settings.ttsSpeed.toStringAsFixed(2)}x',
                            style: const TextStyle(fontSize: 12),
                          ),
                          Slider(
                            value: speech.settings.ttsSpeed.clamp(0.5, 2.0),
                            min: 0.5,
                            max: 2.0,
                            divisions: 15,
                            onChanged: (v) => ctrl.updateSettings(
                              (s) => s.copyWith(ttsSpeed: v),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (ttsDiscovery?.supportsPitch == true) ...[
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pitch: ${speech.settings.ttsPitch.toStringAsFixed(2)}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            Slider(
                              value: speech.settings.ttsPitch.clamp(0.5, 1.5),
                              min: 0.5,
                              max: 1.5,
                              divisions: 10,
                              onChanged: (v) => ctrl.updateSettings(
                                (s) => s.copyWith(ttsPitch: v),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Enable voice output (TTS)',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'Turn off to completely disable speech playback across all chats and agents.',
                    style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
                  ),
                  value: speech.isVoiceEnabled,
                  onChanged: (v) => ctrl.setVoiceEnabled(v),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Automatically speak assistant responses',
                    style: TextStyle(fontSize: 12.5),
                  ),
                  subtitle: Text(
                    'Interrupts automatically when you start speaking or click Stop.',
                    style: TextStyle(fontSize: 11, color: AnticColors.textMuted),
                  ),
                  value: speech.isVoiceEnabled &&
                      speech.settings.autoSpeakResponses,
                  onChanged: speech.isVoiceEnabled
                      ? (v) => ctrl.updateSettings(
                            (s) => s.copyWith(autoSpeakResponses: v),
                          )
                      : null,
                ),
                const SizedBox(height: Gap.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _testTextCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Test playback phrase',
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    if (speech.isSpeaking)
                      AnticButton(
                        label: 'Stop',
                        icon: Icons.stop_rounded,
                        variant: AnticButtonVariant.outline,
                        onPressed: ctrl.stopSpeaking,
                      )
                    else
                      AnticButton(
                        label: 'Test Playback',
                        icon: Icons.play_arrow_rounded,
                        onPressed: () => ctrl.speakMessage(
                          messageId: 'settings-test',
                          text: _testTextCtrl.text,
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Gap.lg),

        // 3. Speech-to-Text Configuration
        AnticPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.mic_none_rounded,
                    size: 18,
                    color: AnticColors.emerald,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Speech-to-Text (STT)',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Gap.md),
              if (sttConns.isEmpty)
                Text(
                  'No STT provider configured yet. Add whisper.cpp, faster-whisper, OpenAI Speech, Deepgram, or AssemblyAI above.',
                  style: TextStyle(fontSize: 12, color: AnticColors.textMuted),
                )
              else ...[
                if (speech.defaultSttConnection != null &&
                    !speech.defaultSttConnection!.kind.isLocal) ...[
                  InlineMessage.info(
                    'Cloud STT active (${speech.defaultSttConnection!.name}): recorded audio will be transmitted to ${speech.defaultSttConnection!.endpointUrl}.',
                  ),
                  const SizedBox(height: Gap.sm),
                ],
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        key: ValueKey(
                          'stt-conn-${speech.settings.defaultSttConnectionId}-${speech.defaultSttConnection?.id}-${sttConns.length}',
                        ),
                        isExpanded: true,
                        initialValue:
                            sttConns.any(
                              (c) => c.id == speech.settings.defaultSttConnectionId,
                            )
                            ? speech.settings.defaultSttConnectionId
                            : speech.defaultSttConnection?.id,
                        dropdownColor: AnticColors.obsidian,
                        decoration: const InputDecoration(
                          labelText: 'Default STT Provider',
                        ),
                        items: [
                          for (final c in sttConns)
                            DropdownMenuItem<String?>(
                              value: c.id,
                              child: Text(
                                '${c.name} (${c.kind.isLocal ? 'Local' : 'Cloud'})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (id) => ctrl.updateSettings(
                          (s) => s.copyWith(defaultSttConnectionId: () => id),
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(
                          'stt-mic-${speech.settings.sttMicrophoneId}-${speech.microphones.length}',
                        ),
                        isExpanded: true,
                        initialValue:
                            speech.microphones.any(
                              (m) => m.id == speech.settings.sttMicrophoneId,
                            )
                            ? speech.settings.sttMicrophoneId
                            : '',
                        dropdownColor: AnticColors.obsidian,
                        decoration: const InputDecoration(
                          labelText: 'Microphone',
                        ),
                        items: [
                          if (!speech.microphones.any((m) => m.id == ''))
                            const DropdownMenuItem<String>(
                              value: '',
                              child: Text(
                                'System Default',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          for (final m in speech.microphones)
                            DropdownMenuItem<String>(
                              value: m.id,
                              child: Text(
                                m.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            ctrl.updateSettings(
                              (s) => s.copyWith(sttMicrophoneId: v),
                            );
                          }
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
                        controller: _sttLangCtrl,
                        enabled: !speech.settings.sttAutoDetect,
                        decoration: const InputDecoration(
                          labelText: 'Recognition language (e.g. en, fr, es)',
                        ),
                        onChanged: (v) => ctrl.updateSettings(
                          (s) => s.copyWith(sttLanguage: v.trim()),
                        ),
                      ),
                    ),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text(
                          'Auto-detect language',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: speech.settings.sttAutoDetect,
                        onChanged: (v) => ctrl.updateSettings(
                          (s) => s.copyWith(sttAutoDetect: v),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.sm),
                if (speech.isRecording)
                  LiveVoiceBar(
                    liveTranscript: speech.liveTranscript,
                    audioLevels: speech.audioLevels,
                    onCancel: ctrl.cancelRecording,
                    onStop: ctrl.stopAndTranscribe,
                  )
                else
                  Row(
                    children: [
                      AnticButton(
                        label: speech.isTranscribing
                            ? 'Transcribing…'
                            : 'Test Record & Transcribe',
                        icon: Icons.mic_rounded,
                        busy: speech.isTranscribing,
                        onPressed: speech.isTranscribing
                            ? null
                            : ctrl.startRecording,
                      ),
                      if (speech.lastTranscription.isNotEmpty) ...[
                        const SizedBox(width: Gap.md),
                        Expanded(
                          child: Text(
                            'Last transcription: "${speech.lastTranscription}"',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: AnticColors.emerald,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openConnectionDialog(
    BuildContext context,
    WorkspaceSpeechController ctrl, {
    SpeechProviderConnection? existing,
  }) async {
    var selectedKind = existing?.kind ?? SpeechProviderKind.elevenLabs;
    final nameCtrl = TextEditingController(
      text: existing?.name ?? selectedKind.label,
    );
    final endpointCtrl = TextEditingController(
      text: existing?.endpointUrl ?? selectedKind.defaultEndpoint,
    );
    final apiKeyCtrl = TextEditingController(text: existing?.apiKey ?? '');
    final extraCtrl = TextEditingController(
      text: existing?.extraConfigJson ?? '{}',
    );
    var showAdvanced = false;
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog(
          backgroundColor: AnticColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AnticColors.emeraldLine),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580, maxHeight: 680),
            child: Padding(
              padding: const EdgeInsets.all(Gap.lg),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            existing == null
                                ? 'Add Speech Provider'
                                : 'Edit ${existing.name}',
                            style: Theme.of(ctx).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.sm),
                    DropdownButtonFormField<SpeechProviderKind>(
                      isExpanded: true,
                      initialValue: selectedKind,
                      dropdownColor: AnticColors.obsidian,
                      decoration: const InputDecoration(
                        labelText: 'Speech Provider',
                      ),
                      items: [
                        for (final k in SpeechProviderKind.values)
                          DropdownMenuItem(
                            value: k,
                            child: Text(
                              '${k.label} · ${k.capabilityBadge} · ${k.isLocal ? 'Local' : 'Cloud'}'
                              '${k.maturity == SpeechProviderMaturity.planned ? ' (Planned)' : ''}',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: k.maturity.isExecutable
                                    ? AnticColors.textPrimary
                                    : AnticColors.textMuted,
                              ),
                            ),
                          ),
                      ],
                      onChanged: existing != null
                          ? null
                          : (k) {
                              if (k == null) return;
                              setModalState(() {
                                selectedKind = k;
                                nameCtrl.text = k.label;
                                endpointCtrl.text = k.defaultEndpoint;
                                dialogError = null;
                              });
                            },
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        _TagPill(
                          label: selectedKind.capabilityBadge,
                          color: AnticColors.emerald,
                        ),
                        const SizedBox(width: 6),
                        _TagPill(
                          label: selectedKind.isLocal
                              ? 'Local / Offline'
                              : 'Cloud Service',
                          color: selectedKind.isLocal
                              ? AnticColors.softEmerald
                              : AnticColors.heritageGold,
                        ),
                        const SizedBox(width: 6),
                        _TagPill(
                          label: selectedKind.maturity.label,
                          color: selectedKind.maturity ==
                                  SpeechProviderMaturity.implementedAndTested
                              ? AnticColors.emerald
                              : selectedKind.maturity ==
                                    SpeechProviderMaturity.planned
                              ? AnticColors.danger
                              : AnticColors.heritageGold,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      selectedKind.summary,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AnticColors.textSecondary,
                      ),
                    ),
                    if (!selectedKind.isLocal) ...[
                      const SizedBox(height: 8),
                      const InlineMessage.info(
                        'Audio or text will be sent to this third-party service when selected.',
                      ),
                    ],
                    if (!selectedKind.maturity.isExecutable) ...[
                      const SizedBox(height: 8),
                      InlineMessage.error(
                        '${selectedKind.label} is Planned and not yet executable.',
                      ),
                    ],
                    const SizedBox(height: Gap.md),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Connection name',
                      ),
                    ),
                    const SizedBox(height: Gap.sm),
                    if (selectedKind != SpeechProviderKind.osNative &&
                        selectedKind != SpeechProviderKind.espeakNg) ...[
                      TextField(
                        controller: endpointCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Endpoint URL',
                        ),
                      ),
                      const SizedBox(height: Gap.sm),
                    ],
                    if (selectedKind.requiresApiKey ||
                        selectedKind == SpeechProviderKind.kokoro ||
                        selectedKind == SpeechProviderKind.fasterWhisper) ...[
                      TextField(
                        controller: apiKeyCtrl,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: selectedKind.requiresApiKey
                              ? 'API Key / Subscription Key (required)'
                              : 'API Key (optional)',
                        ),
                      ),
                      const SizedBox(height: Gap.sm),
                    ],
                    TextButton.icon(
                      onPressed: () =>
                          setModalState(() => showAdvanced = !showAdvanced),
                      icon: Icon(
                        showAdvanced
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 16,
                      ),
                      label: const Text(
                        'Advanced provider configuration (JSON)',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                    if (showAdvanced)
                      TextField(
                        controller: extraCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Extra config JSON',
                          hintText: '{"modelId":"eleven_multilingual_v2"}',
                        ),
                      ),
                    if (dialogError != null) ...[
                      const SizedBox(height: Gap.sm),
                      InlineMessage.error(dialogError!),
                    ],
                    const SizedBox(height: Gap.md),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        AnticButton(
                          label: 'Cancel',
                          variant: AnticButtonVariant.ghost,
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                        const SizedBox(width: Gap.sm),
                        AnticButton(
                          label: 'Save Connection',
                          onPressed: !selectedKind.maturity.isExecutable
                              ? null
                              : () async {
                                  try {
                                    if (extraCtrl.text.trim().isNotEmpty) {
                                      jsonDecode(extraCtrl.text.trim());
                                    }
                                    await ctrl.saveConnection(
                                      existingId: existing?.id,
                                      kind: selectedKind,
                                      name: nameCtrl.text,
                                      endpointUrl: endpointCtrl.text,
                                      apiKey: apiKeyCtrl.text,
                                      extraConfigJson: extraCtrl.text,
                                    );
                                    if (ctx.mounted) Navigator.of(ctx).pop();
                                  } catch (e) {
                                    setModalState(
                                      () => dialogError = e
                                          .toString()
                                          .replaceFirst('Exception: ', ''),
                                    );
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
        ),
      ),
    );
    nameCtrl.dispose();
    endpointCtrl.dispose();
    apiKeyCtrl.dispose();
    extraCtrl.dispose();
  }
}

class _SpeechConnectionTile extends StatelessWidget {
  const _SpeechConnectionTile({
    required this.conn,
    required this.discovery,
    required this.onTest,
    required this.onEdit,
    required this.onDelete,
  });

  final SpeechProviderConnection conn;
  final SpeechCapabilitiesDiscovery? discovery;
  final VoidCallback onTest;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final statusColor = conn.isConnected
        ? AnticColors.emerald
        : conn.lastError != null
        ? AnticColors.danger
        : AnticColors.heritageGold;
    final statusLabel = conn.isConnected
        ? 'Connected'
        : conn.lastError != null
        ? 'Error'
        : 'Unverified';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AnticColors.surfaceInput,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AnticColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      conn.name,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    _TagPill(
                      label: conn.kind.capabilityBadge,
                      color: AnticColors.emerald,
                    ),
                    _TagPill(
                      label: conn.kind.isLocal ? 'Local' : 'Cloud',
                      color: conn.kind.isLocal
                          ? AnticColors.softEmerald
                          : AnticColors.heritageGold,
                    ),
                    _TagPill(label: statusLabel, color: statusColor),
                  ],
                ),
              ),
              TextButton(onPressed: onTest, child: const Text('Test')),
              IconButton(
                tooltip: 'Edit connection',
                icon: Icon(
                  Icons.edit_outlined,
                  size: 16,
                  color: AnticColors.textSecondary,
                ),
                onPressed: onEdit,
              ),
              IconButton(
                tooltip: 'Delete connection',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 17,
                  color: AnticColors.danger,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
          Text(
            '${conn.kind.label} · ${conn.endpointUrl}'
            '${discovery != null && discovery!.discoveryNote.isNotEmpty ? ' · ${discovery!.discoveryNote}' : ''}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (conn.lastError != null) ...[
            const SizedBox(height: 4),
            Text(
              conn.lastError!,
              style: TextStyle(fontSize: 11, color: AnticColors.danger),
            ),
          ],
        ],
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AnticRadii.pill),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
