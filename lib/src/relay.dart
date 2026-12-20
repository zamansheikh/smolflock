import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'flock_key.dart';
import 'pipe.dart';

/// How devices talk to a relay; see docs/protocol.md.
///
/// A relay frame is one byte of [RelayFrame] type, 8 bytes for the other device,
/// 8 bytes for the stream, and the data.
enum RelayFrame {
  open,
  data,
  close;

  static const headerBytes = 17;

  Uint8List encode(String device, String stream, [List<int> data = const []]) =>
      (BytesBuilder(copy: false)
            ..addByte(index)
            ..add(_bytes(device))
            ..add(_bytes(stream))
            ..add(data))
          .takeBytes();

  /// Null if [frame] is not valid.
  static ({RelayFrame type, String device, String stream, Uint8List data})?
  decode(List<int> frame) {
    if (frame.length < headerBytes || frame[0] >= values.length) return null;
    return (
      type: values[frame[0]],
      device: _hex(frame, 1),
      stream: _hex(frame, 9),
      data: Uint8List.fromList(frame.sublist(headerBytes)),
    );
  }

  static Uint8List _bytes(String id) => Uint8List.fromList([
    for (var i = 0; i < 16; i += 2)
      int.parse(id.substring(i, i + 2), radix: 16),
  ]);

  static String _hex(List<int> bytes, int from) => [
    for (final b in bytes.skip(from).take(8))
      b.toRadixString(16).padLeft(2, '0'),
  ].join();
}

extension on WebSocket {
  /// Sends [message], or does nothing if the other side has just left: closing
  /// is noticed a moment later than it happens.
  void send(Object message) {
    try {
      add(message);
    } on StateError {
      // `onDone` follows.
    }
  }
}

