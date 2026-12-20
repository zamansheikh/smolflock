import 'dart:async';
import 'dart:io';

import 'package:llamadart/llamadart.dart';
import 'package:smolflock/smolflock.dart';

/// Runs a model inside the app with llama.cpp.
class PhoneEngine implements DisposableEngine, ChatEngine {
  PhoneEngine._(this._llama, this.name, this.modelBytes);

  final LlamaEngine _llama;

  @override
  final String name;

  @override
  final int modelBytes;

  static const _contextSize = 4096;

  static Future<PhoneEngine> load(
    File file,
    String name,
    int modelBytes,
  ) async {
    final llama = await LlamaEngine.load(
      LlamaModel(ModelSource.path(file.path)),
      // Room for the longest piece a skill sends, plus its answer.
      params: Platform.isAndroid
          // Phone GPUs vary too much to rely on.
          ? const ModelParams(
              contextSize: _contextSize,
              preferredBackend: GpuBackend.cpu,
              gpuLayers: 0,
            )
          : const ModelParams(contextSize: _contextSize),
    );
    return PhoneEngine._(llama, name, modelBytes);
  }

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async {
    final watch = Stopwatch()..start();
    unawaited(cancel.whenCancelled.then((_) => _llama.cancelGeneration()));
    try {
      final completion = await _llama
          .create(
            [
              if (job.system.isNotEmpty)
                LlamaChatMessage.fromText(
                  role: LlamaChatRole.system,
                  text: job.system,
                ),
              LlamaChatMessage.fromText(
                role: LlamaChatRole.user,
                text: job.prompt,
              ),
            ],
            params: GenerationParams(
              maxTokens: job.maxTokens,
              temp: job.temperature,
              seed: seed,
            ),
            enableThinking: false,
            chatTemplateKwargs: job.templateArgs,
          )
          .collect();
      if (cancel.isCancelled) throw EngineException('Cancelled');
      return Answer(
        completion.text.trim(),
        tokens: completion.usage?.completionTokens ?? 0,
        elapsed: watch.elapsed,
      );
    } on LlamaException catch (e) {
      throw EngineException('$e');
    }
  }

  @override
  Stream<String> chat(
    ChatRequest request, {
    required CancelToken cancel,
  }) async* {
    unawaited(cancel.whenCancelled.then((_) => _llama.cancelGeneration()));
    try {
      final messages = await _fitting(request);
      final chunks = _llama.create(
        [
          for (final m in messages)
            LlamaChatMessage.fromText(
              role: switch (m.role) {
                ChatRole.system => LlamaChatRole.system,
                ChatRole.user => LlamaChatRole.user,
                ChatRole.assistant => LlamaChatRole.assistant,
              },
              text: m.text,
            ),
        ],
        params: GenerationParams(
          maxTokens: request.maxTokens,
          temp: request.temperature,
        ),
        enableThinking: false,
      );
      await for (final chunk in chunks) {
        if (cancel.isCancelled) return;
        final text = chunk.text;
        if (text.isNotEmpty) yield text;
      }
    } on LlamaException catch (e) {
      throw EngineException('$e');
    }
  }

  /// The instructions and as many of the latest messages as the model can
  /// remember, next to the answer it is going to write.
  Future<List<ChatMessage>> _fitting(ChatRequest request) async {
    // Every message costs a few extra tokens for its role.
    const perMessage = 8;
    var room = _contextSize - request.maxTokens - 64;
    Future<int> cost(ChatMessage m) async =>
        await _llama.getTokenCount(m.text) + perMessage;

    final system = [
      for (final m in request.messages)
        if (m.role == ChatRole.system) m,
    ];
    for (final m in system) {
      room -= await cost(m);
    }
    final kept = <ChatMessage>[];
    for (final m in request.messages.reversed) {
      if (m.role == ChatRole.system) continue;
      room -= await cost(m);
      if (room < 0) break;
      kept.add(m);
    }
    if (kept.isEmpty) {
      throw EngineException('This message is too long for $name.');
    }
    // A conversation has to start with the user.
    while (kept.length > 1 && kept.last.role == ChatRole.assistant) {
      kept.removeLast();
    }
    return [...system, ...kept.reversed];
  }

  @override
  Future<void> dispose() => _llama.dispose();
}

/// An engine that holds memory until it is disposed.
abstract interface class DisposableEngine implements Engine {
  Future<void> dispose();
}
