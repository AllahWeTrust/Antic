import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';

import '../../domain/platform/tts_service.dart';

/// Native browser Web Speech API (`speechSynthesis`, `SpeechRecognition` /
/// `webkitSpeechRecognition`) and HTML5 `Audio` playback bridge for Flutter Web.
class WebSpeechBridge {
  const WebSpeechBridge._();

  static JSObject? _activeAudio;
  static String? _activeAudioUrl;
  static JSObject? _activeRecognition;

  static JSObject? get _synth =>
      globalContext['speechSynthesis'] as JSObject?;

  static JSFunction? get _speechRecCtor =>
      (globalContext['SpeechRecognition'] as JSFunction?) ??
      (globalContext['webkitSpeechRecognition'] as JSFunction?);

  static bool get isTtsSupported => _synth != null;
  static bool get isAudioSupported => globalContext['Audio'] != null;
  static bool get isSttSupported => _speechRecCtor != null;

  static Future<List<TtsVoice>> listVoices() async {
    final synth = _synth;
    if (synth == null) return const [];
    List<TtsVoice> read() {
      final raw = synth.callMethod<JSObject?>('getVoices'.toJS);
      if (raw == null) return const [];
      final len = (raw['length'] as JSNumber?)?.toDartInt ?? 0;
      final out = <TtsVoice>[];
      for (var i = 0; i < len; i++) {
        final v = raw.getProperty<JSObject?>(i.toJS);
        if (v == null) continue;
        final name = (v['name'] as JSString?)?.toDart.trim() ?? '';
        final lang = (v['lang'] as JSString?)?.toDart.trim() ?? '';
        if (name.isEmpty) continue;
        out.add(TtsVoice(id: name, name: name, locale: lang));
      }
      return out;
    }

    var voices = read();
    if (voices.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      voices = read();
    }
    return voices;
  }

  static Future<void> speak({
    required String text,
    String voiceId = '',
    double rate = 1.0,
    double pitch = 1.0,
    double volume = 1.0,
    VoidCallback? onDone,
    ValueChanged<String>? onError,
  }) async {
    final synth = _synth;
    final utterCtor = globalContext['SpeechSynthesisUtterance'] as JSFunction?;
    if (synth == null || utterCtor == null) {
      onError?.call('Browser speechSynthesis is unavailable.');
      return;
    }
    try {
      synth.callMethod('cancel'.toJS);
      final utter = utterCtor.callAsConstructor<JSObject>(text.toJS);
      utter['rate'] = rate.clamp(0.5, 2.0).toJS;
      utter['pitch'] = pitch.clamp(0.5, 2.0).toJS;
      utter['volume'] = volume.clamp(0.0, 1.0).toJS;

      if (voiceId.trim().isNotEmpty) {
        final rawVoices = synth.callMethod<JSObject?>('getVoices'.toJS);
        final len = (rawVoices?['length'] as JSNumber?)?.toDartInt ?? 0;
        for (var i = 0; i < len; i++) {
          final v = rawVoices?.getProperty<JSObject?>(i.toJS);
          final name = (v?['name'] as JSString?)?.toDart ?? '';
          if (name.toLowerCase() == voiceId.trim().toLowerCase() ||
              name.toLowerCase().contains(voiceId.trim().toLowerCase())) {
            utter['voice'] = v;
            break;
          }
        }
      }

      utter['onend'] = (([JSAny? _]) {
        onDone?.call();
      }).toJS;
      utter['onerror'] = (([JSAny? ev]) {
        final obj = ev as JSObject?;
        final err = (obj?['error'] as JSString?)?.toDart ?? '';
        if (err == 'canceled' || err == 'interrupted') {
          onDone?.call();
        } else {
          onError?.call(
            err.isEmpty ? 'Browser TTS playback error.' : 'Browser TTS: $err',
          );
        }
      }).toJS;
      synth.callMethod('speak'.toJS, utter);
    } catch (e) {
      onError?.call('Browser TTS failed: $e');
    }
  }

  static Future<void> pauseTts() async {
    try {
      _synth?.callMethod('pause'.toJS);
    } catch (_) {}
  }

  static Future<void> resumeTts() async {
    try {
      _synth?.callMethod('resume'.toJS);
    } catch (_) {}
  }

  static Future<void> stopTts() async {
    try {
      _synth?.callMethod('cancel'.toJS);
    } catch (_) {}
  }

