// Loads a model with and without an RPC worker, and says how fast it writes.
//
//   packaging/rpc/build_module.sh macos
//   build/rpc/macos/ggml-rpc-server -H 127.0.0.1 -p 50070 &
//   flutter build macos --debug -t tool/rpc_probe.dart
//   MODEL=/path/to/model.gguf RPC=127.0.0.1:50070 \
//     build/macos/Build/Products/Debug/SmolFlock.app/Contents/MacOS/SmolFlock
//
// The app is sandboxed: the module and the model have to be inside its folder,
// ~/Library/Containers/io.github.zamansheikh.smolflock/Data. Set RPC_MODULE to
// the module there. Without RPC, the model runs on this device alone.
//
// An Android app has no environment, so there the same names are given with
// --dart-define, and the module is libggml-rpc.so in the app's libraries. There
// llamadart 0.28 keeps every layer on the processor, so the worker gets none.
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:llamadart/llamadart.dart';
import 'package:smolflock_app/rpc.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? setting(String name) =>
      Platform.environment[name] ??
      switch (name) {
        'RPC' => const String.fromEnvironment('RPC'),
        'MODEL' => const String.fromEnvironment('MODEL'),
        _ => const String.fromEnvironment('RPC_MODULE'),
      }.nonEmpty;
  final endpoint = setting('RPC');
  if (endpoint != null) {
    final rpc = RpcBackend.load(setting('RPC_MODULE') ?? 'libggml-rpc.so');
    if (rpc == null) {
      print('The RPC module cannot be loaded.');
      exit(1);
    }
    rpc.add(endpoint);
  }
  final llama = await LlamaEngine.load(
    LlamaModel(ModelSource.path(setting('MODEL')!)),
    params: const ModelParams(contextSize: 2048),
  );
  var tokens = 0;
  final watch = Stopwatch()..start();
  for (final question in [
    'Explain in about 150 words why the sky is blue.',
    'List ten tips for saving battery on a phone.',
    'Write a short letter to a landlord asking to fix a broken heater.',
  ]) {
    final answer = await llama
        .create(
          [LlamaChatMessage.fromText(role: LlamaChatRole.user, text: question)],
          params: const GenerationParams(maxTokens: 128, temp: 0),
          enableThinking: false,
        )
        .collect();
    tokens += answer.usage?.completionTokens ?? 0;
  }
  print(
    '${endpoint == null ? 'This device alone' : 'With $endpoint'}: '
    '$tokens tokens, '
    '${(tokens / watch.elapsedMilliseconds * 1000).toStringAsFixed(1)} per second',
  );
  await llama.dispose();
  exit(0);
}

extension on String {
  String? get nonEmpty => isEmpty ? null : this;
}
