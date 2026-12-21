import 'dart:io';

import 'package:smolflock/smolflock.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  final page = File('website/index.html').readAsStringSync();

  test('offers one version, and not one that does not exist yet', () {
    final newest =
        (loadYaml(File('pubspec.yaml').readAsStringSync())
                as YamlMap)['version']
            as String;
    final version = {
      for (final m in RegExp(r'download/v([0-9.]+)/').allMatches(page)) m[1]!,
    }.single;
    expect(
      AppRelease(version: version, files: const {}).isNewerThan(newest),
      isFalse,
    );
    for (final file in [
      'SmolFlock-$version.dmg',
      'SmolFlock-$version-Setup.exe',
      'SmolFlock-$version-android.apk',
      'SmolFlock-x86_64.AppImage',
      'SmolFlock-aarch64.AppImage',
    ]) {
      expect(page, contains('/$file"'));
    }
  });

  test('sends Android phones to Google Play', () {
    expect(
      page,
      contains(
        'data-system="android" '
        'href="https://play.google.com/store/apps/details?id=com.silifton.smolflock"',
      ),
    );
  });

  test('loads nothing from anywhere else', () {
    final style = File('website/style.css').readAsStringSync();
    final script = File('website/main.js').readAsStringSync();
    final loaded = [
      for (final m in RegExp(
        r'<(?:img|script|link)[^>]*?(?:src|href)="([^"]+)"',
      ).allMatches(page))
        if (!m[0]!.contains('rel="canonical"')) m[1]!,
      for (final m in RegExp(r'srcset="([^"]+)"').allMatches(page))
        for (final part in m[1]!.split(',')) part.trim().split(' ').first,
      for (final m in RegExp(r'url\("([^"]+)"\)').allMatches(style)) m[1]!,
    ];
    expect(loaded, isNotEmpty);
    for (final path in loaded) {
      expect(path, startsWith('/'), reason: path);
      expect(File('website$path').existsSync(), isTrue, reason: path);
    }
    for (final word in ['fetch(', 'XMLHttpRequest', 'sendBeacon', 'cookie']) {
      expect(script, isNot(contains(word)));
    }
  });
}
