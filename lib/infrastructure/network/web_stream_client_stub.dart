import 'package:dio/dio.dart';

import 'web_stream_client.dart';

Future<WebFetchStreamResponse> openWebFetchStream({
  required String method,
  required String url,
  required Map<String, String> headers,
  Map<String, dynamic> queryParameters = const {},
  Object? body,
  CancelToken? cancelToken,
}) {
  throw UnsupportedError('openWebFetchStream is only supported on Web.');
}
