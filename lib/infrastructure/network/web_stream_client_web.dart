import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'web_stream_client.dart';

Future<WebFetchStreamResponse> openWebFetchStream({
  required String method,
  required String url,
  required Map<String, String> headers,
  Map<String, dynamic> queryParameters = const {},
  Object? body,
  CancelToken? cancelToken,
}) async {
  var targetUri = Uri.parse(url);
  if (queryParameters.isNotEmpty) {
    targetUri = targetUri.replace(
      queryParameters: {
        ...targetUri.queryParameters,
        for (final e in queryParameters.entries) e.key: '${e.value}',
      },
    );
  }

  final abortCtor = globalContext['AbortController'] as JSFunction?;
  final abortCtrl = abortCtor?.callAsConstructor<JSObject>();
  if (cancelToken != null && abortCtrl != null) {
    if (cancelToken.isCancelled) {
      abortCtrl.callMethod('abort'.toJS);
    } else {
      unawaited(
        cancelToken.whenCancel.then((_) {
          try {
            abortCtrl.callMethod('abort'.toJS);
          } catch (_) {}
        }),
      );
    }
  }

  final jsHeaders = JSObject();
  headers.forEach((k, v) {
    jsHeaders[k] = v.toJS;
  });

  final init = JSObject();
  init['method'] = method.toUpperCase().toJS;
  init['headers'] = jsHeaders;
  init['credentials'] = 'same-origin'.toJS;
  init['cache'] = 'no-store'.toJS;
  if (abortCtrl != null) {
    init['signal'] = abortCtrl['signal'];
  }
  if (body != null && method.toUpperCase() != 'GET') {
    final encoded = body is String ? body : jsonEncode(body);
    init['body'] = encoded.toJS;
  }

  final promise = globalContext.callMethod<JSPromise<JSObject>>(
    'fetch'.toJS,
    targetUri.toString().toJS,
    init,
  );
  final resp = await promise.toDart;
  final status = (resp['status'] as JSNumber?)?.toDartInt ?? 0;
  final ok = (resp['ok'] as JSBoolean?)?.toDart ?? (status >= 200 && status < 300);
  if (!ok) {
    var errBody = '';
    try {
      final textPromise = resp.callMethod<JSPromise<JSString>>('text'.toJS);
      errBody = (await textPromise.toDart).toDart;
    } catch (_) {}
    throw Exception(
      'HTTP $status from ${targetUri.host}: ${errBody.isNotEmpty ? errBody : 'Request failed'}',
    );
  }

  final respBody = resp['body'] as JSObject?;
  if (respBody == null) {
    return WebFetchStreamResponse(
      statusCode: status,
      stream: const Stream<Uint8List>.empty(),
    );
  }

  final reader = respBody.callMethod<JSObject>('getReader'.toJS);
  var streamCancelled = false;
  var streamFinished = false;
  late final StreamController<Uint8List> controller;
  controller = StreamController<Uint8List>(
    onCancel: () {
      streamCancelled = true;
      if (streamFinished) return;
      try {
        final p = reader.callMethod<JSPromise<JSAny?>>('cancel'.toJS);
        unawaited(p.toDart.catchError((_) => null));
      } catch (_) {}
      try {
        abortCtrl?.callMethod('abort'.toJS);
      } catch (_) {}
    },
  );

  unawaited(() async {
    try {
      while (true) {
        if (streamCancelled || cancelToken?.isCancelled == true) {
          if (!streamFinished) {
            try {
              final p = reader.callMethod<JSPromise<JSAny?>>('cancel'.toJS);
              unawaited(p.toDart.catchError((_) => null));
            } catch (_) {}
          }
          break;
        }
        final readPromise = reader.callMethod<JSPromise<JSObject>>('read'.toJS);
        final chunkObj = await readPromise.toDart;
        final done = (chunkObj['done'] as JSBoolean?)?.toDart ?? false;
        if (done) break;
        final value = chunkObj['value'];
        if (value != null && !value.isUndefinedOrNull) {
          final bytes = (value as JSUint8Array).toDart;
          if (bytes.isNotEmpty && !controller.isClosed) {
            controller.add(bytes);
          }
        }
      }
    } catch (e, st) {
      if (!streamCancelled &&
          cancelToken?.isCancelled != true &&
          !controller.isClosed) {
        controller.addError(e, st);
      }
    } finally {
      streamFinished = true;
      try {
        reader.callMethod('releaseLock'.toJS);
      } catch (_) {}
      if (!controller.isClosed) {
        await controller.close();
      }
    }
  }());

  return WebFetchStreamResponse(
    statusCode: status,
    stream: controller.stream,
  );
}
