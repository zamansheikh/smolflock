import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:smolflock/smolflock.dart';

import 'phone_engine.dart';
import 'phone_model.dart';
import 'practice_engine.dart';
import 'settings.dart';

/// The model on this device.
///
/// Chatting and lending share it, so it is in memory only once, and it leaves
/// the memory a while after the last of them is done.
class LocalModel extends ChangeNotifier {
  LocalModel({
    required this.settings,
    required this.store,
    this.load,
    this.unloadAfter = const Duration(minutes: 3),
  });

  final Settings settings;
  final ModelStore store;

  /// Replaces the loading of a real model in tests.
  final Future<DisposableEngine> Function(PhoneModel model)? load;
  final Duration unloadAfter;

  Future<DisposableEngine>? _engine;
  String? _engineId;
  Timer? _unload;
  int _users = 0;

  /// Whoever works waits for this, because a model does one thing at a time.
  Future<void> _queue = Future.value();

  /// The chosen model, if it is on this device.
  PhoneModel? get chosen {
    for (final model in store.models) {
      if (model.id == settings.modelId && store.has(model)) return model;
    }
    return null;
  }

  /// Debug builds can try everything else without a download.
  bool get isPractice => kDebugMode && settings.modelId == PracticeEngine.id;

  bool get isReady => chosen != null || isPractice;
  String? get name => isPractice ? PracticeEngine.title : chosen?.name;
  int get bytes => isPractice ? 1 : chosen?.bytes ?? 0;

  /// What it is good at.
  List<Expert> get experts => isPractice ? const [] : [?chosen?.expert];

  Future<void> choose(String? id) async {
    if (settings.modelId == id) return notifyListeners();
    settings.modelId = id;
    notifyListeners();
    if (_users == 0) await _drop();
  }

  /// Lends the engine, and loads it if nobody has yet. Disposing the result
  /// gives it back.
  Future<DisposableEngine> borrow() async {
    _unload?.cancel();
    _users++;
    try {
      if (_engineId != settings.modelId) await _drop();
      final model = chosen;
      final loading = _engine ??= isPractice
          ? Future.value(PracticeEngine())
          : model == null
          ? throw EngineException('There is no model on this device yet.')
          : (load ?? _loadFile)(model);
      _engineId = settings.modelId;
      return _Borrowed(this, await loading);
    } catch (_) {
      _engine = null;
      _engineId = null;
      _giveBack();
      rethrow;
    }
  }

  Future<DisposableEngine> _loadFile(PhoneModel model) =>
      PhoneEngine.load(store.file(model), model.name, model.bytes);

  void _giveBack() {
    _users--;
    if (_users > 0) return;
    _unload?.cancel();
    _unload = Timer(unloadAfter, () => unawaited(_drop()));
  }

  Future<void> _drop() async {
    final engine = _engine;
    _engine = null;
    _engineId = null;
    if (engine == null) return;
    await _queue;
    await (await engine).dispose();
  }

  /// Waits for its turn. Call the result when done.
  Future<void Function()> _turn() async {
    final before = _queue;
    final done = Completer<void>();
    _queue = done.future;
    await before;
    return done.complete;
  }

  @override
  void dispose() {
    _unload?.cancel();
    unawaited(_drop());
    super.dispose();
  }
}

class _Borrowed implements DisposableEngine, ChatEngine {
  _Borrowed(this.owner, this.engine);

  final LocalModel owner;
  final DisposableEngine engine;
  bool _returned = false;

  @override
  String get name => engine.name;

  @override
  int get modelBytes => switch (engine) {
    final ChatEngine e => e.modelBytes,
    _ => 0,
  };

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async {
    final done = await owner._turn();
    try {
      if (cancel.isCancelled) throw EngineException('Cancelled');
      return await engine.run(job, seed: seed, cancel: cancel);
    } finally {
      done();
    }
  }

  @override
  Stream<String> chat(
    ChatRequest request, {
    required CancelToken cancel,
  }) async* {
    final done = await owner._turn();
    try {
      if (cancel.isCancelled) return;
      yield* (engine as ChatEngine).chat(request, cancel: cancel);
    } finally {
      done();
    }
  }

  @override
  Future<void> dispose() async {
    if (_returned) return;
    _returned = true;
    owner._giveBack();
  }
}

/// This device as a partner to chat with. It loads the model when it is asked
/// for the first time, and works without any network.
class LocalChatWorker implements Worker {
  LocalChatWorker(this.model, {required this.name, required this.isComputer});

  final LocalModel model;

  @override
  String get id => 'local';
  @override
  final String name;
  @override
  final bool isComputer;
  @override
  String get engineName => model.name ?? '';
  @override
  int get modelBytes => model.bytes;
  @override
  int get slots => 1;
  @override
  bool get isConnected => model.isReady;
  @override
  bool get canChat => model.isReady && isGeneral;
  @override
  List<Expert> get experts => model.experts;

  @override
  Stream<String> chat(ChatRequest request) async* {
    final engine = await model.borrow();
    final cancel = CancelToken();
    try {
      yield* (engine as ChatEngine).chat(request, cancel: cancel);
    } finally {
      cancel.cancel();
      await engine.dispose();
    }
  }

  @override
  Attempt start(Job job, {required int seed, required Duration lease}) {
    final cancel = CancelToken();
    Future<Answer> run() async {
      final engine = await model.borrow();
      try {
        return await engine.run(job, seed: seed, cancel: cancel);
      } finally {
        await engine.dispose();
      }
    }

    return Attempt(
      answer: run(),
      alive: Stream.periodic(lease ~/ 3),
      cancel: cancel.cancel,
    );
  }
}
