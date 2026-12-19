import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smolflock/smolflock.dart';
import 'package:smolflock_app/lender.dart';
import 'package:smolflock_app/phone_engine.dart';
import 'package:smolflock_app/settings.dart';

import 'fakes.dart';

void main() {
  late Directory folder;
  late FakePhone phone;
  late Lender lender;
  late FlockKey key;
  late FakeEngine engine;
  Flock? flock;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('smolflock');
    phone = FakePhone();
    engine = FakeEngine();
    key = await FlockKey.generate();
    lender = Lender(
      phone: phone,
      settings: Settings.load(folder),
      announce: false,
    );
    phone.set();
    await pumpEventQueue();
  });
  tearDown(() async {
    await flock?.close();
    flock = null;
    await lender.stop();
    await folder.delete(recursive: true);
  });

  Future<RunReport> send(int jobs) async {
    final f = flock ??= Flock(
      key: key,
      discover: false,
      peers: [(host: '127.0.0.1', port: lender.port!)],
    );
    await f.open();
    await f.waitForWorkers(1, const Duration(seconds: 3));
    return Scheduler(
      workers: () => f.workers,
      changes: f.changes,
    ).run([for (var i = 0; i < jobs; i++) Job(id: '$i', prompt: 'p')]);
  }

  test('does jobs for the flock and counts them', () async {
    await lender.start(key, () async => engine);
    expect(lender.state, LendingState.ready);
    expect(phone.notification, 'Ready to help');
    final report = await send(5);
    expect(report.count(Outcome.passed), 5);
    expect(report.results.first.worker, 'Test phone');
    expect(lender.jobsNow, 5);
    expect(Settings.load(folder).jobsDone, 5);
  });

  test('an iPhone stops while the app is closed, and then goes on', () async {
    phone.worksInBackground = false;
    var loaded = 0;
    Future<FakeEngine> load() async {
      loaded++;
      return engine;
    }

    // Nobody lent it yet, so coming back must not lend it.
    lender.pause();
    await lender.resume();
    expect(lender.state, LendingState.off);

    await lender.start(key, load);
    lender.pause();
    expect(lender.state, LendingState.off);
    await lender.resume();
    expect(lender.state, LendingState.ready);
    expect(phone.awake, isTrue);
    expect(loaded, 2);
    expect((await send(1)).count(Outcome.passed), 1);

    // Who takes it back wants to keep it.
    await lender.stop();
    lender.pause();
    await lender.resume();
    expect(lender.state, LendingState.off);
    expect(phone.awake, isFalse);
  });

  test('other devices go on while the app is closed', () async {
    await lender.start(key, () async => engine);
    lender.pause();
    expect(lender.state, LendingState.ready);
    await lender.resume();
    expect(lender.state, LendingState.ready);
    expect(engine.disposed, isFalse);
  });

  test('says what its model is good at', () async {
    await lender.start(
      key,
      () async => engine,
      experts: [
        Expert(name: 'calculator', abilities: const {'math': 80}),
      ],
    );
    await send(1).timeout(
      const Duration(seconds: 1),
      onTimeout: () {
        // Nobody here does ordinary jobs.
        return RunReport(
          results: [],
          elapsed: Duration.zero,
          workers: {},
          retries: 0,
          backups: 0,
        );
      },
    );
    final worker = flock!.workers.single;
    expect(worker.experts.single.abilities, {'math': 80});
    expect(worker.canChat, isFalse);
  });

  test('rests when unplugged and continues by itself', () async {
    await lender.start(key, () async => engine);
    phone.set(charging: false);
    await pumpEventQueue();
    expect(lender.state, LendingState.resting);
    Timer(const Duration(milliseconds: 600), phone.set);
    final report = await send(2);
    expect(report.count(Outcome.passed), 2);
    expect(report.elapsed, greaterThan(const Duration(milliseconds: 400)));
  });

  test('Stop in the notification takes the phone back', () async {
    await lender.start(key, () async => engine);
    phone.tapStop();
    await pumpEventQueue(times: 100);
    expect(lender.state, LendingState.off);
    expect(engine.disposed, isTrue);
    expect(phone.awake, isFalse);
  });

  test('stopping while the model loads leaves nothing behind', () async {
    final loading = Completer<DisposableEngine>();
    final started = lender.start(key, () => loading.future);
    await pumpEventQueue();
    expect(lender.state, LendingState.starting);
    await lender.stop();
    loading.complete(engine);
    await started;
    expect(lender.state, LendingState.off);
    expect(engine.disposed, isTrue);
    expect(phone.awake, isFalse);
  });

  test('answers chats for the flock', () async {
    await lender.start(key, () async => engine);
    await send(1);
    final worker = flock!.workers.single;
    expect(worker.canChat, isTrue);
    expect(worker.modelBytes, 5);
    expect(worker.isComputer, isFalse);
    const question = ChatRequest([ChatMessage(ChatRole.user, 'Hello?')]);
    expect((await worker.chat(question).join()).trim(), 'Hi');
    expect(lender.jobsNow, 2);
  });

  test('a model that does not load is explained', () async {
    await lender.start(key, () async => throw EngineException('Out of memory'));
    expect(lender.state, LendingState.off);
    expect(lender.problem, contains('Out of memory'));
    expect(phone.awake, isFalse);
  });
}
