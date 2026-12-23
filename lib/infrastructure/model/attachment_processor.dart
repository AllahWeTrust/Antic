import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../domain/model/interaction_contract.dart';
import '../../domain/model/model_entities.dart';

/// Validates, extracts text from, and encodes Model Playground attachments
/// (images, documents, and audio) into actual model request content parts.
class AttachmentProcessor {
  const AttachmentProcessor._();

  static const _uuid = Uuid();
  static const int maxFileSizeBytes = 25 * 1024 * 1024; // 25 MB
  static const int maxExtractedChars = 24000;

  static const Set<String> imageExts = {'png', 'jpg', 'jpeg', 'webp'};
  static const Set<String> documentExts = {
    'pdf',
    'txt',
    'md',
    'markdown',
    'docx',
    'json',
    'csv',
    'yaml',
    'yml',
    'xml',
    'html',
    'log',
  };
  static const Set<String> audioExts = {'mp3', 'wav', 'm4a', 'ogg', 'flac'};

  static List<String> get allAllowedExtensions => [
    ...imageExts,
    ...documentExts,
    ...audioExts,
  ];

  static String mimeTypeForExtension(String ext) => switch (ext) {
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'webp' => 'image/webp',
    'pdf' => 'application/pdf',
    'docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'md' || 'markdown' => 'text/markdown',
    'json' => 'application/json',
    'csv' => 'text/csv',
    'mp3' => 'audio/mpeg',
    'wav' => 'audio/wav',
    'm4a' => 'audio/mp4',
    'ogg' => 'audio/ogg',
    'flac' => 'audio/flac',
    _ => 'text/plain',
  };

  /// Validates and processes a file on disk (or in-memory [bytes] on Web)
  /// into a [PlaygroundAttachment].
  /// Throws a descriptive [Exception] if the file type or size is unsupported.
  static Future<PlaygroundAttachment> processFile({
    required String filePath,
    String? fileName,
    Uint8List? bytes,
  }) async {
    final name = (fileName != null && fileName.trim().isNotEmpty)
        ? fileName.trim()
        : p.basename(filePath);
    final ext = p.extension(name).replaceFirst('.', '').toLowerCase();

    int fileSize;
    File? diskFile;
    if (bytes != null) {
      fileSize = bytes.length;
    } else {
      if (kIsWeb || filePath.trim().isEmpty) {
        throw Exception('Attachment "$name" has no readable bytes or path.');
      }
      diskFile = File(filePath);
      if (!await diskFile.exists()) {
        throw Exception('Attachment file does not exist: "$filePath".');
      }
      fileSize = (await diskFile.stat()).size;
    }

    if (fileSize <= 0) {
      throw Exception('Attachment "$name" is empty (0 bytes).');
    }
    if (fileSize > maxFileSizeBytes) {
      throw Exception(
        'Attachment "$name" exceeds the 25 MB limit (${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB).',
      );
    }

    final PlaygroundAttachmentKind kind;
    if (imageExts.contains(ext)) {
      kind = PlaygroundAttachmentKind.image;
    } else if (documentExts.contains(ext)) {
      kind = PlaygroundAttachmentKind.document;
    } else if (audioExts.contains(ext)) {
      kind = PlaygroundAttachmentKind.audio;
    } else {
      throw Exception(
        'Unsupported file type ".$ext" for "$name". Supported: PNG, JPG, WEBP, PDF, TXT, MD, DOCX, JSON, CSV, MP3, WAV, M4A.',
      );
    }

    final mime = mimeTypeForExtension(ext);
    var extracted = '';
    if (kind == PlaygroundAttachmentKind.document) {
      extracted = bytes != null
          ? extractDocumentTextFromBytes(bytes, name, ext)
          : await extractDocumentText(diskFile!, ext);
    }
    var storedPath = filePath;
    if (kind == PlaygroundAttachmentKind.image &&
        bytes != null &&
        (kIsWeb || storedPath.trim().isEmpty)) {
      storedPath = 'data:$mime;base64,${base64Encode(bytes)}';
    }

    return PlaygroundAttachment(
      id: _uuid.v4(),
      name: name,
      path: storedPath,
      mimeType: mime,
      kind: kind,
      sizeBytes: fileSize,
      extractedText: extracted,
    );
  }

  /// Extracts readable text from in-memory bytes (Web & Desktop).
  static String extractDocumentTextFromBytes(
    Uint8List bytes,
    String fileName,
    String ext,
  ) {
    try {
      if (ext == 'docx') {
        final xml = _extractDocxDocumentXml(bytes);
        if (xml.isEmpty) {
          return '[DOCX file "$fileName" contained no extractable text.]';
        }
        final plain = xml
            .replaceAll(RegExp(r'</w:p>'), '\n')
            .replaceAll(RegExp(r'<[^>]+>'), '')
            .replaceAll('&amp;', '&')
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll('&quot;', '"')
            .replaceAll(RegExp(r'\n{3,}'), '\n\n')
            .trim();
        return _truncate(plain);
      }
      if (ext == 'pdf') {
        final extracted = _extractBasicPdfText(bytes);
        if (extracted.isEmpty) {
          return '[PDF "$fileName" has no extractable text layer (may be scanned or compressed stream).]';
        }
        return _truncate(extracted);
      }
      final text = utf8.decode(bytes, allowMalformed: true).trim();
      return _truncate(text);
    } catch (e) {
      return '[Failed to extract text from "$fileName": $e]';
    }
  }

