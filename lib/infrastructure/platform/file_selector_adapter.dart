import 'package:file_selector/file_selector.dart';

import '../../domain/platform/native_file_picker.dart';

/// Native cross-platform file & folder picker adapter backed by Flutter's
/// official `file_selector` plugin (Windows, macOS, Linux, Android, iOS, Web).
class FileSelectorAdapter implements NativeFilePicker {
  const FileSelectorAdapter();

  @override
  Future<List<PickedFileRef>> pickFiles({
    bool allowMultiple = true,
    List<String>? allowedExtensions,
  }) async {
    final groups = allowedExtensions != null && allowedExtensions.isNotEmpty
        ? [XTypeGroup(label: 'Files', extensions: allowedExtensions)]
        : const <XTypeGroup>[];

    final List<XFile> picked;
    if (allowMultiple) {
      picked = await openFiles(acceptedTypeGroups: groups);
    } else {
      final one = await openFile(acceptedTypeGroups: groups);
      picked = one == null ? const [] : [one];
    }

    final results = <PickedFileRef>[];
    for (final f in picked) {
      int bytes = 0;
      try {
        bytes = await f.length();
      } catch (_) {}
      results.add(
        PickedFileRef(
          name: f.name,
          path: f.path.isNotEmpty ? f.path : f.name,
          sizeBytes: bytes,
        ),
      );
    }
    return results;
  }

  @override
  Future<String?> pickDirectory({String? initialDirectory}) {
    return getDirectoryPath(initialDirectory: initialDirectory);
  }
}
