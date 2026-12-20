import 'dart:async';
import 'dart:io';

import 'chat.dart';
import 'discovery.dart';
import 'expert.dart';
import 'flock_key.dart';
import 'job.dart';
import 'pipe.dart';
import 'relay.dart';
import 'secure_channel.dart';
import 'worker.dart';

/// The devices this one can ask for help.
///
/// It finds devices on the network, connects to them and reconnects when they
/// come back.
class Flock {
  Flock({
    required this.key,
    this.peers = const [],
    this.discover = true,
    this.discoveryPort = defaultDiscoveryPort,
    RelayClient? relay,
    this.relayDelay = const Duration(seconds: 3),
    Worker? local,
  }) : _relay = relay {
    if (local != null) _workers[local.id] = local;
  }

  final FlockKey key;

  /// Devices at known addresses, for networks that block discovery.
  final List<({String host, int port})> peers;
  final bool discover;
  final int discoveryPort;

  RelayClient? _relay;

  /// The way to devices on the internet, if there is one.
  RelayClient? get relay => _relay;

  /// The head start of the local network, which is faster than a relay.
  final Duration relayDelay;

  static const _retryAfter = Duration(seconds: 2);

  final _workers = <String, Worker>{};
  final _changes = StreamController<void>.broadcast();
  final _dialing = <String>{};
  final _notBefore = <String, DateTime>{};
  final _channels = <SecureChannel>{};
  BeaconListener? _listener;
  Timer? _peerTimer;
  Timer? _relayTimer;
  StreamSubscription<void>? _relayChanges;
  bool _closed = false;

  DateTime _lastStranger = DateTime(0);

  /// Whether a device of another flock is lent on this network. People often
  /// start a flock on each device instead of joining the first one.
  bool get strangersNearby =>
      DateTime.now().difference(_lastStranger) < const Duration(seconds: 15);

  /// Addresses that answered but do not have our join code.
  final refused = <String>{};

  List<Worker> get workers => [
    for (final worker in _workers.values)
      if (worker.isConnected) worker,
  ];

  /// Fires when a device joins or leaves.
  Stream<void> get changes => _changes.stream;

  Future<void> open() async {
    if (discover) {
      final listener = _listener = BeaconListener(
        tag: key.tag,
        discoveryPort: discoveryPort,
      );
      listener.found.listen((beacon) {
        if (_workers[beacon.id]?.isConnected ?? false) return;
        unawaited(_dial(beacon.address.address, beacon.port, beacon.id));
      });
      listener.strangers.listen((id) {
        final news = !strangersNearby;
        _lastStranger = DateTime.now();
        if (news && !_closed) _changes.add(null);
      });
      await listener.start();
    }
    if (_relay case final relay?) unawaited(useRelay(relay));
    if (peers.isNotEmpty) {
      void dialAll() {
        for (final peer in peers) {
          unawaited(_dial(peer.host, peer.port, null));
        }
      }

      dialAll();
      _peerTimer = Timer.periodic(_retryAfter, (_) => dialAll());
    }
  }

  /// Also reaches devices over the internet through [relay], or stops when it is
  /// null. Whoever opened it closes it.
  Future<void> useRelay(RelayClient? relay) async {
    _relay = relay;
    _relayTimer?.cancel();
    _relayTimer = null;
    final before = _relayChanges;
    _relayChanges = null;
    await before?.cancel();
    if (relay == null || _closed || _relay != relay) return;
    void dialAll() {
      if (_relay != relay) return;
      for (final id in relay.serving) {
        if (_workers[id]?.isConnected ?? false) continue;
        unawaited(_connect('relay $id', id, () async => relay.dial(id)));
      }
    }

    _relayChanges = relay.changes.listen((_) => Timer(relayDelay, dialAll));
    // Also after a connection that did not work out.
    _relayTimer = Timer.periodic(const Duration(seconds: 10), (_) => dialAll());
    Timer(relayDelay, dialAll);
  }

  /// Connects to a device at a known address, once.
  Future<void> connectTo(String host, int port) async =>
      unawaited(_dial(host, port, null));

  /// Waits until [count] devices are connected or [timeout] has passed.
  Future<void> waitForWorkers(int count, Duration timeout) async {
    if (workers.length >= count) return;
    await changes
        .firstWhere((_) => workers.length >= count, orElse: () {})
        .timeout(timeout, onTimeout: () {});
  }