  static Future<void> playAudioBytes({
    required Uint8List bytes,
    required String format,
    VoidCallback? onComplete,
  }) async {
    await stopAudio();
    if (bytes.isEmpty) {
      onComplete?.call();
      return;
    }
    try {
      final mime = format.toLowerCase().contains('wav')
          ? 'audio/wav'
          : 'audio/mpeg';
      final blobCtor = globalContext['Blob'] as JSFunction;
      final urlObj = globalContext['URL'] as JSObject;
      final audioCtor = globalContext['Audio'] as JSFunction;

      final parts = JSArray<JSAny?>();
      parts.callMethod('push'.toJS, bytes.toJS);
      final opts = JSObject();
      opts['type'] = mime.toJS;
      final blob = blobCtor.callAsConstructor<JSObject>(parts, opts);
      final blobUrl = urlObj.callMethod<JSString>('createObjectURL'.toJS, blob);
      final urlStr = blobUrl.toDart;

      final audio = audioCtor.callAsConstructor<JSObject>(blobUrl);
      _activeAudio = audio;
      _activeAudioUrl = urlStr;

      void finish() {
        if (_activeAudio == audio) {
          _activeAudio = null;
        }
        if (_activeAudioUrl == urlStr) {
          _activeAudioUrl = null;
        }
        try {
          urlObj.callMethod('revokeObjectURL'.toJS, urlStr.toJS);
        } catch (_) {}
        onComplete?.call();
      }

      audio['onended'] = (([JSAny? _]) => finish()).toJS;
      audio['onerror'] = (([JSAny? _]) => finish()).toJS;
      audio.callMethod('play'.toJS);
    } catch (_) {
      onComplete?.call();
    }
  }

  static Future<void> stopAudio() async {
    final audio = _activeAudio;
    final urlStr = _activeAudioUrl;
    _activeAudio = null;
    _activeAudioUrl = null;
    if (audio != null) {
      try {
        audio.callMethod('pause'.toJS);
        audio['currentTime'] = 0.toJS;
      } catch (_) {}
    }
    if (urlStr != null) {
      try {
        final urlObj = globalContext['URL'] as JSObject?;
        urlObj?.callMethod('revokeObjectURL'.toJS, urlStr.toJS);
      } catch (_) {}
    }
  }

  static Future<void> startLiveStt({
    required String languageHint,
    required ValueChanged<String> onPartial,
    required ValueChanged<String> onFinal,
    required ValueChanged<String> onError,
  }) async {
    await stopLiveStt();
    final ctor = _speechRecCtor;
    if (ctor == null) {
      onError(
        'Live browser Speech-to-Text is not supported in this browser. Use Chrome or Edge, or configure a Cloud STT provider (OpenAI / Deepgram).',
      );
      return;
    }
    try {
      final rec = ctor.callAsConstructor<JSObject>();
      rec['continuous'] = true.toJS;
      rec['interimResults'] = true.toJS;
      if (languageHint.trim().isNotEmpty) {
        rec['lang'] = languageHint.trim().toJS;
      }
      rec['onresult'] = (([JSAny? ev]) {
        final e = ev as JSObject?;
        final results = e?['results'] as JSObject?;
        if (results == null) return;
        final resultIndex = (e?['resultIndex'] as JSNumber?)?.toDartInt ?? 0;
        final len = (results['length'] as JSNumber?)?.toDartInt ?? 0;
        final partialBuf = StringBuffer();
        for (var i = resultIndex; i < len; i++) {
          final res = results.getProperty<JSObject?>(i.toJS);
          if (res == null) continue;
          final isFinal = (res['isFinal'] as JSBoolean?)?.toDart ?? false;
          final alt = res.getProperty<JSObject?>(0.toJS);
          final transcript =
              (alt?['transcript'] as JSString?)?.toDart.trim() ?? '';
          if (transcript.isEmpty) continue;
          if (isFinal) {
            onFinal(transcript);
          } else {
            if (partialBuf.isNotEmpty) partialBuf.write(' ');
            partialBuf.write(transcript);
          }
        }
        onPartial(partialBuf.toString());
      }).toJS;
      rec['onerror'] = (([JSAny? ev]) {
        final obj = ev as JSObject?;
        final err = (obj?['error'] as JSString?)?.toDart ?? 'unknown';
        if (err == 'aborted' || err == 'no-speech') return;
        onError('Browser microphone/STT error: $err');
      }).toJS;
      // Chrome/Edge continuous SpeechRecognition still auto-stops after
      // extended silence; seamlessly restart while the session remains active
      // (so hands-free voice mode stays listening during thinking/speaking).
      rec['onend'] = (([JSAny? _]) {
        if (_activeRecognition == rec) {
          Future<void>.delayed(const Duration(milliseconds: 160), () {
            if (_activeRecognition == rec) {
              try {
                rec.callMethod('start'.toJS);
              } catch (_) {}
            }
          });
        }
      }).toJS;
      _activeRecognition = rec;
      rec.callMethod('start'.toJS);
    } catch (e) {
      onError('Failed to start browser speech recognition: $e');
    }
  }

  static Future<void> stopLiveStt() async {
    final rec = _activeRecognition;
    _activeRecognition = null;
    if (rec != null) {
      try {
        rec.callMethod('stop'.toJS);
      } catch (_) {}
    }
  }
}
