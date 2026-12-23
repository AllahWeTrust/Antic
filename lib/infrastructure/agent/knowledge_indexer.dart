import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// Real local text/markdown/JSON/code file indexer for Agent Knowledge sources.
/// Reads file content safely (capped at 64 KB per file) without moving or
/// modifying original files, and reports real errors for unreadable/binary files.
class KnowledgeIndexer {
  static const _textExts = {
    '.txt',
    '.md',
    '.markdown',
    '.json',
    '.yaml',
    '.yml',
    '.csv',
    '.xml',
    '.html',
    '.dart',
    '.py',
    '.ts',
    '.js',
    '.sql',
    '.toml',
    '.ini',
    '.log',
  };

  static const int _maxBytes = 65536;

  static Future<({bool indexed, String excerpt, String? error})> indexFile(
    String filePath, {
    Uint8List? bytes,
    String? fileName,
  }) async {
    final nameOrPath = (fileName != null && fileName.trim().isNotEmpty)
        ? fileName.trim()
        : filePath;
    final ext = p.extension(nameOrPath).toLowerCase();
    if (!_textExts.contains(ext)) {
      return (
        indexed: false,
        excerpt: '',
        error:
            'Binary/unsupported format ($ext): stored as reference only (text indexing supports .md, .txt, .json, .yaml, .csv, code).',
      );
    }
    if (bytes != null) {
      try {
        final slice = bytes.length > _maxBytes
            ? bytes.sublist(0, _maxBytes)
            : bytes;
        final text = utf8.decode(slice, allowMalformed: true).trim();
        return (indexed: true, excerpt: text, error: null);
      } catch (e) {
        return (indexed: false, excerpt: '', error: 'Failed to decode file: $e');
      }
    }
    if (kIsWeb || filePath.trim().isEmpty) {
      return (
        indexed: false,
        excerpt: '',
        error: 'No file bytes or local path available to index.',
      );
    }
    final file = File(filePath);
    if (!await file.exists()) {
      return (
        indexed: false,
        excerpt: '',
        error: 'File not found at "$filePath".',
      );
    }
    try {
      final readBytes = await file.openRead(0, _maxBytes).fold<List<int>>(
        <int>[],
        (acc, chunk) => acc..addAll(chunk),
      );
      final text = utf8.decode(readBytes, allowMalformed: true).trim();
      return (indexed: true, excerpt: text, error: null);
    } catch (e) {
      return (indexed: false, excerpt: '', error: 'Failed to read file: $e');
    }
  }
}
