import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:smolflock/smolflock.dart';
import 'package:test/test.dart';

/// Writes [words], then does what a test wants.
class FakeChat implements ChatEngine {
  FakeChat(this.words, {this.modelBytes = 0, this.then, this.gap = 1});

  final List<String> words;
  final Future<void> Function(CancelToken cancel)? then;
  final int gap;
  ChatRequest? asked;
  bool cancelled = false;

  @override
  final int modelBytes;
  @override
  String get name => 'fake';

  @override
  Stream<String> chat(ChatRequest request, {required CancelToken cancel}) {
    asked = request;
    unawaited(cancel.whenCancelled.then((_) => cancelled = true));
    return () async* {
      for (final word in words) {
        await Future<void>.delayed(Duration(milliseconds: gap));
        yield word;
      }
      await then?.call(cancel);
    }();
  }

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async => const Answer('job');
}

const _hi = ChatRequest([
  ChatMessage(ChatRole.system, 'Be nice.'),
  ChatMessage(ChatRole.user, 'হ্যালো 👋'),
]);

void main() {
  late FlockKey key;
  final servers = <WorkerServer>[];
  Flock? flock;

  setUp(() async => key = await FlockKey.generate());
  tearDown(() async {
    await flock?.close();
    flock = null;
    for (final server in servers) {
      await server.stop();
    }
    servers.clear();
  });

  Future<WorkerServer> serve(
    Engine engine,
    String name, {
    bool isComputer = true,
    bool Function()? canWork,
  }) async {
    final server = WorkerServer(
      key: key,
      engine: engine,
      name: name,
      announce: false,
      isComputer: isComputer,
      canWork: canWork,
    );
    servers.add(server);
    await server.start();
    return server;
  }

  Future<List<Worker>> connect() async {
    final f = flock = Flock(
      key: key,
      discover: false,
      peers: [for (final s in servers) (host: '127.0.0.1', port: s.boundPort)],
    );
    await f.open();
    await f.waitForWorkers(servers.length, const Duration(seconds: 3));
    return f.workers;
  }

  /// The final text, and the devices that tried.
  Future<(String, List<String>)> ask(List<Worker> workers) async {
    var text = '';
    final tried = <String>[];
    await for (final event in askFlock(_hi, workers)) {
      switch (event) {
        case ChatStarted(:final worker):
          tried.add(worker.name);
          text = '';
        case ChatText(text: final piece):
          text += piece;
        case _:
          break;
      }
    }
    return (text, tried);
  }

  test('an answer arrives in pieces and in order', () async {
    final engine = FakeChat([
      for (var i = 0; i < 60; i++) '$i ',
      'শেষ',
    ], gap: 4);
    await serve(engine, 'a');
    final worker = (await connect()).single;
    final pieces = await worker.chat(_hi).toList();
    expect(pieces.join(), '${List.generate(60, (i) => '$i ').join()}শেষ');
    expect(pieces.length, greaterThan(2));
    // Not one network message for every word.
    expect(pieces.length, lessThan(60));
    expect(engine.asked!.messages.last.text, 'হ্যালো 👋');
    expect(engine.asked!.messages.first.role, ChatRole.system);
  });

  test('stopping early stops the device', () async {
    final engine = FakeChat(['one '], then: (cancel) => cancel.whenCancelled);
    await serve(engine, 'a');
    final worker = (await connect()).single;
    expect(await worker.chat(_hi).first, 'one ');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(engine.cancelled, isTrue);
    // And it is free again.
    expect(await worker.chat(_hi).first, 'one ');
  });

  test('the biggest model is asked first', () async {
    await serve(FakeChat(['a'], modelBytes: 5), 'phone', isComputer: false);
    await serve(FakeChat(['b'], modelBytes: 9), 'big');
    await serve(FakeChat(['c'], modelBytes: 5), 'computer');
    await serve(CommandEngine('cat'), 'no chat');
    final order = byStrength(await connect());
    expect([for (final w in order) w.name], ['big', 'computer', 'phone']);
  });

  test('another device answers if the first one leaves', () async {
    late WorkerServer doomed;
    doomed = await serve(
      FakeChat(
        ['half an '],
        modelBytes: 9,
        then: (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 150));
          unawaited(doomed.stop());
          await Future<void>.delayed(const Duration(seconds: 1));
        },
      ),
      'leaves',
    );
    await serve(FakeChat(['whole ', 'answer'], modelBytes: 1), 'stays');
    final (text, tried) = await ask(byStrength(await connect()));
    expect(tried, ['leaves', 'stays']);
    expect(text, 'whole answer');
  });

  test('a device that is busy or resting is skipped', () async {
    await serve(FakeChat(['x'], modelBytes: 9), 'hot', canWork: () => false);
    await serve(FakeChat(['ok'], modelBytes: 1), 'cool');
    final (text, tried) = await ask(byStrength(await connect()));
    expect(tried, ['hot', 'cool']);
    expect(text, 'ok');
  });

  test('says why nobody answered', () async {
    await serve(
      FakeChat([], then: (_) async => throw EngineException('no memory')),
      'a',
    );
    final workers = byStrength(await connect());
    await expectLater(
      askFlock(_hi, workers).drain<void>(),
      throwsA(
        isA<ChatException>().having((e) => '$e', 'text', contains('no memory')),
      ),
    );
    await expectLater(
      askFlock(_hi, const []).drain<void>(),
      throwsA(isA<ChatException>()),
    );
  });

  test('a conversation too long to send is explained', () async {
    await serve(FakeChat(['x']), 'a');
    final workers = await connect();
    final huge = ChatRequest([
      ChatMessage(ChatRole.user, 'x' * (5 * 1024 * 1024)),
    ]);
    await expectLater(
      askFlock(huge, workers).drain<void>(),
      throwsA(
        isA<ChatException>().having((e) => '$e', 'text', contains('too long')),
      ),
    );
  });

  test('works without a network', () async {
    final engine = FakeChat(['a', 'b']);
    expect(await LocalWorker(engine).chat(_hi).join(), 'ab');
  });

  test('notes of a reasoning model are dropped', () async {
    Future<String> clean(List<String> pieces) =>
        withoutThinking(Stream.fromIterable(pieces)).join();
    expect(await clean(['Hello', ' you']), 'Hello you');
    expect(await clean(['<th', 'ink>hm', 'm</thi', 'nk>', '\n\n', 'Hi']), 'Hi');
    expect(await clean(['<think>a</think>Hi <think>']), 'Hi <think>');
    expect(await clean(['<', 'b>bold']), '<b>bold');
    expect(await clean(['<']), '<');
    expect(await clean(['<think>never ends']), '');
  });

  test('reads the stream of a model server', () async {
    final server = await HttpServer.bind('127.0.0.1', 0);
    addTearDown(() => server.close(force: true));
    late Map<String, Object?> asked;
    server.listen((request) async {
      asked =
          jsonDecode(await utf8.decodeStream(request)) as Map<String, Object?>;
      for (final text in ['Hel', 'lo 👋']) {
        request.response.write(
          'data: ${jsonEncode({
            'choices': [
              {
                'delta': {'content': text},
              },
            ],
          })}\n\n',
        );
      }
      request.response.write('data: {"choices": []}\n\ndata: [DONE]\n\n');
      await request.response.close();
    });
    final engine = OpenAiEngine(
      Uri.parse('http://127.0.0.1:${server.port}/v1'),
      model: 'tiny',
    );
    expect(await engine.chat(_hi, cancel: CancelToken()).join(), 'Hello 👋');
    expect(asked['stream'], isTrue);
    expect(asked['messages'], hasLength(2));
  });
}
