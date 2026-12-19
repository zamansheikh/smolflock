import 'dart:async';
import 'dart:io';

import 'package:smolflock/smolflock.dart';
import 'package:smolflock_app/phone.dart';
import 'package:smolflock_app/phone_engine.dart';
import 'package:smolflock_app/phone_model.dart';

/// The models of the app, without its assets.
final testModels = sortedModels(ExpertLibrary([Directory('../experts')]).all());

class FakePhone implements Phone {
  final _status = StreamController<PhoneStatus?>.broadcast();
  bool awake = false;
  String? notification;

  @override
  bool worksInBackground = true;

  void set({bool charging = true, double? celsius = 30}) => _status.add(
    PhoneStatus(battery: 80, charging: charging, celsius: celsius),
  );
  void tapStop() => _status.add(null);

  @override
  String get noun => 'phone';
  @override
  bool get isHandheld => true;
  @override
  Stream<PhoneStatus?> get status => _status.stream;
  @override
  Future<String> name() async => 'Test phone';
  @override
  Future<void> askToNotify() async {}
  @override
  Future<void> keepAwake(String notification) async {
    awake = true;
    this.notification = notification;
  }

  @override
  Future<void> letSleep() async => awake = false;
  @override
  Future<void> hearOthers({required bool on}) async {}
}

class FakeEngine implements DisposableEngine, ChatEngine {
  FakeEngine({this.reply = 'Hi', this.hold, this.modelBytes = 5, this.search});

  final String reply;

  /// What it wants to search for, if it is big enough to be asked.
  final String? search;

  /// Keeps an answer open until it completes.
  final Future<void>? hold;
  bool disposed = false;
  int busy = 0;
  int mostBusy = 0;
  ChatRequest? asked;

  Future<void> _work() async {
    busy++;
    if (busy > mostBusy) mostBusy = busy;
    await Future<void>.delayed(const Duration(milliseconds: 5));
    busy--;
  }

  @override
  final int modelBytes;

  @override
  Stream<String> chat(
    ChatRequest request, {
    required CancelToken cancel,
  }) async* {
    if (request.messages.firstOrNull?.text.startsWith('Decide whether') ??
        false) {
      yield search == null ? 'NO' : 'SEARCH: $search';
      return;
    }
    asked = request;
    await _work();
    for (final word in reply.split(' ')) {
      yield '$word ';
    }
    await hold;
  }

  @override
  String get name => 'fake';

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async {
    await _work();
    return const Answer('ok');
  }

  @override
  Future<void> dispose() async => disposed = true;
}
