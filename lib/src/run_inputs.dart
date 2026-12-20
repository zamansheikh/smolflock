import 'dart:io';

import 'package:path/path.dart' as p;

/// Reads the inputs for `smolflock run`, by path.
///
/// A file is read as it is, whatever its name. A folder stands for the
/// `.txt` and `.md` files in it, sorted by name; with [recursive] the
/// folders inside it are read too. A folder with no such files throws a
/// [FormatException] saying so, instead of quietly doing nothing.
Future<Map<String, String>> readRunInputs(
  List<String> paths, {
  bool recursive = false,
}) async {
  final inputs = <String, String>{};
  for (final path in paths) {
    if (await FileSystemEntity.isDirectory(path)) {
      final files = <String>[];
      await for (final entity in Directory(path).list(recursive: recursive)) {
        if (entity is File && _isTextFile(entity.path)) {
          files.add(entity.path);
        }
      }
      if (files.isEmpty) {
        throw FormatException(
          'No .txt or .md files in folder "$path"'
          '${recursive ? '' : ' (use --recursive to look in the folders inside it)'}.',
        );
      }
      files.sort((a, b) {
        final byName = p.basename(a).compareTo(p.basename(b));
        return byName != 0 ? byName : a.compareTo(b);
      });
      for (final file in files) {
        inputs[file] = await File(file).readAsString();
      }
    } else {
      inputs[path] = await File(path).readAsString();
    }
  }
  return inputs;
}

bool _isTextFile(String path) {
  final extension = p.extension(path).toLowerCase();
  return extension == '.txt' || extension == '.md';
}
