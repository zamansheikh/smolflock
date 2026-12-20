import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:smolflock/smolflock.dart';

import 'phone.dart';
import 'phone_engine.dart';
import 'settings.dart';

enum LendingState { off, starting, ready, working, resting }

/// Lends this phone to the flock and takes it back.
class Lender extends ChangeNotifier {
  Lender({required this.phone, required this.settings, this.announce = true}) {
    _statusSubscription = phone.status.listen((status) {
      if (status == null) {
        unawaited(stop());
        return;
      }
      this.status = status;
      _update();
    });
  }

  final Phone phone;
  final Settings settings;
  final bool announce;

  static const _usualPort = 47475;

  /// How other devices know this one, on the local network and on a relay.
  final String id = newDeviceId();
  RelayClient? _relay;

  /// Also lends this device over the internet, or stops when it is null.
  void useRelay(RelayClient? relay) {
    _relay = relay;
    _server?.useRelay(relay);
  }

  late final StreamSubscription<PhoneStatus?> _statusSubscription;
  WorkerServer? _server;
  DisposableEngine? _engine;
  String? _restReason;
  String? _notified;
  int _running = 0;
  bool _starting = false;

  /// Does the last start again.
  Future<void> Function()? _startAgain;

  /// Completes when [pause] is done.
  Future<void>? _pausing;

  /// Goes up with each start and stop, so that a slow start which was
  /// cancelled in the meantime can tell.
  int _turn = 0;

  PhoneStatus? status;

  /// Why the last start failed, for the user.
  String? problem;

  /// Jobs finished since lending was switched on.
  int jobsNow = 0;

  bool get isOn => _starting || _server != null;
  int? get port => _server?.boundPort;

  LendingState get state => _starting
      ? LendingState.starting
      : _server == null
      ? LendingState.off
      : _running > 0
      ? LendingState.working
      : _restReason != null
      ? LendingState.resting
      : LendingState.ready;

  String get message => switch (state) {
    LendingState.off => 'Resting',
    LendingState.starting => 'Waking up the model',
    LendingState.ready => 'Ready to help',
    LendingState.working => 'Working on a job',
    LendingState.resting => _restReason!,
  };

  Future<void> start(
    FlockKey key,
    Future<DisposableEngine> Function() loadEngine, {
    List<Expert> experts = const [],
  }) async {
    if (isOn) return;
    _startAgain = () => start(key, loadEngine, experts: experts);
    final turn = ++_turn;
    problem = null;
    jobsNow = 0;
    _starting = true;
    notifyListeners();
    DisposableEngine? engine;
    try {
      await phone.askToNotify();
      await phone.keepAwake(message);
      _notified = message;
      final name = await phone.name();
      engine = await loadEngine();
      if (turn != _turn) return await engine.dispose();
      WorkerServer serverOn(int port) => WorkerServer(
        key: key,
        engine: _CountingEngine(engine!, this),
        name: name,
        port: port,
        announce: announce,
        canWork: () => _restReason == null,
        isComputer: !phone.isHandheld,
        experts: experts,
        id: id,
      );
      var server = serverOn(_usualPort);
      try {
        await server.start();
      } on SocketException {
        // Taken by something else; the others learn the port anyway.
        server = serverOn(0);
        await server.start();
      }
      if (turn != _turn) {
        await server.stop();
        return await engine.dispose();
      }
      server.useRelay(_relay);
      _engine = engine;
      _server = server;
      _starting = false;
      _update();
    } on Exception catch (e) {
      await engine?.dispose();
      if (turn != _turn) return;
      problem = 'This ${phone.noun} could not start lending. $e';
      await stop();
    }
  }

  Future<void> stop() async {
    if (!isOn) return;
    _turn++;
    final (server, engine) = (_server, _engine);
    _server = null;
    _engine = null;
    _starting = false;
    _restReason = null;
    _notified = null;
    notifyListeners();
    await server?.stop();
    await engine?.dispose();
    await phone.letSleep();
  }

  /// Stops while the app is not on screen, if the system would pause it anyway.
  /// The other devices then learn at once that this one is gone.
  void pause() {
    if (isOn && !phone.worksInBackground) _pausing = stop();
  }

  /// Lends the phone again after a [pause].
  Future<void> resume() async {
    final pausing = _pausing;
    if (pausing == null) return;
    _pausing = null;
    await pausing;
    await _startAgain?.call();
  }

  /// Applies the rules again after a change in status or settings.
  void rulesChanged() => _update();

  void _update() {
    _restReason = LendingRules(onlyWhileCharging: settings.onlyWhileCharging)
        .reasonToRest(status, cooling: _restReason == LendingRules.coolingDown);
    notifyListeners();
    if (_server != null && _notified != message) {
      unawaited(phone.keepAwake(_notified = message));
    }
  }

  void _jobStarted() {
    _running++;
    _update();
  }

  void _jobEnded({required bool finished}) {
    _running--;
    if (finished) {
      jobsNow++;
      settings.jobsDone++;
    }
    _update();
  }

  @override
  void dispose() {
    unawaited(_statusSubscription.cancel());
    unawaited(stop());
    super.dispose();
  }
}

/// Tells the lender when jobs start and end.
class _CountingEngine implements ChatEngine {
  _CountingEngine(this.inner, this.lender);

  final Engine inner;
  final Lender lender;

  @override
  String get name => inner.name;

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async {
    lender._jobStarted();
    var finished = false;
    try {
      final answer = await inner.run(job, seed: seed, cancel: cancel);
      finished = true;
      return answer;
    } finally {
      lender._jobEnded(finished: finished);
    }
  }

  @override
  int get modelBytes => switch (inner) {
    final ChatEngine e => e.modelBytes,
    _ => 0,
  };

  @override
  Stream<String> chat(
    ChatRequest request, {
    required CancelToken cancel,
  }) async* {
    lender._jobStarted();
    var finished = false;
    try {
      yield* (inner as ChatEngine).chat(request, cancel: cancel);
      finished = !cancel.isCancelled;
    } finally {
      lender._jobEnded(finished: finished);
    }
  }
}