  Future<void> close() async {
    _closed = true;
    _peerTimer?.cancel();
    _relayTimer?.cancel();
    await _relayChanges?.cancel();
    await _listener?.stop();
    for (final channel in [..._channels]) {
      channel.close();
    }
    await _changes.close();
  }

  Future<void> _dial(String host, int port, String? id) => _connect(
    '$host:$port',
    id,
    () async => SocketPipe(
      await Socket.connect(host, port, timeout: const Duration(seconds: 4)),
    ),
  );

  Future<void> _connect(
    String address,
    String? id,
    Future<BytePipe> Function() openPipe,
  ) async {
    // One device can announce itself on several addresses.
    final target = id ?? address;
    if (_closed ||
        _dialing.contains(target) ||
        _workers.values.any(
          (w) => w is RemoteWorker && w.address == address && w.isConnected,
        ) ||
        DateTime.now().isBefore(_notBefore[address] ?? DateTime(0))) {
      return;
    }
    _dialing.add(target);
    SecureChannel? channel;
    try {
      channel = await SecureChannel.dial(await openPipe(), key);
      _channels.add(channel);
      await channel.send({'type': 'hello'});
      final messages = StreamIterator(channel.messages);
      if (!await messages.moveNext().timeout(SecureChannel.handshakeTimeout)) {
        // A device with another join code hangs up on our hello.
        throw WrongFlockException();
      }
      if (messages.current
          case {
                'type': 'hello',
                'id': final String id,
                'name': final String name,
                'engine': final String engine,
                'slots': final int slots,
              } &&
              final hello when slots > 0) {
        if (_closed || (_workers[id]?.isConnected ?? false)) return;
        refused.remove(address);
        final worker = RemoteWorker._(
          channel,
          id: id,
          address: address,
          name: _printable(name),
          engineName: _printable(engine),
          slots: slots.clamp(1, 64),
          // Devices with version 0.1 do not send these.
          canChat: hello['chat'] == true,
          modelBytes: switch (hello['model_bytes']) {
            final int bytes when bytes > 0 => bytes,
            _ => 0,
          },
          isComputer: hello['computer'] == true,
          experts: [
            if (hello['experts'] case final List<Object?> experts)
              for (final expert in experts.take(16)) ?Expert.fromJson(expert),
          ],
        );
        _workers[id] = worker;
        _changes.add(null);
        _dialing.remove(target);
        await worker._listen(messages);
        if (!_closed) _changes.add(null);
      }
    } on WrongFlockException {
      refused.add(address);
      _notBefore[address] = DateTime.now().add(const Duration(seconds: 30));
    } on Exception {
      _notBefore[address] = DateTime.now().add(_retryAfter);
    } finally {
      _dialing.remove(target);
      channel?.close();
      _channels.remove(channel);
    }
  }

  /// Names come from other devices and are printed in a terminal.
  static String _printable(String text) {
    final clean = text.replaceAll(RegExp(r'[\x00-\x1f\x7f-\x9f]'), '');
    return clean.length > 40 ? clean.substring(0, 40) : clean;
  }
}

/// Another device in the flock.
class RemoteWorker implements Worker {
  RemoteWorker._(
    this._channel, {
    required this.id,
    required this.address,
    required this.name,
    required this.engineName,
    required this.slots,
    required this.canChat,
    required this.modelBytes,
    required this.isComputer,
    required this.experts,
  });

  final SecureChannel _channel;
  final String address;

  /// Whether the connection goes through a relay.
  bool get isRemote => address.startsWith('relay ');
  @override
  final String id;
  @override
  final String name;
  @override
  final String engineName;
  @override
  final int slots;
  @override
  final bool canChat;
  @override
  final int modelBytes;
  @override
  final bool isComputer;
  @override
  final List<Expert> experts;

  /// A device that stays silent this long has left the conversation.
  static const _chatLease = Duration(seconds: 8);

  bool _connected = true;
  int _next = 0;
  final _waiting =
      <String, ({Completer<Answer> answer, StreamController<void> alive})>{};
  final _chats = <String, _Chat>{};

  @override
  bool get isConnected => _connected;

