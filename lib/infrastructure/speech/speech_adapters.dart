import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../domain/platform/tts_service.dart';
import '../../domain/speech/language_detector.dart';
import '../../domain/speech/speech_entities.dart';
import '../../domain/speech/speech_types.dart';
import 'audio_io_services.dart';

/// Unified STT adapter contract — each provider implements its own real HTTP
/// or local protocol while returning ANTIC's normalized [AnticSttResult].
abstract interface class SttProviderAdapter {
  Future<AnticSttResult> transcribe({
    required SpeechProviderConnection connection,
    required AnticSttRequest request,
    CancelToken? cancelToken,
  });

  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection,
  );
}

/// Unified TTS adapter contract — each provider implements its own real HTTP
/// or native/local protocol while returning ANTIC's normalized [AnticTtsResult].
abstract interface class TtsProviderAdapter {
  Future<AnticTtsResult> synthesize({
    required SpeechProviderConnection connection,
    required AnticTtsRequest request,
    CancelToken? cancelToken,
  });

  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection,
  );
}

String _cleanBase(String url) => url.trim().replaceAll(RegExp(r'/+$'), '');

double? _extractSpeechResponseCostUsd(Headers headers, [dynamic data]) {
  for (final h in const [
    'x-cost-usd',
    'x-litellm-response-cost',
    'x-billing-cost',
    'x-response-cost',
    'x-openai-cost-usd',
  ]) {
    final raw = headers.value(h)?.trim();
    if (raw != null && raw.isNotEmpty) {
      final parsed = double.tryParse(raw.replaceAll(RegExp(r'[^0-9.]'), ''));
      if (parsed != null && parsed >= 0) return parsed;
    }
  }
  if (data is Map) {
    for (final k in const ['cost_usd', 'cost', 'total_cost']) {
      final v = data[k];
      if (v is num && v >= 0) return v.toDouble();
    }
  }
  return null;
}

// ─────────────────────────────────────────────────────────────────────────────
// 1. OS NATIVE TTS ADAPTER (Windows System.Speech / macOS say / Linux eSpeak)
// ─────────────────────────────────────────────────────────────────────────────

class OsNativeTtsAdapter implements TtsProviderAdapter {
  OsNativeTtsAdapter(this._tts);

  final TtsService _tts;

  @override
  Future<AnticTtsResult> synthesize({
    required SpeechProviderConnection connection,
    required AnticTtsRequest request,
    CancelToken? cancelToken,
  }) async {
    if (!_tts.isSupported) {
      throw Exception('OS native speech is not supported on this platform.');
    }
    var chosenVoice = request.voiceId.trim();
    final detectedLang = SpeechLanguageDetector.detectLanguageCode(
      request.text,
    );
    final voices = await _tts.listVoices();
    // Always detect the spoken text's language: if no voice is pinned, or if
    // the pinned voice is for a different language than the message, auto-pick
    // an installed OS voice matching the detected language.
    final pinnedVoice = (chosenVoice.isNotEmpty && chosenVoice != 'auto')
        ? voices.where((v) => v.id == chosenVoice).firstOrNull
        : null;
    final pinnedMatchesLang =
        pinnedVoice != null &&
        pinnedVoice.locale.toLowerCase().startsWith(detectedLang);
    if (!pinnedMatchesLang) {
      final match = voices
          .where((v) => v.locale.toLowerCase().startsWith(detectedLang))
          .firstOrNull;
      if (match != null) {
        chosenVoice = match.id;
      } else if (chosenVoice == 'auto') {
        chosenVoice = '';
      }
    }
    await _tts.speak(
      messageId: 'native-${DateTime.now().millisecondsSinceEpoch}',
      text: request.text,
      voiceId: chosenVoice.isEmpty ? null : chosenVoice,
      rate: request.speed,
    );
    return AnticTtsResult(
      audioBytes: Uint8List(0),
      audioFormat: 'native',
      playedNatively: true,
      playbackMetadata: {
        'engine': 'os_native',
        'voice': chosenVoice,
        'detectedLanguage': detectedLang,
      },
    );
  }

  @override
  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection,
  ) async {
    final voices = await _tts.listVoices();
    final langs = {
      for (final v in voices)
        if (v.locale.isNotEmpty) v.locale,
    }.toList()..sort();
    return SpeechCapabilitiesDiscovery(
      voices: [
        for (final v in voices)
          DiscoveredSpeechVoice(id: v.id, name: v.name, language: v.locale),
      ],
      languages: langs,
      audioFormats: const ['native'],
      supportsStreaming: false,
      supportsMultilingual: langs.length > 1,
      supportsSpeed: true,
      supportsPitch: false,
      supportsVolume: false,
      discoveryNote: voices.isEmpty
          ? 'No system voices detected.'
          : '${voices.length} OS voice(s) discovered locally.',
    );
  }
}

/// Built-in Windows offline Speech-to-Text via `System.Speech.Recognition`.
class OsNativeSttAdapter implements SttProviderAdapter {
  const OsNativeSttAdapter();

