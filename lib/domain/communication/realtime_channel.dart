/// Bidirectional realtime channel (e.g. agent events, streaming tokens).
///
/// Kept transport-agnostic so a workspace runtime can be reached over
/// WebSockets today and other transports later.
abstract interface class RealtimeChannel {
  Stream<Object?> get messages;

  /// Completes when the channel is established; throws if it cannot be.
  Future<void> get ready;

  void send(Object? message);

  Future<void> close();
}

/// Opens realtime channels to a workspace runtime.
abstract interface class RealtimeConnector {
  RealtimeChannel connect(Uri endpoint, {String? accessToken});
}

