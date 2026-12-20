import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'chat.dart';
import 'discovery.dart';
import 'engine.dart';
import 'expert.dart';
import 'flock_key.dart';
import 'job.dart';
import 'pipe.dart';
import 'relay.dart';
import 'secure_channel.dart';

/// Lends this device to the flock: it accepts jobs, runs them on [engine] and
/// sends the answers back.
///
/// A job is only text for the model. Nothing a job contains is ever run as
/// code or opened as a file.
class WorkerServer {
  WorkerServer({
    required this.key,
    required this.engine,
    required this.name,
    this.slots = 1,
    this.port = 0,
    this.announce = true,
    this.discoveryPort = defaultDiscoveryPort,
    this.canWork,
    this.isComputer = true,
    this.experts = const [],
    RelayClient? relay,
    String? id,
    this.log,
  }) : _relay = relay,
       id = id ?? relay?.id ?? newDeviceId();

  final FlockKey key;
  final Engine engine;
  final String name;

  /// How many jobs run at the same time.
  final int slots;
  final int port;
  final bool announce;
  final int discoveryPort;

  /// Asked before each job. A phone can refuse while it is hot or not
  /// charging, and the job goes to another device.
  final bool Function()? canWork;
  final bool isComputer;

  /// What the model of [engine] is good at, if we know it.
  final List<Expert> experts;

  final void Function(String message)? log;
  final String id;

  static const _maxConnections = 32;
  static const _maxTokens = 8192;

  RelayClient? _relay;
  ServerSocket? _server;
  BeaconSender? _beacon;
  final _pipes = <BytePipe>{};
  final _running = <CancelToken>{};

  int get boundPort => _server!.port;

  Future<void> start() async {
    final server = _server = await ServerSocket.bind(
      InternetAddress.anyIPv4,
      port,
    );
    server.listen((socket) => _accept(SocketPipe(socket)));
    _relay?.serve(_accept);
    if (announce) {
      _beacon = BeaconSender(
        tag: key.tag,
        id: id,
        port: server.port,
        discoveryPort: discoveryPort,
      );
      await _beacon!.start();
    }
  }

  /// Also accepts devices over the internet through [relay], which must have the
  /// same [id], or stops when it is null.
  void useRelay(RelayClient? relay) {
    if (_relay == relay) return;
    _relay?.serve(null);
    _relay = relay;
    if (_server != null) relay?.serve(_accept);
  }

  void _accept(BytePipe pipe) {
    if (_pipes.length >= _maxConnections) return pipe.close();
    _pipes.add(pipe);
    unawaited(_serve(pipe).whenComplete(() => _pipes.remove(pipe)));
  }

  /// Leaves the flock at once. Unfinished jobs go to other devices.
  Future<void> stop() async {
    _beacon?.stop();
    _relay?.serve(null);
    for (final cancel in [..._running]) {
      cancel.cancel();
    }
    for (final pipe in [..._pipes]) {
      pipe.close();
    }
    await _server?.close();
  }

