import 'dart:io';

import 'package:material_ui/material_ui.dart';

Widget? buildLocalFileImageWidget(
  String filePath, {
  BoxFit fit = BoxFit.cover,
}) {
  final file = File(filePath);
  if (!file.existsSync()) return null;
  return Image.file(
    file,
    fit: fit,
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
  );
}
