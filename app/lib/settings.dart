import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// What the app remembers, in a file only this app can read.
class Settings {
  Settings._(this._file, this._values);

  final File _file;
  final Map<String, Object?> _values;

  static Settings load(Directory folder) {
    final file = File(p.join(folder.path, 'settings.json'));
    try {
      if (jsonDecode(file.readAsStringSync())
          case final Map<String, Object?> v) {
        return Settings._(file, v);
      }
    } on FileSystemException {
      // First start.
    } on FormatException {
      // Damaged; start again.
    }
    return Settings._(file, {});
  }

  String? get joinCode => _values['join_code'] as String?;
  set joinCode(String? value) => _set('join_code', value);

  String? get modelId => _values['model'] as String?;
  set modelId(String? value) => _set('model', value);

  bool get onlyWhileCharging => _values['only_while_charging'] as bool? ?? true;
  set onlyWhileCharging(bool value) => _set('only_while_charging', value);

  /// The relay for connections over the internet, or null without them.
  Uri? get relay => switch (_values['relay']) {
    final String url => Uri.tryParse(url),
    _ => null,
  };
  set relay(Uri? value) => _set('relay', value?.toString());

  /// The name of the device to chat with, or null for the strongest one.
  String? get chatDevice => _values['chat_device'] as String?;
  set chatDevice(String? value) => _set('chat_device', value);

  /// Whether the chat may look things up on the web, or null as long as the user
  /// has not been asked.
  bool? get webSearch => _values['web_search'] as bool?;
  set webSearch(bool? value) => _set('web_search', value);

  /// Whether to ask once a day if there is a new version of the app.
  bool get lookForUpdates => _values['look_for_updates'] as bool? ?? true;
  set lookForUpdates(bool value) => _set('look_for_updates', value);

  int get jobsDone => _values['jobs_done'] as int? ?? 0;
  set jobsDone(int value) => _set('jobs_done', value);

  void _set(String key, Object? value) {
    _values[key] = value;
    // Renaming is atomic, so a crash cannot leave half a file.
    final next = File('${_file.path}.new')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(_values), flush: true);
    next.renameSync(_file.path);
  }
}
