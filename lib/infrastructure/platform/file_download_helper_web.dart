import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Triggers a native browser file download on Web and returns [filename].
Future<String> saveTextFileDownload({
  required String filename,
  required String content,
  String? preferredDirectory,
}) async {
  final blobCtor = globalContext['Blob'] as JSFunction;
  final opts = JSObject();
  opts['type'] = 'application/json;charset=utf-8'.toJS;
  final blob = blobCtor.callAsConstructor<JSObject>(
    <JSAny>[content.toJS].toJS,
    opts,
  );
  final urlObj = globalContext['URL'] as JSObject;
  final objectUrl =
      urlObj.callMethod<JSString>('createObjectURL'.toJS, blob).toDart;
  final doc = globalContext['document'] as JSObject;
  final anchor =
      doc.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
  anchor['href'] = objectUrl.toJS;
  anchor['download'] = filename.toJS;
  final style = anchor['style'] as JSObject;
  style['display'] = 'none'.toJS;
  final body = doc['body'] as JSObject?;
  body?.callMethod<JSAny?>('appendChild'.toJS, anchor);
  anchor.callMethod<JSAny?>('click'.toJS);
  body?.callMethod<JSAny?>('removeChild'.toJS, anchor);
  Future<void>.delayed(const Duration(seconds: 2), () {
    try {
      urlObj.callMethod<JSAny?>('revokeObjectURL'.toJS, objectUrl.toJS);
    } catch (_) {}
  });
  return filename;
}
