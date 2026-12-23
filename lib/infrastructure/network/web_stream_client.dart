import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'web_stream_client_stub.dart'
    if (dart.library.js_interop) 'web_stream_client_web.dart'
    as impl;

class WebFetchStreamResponse {
  const WebFetchStreamResponse({
    required this.statusCode,
    required this.stream,
  });

  final int statusCode;
  final Stream<Uint8List> stream;
}

/// Opens a true incremental HTTP response stream using the browser `fetch()`
/// `ReadableStream` API on Web (instead of `XMLHttpRequest`, which buffers the
/// entire response until completion). Throws [UnsupportedError] on non-Web.
Future<WebFetchStreamResponse> openWebFetchStream({
  required String method,
  required String url,
  required Map<String, String> headers,
  Map<String, dynamic> queryParameters = const {},
  Object? body,
  CancelToken? cancelToken,
}) => impl.openWebFetchStream(
  method: method,
  url: url,
  headers: headers,
  queryParameters: queryParameters,
  body: body,
  cancelToken: cancelToken,
);