  @override
  Attempt start(Job job, {required int seed, required Duration lease}) {
    // Job ids can hold file names, which are nobody else's business.
    final wireId = '${++_next}';
    final waiting = (
      answer: Completer<Answer>(),
      alive: StreamController<void>(),
    );
    if (!_connected) {
      waiting.answer.completeError(WorkerLost());
    } else {
      _channel.send({
        'type': 'job',
        'id': wireId,
        'system': job.system,
        'prompt': job.prompt,
        'max_tokens': job.maxTokens,
        'temperature': job.temperature,
        'seed': seed,
        'lease_ms': lease.inMilliseconds,
        if (job.templateArgs.isNotEmpty) 'template_args': job.templateArgs,
      }).ignore();
      // After sending, because a job that is too large throws.
      _waiting[wireId] = waiting;
    }
    return Attempt(
      answer: waiting.answer.future,
      alive: waiting.alive.stream,
      cancel: () {
        if (_waiting.remove(wireId) == null) return;
        _channel.send({'type': 'cancel', 'id': wireId}).ignore();
      },
    );
  }

  @override
  Stream<String> chat(ChatRequest request) {
    final wireId = 'c${++_next}';
    late final _Chat chat;
    chat = _Chat(
      lease: _chatLease,
      onListen: () {
        if (!_connected) return chat.fail(WorkerLost());
        try {
          _channel.send({
            'type': 'chat',
            'id': wireId,
            'messages': [for (final m in request.messages) m.toJson()],
            'max_tokens': request.maxTokens,
            'temperature': request.temperature,
            'lease_ms': _chatLease.inMilliseconds,
          }).ignore();
        } on ArgumentError {
          return chat.fail(ChatException('the conversation is too long'));
        }
        _chats[wireId] = chat;
      },
      onEnd: () {
        if (_chats.remove(wireId) == null) return;
        _channel.send({'type': 'cancel', 'id': wireId}).ignore();
      },
    );
    return chat.stream;
  }

  Future<void> _listen(StreamIterator<Map<String, Object?>> messages) async {
    try {
      while (await messages.moveNext()) {
        switch (messages.current) {
          case {'type': 'alive', 'id': final String id}:
            _waiting[id]?.alive.add(null);
            _chats[id]?.renew();
          case {
            'type': 'text',
            'id': final String id,
            'text': final String text,
          }:
            _chats[id]?.add(text);
          case {'type': 'end', 'id': final String id}:
            _chats.remove(id)?.finish();
          case {
            'type': 'answer',
            'id': final String id,
            'text': final String text,
            'tokens': final int tokens,
            'ms': final int ms,
          }:
            _waiting
                .remove(id)
                ?.answer
                .complete(
                  Answer(
                    text,
                    tokens: tokens,
                    elapsed: Duration(milliseconds: ms),
                  ),
                );
          case {
            'type': 'failed',
            'id': final String id,
            'reason': final String reason,
          }:
            _waiting.remove(id)?.answer.completeError(Exception(reason));
            _chats.remove(id)?.fail(ChatException(reason));
          case {'type': 'busy', 'id': final String id}:
            _waiting.remove(id)?.answer.completeError(WorkerBusy());
            _chats.remove(id)?.fail(WorkerBusy());
        }
      }
    } finally {
      _connected = false;
      for (final waiting in [..._waiting.values]) {
        waiting.answer.completeError(WorkerLost());
      }
      _waiting.clear();
      final chats = [..._chats.values];
      _chats.clear();
      for (final chat in chats) {
        chat.fail(WorkerLost());
      }
    }
  }
}

/// One answer that another device is writing.
class _Chat {
  _Chat({
    required this.lease,
    required void Function() onListen,
    required this.onEnd,
  }) {
    _text = StreamController<String>(
      onListen: () {
        renew();
        onListen();
      },
      onCancel: _end,
    );
  }

  final Duration lease;

  /// Called once, when nobody waits for the answer any more.
  final void Function() onEnd;
  late final StreamController<String> _text;
  Timer? _silence;
  bool _ended = false;

  Stream<String> get stream => _text.stream;

  void renew() {
    _silence?.cancel();
    _silence = Timer(lease, () => fail(WorkerLost()));
  }

  void add(String text) {
    if (_ended) return;
    renew();
    _text.add(text);
  }

  void finish() {
    if (_ended) return;
    _end();
    unawaited(_text.close());
  }

  void fail(Object error) {
    if (_ended) return;
    _text.addError(error);
    finish();
  }

  void _end() {
    if (_ended) return;
    _ended = true;
    _silence?.cancel();
    onEnd();
  }
}
