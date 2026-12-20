import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smolflock_app/phone_model.dart';

import 'fakes.dart';

void main() {
  final data = List.generate(300000, (i) => Random(i).nextInt(256));
  late Directory folder;
  late ModelStore store;
  late HttpServer server;
  late void Function(HttpRequest request) answer;
  final ranges = <String?>[];

  PhoneModel model({String? checksum}) => PhoneModel(
    id: 'test',
    name: 'Test',
    advice: '',
    bytes: data.length,
    sha256: checksum ?? '${sha256.convert(data)}',
    url: 'http://127.0.0.1:${server.port}/model.gguf',
    license: '',
  );

  void serve(HttpRequest request) {
    final range = request.headers.value('range');
    final from = range == null
        ? 0
        : int.parse(RegExp(r'\d+').firstMatch(range)![0]!);
    if (from > 0) request.response.statusCode = HttpStatus.partialContent;
    request.response.add(data.sublist(from));
    unawaited(request.response.close());
  }

  /// Sends a third of the file and hangs up.
  Future<void> hangUp(HttpRequest request) async {
    final socket = await request.response.detachSocket(writeHeaders: false);
    socket
      ..write('HTTP/1.1 200 OK\r\ncontent-length: ${data.length}\r\n\r\n')
      ..add(data.sublist(0, 100000));
    await socket.flush();
    await socket.close();
  }

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('smolflock');
    store = ModelStore(folder);
    server = await HttpServer.bind('127.0.0.1', 0);
    ranges.clear();
    answer = serve;
    server.listen((request) {
      ranges.add(request.headers.value('range'));
      answer(request);
    });
  });
  tearDown(() async {
    await server.close(force: true);
    await folder.delete(recursive: true);
  });

  test('downloads, reports progress and checks the file', () async {
    final progress = await store.download(model()).toList();
    expect(progress.last, 1);
    expect(progress, orderedEquals([...progress]..sort()));
    expect(await store.file(model()).readAsBytes(), data);
  });

  test('continues where a lost connection stopped', () async {
    answer = hangUp;
    await expectLater(
      store.download(model()).drain<void>(),
      throwsA(isA<DownloadException>()),
    );
    expect(store.has(model()), isFalse);
    answer = serve;
    await store.download(model()).drain<void>();
    expect(ranges.last, startsWith('bytes='));
    expect(await store.file(model()).readAsBytes(), data);
  });

  test('starts again if the server cannot continue', () async {
    File('${store.file(model()).path}.part').writeAsBytesSync([1, 2, 3]);
    answer = (request) {
      request.response.add(data);
      unawaited(request.response.close());
    };
    await store.download(model()).drain<void>();
    expect(await store.file(model()).readAsBytes(), data);
  });

  test('never keeps a file with the wrong checksum', () async {
    final wrong = model(checksum: '0' * 64);
    await expectLater(
      store.download(wrong).drain<void>(),
      throwsA(
        isA<DownloadException>().having(
          (e) => '$e',
          'text',
          contains('damaged'),
        ),
      ),
    );
    expect(folder.listSync(), isEmpty);
  });

  test('explains a server error', () async {
    answer = (request) {
      request.response.statusCode = 503;
      unawaited(request.response.close());
    };
    await expectLater(
      store.download(model()).drain<void>(),
      throwsA(
        isA<DownloadException>().having((e) => '$e', 'text', contains('503')),
      ),
    );
  });

  test('the app has all experts of the project', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final models = await loadModels();
    expect([for (final m in models) m.id], [for (final m in testModels) m.id]);
    // Those for everything come first, the smallest one at the top.
    expect(models.first.id, 'qwen3.5-0.8b');
    expect(models.last.isGeneral, isFalse);
  });

  test('every model in the app is pinned and checked', () {
    expect({for (final m in testModels) m.id}, hasLength(testModels.length));
    for (final m in testModels) {
      expect(m.url, startsWith('https://'), reason: m.id);
      expect(m.url, matches(RegExp('/resolve/[0-9a-f]{40}/')), reason: m.id);
      expect(m.sha256, matches(RegExp(r'^[0-9a-f]{64}$')), reason: m.id);
    }
  });
}
