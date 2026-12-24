import 'dart:typed_data';

/// Cross-platform representation of a file selected via the OS native picker.
class PickedFileRef {
  const PickedFileRef({
    required this.name,
    required this.path,
    required this.sizeBytes,
    this.bytes,
  });

  final String name;
  final String path;
  final int sizeBytes;
  final Uint8List? bytes;

  String get extension {
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return 'File';
    return name.substring(dot + 1).toUpperCase();
  }

  String get formattedSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// Platform-agnostic native file & folder picker contract.
abstract interface class NativeFilePicker {
  /// Opens the OS native file dialog and returns selected files (empty if cancelled).
  Future<List<PickedFileRef>> pickFiles({
    bool allowMultiple = true,
    List<String>? allowedExtensions,
  });

  /// Opens the OS native directory dialog and returns the selected folder path
  /// (null if cancelled or unsupported on the current platform).
  Future<String?> pickDirectory({String? initialDirectory});

  /// Opens the OS native Save As dialog and returns the chosen destination path
  /// (null if cancelled or unsupported on the current platform).
  Future<String?> pickSaveFile({
    required String suggestedName,
    String? initialDirectory,
  });
}
