import 'dart:convert';
import 'dart:io';

Future<String?> readLocalFileBase64Safe(
  String filePath, {
  int maxBytes = 8 * 1024 * 1024,
}) async {
  try {
    final f = File(filePath);
    if (!await f.exists()) return null;
    final len = await f.length();
    if (len <= 0 || len > maxBytes) return null;
    return base64Encode(await f.readAsBytes());
  } catch (_) {
    return null;
  }
}
