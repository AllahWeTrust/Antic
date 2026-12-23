import 'package:flutter/foundation.dart';

import '../../domain/platform/tts_service.dart';

/// Non-web stub for browser Web Speech & HTML5 Audio playback.
class WebSpeechBridge {
  const WebSpeechBridge._();

  static bool get isTtsSupported => false;
  static bool get isAudioSupported => false;
  static bool get isSttSupported => false;

  static Future<List<TtsVoice>> listVoices() async => const [];

  static Future<void> speak({
    required String text,
    String voiceId = '',
    double rate = 1.0,
    double pitch = 1.0,
    double volume = 1.0,
    VoidCallback? onDone,
    ValueChanged<String>? onError,
  }) async {
    onError?.call('Browser TTS is only available on Web.');
  }

  static Future<void> pauseTts() async {}
  static Future<void> resumeTts() async {}
  static Future<void> stopTts() async {}

  static Future<void> playAudioBytes({
    required Uint8List bytes,
    required String format,
    VoidCallback? onComplete,
  }) async {
    onComplete?.call();
  }

  static Future<void> stopAudio() async {}

  static Future<void> startLiveStt({
    required String languageHint,
    required ValueChanged<String> onPartial,
    required ValueChanged<String> onFinal,
    required ValueChanged<String> onError,
  }) async {
    onError('Browser STT is only available on Web.');
  }

  static Future<void> stopLiveStt() async {}
}
