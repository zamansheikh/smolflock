import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// The fields of a YAML file that a person wrote, with errors they understand.
class YamlFields {
  YamlFields._(this._yaml, this._file);

  final YamlMap _yaml;
  final String _file;

  /// Reads [source], which people know as [file]. Only the [known] fields may be
  /// in it, so a typo does not go unnoticed.
  static YamlFields parse(String source, String file, Set<String> known) {
    final YamlMap yaml;
    try {
      final Object? loaded = loadYaml(source);
      if (loaded is! YamlMap) {
        throw FormatException('$file must contain fields.');
      }
      yaml = loaded;
    } on YamlException catch (e) {
      throw FormatException('$file is not valid YAML: ${e.message}');
    }
    for (final field in yaml.keys) {
      if (!known.contains(field)) {
        throw FormatException(
          'Unknown field "$field". Known fields: ${known.join(', ')}.',
        );
      }
    }
    return YamlFields._(yaml, file);
  }

  T? read<T extends Object>(String field) => switch (_yaml[field]) {
    null => null,
    final T value => value,
    final other => throw FormatException(
      '"$field" has the wrong kind of value: $other',
    ),
  };

  T need<T extends Object>(String field) =>
      read<T>(field) ?? (throw FormatException('$_file needs "$field".'));

  /// The name, which is also the name of the folder.
  String name() {
    final name = need<String>('name');
    if (!isPlainName(name)) {
      throw FormatException(
        '"$name" is not a valid name: use a-z, 0-9 and dashes.',
      );
    }
    return name;
  }
}

/// Whether [name] only has the characters that work in any folder and command.
bool isPlainName(String name) => RegExp(r'^[a-z][a-z0-9.-]*$').hasMatch(name);

/// Replaces `{{name}}` in [template] by its value, in one pass, so that text
/// inside a value is never treated as a placeholder.
///
/// [missing] is called for a name without a value.
String fillTemplate(
  String template,
  Map<String, String> values, {
  required Never Function(String name) missing,
}) => template.replaceAllMapped(
  RegExp(r'\{\{(\w+)\}\}'),
  (m) => values[m[1]] ?? missing(m[1]!),
);

/// Things described in folders that each contain one YAML file.
class YamlLibrary<T> {
  YamlLibrary(
    this.directories, {
    required this.what,
    required T Function(String source) parse,
    required String Function(T item) nameOf,
  }) : _parse = parse,
       _nameOf = nameOf;

  /// Searched in order; the first one with a name wins.
  final List<Directory> directories;

  /// What is in here, such as `skill`. Its file is called `skill.yaml`.
  final String what;
  final T Function(String source) _parse;
  final String Function(T item) _nameOf;

  /// Everything there is, sorted by name.
  List<T> all() {
    final items = <String, T>{};
    for (final directory in directories) {
      if (!directory.existsSync()) continue;
      for (final folder in directory.listSync().whereType<Directory>()) {
        final file = File(p.join(folder.path, '$what.yaml'));
        if (!file.existsSync()) continue;
        final T item;
        try {
          item = _parse(file.readAsStringSync());
        } on FormatException catch (e) {
          throw FormatException('${file.path}: ${e.message}');
        }
        final name = _nameOf(item);
        if (name != p.basename(folder.path)) {
          throw FormatException(
            '${file.path}: the folder must be named "$name".',
          );
        }
        items.putIfAbsent(name, () => item);
      }
    }
    return [for (final name in items.keys.toList()..sort()) items[name] as T];
  }

  T find(String name) {
    final items = all();
    if (items.isEmpty) {
      throw FormatException(
        'No ${what}s found. Looked in:\n'
        '${directories.map((d) => '  ${d.path}').join('\n')}',
      );
    }
    return items.where((item) => _nameOf(item) == name).firstOrNull ??
        (throw FormatException(
          'There is no $what "$name". '
          'Available: ${items.map(_nameOf).join(', ')}.',
        ));
  }
}
