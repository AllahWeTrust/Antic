import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../../domain/communication/realtime_channel.dart';

/// WebSocket transport for [RealtimeChannel]. Messages are JSON-encoded.
///
/// Browsers cannot set WebSocket headers, so the access token is passed as
/// the `access_token` query parameter.
class WebSocketRealtimeConnector implements RealtimeConnector {
  const WebSocketRealtimeConnector();

  @override
  RealtimeChannel connect(Uri endpoint, {String? accessToken}) {
    final wsUri = endpoint.replace(
      scheme: endpoint.scheme == 'https' ? 'wss' : 'ws',
      queryParameters: {
        ...endpoint.queryParameters,
        if (accessToken != null && accessToken.isNotEmpty)
          'access_token': accessToken,
      },
    );
    return _WebSocketRealtimeChannel(WebSocketChannel.connect(wsUri));
  }
}

class _WebSocketRealtimeChannel implements RealtimeChannel {
  _WebSocketRealtimeChannel(this._channel);

  final WebSocketChannel _channel;

  @override
  Future<void> get ready => _channel.ready;

  @override
  late final Stream<Object?> messages = _channel.stream
      .map<Object?>((raw) => raw is String ? jsonDecode(raw) : raw)
      .asBroadcastStream();

  @override
  void send(Object? message) => _channel.sink.add(jsonEncode(message));

  @override
  Future<void> close() async => _channel.sink.close();
}

