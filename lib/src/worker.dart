import 'dart:async';

import 'chat.dart';
import 'engine.dart';
import 'expert.dart';
import 'job.dart';

/// The device left before it finished.
class WorkerLost implements Exception {
  @override
  String toString() => 'the device left';
}

/// The device is there but will not take a job right now.
class WorkerBusy implements Exception {
  @override
  String toString() => 'the device is busy';
}

/// One try at a job on one device.
class Attempt {
  Attempt({required this.answer, required this.alive, required this.cancel});

  final Future<Answer> answer;

  /// Emits while the device confirms that it is still working.
  final Stream<void> alive;
  final void Function() cancel;
}

/// A device that can do jobs.
abstract interface class Worker {
  String get id;
  String get name;
  String get engineName;
  int get slots;
  bool get isConnected;

  /// What its model is good at. Without any, it is a general model that we know
  /// nothing about.
  List<Expert> get experts;

  /// Whether [chat] works.
  bool get canChat;

  /// The size of its model file, or 0 if unknown.
  int get modelBytes;
  bool get isComputer;

  Attempt start(Job job, {required int seed, required Duration lease});

  /// Writes the next answer of a conversation, piece by piece. Cancelling the
  /// subscription stops the device.
  Stream<String> chat(ChatRequest request);
}

/// This device doing its own jobs, with no network in between.
class LocalWorker implements Worker {
  LocalWorker(
    this.engine, {
    this.name = 'this device',
    this.slots = 1,
    this.isComputer = true,
    this.experts = const [],
  });

  final Engine engine;
  @override
  final bool isComputer;
  @override
  final List<Expert> experts;

  @override
  String get id => 'local';
  @override
  final String name;
  @override
  String get engineName => engine.name;
  @override
  final int slots;
  @override
  bool get isConnected => true;

  @override
  Attempt start(Job job, {required int seed, required Duration lease}) {
    final cancel = CancelToken();
    return Attempt(
      answer: engine.run(job, seed: seed, cancel: cancel),
      alive: Stream.periodic(lease ~/ 3),
      cancel: cancel.cancel,
    );
  }

  @override
  bool get canChat => engine is ChatEngine && isGeneral;

  @override
  int get modelBytes => switch (engine) {
    final ChatEngine e => e.modelBytes,
    _ => 0,
  };

  @override
  Stream<String> chat(ChatRequest request) {
    final cancel = CancelToken();
    return (engine as ChatEngine)
        .chat(request, cancel: cancel)
        .onCancel(cancel.cancel);
  }
}

extension on Stream<String> {
  /// Calls [action] when the listener stops early or the stream ends.
  Stream<String> onCancel(void Function() action) async* {
    try {
      yield* this;
    } finally {
      action();
    }
  }
}