  Future<void> _serve(BytePipe pipe) async {
    final mine = <String, CancelToken>{};
    SecureChannel? channel;
    try {
      channel = await SecureChannel.accept(pipe, key);
      // A stranger can connect but not say hello, so do not wait for long.
      final strangerTimer = Timer(SecureChannel.handshakeTimeout, pipe.close);
      var welcomed = false;
      try {
        await for (final message in channel.messages) {
          switch (message) {
            case {'type': 'hello'} when !welcomed:
              welcomed = true;
              strangerTimer.cancel();
              await channel.send({
                'type': 'hello',
                'id': id,
                'name': name,
                'engine': engine.name,
                'slots': slots,
                'computer': isComputer,
                if (experts.isNotEmpty)
                  'experts': [for (final e in experts) e.toJson()],
                // Nobody should chat with a model that only translates. Devices
                // with version 0.3 know nothing of experts, but they know this.
                if (engine case final ChatEngine e
                    when areGeneral(experts)) ...{
                  'chat': true,
                  'model_bytes': e.modelBytes,
                },
              });
            case {
                      'type': 'job',
                      'id': final String jobId,
                      'system': final String system,
                      'prompt': final String prompt,
                      'max_tokens': final int maxTokens,
                      'temperature': final num temperature,
                      'seed': final int seed,
                      'lease_ms': final int leaseMs,
                    } &&
                    final request
                when welcomed && !mine.containsKey(jobId):
              if (_running.length >= slots || !(canWork?.call() ?? true)) {
                await channel.send({'type': 'busy', 'id': jobId});
                continue;
              }
              final cancel = mine[jobId] = CancelToken();
              _running.add(cancel);
              final job = Job(
                id: jobId,
                system: system,
                prompt: prompt,
                maxTokens: maxTokens.clamp(1, _maxTokens),
                temperature: temperature.toDouble().clamp(0, 2),
                templateArgs: templateArgsFrom(request['template_args']),
              );
              unawaited(
                _run(channel, job, seed, leaseMs, cancel).whenComplete(() {
                  _running.remove(cancel);
                  mine.remove(jobId);
                }),
              );
            case {
                  'type': 'chat',
                  'id': final String chatId,
                  'messages': final List<Object?> messages,
                  'max_tokens': final int maxTokens,
                  'temperature': final num temperature,
                  'lease_ms': final int leaseMs,
                }
                when welcomed && !mine.containsKey(chatId):
              if (engine is! ChatEngine ||
                  _running.length >= slots ||
                  !(canWork?.call() ?? true)) {
                await channel.send({'type': 'busy', 'id': chatId});
                continue;
              }
              final cancel = mine[chatId] = CancelToken();
              _running.add(cancel);
              final request = ChatRequest(
                [for (final m in messages) ChatMessage.fromJson(m)],
                maxTokens: maxTokens.clamp(1, _maxTokens),
                temperature: temperature.toDouble().clamp(0, 2),
              );
              unawaited(
                _chat(channel, chatId, request, leaseMs, cancel).whenComplete(
                  () {
                    _running.remove(cancel);
                    mine.remove(chatId);
                  },
                ),
              );
            case {'type': 'cancel', 'id': final String jobId}:
              mine[jobId]?.cancel();
          }
        }
      } finally {
        strangerTimer.cancel();
      }
    } on WrongFlockException {
      log?.call('Refused ${pipe.remote}: wrong join code');
    } on TimeoutException {
      // Connected but never spoke.
    } on SocketException {
      // Left during the handshake.
    } on FormatException {
      log?.call('Closed a connection that sent an unreadable message');
    } finally {
      for (final cancel in [...mine.values]) {
        cancel.cancel();
      }
      channel?.close();
      pipe.close();
    }
  }

  /// Writes one answer of a conversation and sends it while it grows.
  Future<void> _chat(
    SecureChannel channel,
    String id,
    ChatRequest request,
    int leaseMs,
    CancelToken cancel,
  ) => _report(channel, id, leaseMs, cancel, 'chat', () async {
    // Several words per message: one message per word would cost a phone more
    // than the words are worth.
    final waiting = StringBuffer();
    void flush() {
      if (waiting.isEmpty) return;
      unawaited(
        channel.send({'type': 'text', 'id': id, 'text': waiting.toString()}),
      );
      waiting.clear();
    }

    final timer = Timer.periodic(const Duration(milliseconds: 60), (_) {
      flush();
    });
    try {
      await for (final text in (engine as ChatEngine).chat(
        request,
        cancel: cancel,
      )) {
        if (cancel.isCancelled) return;
        waiting.write(text);
      }
    } finally {
      timer.cancel();
    }
    if (cancel.isCancelled) return;
    flush();
    await channel.send({'type': 'end', 'id': id});
  });

  Future<void> _run(
    SecureChannel channel,
    Job job,
    int seed,
    int leaseMs,
    CancelToken cancel,
  ) => _report(channel, job.id, leaseMs, cancel, 'job', () async {
    final answer = await engine.run(job, seed: seed, cancel: cancel);
    if (cancel.isCancelled) return;
    await channel.send({
      'type': 'answer',
      'id': job.id,
      'text': answer.text,
      'tokens': answer.tokens,
      'ms': answer.elapsed.inMilliseconds,
    });
  });

  /// Runs [work] and tells the asker that this device is alive, or why the work
  /// failed.
  Future<void> _report(
    SecureChannel channel,
    String id,
    int leaseMs,
    CancelToken cancel,
    String what,
    Future<void> Function() work,
  ) async {
    log?.call('Working on $what $id');
    // Tells the asker that this device is still here and still busy.
    final alive = Timer.periodic(
      Duration(milliseconds: max(50, leaseMs ~/ 3)),
      (_) => unawaited(channel.send({'type': 'alive', 'id': id})),
    );
    try {
      await work();
    } catch (e) {
      // Whatever an engine throws, the asker must hear that the job failed.
      if (cancel.isCancelled) return;
      log?.call('Could not finish $what $id: $e');
      final reason = '$e';
      await channel.send({
        'type': 'failed',
        'id': id,
        'reason': reason.substring(0, min(500, reason.length)),
      });
    } finally {
      alive.cancel();
    }
  }
}
