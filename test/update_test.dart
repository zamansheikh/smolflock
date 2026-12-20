import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;
import 'package:smolflock/smolflock.dart';
import 'package:test/test.dart';

void main() {
  late KeyPair key;
  late String public;
  late HttpServer server;
  late Directory folder;
  var page = <int>[];
  var status = 200;

  setUp(() async {
    final pair = await Ed25519().newKeyPair();
    key = pair;
    public = base64.encode((await pair.extractPublicKey()).bytes);
    folder = Directory.systemTemp.createTempSync('smolflock');
    status = 200;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response
        ..statusCode = status
        ..add(page);
      await request.response.close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    folder.deleteSync(recursive: true);
  });

  String url() => 'http://localhost:${server.port}/file';

  Future<ReleaseFile> file(List<int> content) async => ReleaseFile(
    url: url(),
    bytes: content.length,
    sha256: (await Sha256().hash(
      content,
    )).bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
  );

  group('an announcement', () {
    test('arrives as it was signed', () async {
      final release = AppRelease(
        version: '1.2.3',
        news: const ['নতুন, "quoted"'],
        files: {
          'windows': await file([1, 2, 3]),
        },
      );
      page = utf8.encode(await release.seal(key));
      final read = (await AppRelease.latest(page: url(), key: public))!;
      expect(read.version, '1.2.3');
      expect(read.news, ['নতুন, "quoted"']);
      expect(read.files.keys, ['windows']);
      expect(read.files['windows']!.sha256, release.files['windows']!.sha256);
    });

    test('is refused when changed or signed by someone else', () async {
      const release = AppRelease(version: '1.2.3', files: {});
      final sealed = await release.seal(key);
      for (final (text, trusted) in [
        (sealed.replaceFirst('1.2.3', '1.2.4'), public),
        (sealed, AppRelease.usualKey),
        ('{}', public),
        ('<html>', public),
      ]) {
        page = utf8.encode(text);
        await expectLater(
          AppRelease.latest(page: url(), key: trusted),
          throwsA(isA<UpdateException>()),
        );
      }
    });

    test('does not have to exist, and can be out of reach', () async {
      status = 404;
      expect(await AppRelease.latest(page: url(), key: public), isNull);
      status = 500;
      await expectLater(
        AppRelease.latest(page: url(), key: public),
        throwsA(isA<UpdateException>()),
      );
      final gone = url();
      await server.close(force: true);
      await expectLater(
        AppRelease.latest(page: gone, key: public),
        throwsA(isA<UpdateException>()),
      );
    });
  });

  test('versions are compared by number', () {
    bool newer(String a, String b) =>
        AppRelease(version: a, files: const {}).isNewerThan(b);
    expect(newer('0.10.0', '0.9.1'), isTrue);
    expect(newer('1.0.0', '0.99.99'), isTrue);
    expect(newer('0.3.1', '0.3'), isTrue);
    expect(newer('0.3.0', '0.3.0'), isFalse);
    expect(newer('0.2.9', '0.3.0'), isFalse);
  });

  group('a download', () {
    test('is complete and genuine, or is not there', () async {
      final good = List.generate(300000, (i) => i % 251);
      final release = await file(good);
      final target = File(p.join(folder.path, 'new', 'app'));
      page = good;
      final progress = await release.download(target).toList();
      expect(progress.last, 1);
      expect(target.readAsBytesSync(), good);
      target.deleteSync();

      for (final bad in [
        [...good]..[7] = 99,
        good.sublist(0, 1000),
        [...good, 1],
      ]) {
        page = bad;
        await expectLater(
          release.download(target).drain<void>(),
          throwsA(isA<UpdateException>()),
        );
        expect(target.parent.listSync(), isEmpty);
      }
    });
  });
}
