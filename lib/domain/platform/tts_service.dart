/// Voice metadata returned by a [TtsService].
class TtsVoice {
  const TtsVoice({
    required this.id,
    required this.name,
    this.locale = '',
  });

  final String id;
  final String name;
  final String locale;
}

enum TtsPlaybackStatus { idle, playing, paused, unsupported, error }

/// Live playback state emitted by [TtsService].
class TtsPlaybackState {
  const TtsPlaybackState({
    this.status = TtsPlaybackStatus.idle,
    this.activeMessageId,
    this.selectedVoiceId,
    this.rate = 1.0,
    this.errorMessage,
  });

  final TtsPlaybackStatus status;
  final String? activeMessageId;
  final String? selectedVoiceId;
  final double rate;
  final String? errorMessage;

  TtsPlaybackState copyWith({
    TtsPlaybackStatus? status,
    String? Function()? activeMessageId,
    String? Function()? selectedVoiceId,
    double? rate,
    String? Function()? errorMessage,
  }) => TtsPlaybackState(
    status: status ?? this.status,
    activeMessageId: activeMessageId != null
        ? activeMessageId()
        : this.activeMessageId,
    selectedVoiceId: selectedVoiceId != null
        ? selectedVoiceId()
        : this.selectedVoiceId,
    rate: rate ?? this.rate,
    errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
  );
}

/// Reusable Text-to-Speech interface decoupled from LLM text-generation providers.
abstract interface class TtsService {
  bool get isSupported;
  TtsPlaybackState get state;
  Stream<TtsPlaybackState> get stateStream;

  Future<List<TtsVoice>> listVoices();
  Future<void> speak({
    required String messageId,
    required String text,
    String? voiceId,
    double rate = 1.0,
  });
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  void dispose();
}