  /// Extracts readable text from supported document formats on disk.
  static Future<String> extractDocumentText(File file, String ext) async {
    try {
      final bytes = await file.readAsBytes();
      return extractDocumentTextFromBytes(bytes, p.basename(file.path), ext);
    } catch (e) {
      return '[Failed to extract text from "${p.basename(file.path)}": $e]';
    }
  }

  /// Converts persisted [PlaygroundAttachment]s into actual outgoing
  /// [AnticContentPart]s (base64 images + extracted document text).
  static Future<List<AnticContentPart>> buildContentParts({
    required String promptText,
    required List<PlaygroundAttachment> attachments,
  }) async {
    final parts = <AnticContentPart>[];
    final textBuf = StringBuffer();

    for (final a in attachments) {
      if (a.kind == PlaygroundAttachmentKind.document) {
        var docText = a.extractedText;
        if (!kIsWeb && docText.isEmpty && a.path.isNotEmpty) {
          final f = File(a.path);
          if (await f.exists()) {
            final ext = p.extension(a.name).replaceFirst('.', '').toLowerCase();
            docText = await extractDocumentText(f, ext);
          }
        }
        if (docText.isNotEmpty) {
          textBuf.writeln('--- Attached Document: ${a.name} ---');
          textBuf.writeln(docText);
          textBuf.writeln('--- End of ${a.name} ---\n');
        }
      }
    }

    if (promptText.trim().isNotEmpty) {
      textBuf.write(promptText.trim());
    }
    if (textBuf.isNotEmpty) {
      parts.add(AnticContentPart.text(textBuf.toString()));
    }

    for (final a in attachments) {
      if (a.kind == PlaygroundAttachmentKind.image && a.path.isNotEmpty) {
        if (a.path.startsWith('data:')) {
          final comma = a.path.indexOf(',');
          if (comma > 0) {
            final b64 = a.path.substring(comma + 1);
            parts.add(
              AnticContentPart.imageBase64(b64, mimeType: a.mimeType),
            );
          }
          continue;
        }
        if (!kIsWeb) {
          final f = File(a.path);
          if (await f.exists()) {
            final bytes = await f.readAsBytes();
            parts.add(
              AnticContentPart.imageBase64(
                base64Encode(bytes),
                mimeType: a.mimeType,
              ),
            );
          }
        }
      }
    }

    return parts;
  }

  static String _truncate(String s) => s.length > maxExtractedChars
      ? '${s.substring(0, maxExtractedChars)}\n…[truncated at $maxExtractedChars chars]'
      : s;

  /// Pure-Dart ZIP local-file-header extractor for `word/document.xml` in DOCX.
  static String _extractDocxDocumentXml(Uint8List bytes) {
    final bd = ByteData.sublistView(bytes);
    var offset = 0;
    while (offset + 30 <= bytes.length) {
      // ZIP local file header signature: 0x04034b50
      if (bd.getUint32(offset, Endian.little) != 0x04034b50) break;
      final method = bd.getUint16(offset + 8, Endian.little);
      final compSize = bd.getUint32(offset + 18, Endian.little);
      final nameLen = bd.getUint16(offset + 26, Endian.little);
      final extraLen = bd.getUint16(offset + 28, Endian.little);
      final nameStart = offset + 30;
      final dataStart = nameStart + nameLen + extraLen;
      if (dataStart > bytes.length) break;
      final entryName = utf8.decode(
        bytes.sublist(nameStart, nameStart + nameLen),
        allowMalformed: true,
      );
      if (entryName == 'word/document.xml' &&
          compSize > 0 &&
          dataStart + compSize <= bytes.length) {
        final raw = bytes.sublist(dataStart, dataStart + compSize);
        if (method == 0) {
          return utf8.decode(raw, allowMalformed: true);
        } else if (method == 8) {
          final inflated = ZLibDecoder(raw: true).convert(raw);
          return utf8.decode(inflated, allowMalformed: true);
        }
      }
      if (compSize == 0) break;
      offset = dataStart + compSize;
    }
    return '';
  }

  /// Extracts readable text strings from uncompressed PDF text operators.
  static String _extractBasicPdfText(Uint8List bytes) {
    final latin = latin1.decode(bytes, allowInvalid: true);
    final matches = RegExp(r'\(([^()\\]{2,200})\)\s*Tj').allMatches(latin);
    final buf = StringBuffer();
    for (final m in matches) {
      final chunk = m.group(1)?.trim() ?? '';
      if (chunk.isNotEmpty) {
        buf.write(chunk);
        buf.write(' ');
      }
    }
    return buf.toString().trim();
  }
}