  @override
  Future<AnticSttResult> transcribe({
    required SpeechProviderConnection connection,
    required AnticSttRequest request,
    CancelToken? cancelToken,
  }) async {
    if (kIsWeb || !Platform.isWindows) {
      throw Exception(
        'OS Native STT is currently built-in on Windows. On macOS/Linux, add whisper.cpp, faster-whisper, OpenAI, or Deepgram.',
      );
    }
    final tmp = File(
      p.join(
        Directory.systemTemp.path,
        'antic_os_stt_${DateTime.now().millisecondsSinceEpoch}.wav',
      ),
    );
    await tmp.writeAsBytes(request.audioBytes, flush: true);
    try {
      final safePath = tmp.path.replaceAll("'", "''");
      final langHint =
          request.language.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
      final autoFlag = request.autoDetectLanguage ? r'$true' : r'$false';
      final script = '''
\$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -AssemblyName System.Speech
\$installed = [System.Speech.Recognition.SpeechRecognitionEngine]::InstalledRecognizers()
\$hint = '$langHint'
\$auto = $autoFlag
\$uiLang = [System.Globalization.CultureInfo]::CurrentUICulture.Name
\$candidates = @()
if (\$auto) {
  \$candidates = @(\$installed | Select-Object -First 4)
} else {
  if (\$hint.Length -gt 0) {
    \$m = \$installed | Where-Object { \$_.Culture.Name -like "\$hint*" } | Select-Object -First 1
    if (\$m) { \$candidates = @(\$m) }
  }
  if (\$candidates.Count -eq 0 -and \$installed.Count -gt 0) {
    \$candidates = @(\$installed[0])
  }
}
\$bestScore = -1.0
\$bestText = ""
\$bestLang = ""
\$bestConf = 0.0
foreach (\$ri in \$candidates) {
  try {
    \$eng = New-Object System.Speech.Recognition.SpeechRecognitionEngine(\$ri.Culture)
    \$eng.LoadGrammar((New-Object System.Speech.Recognition.DictationGrammar))
    \$eng.SetInputToWaveFile('$safePath')
    \$texts = @()
    \$confs = @()
    \$wconfs = @()
    while (\$true) {
      try { \$r = \$eng.Recognize() } catch { break }
      if (\$null -eq \$r) { break }
      if (\$r.Text) {
        \$texts += \$r.Text
        \$confs += [double]\$r.Confidence
        foreach (\$w in \$r.Words) { \$wconfs += [double]\$w.Confidence }
      }
    }
    \$eng.Dispose()
    \$joined = (\$texts -join ' ').Trim()
    if (\$joined.Length -gt 0) {
      \$avgC = if (\$confs.Count -gt 0) { (\$confs | Measure-Object -Average).Average } else { 0.0 }
      \$avgW = if (\$wconfs.Count -gt 0) { (\$wconfs | Measure-Object -Average).Average } else { \$avgC }
      \$prior = 0.0
      \$cName = \$ri.Culture.Name
      if ((\$hint.Length -gt 0 -and \$cName -like "\$hint*") -or \$cName -eq \$uiLang -or \$cName -like "en*") {
        \$prior = 0.04
      }
      \$score = 0.70 * \$avgC + 0.30 * \$avgW + \$prior
      if (\$score -gt \$bestScore) {
        \$bestScore = \$score
        \$bestText = \$joined
        \$bestLang = \$cName
        \$bestConf = \$avgC
      }
    }
  } catch {}
}
if (\$bestScore -lt 0.12) { \$bestText = "" }
\$b64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes(\$bestText))
\$cStr = \$bestConf.ToString('0.000', [System.Globalization.CultureInfo]::InvariantCulture)
[Console]::Out.WriteLine("{`"lang`":`"\$bestLang`",`"conf`":\$cStr,`"textB64`":`"\$b64`"}")
''';
      final res = await Process.run('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        script,
      ]);
      if (res.exitCode != 0) {
        final err = res.stderr.toString().trim();
        throw Exception(
          err.isEmpty
              ? 'Windows Speech Recognition failed (ensure a Windows Speech language pack is installed).'
              : err,
        );
      }
      final rawOut = res.stdout.toString().trim();
      String text = '';
      String? detectedLang = langHint.isEmpty ? null : langHint;
      double? conf;
      final jsonLine = rawOut
          .split(RegExp(r'\r?\n'))
          .map((l) => l.trim())
          .where((l) => l.startsWith('{'))
          .lastOrNull;
      if (jsonLine != null) {
        try {
          final map = jsonDecode(jsonLine) as Map<String, dynamic>;
          text = decodeSttUtf8Base64(map['textB64']?.toString() ?? '');
          final l = map['lang']?.toString().trim() ?? '';
          if (l.isNotEmpty) detectedLang = l;
          conf = (map['conf'] as num?)?.toDouble();
        } catch (_) {
          text = rawOut;
        }
      }
      return AnticSttResult(
        text: text.trim(),
        detectedLanguage: detectedLang,
        confidence: conf,
        providerMetadata: const {'engine': 'windows_system_speech'},
      );
    } finally {
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
    }
  }

  @override
  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection,
  ) async {
    if (kIsWeb) {
      return const SpeechCapabilitiesDiscovery(
        discoveryNote: 'Browser Web SpeechRecognition (Chrome / Edge).',
      );
    }
    if (!Platform.isWindows) {
      return const SpeechCapabilitiesDiscovery(
        discoveryNote: 'Use whisper.cpp or cloud STT on non-Windows hosts.',
      );
    }
    final res = await Process.run('powershell', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      'Add-Type -AssemblyName System.Speech; '
          '[System.Speech.Recognition.SpeechRecognitionEngine]::InstalledRecognizers() | '
          'ForEach-Object { \$_.Culture.Name }',
    ]);
    final langs = res.exitCode == 0
        ? res.stdout
              .toString()
              .split(RegExp(r'\r?\n'))
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList()
        : const <String>[];
    return SpeechCapabilitiesDiscovery(
      languages: langs,
      audioFormats: const ['wav'],
      supportsMultilingual: langs.length > 1,
      discoveryNote: langs.isEmpty
          ? 'No Windows Speech Recognition packs installed.'
          : 'Windows Speech Recognition ready (${langs.join(', ')}).',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 2. ELEVENLABS NATIVE TTS ADAPTER (xi-api-key + /text-to-speech/{voice_id})
// ─────────────────────────────────────────────────────────────────────────────

class ElevenLabsTtsAdapter implements TtsProviderAdapter {
  ElevenLabsTtsAdapter(this._dio);

  final Dio _dio;

  @override
  Future<AnticTtsResult> synthesize({
    required SpeechProviderConnection connection,
    required AnticTtsRequest request,
    CancelToken? cancelToken,
  }) async {
    final base = _cleanBase(connection.endpointUrl);
    final voiceId = request.voiceId.trim().isNotEmpty
        ? request.voiceId.trim()
        : (connection.extraConfig['defaultVoiceId']?.toString() ??
              '21m00Tcm4TlvDq8ikWAM');
    final modelId = request.model.trim().isNotEmpty
        ? request.model.trim()
        : (connection.extraConfig['modelId']?.toString() ??
              'eleven_multilingual_v2');

    final res = await _dio.post<List<int>>(
      '$base/text-to-speech/$voiceId',
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.bytes,
        headers: {
          'xi-api-key': connection.apiKey.trim(),
          'Content-Type': 'application/json',
          'Accept': 'audio/mpeg',
        },
        receiveTimeout: const Duration(seconds: 60),
      ),
      data: {
        'text': request.text,
        'model_id': modelId,
        'voice_settings': {
          'stability': 0.5,
          'similarity_boost': 0.75,
          'speed': request.speed.clamp(0.7, 1.2),
        },
      },
    );
    return AnticTtsResult(
      audioBytes: Uint8List.fromList(res.data ?? const []),
      audioFormat: 'mp3',
      playbackMetadata: {'provider': 'elevenlabs', 'voiceId': voiceId},
    );
  }

  @override
  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection,
  ) async {
    final base = _cleanBase(connection.endpointUrl);
    final res = await _dio.get<Map<String, dynamic>>(
      '$base/voices',
      options: Options(
        headers: {'xi-api-key': connection.apiKey.trim()},
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
    final raw = (res.data?['voices'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>();
    final voices = [
      for (final v in raw)
        DiscoveredSpeechVoice(
          id: v['voice_id']?.toString() ?? '',
          name: v['name']?.toString() ?? 'Voice',
          language: (v['labels'] as Map?)?['accent']?.toString() ?? '',
          gender: (v['labels'] as Map?)?['gender']?.toString() ?? '',
        ),
    ];
    return SpeechCapabilitiesDiscovery(
      voices: voices,
      models: const ['eleven_multilingual_v2', 'eleven_flash_v2_5'],
      audioFormats: const ['mp3', 'pcm'],
      supportsStreaming: true,
      supportsMultilingual: true,
      supportsSpeed: true,
      discoveryNote: '${voices.length} ElevenLabs voice(s) discovered.',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 3. OPENAI / KOKORO / FASTER-WHISPER SPEECH ADAPTER
// ─────────────────────────────────────────────────────────────────────────────

class OpenAiSpeechAdapter implements TtsProviderAdapter, SttProviderAdapter {
  OpenAiSpeechAdapter(this._dio);

  final Dio _dio;

  Map<String, String> _headers(SpeechProviderConnection c) => {
    if (c.apiKey.trim().isNotEmpty) 'Authorization': 'Bearer ${c.apiKey.trim()}',
  };

  @override
  Future<AnticTtsResult> synthesize({
    required SpeechProviderConnection connection,
    required AnticTtsRequest request,
    CancelToken? cancelToken,
  }) async {
    final base = _cleanBase(connection.endpointUrl);
    final cfgModel =
        (connection.extraConfig['ttsModel'] ??
                connection.extraConfig['modelId'])
            ?.toString()
            .trim() ??
        '';
    final model = request.model.trim().isNotEmpty
        ? request.model.trim()
        : (cfgModel.isNotEmpty
              ? cfgModel
              : (connection.kind == SpeechProviderKind.kokoro
                    ? 'kokoro'
                    : (connection.kind == SpeechProviderKind.voxcpm2
                          ? 'openbmb/VoxCPM2'
                          : (connection.kind == SpeechProviderKind.seamlessM4tV2
                                ? 'facebook/seamless-m4t-v2-large'
                                : 'gpt-4o-mini-tts'))));
    final voice = request.voiceId.trim().isNotEmpty
        ? request.voiceId.trim()
        : (connection.kind == SpeechProviderKind.kokoro ? 'af_heart' : 'coral');
    final fmt = request.audioFormat.isEmpty ? 'mp3' : request.audioFormat;

    final isLoopback =
        base.contains('127.0.0.1') || base.contains('localhost');
    final res = await _dio.post<List<int>>(
      '$base/audio/speech',
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.bytes,
        headers: {..._headers(connection), 'Content-Type': 'application/json'},
        receiveTimeout: isLoopback
            ? const Duration(seconds: 90)
            : const Duration(seconds: 90),
      ),
      data: {
        'model': model,
        'input': request.text,
        'voice': voice,
        if (request.language.trim().isNotEmpty) 'language': request.language,
        'speed': request.speed.clamp(0.25, 4.0),
        'response_format': fmt,
      },
    );
    final reportedCost = _extractSpeechResponseCostUsd(res.headers);
    return AnticTtsResult(
      audioBytes: Uint8List.fromList(res.data ?? const []),
      audioFormat: fmt,
      playbackMetadata: {
        'provider': connection.kind.wireName,
        'voice': voice,
        'model': model,
        'providerReportedCostUsd': ?reportedCost,
      },
    );
  }

  @override
  Future<AnticSttResult> transcribe({
    required SpeechProviderConnection connection,
    required AnticSttRequest request,
    CancelToken? cancelToken,
  }) async {
    final base = _cleanBase(connection.endpointUrl);
    final cfgModel =
        (connection.extraConfig['sttModel'] ??
                connection.extraConfig['modelId'])
            ?.toString()
            .trim() ??
        '';
    final model = request.model.trim().isNotEmpty
        ? request.model.trim()
        : (cfgModel.isNotEmpty ? cfgModel : 'whisper-1');

    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(
        request.audioBytes,
        filename: request.fileName,
      ),
      'model': model,
      'response_format': 'verbose_json',
      if (!request.autoDetectLanguage && request.language.trim().isNotEmpty)
        'language': request.language.trim(),
    });

    final isLoopback =
        base.contains('127.0.0.1') || base.contains('localhost');
    final res = await _dio.post<Map<String, dynamic>>(
      '$base/audio/transcriptions',
      cancelToken: cancelToken,
      options: Options(
        headers: _headers(connection),
        receiveTimeout: isLoopback
            ? const Duration(seconds: 90)
            : const Duration(seconds: 90),
      ),
      data: form,
    );
    final data = res.data ?? const <String, dynamic>{};
    final rawSegs = (data['segments'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>();
    final conf =
        (data['confidence'] as num?)?.toDouble() ??
        (data['language_probability'] as num?)?.toDouble();
    final reportedModel = data['model']?.toString().trim() ?? '';
    final reportedDevice = data['device']?.toString().trim() ?? '';
    return AnticSttResult(
      text: (data['text']?.toString() ?? '').trim(),
      detectedLanguage: data['language']?.toString(),
      confidence: conf,
      segments: [
        for (final s in rawSegs)
          AnticSttSegment(
            text: (s['text']?.toString() ?? '').trim(),
            startSeconds: (s['start'] as num?)?.toDouble(),
            endSeconds: (s['end'] as num?)?.toDouble(),
          ),
      ],
      providerMetadata: {
        'model': reportedModel.isNotEmpty ? reportedModel : model,
        if (reportedDevice.isNotEmpty) 'device': reportedDevice,
      },
    );
  }

  @override
  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection,
  ) async {
    final base = _cleanBase(connection.endpointUrl);
    final discoveredModels = <String>[];
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '$base/models',
        options: Options(
          headers: _headers(connection),
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      final data = (res.data?['data'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();
      for (final m in data) {
        final id = m['id']?.toString() ?? '';
        if (id.isNotEmpty) discoveredModels.add(id);
      }
    } catch (_) {}

    final voices = connection.kind == SpeechProviderKind.kokoro
        ? const [
            DiscoveredSpeechVoice(id: 'af_heart', name: 'Heart (en-US)'),
            DiscoveredSpeechVoice(id: 'af_bella', name: 'Bella (en-US)'),
            DiscoveredSpeechVoice(id: 'am_adam', name: 'Adam (en-US)'),
            DiscoveredSpeechVoice(id: 'bf_emma', name: 'Emma (en-GB)'),
          ]
        : const [
            DiscoveredSpeechVoice(id: 'alloy', name: 'Alloy'),
            DiscoveredSpeechVoice(id: 'ash', name: 'Ash'),
            DiscoveredSpeechVoice(id: 'coral', name: 'Coral'),
            DiscoveredSpeechVoice(id: 'echo', name: 'Echo'),
            DiscoveredSpeechVoice(id: 'nova', name: 'Nova'),
            DiscoveredSpeechVoice(id: 'onyx', name: 'Onyx'),
            DiscoveredSpeechVoice(id: 'sage', name: 'Sage'),
            DiscoveredSpeechVoice(id: 'shimmer', name: 'Shimmer'),
          ];
    return SpeechCapabilitiesDiscovery(
      voices: connection.kind.supportsTts ? voices : const [],
      models: discoveredModels.isNotEmpty
          ? discoveredModels.take(16).toList()
          : const ['tts-1', 'tts-1-hd', 'whisper-1'],
      audioFormats: const ['mp3', 'wav', 'opus'],
      supportsStreaming: true,
      supportsLanguageDetection: true,
      supportsMultilingual: true,
      supportsSpeed: true,
      discoveryNote: discoveredModels.isNotEmpty
          ? 'Connected — ${discoveredModels.length} model(s) exposed.'
          : 'Using standard ${connection.kind.label} voice catalog.',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 4. DEEPGRAM NATIVE STT & TTS ADAPTER (Authorization: Token + /listen & /speak)
// ─────────────────────────────────────────────────────────────────────────────

class DeepgramSpeechAdapter implements TtsProviderAdapter, SttProviderAdapter {
  DeepgramSpeechAdapter(this._dio);

  final Dio _dio;

  @override
  Future<AnticSttResult> transcribe({
    required SpeechProviderConnection connection,
    required AnticSttRequest request,
    CancelToken? cancelToken,
  }) async {
    final base = _cleanBase(connection.endpointUrl);
    final model = request.model.trim().isNotEmpty ? request.model : 'nova-2';
    final res = await _dio.post<Map<String, dynamic>>(
      '$base/listen',
      cancelToken: cancelToken,
      queryParameters: {
        'model': model,
        'smart_format': 'true',
        if (request.autoDetectLanguage)
          'detect_language': 'true'
        else if (request.language.isNotEmpty)
          'language': request.language,
      },
      options: Options(
        headers: {
          'Authorization': 'Token ${connection.apiKey.trim()}',
          'Content-Type': request.mimeType,
        },
        receiveTimeout: const Duration(seconds: 60),
      ),
      data: Stream.fromIterable([request.audioBytes]),
    );
    final results = res.data?['results'] as Map<String, dynamic>?;
    final channels = results?['channels'] as List<dynamic>? ?? const [];
    final firstCh = channels.firstOrNull as Map<String, dynamic>?;
    final alts = firstCh?['alternatives'] as List<dynamic>? ?? const [];
    final best = alts.firstOrNull as Map<String, dynamic>?;
    return AnticSttResult(
      text: (best?['transcript']?.toString() ?? '').trim(),
      detectedLanguage: firstCh?['detected_language']?.toString(),
      confidence: (best?['confidence'] as num?)?.toDouble(),
      providerMetadata: {'provider': 'deepgram', 'model': model},
    );
  }

  @override
  Future<AnticTtsResult> synthesize({
    required SpeechProviderConnection connection,
    required AnticTtsRequest request,
    CancelToken? cancelToken,
  }) async {
    final base = _cleanBase(connection.endpointUrl);
    final voice = request.voiceId.trim().isNotEmpty
        ? request.voiceId.trim()
        : 'aura-asteria-en';
    final res = await _dio.post<List<int>>(
      '$base/speak',
      cancelToken: cancelToken,
      queryParameters: {'model': voice},
      options: Options(
        responseType: ResponseType.bytes,
        headers: {
          'Authorization': 'Token ${connection.apiKey.trim()}',
          'Content-Type': 'application/json',
        },
        receiveTimeout: const Duration(seconds: 60),
      ),
      data: {'text': request.text},
    );
    return AnticTtsResult(
      audioBytes: Uint8List.fromList(res.data ?? const []),
      audioFormat: 'mp3',
      playbackMetadata: {'provider': 'deepgram', 'voice': voice},
    );
  }

  @override
  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection,
  ) async {
    final base = _cleanBase(connection.endpointUrl);
    // Verify API key against /projects
    await _dio.get<Map<String, dynamic>>(
      '$base/projects',
      options: Options(
        headers: {'Authorization': 'Token ${connection.apiKey.trim()}'},
        receiveTimeout: const Duration(seconds: 12),
      ),
    );
    return const SpeechCapabilitiesDiscovery(
      voices: [
        DiscoveredSpeechVoice(id: 'aura-asteria-en', name: 'Aura Asteria (en)'),
        DiscoveredSpeechVoice(id: 'aura-orion-en', name: 'Aura Orion (en)'),
        DiscoveredSpeechVoice(id: 'aura-luna-en', name: 'Aura Luna (en)'),
      ],
      models: ['nova-2', 'nova-3', 'aura-asteria-en'],
      audioFormats: ['mp3', 'wav'],
      supportsStreaming: true,
      supportsLanguageDetection: true,
      supportsMultilingual: true,
      supportsSpeed: false,
      discoveryNote: 'Deepgram API token verified.',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 5. GOOGLE CLOUD SPEECH ADAPTER (Base64 JSON TTS & STT + /voices discovery)
// ─────────────────────────────────────────────────────────────────────────────

class GoogleCloudSpeechAdapter
    implements TtsProviderAdapter, SttProviderAdapter {
  GoogleCloudSpeechAdapter(this._dio);

  final Dio _dio;

  @override
  Future<AnticTtsResult> synthesize({
    required SpeechProviderConnection connection,
    required AnticTtsRequest request,
    CancelToken? cancelToken,
  }) async {
    final base = _cleanBase(connection.endpointUrl);
    final res = await _dio.post<Map<String, dynamic>>(
      '$base/text:synthesize',
      cancelToken: cancelToken,
      queryParameters: {'key': connection.apiKey.trim()},
      options: Options(
        headers: const {'Content-Type': 'application/json'},
        receiveTimeout: const Duration(seconds: 60),
      ),
      data: {
        'input': {'text': request.text},
        'voice': {
          'languageCode': request.language.isEmpty ? 'en-US' : request.language,
          if (request.voiceId.isNotEmpty) 'name': request.voiceId,
        },
        'audioConfig': {
          'audioEncoding': 'MP3',
          'speakingRate': request.speed.clamp(0.25, 4.0),
          'pitch': ((request.pitch - 1.0) * 10.0).clamp(-20.0, 20.0),
        },
      },
    );
    final b64 = res.data?['audioContent']?.toString() ?? '';
    return AnticTtsResult(
      audioBytes: b64.isEmpty ? Uint8List(0) : base64Decode(b64),
      audioFormat: 'mp3',
      playbackMetadata: {'provider': 'google_cloud'},
    );
  }

  @override
  Future<AnticSttResult> transcribe({
    required SpeechProviderConnection connection,
    required AnticSttRequest request,
    CancelToken? cancelToken,
  }) async {
    final sttBase =
        connection.extraConfig['sttEndpoint']?.toString() ??
        'https://speech.googleapis.com/v1';
    final res = await _dio.post<Map<String, dynamic>>(
      '${_cleanBase(sttBase)}/speech:recognize',
      cancelToken: cancelToken,
      queryParameters: {'key': connection.apiKey.trim()},
      options: Options(
        headers: const {'Content-Type': 'application/json'},
        receiveTimeout: const Duration(seconds: 60),
      ),
      data: {
        'config': {
          'encoding': 'LINEAR16',
          'languageCode': request.language.isEmpty ? 'en-US' : request.language,
        },
        'audio': {'content': base64Encode(request.audioBytes)},
      },
    );
    final results = (res.data?['results'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>();
    final buf = StringBuffer();
    double? conf;
    for (final r in results) {
      final alts = r['alternatives'] as List<dynamic>? ?? const [];
      final best = alts.firstOrNull as Map<String, dynamic>?;
      if (best?['transcript'] != null) {
        buf.write('${best!['transcript']} ');
        conf ??= (best['confidence'] as num?)?.toDouble();
      }
    }
    return AnticSttResult(
      text: buf.toString().trim(),
      confidence: conf,
      providerMetadata: {'provider': 'google_cloud'},
    );
  }

  @override
  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection,
  ) async {
    final base = _cleanBase(connection.endpointUrl);
    final res = await _dio.get<Map<String, dynamic>>(
      '$base/voices',
      queryParameters: {'key': connection.apiKey.trim()},
      options: Options(receiveTimeout: const Duration(seconds: 15)),
    );
    final raw = (res.data?['voices'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>();
    final voices = <DiscoveredSpeechVoice>[];
    final langs = <String>{};
    for (final v in raw.take(60)) {
      final codes = (v['languageCodes'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList();
      langs.addAll(codes);
      voices.add(
        DiscoveredSpeechVoice(
          id: v['name']?.toString() ?? '',
          name: v['name']?.toString() ?? '',
          language: codes.firstOrNull ?? '',
          gender: v['ssmlGender']?.toString() ?? '',
        ),
      );
    }
    return SpeechCapabilitiesDiscovery(
      voices: voices,
      languages: langs.toList()..sort(),
      audioFormats: const ['mp3', 'wav'],
      supportsMultilingual: true,
      supportsSpeed: true,
      supportsPitch: true,
      discoveryNote: '${voices.length} Google Cloud voice(s) discovered.',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 6. AZURE SPEECH ADAPTER (Ocp-Apim-Subscription-Key + SSML XML TTS + WAV STT)
// ─────────────────────────────────────────────────────────────────────────────

class AzureSpeechAdapter implements TtsProviderAdapter, SttProviderAdapter {
  AzureSpeechAdapter(this._dio);

  final Dio _dio;

  @override
  Future<AnticTtsResult> synthesize({
    required SpeechProviderConnection connection,
    required AnticTtsRequest request,
    CancelToken? cancelToken,
  }) async {
    final base = _cleanBase(connection.endpointUrl);
    String escapeXml(String s) => s
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
    final lang = escapeXml(request.language.isEmpty ? 'en-US' : request.language);
    final voice = escapeXml(
      request.voiceId.isEmpty ? 'en-US-JennyNeural' : request.voiceId,
    );
    final ratePct = ((request.speed - 1.0) * 100).round();
    final rateStr = ratePct >= 0 ? '+$ratePct%' : '$ratePct%';
    final escaped = escapeXml(request.text);
    final ssml =
        '<speak version="1.0" xml:lang="$lang">'
        '<voice name="$voice">'
        '<prosody rate="$rateStr">$escaped</prosody>'
        '</voice></speak>';

    final res = await _dio.post<List<int>>(
      '$base/cognitiveservices/v1',
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.bytes,
        headers: {
          'Ocp-Apim-Subscription-Key': connection.apiKey.trim(),
          'Content-Type': 'application/ssml+xml',
          'X-Microsoft-OutputFormat': 'audio-16khz-128kbitrate-mono-mp3',
          'User-Agent': 'ANTIC',
        },
        receiveTimeout: const Duration(seconds: 60),
      ),
      data: ssml,
    );
    return AnticTtsResult(
      audioBytes: Uint8List.fromList(res.data ?? const []),
      audioFormat: 'mp3',
      playbackMetadata: {'provider': 'azure_speech', 'voice': voice},
    );
  }

  @override
  Future<AnticSttResult> transcribe({
    required SpeechProviderConnection connection,
    required AnticSttRequest request,
    CancelToken? cancelToken,
  }) async {
    final sttBase =
        connection.extraConfig['sttEndpoint']?.toString() ??
        _cleanBase(connection.endpointUrl).replaceFirst('.tts.', '.stt.');
    final lang = request.language.isEmpty ? 'en-US' : request.language;
    final res = await _dio.post<Map<String, dynamic>>(
      '$sttBase/speech/recognition/conversation/cognitiveservices/v1',
      cancelToken: cancelToken,
      queryParameters: {'language': lang},
      options: Options(
        headers: {
          'Ocp-Apim-Subscription-Key': connection.apiKey.trim(),
          'Content-Type': 'audio/wav; codecs=audio/pcm; samplerate=16000',
        },
        receiveTimeout: const Duration(seconds: 60),
      ),
      data: Stream.fromIterable([request.audioBytes]),
    );
    return AnticSttResult(
      text: (res.data?['DisplayText']?.toString() ?? '').trim(),
      detectedLanguage: lang,
      providerMetadata: {'provider': 'azure_speech'},
    );
  }

  @override
  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection,
  ) async {
    final base = _cleanBase(connection.endpointUrl);
    final res = await _dio.get<List<dynamic>>(
      '$base/cognitiveservices/voices/list',
      options: Options(
        headers: {'Ocp-Apim-Subscription-Key': connection.apiKey.trim()},
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
    final raw = (res.data ?? const []).whereType<Map<String, dynamic>>();
    final voices = [
      for (final v in raw.take(60))
        DiscoveredSpeechVoice(
          id: v['ShortName']?.toString() ?? '',
          name: v['DisplayName']?.toString() ?? '',
          language: v['Locale']?.toString() ?? '',
          gender: v['Gender']?.toString() ?? '',
        ),
    ];
    return SpeechCapabilitiesDiscovery(
      voices: voices,
      audioFormats: const ['mp3', 'wav'],
      supportsStreaming: true,
      supportsMultilingual: true,
      supportsSpeed: true,
      supportsPitch: true,
      discoveryNote: '${voices.length} Azure Neural voice(s) discovered.',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 7. LOCAL WHISPER.CPP SERVER ADAPTER (POST /inference multipart)
// ─────────────────────────────────────────────────────────────────────────────

class WhisperCppSttAdapter implements SttProviderAdapter {
  WhisperCppSttAdapter(this._dio);

  final Dio _dio;

  @override
  Future<AnticSttResult> transcribe({
    required SpeechProviderConnection connection,
    required AnticSttRequest request,
    CancelToken? cancelToken,
  }) async {
    final base = _cleanBase(connection.endpointUrl);
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(
        request.audioBytes,
        filename: request.fileName,
      ),
      'response_format': 'json',
      if (!request.autoDetectLanguage && request.language.isNotEmpty)
        'language': request.language,
    });
    final res = await _dio.post<Map<String, dynamic>>(
      '$base/inference',
      cancelToken: cancelToken,
      options: Options(receiveTimeout: const Duration(seconds: 90)),
      data: form,
    );
    return AnticSttResult(
      text: (res.data?['text']?.toString() ?? '').trim(),
      detectedLanguage: res.data?['language']?.toString(),
      providerMetadata: {'provider': 'whisper_cpp'},
    );
  }

  @override
  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection,
  ) async {
    final base = _cleanBase(connection.endpointUrl);
    await _dio.get<dynamic>(
      base,
      options: Options(receiveTimeout: const Duration(seconds: 8)),
    );
    return const SpeechCapabilitiesDiscovery(
      audioFormats: ['wav'],
      supportsLanguageDetection: true,
      supportsMultilingual: true,
      discoveryNote: 'whisper.cpp local server reachable.',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 8. LOCAL PIPER HTTP TTS ADAPTER (POST / JSON -> WAV bytes)
// ─────────────────────────────────────────────────────────────────────────────

class PiperHttpTtsAdapter implements TtsProviderAdapter {
  PiperHttpTtsAdapter(this._dio);

  final Dio _dio;

  @override
  Future<AnticTtsResult> synthesize({
    required SpeechProviderConnection connection,
    required AnticTtsRequest request,
    CancelToken? cancelToken,
  }) async {
    final base = _cleanBase(connection.endpointUrl);
    final lengthScale = (1.0 / request.speed.clamp(0.5, 2.0));
    final res = await _dio.post<List<int>>(
      base,
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.bytes,
        headers: const {'Content-Type': 'application/json'},
        receiveTimeout: const Duration(seconds: 60),
      ),
      data: {
        'text': request.text,
        if (request.voiceId.isNotEmpty) 'speaker': request.voiceId,
        'length_scale': lengthScale,
      },
    );
    return AnticTtsResult(
      audioBytes: Uint8List.fromList(res.data ?? const []),
      audioFormat: 'wav',
      playbackMetadata: {'provider': 'piper'},
    );
  }

  @override
  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection,
  ) async {
    final base = _cleanBase(connection.endpointUrl);
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '$base/voices',
        options: Options(receiveTimeout: const Duration(seconds: 8)),
      );
      final raw = res.data?['voices'];
      if (raw is List) {
        final voices = [
          for (final v in raw.whereType<Map>())
            DiscoveredSpeechVoice(
              id: v['id']?.toString() ?? '',
              name: v['name']?.toString() ?? 'Voice',
              language: v['language']?.toString() ?? '',
            ),
        ];
        return SpeechCapabilitiesDiscovery(
          voices: voices,
          audioFormats: const ['wav'],
          supportsSpeed: true,
          supportsMultilingual: true,
          discoveryNote:
              'Local Piper Neural TTS ready (${voices.length} voice(s) installed; additional languages download on demand).',
        );
      }
    } catch (_) {}
    await _dio.get<dynamic>(
      base,
      options: Options(receiveTimeout: const Duration(seconds: 8)),
    );
    return const SpeechCapabilitiesDiscovery(
      audioFormats: ['wav'],
      supportsSpeed: true,
      supportsMultilingual: true,
      discoveryNote: 'Piper local HTTP server reachable.',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 9. ASSEMBLYAI NATIVE STT ADAPTER (/upload + /transcript)
// ─────────────────────────────────────────────────────────────────────────────

class AssemblyAiSttAdapter implements SttProviderAdapter {
  AssemblyAiSttAdapter(this._dio);

  final Dio _dio;

  @override
  Future<AnticSttResult> transcribe({
    required SpeechProviderConnection connection,
    required AnticSttRequest request,
    CancelToken? cancelToken,
  }) async {
    final base = _cleanBase(connection.endpointUrl);
    final key = connection.apiKey.trim();
    final up = await _dio.post<Map<String, dynamic>>(
      '$base/upload',
      cancelToken: cancelToken,
      options: Options(
        headers: {
          'authorization': key,
          'content-type': 'application/octet-stream',
        },
        receiveTimeout: const Duration(seconds: 60),
      ),
      data: Stream.fromIterable([request.audioBytes]),
    );
    final audioUrl = up.data?['upload_url']?.toString() ?? '';
    if (audioUrl.isEmpty) {
      throw Exception('AssemblyAI upload did not return an upload_url.');
    }
    final created = await _dio.post<Map<String, dynamic>>(
      '$base/transcript',
      cancelToken: cancelToken,
      options: Options(
        headers: {'authorization': key, 'content-type': 'application/json'},
      ),
      data: {
        'audio_url': audioUrl,
        if (request.autoDetectLanguage)
          'language_detection': true
        else if (request.language.isNotEmpty)
          'language_code': request.language,
      },
    );
    final id = created.data?['id']?.toString() ?? '';
    var status = created.data?['status']?.toString() ?? '';
    var data = created.data ?? const <String, dynamic>{};
    for (var i = 0; i < 30 && status != 'completed' && status != 'error'; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final poll = await _dio.get<Map<String, dynamic>>(
        '$base/transcript/$id',
        cancelToken: cancelToken,
        options: Options(headers: {'authorization': key}),
      );
      data = poll.data ?? const {};
      status = data['status']?.toString() ?? '';
    }
    if (status == 'error') {
      throw Exception('AssemblyAI transcription error: ${data['error']}');
    }
    if (status != 'completed') {
      throw Exception(
        'AssemblyAI transcription timed out (last status: "$status").',
      );
    }
    return AnticSttResult(
      text: (data['text']?.toString() ?? '').trim(),
      detectedLanguage: data['language_code']?.toString(),
      confidence: (data['confidence'] as num?)?.toDouble(),
      providerMetadata: {'provider': 'assemblyai', 'transcriptId': id},
    );
  }

  @override
  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection,
  ) async {
    final base = _cleanBase(connection.endpointUrl);
    await _dio.get<Map<String, dynamic>>(
      '$base/transcript?limit=1',
      options: Options(
        headers: {'authorization': connection.apiKey.trim()},
        receiveTimeout: const Duration(seconds: 12),
      ),
    );
    return const SpeechCapabilitiesDiscovery(
      audioFormats: ['wav', 'mp3', 'm4a'],
      supportsLanguageDetection: true,
      supportsMultilingual: true,
      discoveryNote: 'AssemblyAI API key verified.',
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 10. PASSE-PARTOUT CUSTOM HTTP SPEECH ADAPTER (ANY TTS / STT ENDPOINT)
// ─────────────────────────────────────────────────────────────────────────────

/// Universal custom HTTP connector for ANY local or cloud TTS/STT API.
/// Configurable via `extraConfig`:
/// - `authHeader`: header name (default `Authorization`)
/// - `authPrefix`: header prefix (default `Bearer `)
/// - `authQueryParam`: optional query parameter name (e.g. `key`)
/// - `ttsPath`: path appended to endpoint (default `/v1/audio/speech`; use `""` for exact URL)
/// - `ttsTextField`: JSON key for input text (default `input`)
/// - `ttsVoiceField`: JSON key for voice (default `voice`)
/// - `ttsModel`: optional model string
/// - `audioFormat`: response format (default `mp3`)
/// - `sttPath`: path appended to endpoint (default `/v1/audio/transcriptions`)
/// - `sttFileField`: multipart file field name (default `file`)
/// - `sttTextField`: response JSON key for transcript (default `text`)
class CustomHttpSpeechAdapter
    implements TtsProviderAdapter, SttProviderAdapter {
  CustomHttpSpeechAdapter(this._dio);

  final Dio _dio;

  Map<String, String> _authHeaders(SpeechProviderConnection c) {
    final key = c.apiKey.trim();
    if (key.isEmpty) return const {};
    final queryParam = c.extraConfig['authQueryParam']?.toString().trim() ?? '';
    if (queryParam.isNotEmpty) return const {};
    final headerName =
        c.extraConfig['authHeader']?.toString().trim().isNotEmpty == true
        ? c.extraConfig['authHeader'].toString().trim()
        : 'Authorization';
    final prefix = c.extraConfig.containsKey('authPrefix')
        ? (c.extraConfig['authPrefix']?.toString() ?? '')
        : 'Bearer ';
    return {headerName: '$prefix$key'};
  }

  Map<String, dynamic> _authQuery(SpeechProviderConnection c) {
    final key = c.apiKey.trim();
    final queryParam = c.extraConfig['authQueryParam']?.toString().trim() ?? '';
    if (key.isEmpty || queryParam.isEmpty) return const {};
    return {queryParam: key};
  }

  String _joinUrl(String base, String path) {
    final b = _cleanBase(base);
    final pth = path.trim();
    if (pth.isEmpty || pth == '/') return b;
    if (pth.startsWith('http://') || pth.startsWith('https://')) return pth;
    return pth.startsWith('/') ? '$b$pth' : '$b/$pth';
  }

  @override
  Future<AnticTtsResult> synthesize({
    required SpeechProviderConnection connection,
    required AnticTtsRequest request,
    CancelToken? cancelToken,
  }) async {
    final cfg = connection.extraConfig;
    final ttsPath = cfg.containsKey('ttsPath')
        ? (cfg['ttsPath']?.toString() ?? '')
        : '/v1/audio/speech';
    final textField =
        cfg['ttsTextField']?.toString().trim().isNotEmpty == true
        ? cfg['ttsTextField'].toString().trim()
        : 'input';
    final voiceField =
        cfg['ttsVoiceField']?.toString().trim().isNotEmpty == true
        ? cfg['ttsVoiceField'].toString().trim()
        : 'voice';
    final fmt =
        cfg['audioFormat']?.toString().trim().isNotEmpty == true
        ? cfg['audioFormat'].toString().trim()
        : (request.audioFormat.isEmpty ? 'mp3' : request.audioFormat);
    final model = request.model.trim().isNotEmpty
        ? request.model.trim()
        : (cfg['ttsModel']?.toString().trim() ?? '');

    final payload = <String, dynamic>{
      textField: request.text,
      if (request.voiceId.trim().isNotEmpty) voiceField: request.voiceId.trim(),
      if (model.isNotEmpty) 'model': model,
      'speed': request.speed.clamp(0.25, 4.0),
    };
    if (cfg['extraBody'] is Map) {
      payload.addAll(Map<String, dynamic>.from(cfg['extraBody'] as Map));
    }

    final res = await _dio.post<List<int>>(
      _joinUrl(connection.endpointUrl, ttsPath),
      queryParameters: _authQuery(connection),
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.bytes,
        headers: {
          ..._authHeaders(connection),
          'Content-Type': 'application/json',
        },
        receiveTimeout: const Duration(seconds: 60),
      ),
      data: payload,
    );
    final costUsd = _extractSpeechResponseCostUsd(res.headers);
    final ctype = (res.headers.value('content-type') ?? '').toLowerCase();
    final detectedFmt = ctype.contains('wav') ? 'wav' : fmt;
    return AnticTtsResult(
      audioBytes: Uint8List.fromList(res.data ?? const []),
      audioFormat: detectedFmt,
      playbackMetadata: {
        'provider': 'custom_http',
        if (model.isNotEmpty) 'model': model,
        'providerReportedCostUsd': ?costUsd,
      },
    );
  }

  @override
  Future<AnticSttResult> transcribe({
    required SpeechProviderConnection connection,
    required AnticSttRequest request,
    CancelToken? cancelToken,
  }) async {
    final cfg = connection.extraConfig;
    final sttPath = cfg.containsKey('sttPath')
        ? (cfg['sttPath']?.toString() ?? '')
        : '/v1/audio/transcriptions';
    final fileField =
        cfg['sttFileField']?.toString().trim().isNotEmpty == true
        ? cfg['sttFileField'].toString().trim()
        : 'file';
    final textKey =
        cfg['sttTextField']?.toString().trim().isNotEmpty == true
        ? cfg['sttTextField'].toString().trim()
        : 'text';
    final model = request.model.trim().isNotEmpty
        ? request.model.trim()
        : (cfg['sttModel']?.toString().trim() ?? '');

    final form = FormData.fromMap({
      fileField: MultipartFile.fromBytes(
        request.audioBytes,
        filename: request.fileName,
      ),
      if (model.isNotEmpty) 'model': model,
      if (!request.autoDetectLanguage && request.language.isNotEmpty)
        'language': request.language,
    });
    final res = await _dio.post<dynamic>(
      _joinUrl(connection.endpointUrl, sttPath),
      queryParameters: _authQuery(connection),
      cancelToken: cancelToken,
      options: Options(
        headers: _authHeaders(connection),
        receiveTimeout: const Duration(seconds: 90),
      ),
      data: form,
    );
    final data = res.data;
    final costUsd = _extractSpeechResponseCostUsd(res.headers, data);
    final text = data is Map
        ? (data[textKey]?.toString() ?? data['text']?.toString() ?? '').trim()
        : (data?.toString() ?? '').trim();
    final lang = data is Map ? data['language']?.toString() : null;
    return AnticSttResult(
      text: text,
      detectedLanguage: lang,
      providerMetadata: {
        'provider': 'custom_http',
        if (model.isNotEmpty) 'model': model,
        'providerReportedCostUsd': ?costUsd,
      },
    );
  }

  @override
  Future<SpeechCapabilitiesDiscovery> discoverCapabilities(
    SpeechProviderConnection connection,
  ) async {
    final base = _cleanBase(connection.endpointUrl);
    final cfg = connection.extraConfig;
    final healthPath = cfg['healthPath']?.toString().trim() ?? '';
    final probeUrl = healthPath.isNotEmpty ? _joinUrl(base, healthPath) : base;
    final res = await _dio.get<dynamic>(
      probeUrl,
      queryParameters: _authQuery(connection),
      options: Options(
        headers: _authHeaders(connection),
        receiveTimeout: const Duration(seconds: 10),
        validateStatus: (s) => s != null && s < 500,
      ),
    );
    return SpeechCapabilitiesDiscovery(
      audioFormats: const ['mp3', 'wav'],
      supportsLanguageDetection: true,
      supportsMultilingual: true,
      supportsSpeed: true,
      discoveryNote:
          'Custom Speech API reachable at $base (HTTP ${res.statusCode}).',
    );
  }
}
