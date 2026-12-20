// Announces a release to the installed apps. Run it on the computer that has the
// key, with the files of the release in one folder:
//
//   dart run tools/sign_release.dart <folder> <file with the key>
//
// It writes update.json for all systems and appcast.xml for the Mac into the
// folder. Both belong next to the downloads. See docs/releasing.md.
//
// Apps that you build from a copy of this project need a key of your own:
//
//   dart run tools/sign_release.dart new-key <file>
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;
import 'package:smolflock/smolflock.dart';
import 'package:yaml/yaml.dart';

Future<void> main(List<String> arguments) async {
  final [folder, keyFile, ...rest] = arguments;
  if (folder == 'new-key') return _newKey(File(keyFile));
  // Only for trying out an update: where the files are, and as which version.
  final isTest = rest.isNotEmpty;

  final pubspec = loadYaml(File('app/pubspec.yaml').readAsStringSync()) as Map;
  final [version, build] = (isTest ? rest[1] : '${pubspec['version']}').split(
    '+',
  );
  final page = isTest
      ? rest[0]
      : 'https://github.com/zamansheikh/smolflock/releases/download/v$version';

  final secret = loadYaml(File(keyFile).readAsStringSync()) as Map;
  final key = await Ed25519().newKeyPairFromSeed(
    base64.decode('${secret['private_key']}'),
  );
  final public = base64.encode((await key.extractPublicKey()).bytes);
  if (!isTest && public != AppRelease.usualKey) {
    _stop('The apps do not accept this key.');
  }

  final names = {
    'macos': 'SmolFlock-$version.dmg',
    'windows': 'SmolFlock-$version-Setup.exe',
    'android': 'SmolFlock-$version-android.apk',
    'linux-x64': 'SmolFlock-x86_64.AppImage',
    'linux-arm64': 'SmolFlock-aarch64.AppImage',
  };
  final files = <String, ReleaseFile>{};
  for (final MapEntry(key: system, value: name) in names.entries) {
    final file = File(p.join(folder, name));
    if (!file.existsSync()) {
      if (!isTest) _stop('$name is missing in $folder.');
      continue;
    }
    final hash = await Sha256().hash(file.readAsBytesSync());
    files[system] = ReleaseFile(
      url: '$page/$name',
      bytes: file.lengthSync(),
      sha256: hash.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
    );
  }

  final news = _news(File('CHANGELOG.md').readAsStringSync(), version);
  if (news.isEmpty && !isTest) _stop('CHANGELOG.md says nothing of $version.');
  final release = AppRelease(
    version: version,
    news: news.isEmpty ? ['Only a test.'] : news,
    files: files,
  );
  final sealed = await release.seal(key);
  await AppRelease.open(sealed, key: public);
  File(p.join(folder, 'update.json')).writeAsStringSync(sealed);

  if (files['macos'] case final mac?) {
    final disk = File(p.join(folder, names['macos'])).readAsBytesSync();
    final signature = await Ed25519().sign(disk, keyPair: key);
    File(p.join(folder, 'appcast.xml')).writeAsStringSync('''
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>SmolFlock</title>
    <item>
      <title>$version</title>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <enclosure url="${mac.url}" length="${mac.bytes}" type="application/octet-stream" sparkle:edSignature="${base64.encode(signature.bytes)}"/>
    </item>
  </channel>
</rss>
''');
  }
  stdout.writeln('SmolFlock $version for ${files.keys.join(', ')}');
  for (final line in release.news) {
    stdout.writeln('- $line');
  }
}

Future<void> _newKey(File file) async {
  if (file.existsSync()) _stop('${file.path} exists already.');
  final key = await Ed25519().newKeyPair();
  final public = base64.encode((await key.extractPublicKey()).bytes);
  file.writeAsStringSync(
    '# Signs updates. Never share it, and never lose it.\n'
    'public_key: $public\n'
    'private_key: ${base64.encode(await key.extractPrivateKeyBytes())}\n',
  );
  stdout.writeln(public);
}

/// The points under the heading of [version], without their formatting.
List<String> _news(String changelog, String version) {
  final sections = changelog.split(RegExp(r'^## ', multiLine: true));
  for (final section in sections) {
    if (!section.startsWith('$version ')) continue;
    return [
      for (final point
          in section.split(RegExp(r'^- ', multiLine: true)).skip(1))
        point
            .replaceAllMapped(
              RegExp(r'\[([^\]]*)\]\([^)]*\)'),
              (link) => link[1]!,
            )
            .replaceAll(RegExp('[*`]'), '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim(),
    ];
  }
  return const [];
}

Never _stop(String why) {
  stderr.writeln(why);
  exit(1);
}