/// A random id of 16 hexadecimal digits.
String newDeviceId() {
  final random = Random.secure();
  return List.generate(
    8,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

/// Connects the devices of a flock over the internet.
///
/// The relay sees which addresses meet in a room, when, and how much they
/// send. It cannot read anything: the devices encrypt everything with the join
/// code before it reaches the relay, exactly like on a local network.
class RelayClient {
  RelayClient(this.url, this.key, {String? id}) : id = id ?? newDeviceId();

  /// Such as `wss://relay.example.com`.
  final Uri url;
  final FlockKey key;

  /// How the other devices address this one.
  final String id;

  static const _maxData = 60 * 1024;

  final _changes = StreamController<void>.broadcast();
  final _streams = <(String, String), _RelayPipe>{};
  void Function(BytePipe pipe)? _onPipe;
  WebSocket? _socket;
  Timer? _retry;
  int _failures = 0;
  bool _open = false;

  /// The other devices that accept work, by id.
  Set<String> serving = {};

  bool get isConnected => _socket != null;

  /// Fires when [serving] or [isConnected] changes.
  Stream<void> get changes => _changes.stream;

  /// Connects, and connects again whenever the connection is lost.
  void open() {
    if (_open) return;
    _open = true;
    unawaited(_connect());
  }

  Future<void> close() async {
    _open = false;
    _retry?.cancel();
    final socket = _socket;
    _drop();
    await socket?.close();
  }

  /// Accepts connections from other devices and passes them to [onPipe], or
  /// stops when it is null.
  void serve(void Function(BytePipe pipe)? onPipe) {
    _onPipe = onPipe;
    _sayWhetherServing();
  }

  /// Opens a connection to the device with [device] as its id.
  BytePipe dial(String device) {
    final stream = newDeviceId();
    final pipe = _streams[(device, stream)] = _RelayPipe(
      this,
      device,
      stream,
      isDialed: true,
    );
    _send(RelayFrame.open, device, stream);
    return pipe;
  }

  void _sayWhetherServing() =>
      _socket?.send(jsonEncode({'serving': _onPipe != null}));

  void _send(
    RelayFrame type,
    String device,
    String stream, [
    Uint8List? data,
  ]) => _socket?.send(type.encode(device, stream, data ?? const []));

  Future<void> _connect() async {
    try {
      final base = url.toString().replaceFirst(RegExp(r'/+$'), '');
      final socket = await WebSocket.connect(
        '$base/v1/${key.room}/$id',
      ).timeout(const Duration(seconds: 10));
      if (!_open) return await socket.close();
      // Notices a lost connection, and keeps routers from forgetting it.
      socket.pingInterval = const Duration(seconds: 20);
      _socket = socket;
      _failures = 0;
      _sayWhetherServing();
      _changes.add(null);
      socket.listen(
        _receive,
        onDone: () => _lost(socket),
        onError: (_) => _lost(socket),
      );
    } on Exception {
      _retryLater();
    }
  }

  void _lost(WebSocket socket) {
    if (_socket != socket) return;
    _drop();
    _retryLater();
  }

  void _drop() {
    _socket = null;
    serving = {};
    for (final pipe in [..._streams.values]) {
      pipe._ended();
    }
    _streams.clear();
    if (!_changes.isClosed) _changes.add(null);
  }

  void _retryLater() {
    if (!_open) return;
    // 1 s, 2 s, 4 s and so on, up to a minute, and never all at once.
    final seconds = min(60, 1 << min(_failures++, 6));
    _retry = Timer(
      Duration(milliseconds: seconds * (700 + Random().nextInt(600))),
      () => unawaited(_connect()),
    );
  }

  void _receive(Object? message) {
    if (message is String) {
      try {
        if (jsonDecode(message) case {'serving': final List<Object?> ids}) {
          serving = {...ids.whereType<String>()}..remove(id);
          // A device that lost its connection cannot say goodbye.
          for (final pipe in [..._streams.values]) {
            if (!pipe.isDialed || serving.contains(pipe.device)) continue;
            _streams.remove((pipe.device, pipe.stream));
            pipe._ended();
          }
          _changes.add(null);
        }
      } on FormatException {
        // Not from a relay we understand.
      }
      return;
    }
    final frame = RelayFrame.decode(message! as List<int>);
    if (frame == null) return;
    final address = (frame.device, frame.stream);
    switch (frame.type) {
      case RelayFrame.open:
        final onPipe = _onPipe;
        if (onPipe == null || _streams.containsKey(address)) {
          _send(RelayFrame.close, frame.device, frame.stream);
          return;
        }
        final pipe = _streams[address] = _RelayPipe(
          this,
          frame.device,
          frame.stream,
        );
        onPipe(pipe);
      case RelayFrame.data:
        _streams[address]?._incoming.add(frame.data);
      case RelayFrame.close:
        _streams.remove(address)?._ended();
    }
  }
}

class _RelayPipe implements BytePipe {
  _RelayPipe(this.client, this.device, this.stream, {this.isDialed = false});

  final RelayClient client;
  final String device;
  final String stream;

  /// Whether we asked for this connection, so the other device has to be one
  /// that accepts work.
  final bool isDialed;
  final _incoming = StreamController<Uint8List>();
  bool _closed = false;

  @override
  Stream<Uint8List> get incoming => _incoming.stream;

  @override
  String get remote => 'the internet';

  @override
  void add(Uint8List bytes) {
    if (_closed) return;
    for (var i = 0; i < bytes.length; i += RelayClient._maxData) {
      client._send(
        RelayFrame.data,
        device,
        stream,
        Uint8List.sublistView(
          bytes,
          i,
          min(i + RelayClient._maxData, bytes.length),
        ),
      );
    }
  }

  @override
  void close() {
    if (_closed) return;
    client._streams.remove((device, stream));
    client._send(RelayFrame.close, device, stream);
    _ended();
  }

  void _ended() {
    if (_closed) return;
    _closed = true;
    unawaited(_incoming.close());
  }
}

/// A relay that anyone can run: `smolflock relay`.
///
/// It only passes frames on between devices in the same room. It keeps nothing,
/// and it cannot read what it passes on.
class RelayServer {
  RelayServer({
    this.address = '0.0.0.0',
    this.port = 47480,
    this.maxDevices = 1000,
    this.maxDevicesPerRoom = 32,
    this.maxConnectionsPerAddress = 64,
    this.bytesPerSecond = 2 * 1024 * 1024,
    this.trustProxy = false,
  });

  final String address;
  final int port;

  /// For all flocks together, so that a relay cannot crowd out whatever else
  /// runs on the same server.
  final int maxDevices;
  final int maxDevicesPerRoom;
  final int maxConnectionsPerAddress;

  /// What one device may send on average. Short bursts may be larger.
  final int bytesPerSecond;

  /// Whether a web server in front tells the real address of a device.
  final bool trustProxy;

  static final _path = RegExp(r'^/v1/([0-9a-f]{32})/([0-9a-f]{16})$');
  static const _maxFrame = 64 * 1024;

  HttpServer? _server;
  final _rooms = <String, Map<String, _RelayDevice>>{};
  final _perAddress = <String, int>{};

  int get boundPort => _server!.port;
  int get rooms => _rooms.length;
  int get devices => _rooms.values.fold(0, (sum, room) => sum + room.length);

  Future<void> start() async {
    final server = _server = await HttpServer.bind(address, port);
    server.listen((request) => unawaited(_handle(request)));
  }

  Future<void> stop() async {
    for (final room in [..._rooms.values]) {
      for (final device in [...room.values]) {
        unawaited(device.socket.close(WebSocketStatus.goingAway));
      }
    }
    await _server?.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    Future<void> refuse(int status, String text) async {
      request.response
        ..statusCode = status
        ..write(text);
      await request.response.close();
    }

    if (request.uri.path == '/') {
      return refuse(HttpStatus.ok, 'SmolFlock relay\n');
    }
    final match = _path.firstMatch(request.uri.path);
    if (match == null || !WebSocketTransformer.isUpgradeRequest(request)) {
      return refuse(HttpStatus.notFound, 'Not found\n');
    }
    final (roomId, id) = (match[1]!, match[2]!);
    final from =
        (trustProxy ? request.headers.value('x-forwarded-for') : null)
            ?.split(',')
            .last
            .trim() ??
        request.connectionInfo!.remoteAddress.address;
    final known = _rooms[roomId];
    if ((_perAddress[from] ?? 0) >= maxConnectionsPerAddress ||
        (known != null &&
            !known.containsKey(id) &&
            known.length >= maxDevicesPerRoom)) {
      return refuse(HttpStatus.tooManyRequests, 'Too many connections\n');
    }
    if (devices >= maxDevices) {
      return refuse(HttpStatus.serviceUnavailable, 'This relay is full\n');
    }
    _perAddress[from] = (_perAddress[from] ?? 0) + 1;
    final WebSocket socket;
    try {
      socket = await WebSocketTransformer.upgrade(request);
    } on Exception {
      _forget(from);
      return;
    }
    socket.pingInterval = const Duration(seconds: 30);
    final room = _rooms.putIfAbsent(roomId, () => {});
    final device = _RelayDevice(socket);
    // A device that lost its connection may come back before we notice.
    final old = room[id];
    room[id] = device;
    if (old != null) unawaited(old.socket.close(WebSocketStatus.goingAway));
    _tellServing(room, only: device);

    void left() {
      if (device.gone) return;
      device.gone = true;
      _forget(from);
      if (room[id] != device) return;
      room.remove(id);
      if (room.isEmpty) {
        _rooms.remove(roomId);
      } else if (device.serving) {
        _tellServing(room);
      }
    }

    socket.listen(
      (message) {
        if (!device.withinLimits(message, bytesPerSecond, _maxFrame)) {
          unawaited(socket.close(WebSocketStatus.policyViolation, 'Too much'));
          return;
        }
        if (message is String) {
          try {
            if (jsonDecode(message) case {
              'serving': final bool serving,
            } when serving != device.serving) {
              device.serving = serving;
              _tellServing(room);
            }
          } on FormatException {
            // Ignored, like everything else we do not understand.
          }
          return;
        }
        final frame = RelayFrame.decode(message as List<int>);
        if (frame == null) return;
        final to = room[frame.device];
        if (to == null) {
          if (frame.type != RelayFrame.close) {
            socket.send(RelayFrame.close.encode(frame.device, frame.stream));
          }
          return;
        }
        to.socket.send(frame.type.encode(id, frame.stream, frame.data));
      },
      onDone: left,
      onError: (_) => left(),
    );
  }

  void _forget(String from) {
    final left = (_perAddress[from] ?? 1) - 1;
    if (left <= 0) {
      _perAddress.remove(from);
    } else {
      _perAddress[from] = left;
    }
  }

  void _tellServing(Map<String, _RelayDevice> room, {_RelayDevice? only}) {
    final message = jsonEncode({
      'serving': [
        for (final MapEntry(key: id, value: device) in room.entries)
          if (device.serving) id,
      ],
    });
    for (final device in only == null ? room.values : [only]) {
      device.socket.send(message);
    }
  }
}

class _RelayDevice {
  _RelayDevice(this.socket);

  final WebSocket socket;
  bool serving = false;
  bool gone = false;
  final _watch = Stopwatch()..start();
  double _budget = 0;
  int _last = 0;

  /// Whether the device stays within its limits. The unused part of ten seconds
  /// is kept for bursts.
  bool withinLimits(Object? message, int perSecond, int maxFrame) {
    final size = message is String
        ? message.length
        : (message! as List<int>).length;
    final now = _watch.elapsedMilliseconds;
    if (_last == 0) _budget = perSecond * 10.0;
    _budget = min(perSecond * 10.0, _budget + (now - _last) * perSecond / 1000);
    _last = max(now, 1);
    _budget -= size + 64;
    return size <= maxFrame && _budget >= 0;
  }
}
