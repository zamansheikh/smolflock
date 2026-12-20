import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:smolflock/smolflock.dart';
import 'package:smolflock/src/relay.dart';
import 'package:test/test.dart';

void main() {
  late RelayServer relay;
  late FlockKey key;
  final cleanUp = <Future<void> Function()>[];

  setUp(() async {
    key = await FlockKey.generate();
    relay = RelayServer(address: '127.0.0.1', port: 0);
    await relay.start();
  });
  tearDown(() async {
    for (final step in cleanUp.reversed) {
      await step();
    }
    cleanUp.clear();
    await relay.stop();
  });

  Uri url([int? port]) =>
      Uri.parse('ws://127.0.0.1:${port ?? relay.boundPort}');

  RelayClient client({FlockKey? as, int? port}) {
    final c = RelayClient(url(port), as ?? key)..open();
    cleanUp.add(c.close);
    return c;
  }

  /// A device that is only reachable over the relay.
  Future<WorkerServer> serve(String name, {FlockKey? as, int? port}) async {
    final server = WorkerServer(
      key: as ?? key,
      engine: SimulatedEngine(delay: const Duration(milliseconds: 10)),
      name: name,
      announce: false,
      relay: client(as: as, port: port),
    );
    cleanUp.add(server.stop);
    await server.start();
    return server;
  }

  Future<Flock> ask({FlockKey? as, int? port}) async {
    final flock = Flock(
      key: as ?? key,
      discover: false,
      relay: client(as: as, port: port),
      relayDelay: const Duration(milliseconds: 50),
    );
    cleanUp.add(flock.close);
    await flock.open();
    return flock;
  }

  test('devices work and chat over the internet', () async {
    await serve('home');
    final flock = await ask();
    await flock.waitForWorkers(1, const Duration(seconds: 5));
    final worker = flock.workers.single as RemoteWorker;
    expect(worker.name, 'home');
    expect(worker.isRemote, isTrue);

    final report =
        await Scheduler(
          workers: () => flock.workers,
          changes: flock.changes,
        ).run([
          // One of them is larger than a relay frame.
          Job(id: 'big', prompt: 'ঝাঁক ' * 40000),
          for (var i = 0; i < 10; i++) Job(id: '$i', prompt: 'p'),
        ]);
    expect(report.count(Outcome.passed), 11);

    const question = ChatRequest([ChatMessage(ChatRole.user, 'Hello')]);
    expect(await worker.chat(question).join(), contains('Hello'));
  });

  test('a device that stops lending disappears', () async {
    final server = await serve('home');
    final flock = await ask();
    await flock.waitForWorkers(1, const Duration(seconds: 5));
    await server.stop();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(flock.workers, isEmpty);
    expect(flock.relay!.serving, isEmpty);
  });

  test('a device that vanishes without a word disappears too', () async {
    final connection = client();
    final server = WorkerServer(
      key: key,
      engine: SimulatedEngine(),
      name: 'home',
      announce: false,
      relay: connection,
    );
    cleanUp.add(server.stop);
    await server.start();
    final flock = await ask();
    await flock.waitForWorkers(1, const Duration(seconds: 5));
    await connection.close();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(flock.workers, isEmpty);
  });

  test('flocks do not see each other', () async {
    final other = await FlockKey.generate();
    expect(other.room, isNot(key.room));
    await serve('theirs', as: other);
    await serve('mine');
    final flock = await ask();
    await flock.waitForWorkers(2, const Duration(milliseconds: 700));
    expect([for (final w in flock.workers) w.name], ['mine']);
  });

  test('the relay learns neither the code nor the content', () async {
    expect(key.room, hasLength(32));
    expect(key.joinCode.toLowerCase(), isNot(contains(key.room)));
    expect(key.room, isNot(startsWith(key.tag)));

    // A relay that writes down everything it sees.
    final seen = StringBuffer();
    final spy = await HttpServer.bind('127.0.0.1', 0);
    cleanUp.add(() => spy.close(force: true));
    spy.listen((request) async {
      seen.write(request.uri);
      final up = await WebSocket.connect('${url()}${request.uri.path}');
      final down = await WebSocketTransformer.upgrade(request);
      void pass(WebSocket from, WebSocket to) => from.listen((m) {
        seen.write(
          m is String ? m : utf8.decode(m as List<int>, allowMalformed: true),
        );
        to.add(m);
      }, onDone: to.close);
      pass(down, up);
      pass(up, down);
    });
    await serve('secret-name', port: spy.port);
    final flock = await ask(port: spy.port);
    await flock.waitForWorkers(1, const Duration(seconds: 5));
    const question = ChatRequest([ChatMessage(ChatRole.user, 'my diary')]);
    expect(await flock.workers.single.chat(question).join(), contains('diary'));
    expect('$seen', contains(key.room));
    for (final secret in ['diary', 'secret-name', 'prompt', key.joinCode]) {
      expect('$seen', isNot(contains(secret)));
    }
  });

  test('someone who knows the room still cannot join', () async {
    final server = await serve('home');
    final thief = await WebSocket.connect(
      '${url()}/v1/${key.room}/${newDeviceId()}',
    );
    final answers = <Object?>[];
    thief.listen(answers.add);
    final stream = newDeviceId();
    thief.add(RelayFrame.open.encode(server.id, stream));
    thief.add(
      RelayFrame.data.encode(server.id, stream, [
        0,
        0,
        0,
        33,
        1,
        ...List.filled(32, 9),
      ]),
    );
    thief.add(
      RelayFrame.data.encode(server.id, stream, [
        0,
        0,
        0,
        20,
        ...List.filled(20, 7),
      ]),
    );
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final last = RelayFrame.decode(answers.last! as List<int>)!;
    expect(last.type, RelayFrame.close);
    await thief.close();
  });

  test('devices find each other again after the relay restarts', () async {
    final port = relay.boundPort;
    await serve('home');
    final flock = await ask();
    await flock.waitForWorkers(1, const Duration(seconds: 5));
    await relay.stop();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(flock.workers, isEmpty);
    relay = RelayServer(address: '127.0.0.1', port: port);
    await relay.start();
    await flock.waitForWorkers(1, const Duration(seconds: 15));
    expect(flock.workers.single.name, 'home');
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('refuses nonsense and too many connections', () async {
    Future<int> status(String path) async {
      final client = HttpClient();
      final request = await client.getUrl(
        Uri.parse('http://127.0.0.1:${relay.boundPort}$path'),
      );
      final response = await request.close();
      await response.drain<void>();
      client.close();
      return response.statusCode;
    }

    expect(await status('/'), 200);
    expect(await status('/v1/${key.room}/x'), 404);
    expect(await status('/v1/${key.room}/${newDeviceId()}'), 404);

    final small = RelayServer(
      address: '127.0.0.1',
      port: 0,
      maxDevicesPerRoom: 2,
    );
    await small.start();
    cleanUp.add(small.stop);
    Future<WebSocket> join() => WebSocket.connect(
      'ws://127.0.0.1:${small.boundPort}/v1/${key.room}/${newDeviceId()}',
    );
    final first = await join();
    final second = await join();
    await expectLater(join(), throwsA(isA<WebSocketException>()));
    await first.close();
    await second.close();

    final full = RelayServer(address: '127.0.0.1', port: 0, maxDevices: 1);
    await full.start();
    cleanUp.add(full.stop);
    Future<WebSocket> other() async => WebSocket.connect(
      'ws://127.0.0.1:${full.boundPort}'
      '/v1/${(await FlockKey.generate()).room}/${newDeviceId()}',
    );
    final only = await other();
    await expectLater(other(), throwsA(isA<WebSocketException>()));
    await only.close();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await (await other()).close();
  });

  test('a device that floods the relay is cut off', () async {
    final tiny = RelayServer(
      address: '127.0.0.1',
      port: 0,
      bytesPerSecond: 1000,
    );
    await tiny.start();
    cleanUp.add(tiny.stop);
    // The relay closes it.
    // ignore: close_sinks
    final socket = await WebSocket.connect(
      'ws://127.0.0.1:${tiny.boundPort}/v1/${key.room}/${newDeviceId()}',
    );
    final done = Completer<void>();
    socket.listen((_) {}, onDone: done.complete);
    for (var i = 0; i < 20; i++) {
      socket.add(List.filled(1000, 1));
    }
    await done.future.timeout(const Duration(seconds: 3));
    expect(socket.closeCode, WebSocketStatus.policyViolation);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(tiny.devices, 0);
    expect(tiny.rooms, 0);
  });
}
