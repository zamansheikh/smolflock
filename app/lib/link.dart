import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:smolflock/smolflock.dart';

import 'lender.dart';
import 'local_model.dart';

/// Keeps this device connected to the others in its flock.
class FlockLink extends ChangeNotifier {
  FlockLink({
    required this.flockKey,
    required this.lender,
    required this.model,
    this.discover = true,
  });

  final FlockKey flockKey;
  final Lender lender;
  final LocalModel model;
  final bool discover;

  Flock? _flock;
  RelayClient? _relay;
  StreamSubscription<void>? _relayChanges;
  int? _ownPort;
  String _name = '';

  /// Why other devices cannot be found, for the user.
  String? problem;

  Flock? get flock => _flock;

  /// The relay for connections over the internet, or null without them.
  Uri? get relayUrl => lender.settings.relay;

  /// Whether the relay answers.
  bool get isRelayConnected => _relay?.isConnected ?? false;

  /// Whether somebody nearby uses another flock.
  bool get strangersNearby => _flock?.strangersNearby ?? false;

  /// What another device needs to join.
  FlockInvite get invite => FlockInvite(flockKey, relay: relayUrl);

  Future<void> useRelay(Uri? url) async {
    lender.settings.relay = url;
    await _connectRelay();
    _changed();
  }

  Future<void> _connectRelay() async {
    final before = _relay;
    await _relayChanges?.cancel();
    final url = relayUrl;
    final relay = _relay = url == null || _flock == null
        ? null
        : RelayClient(url, flockKey, id: lender.id);
    lender.useRelay(relay);
    await _flock?.useRelay(relay);
    await before?.close();
    _relayChanges = relay?.changes.listen((_) => _changed());
    relay?.open();
  }

  /// All devices that can do jobs, with this one if it is lent.
  List<Worker> get devices => _flock?.workers ?? const [];

  /// The other devices.
  List<Worker> get others => [
    for (final device in devices)
      if (device.id != lender.id) device,
  ];

  /// Everyone who can help with a chat. This device takes part as soon as it has
  /// a model, lent or not.
  List<Worker> get team => [
    ...others,
    if (model.isReady)
      LocalChatWorker(
        model,
        name: 'This ${lender.phone.noun}',
        isComputer: !lender.phone.isHandheld,
      ),
  ];

  /// Fires when [team] may have changed.
  Stream<void> get teamChanges => _flock?.changes ?? const Stream.empty();

  /// Starts to look for devices.
  Future<void> open() async {
    if (_flock != null) return;
    final flock = _flock = Flock(key: flockKey, discover: discover);
    flock.changes.listen((_) => _changed());
    lender.addListener(_useOwnDevice);
    model.addListener(_changed);
    _name = await lender.phone.name();
    await hearOthers(on: true);
    try {
      await flock.open();
    } on SocketException catch (e) {
      problem = 'Cannot look for devices on this network: ${e.message}';
      _changed();
    }
    _useOwnDevice();
    await _connectRelay();
  }

  /// What other devices call this one.
  String get name => _name;

  /// Listening for new devices costs a little power, so a phone only does it
  /// while the app is on screen. Connected devices stay connected.
  Future<void> hearOthers({required bool on}) =>
      lender.phone.hearOthers(on: on);

  Future<void> close() async {
    lender.removeListener(_useOwnDevice);
    model.removeListener(_changed);
    final flock = _flock;
    _flock = null;
    lender.useRelay(null);
    await _relayChanges?.cancel();
    await _relay?.close();
    await hearOthers(on: false);
    await flock?.close();
  }

  void _changed() {
    if (_flock != null) notifyListeners();
  }

  /// This device is in the flock like any other once it is lent.
  void _useOwnDevice() {
    final port = lender.port;
    if (port != null && port != _ownPort) {
      unawaited(_flock?.connectTo('127.0.0.1', port));
    }
    _ownPort = port;
  }
}
