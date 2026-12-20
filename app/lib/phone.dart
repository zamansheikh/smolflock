import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Battery and heat, as the phone reports them.
class PhoneStatus {
  const PhoneStatus({
    required this.battery,
    required this.charging,
    this.celsius,
    this.heat = 0,
  });

  /// From 0 to 100.
  final int battery;
  final bool charging;

  /// The temperature of the battery, or null on an iPhone, which keeps it secret.
  final double? celsius;

  /// Android's thermal status: 0 is none, 3 is severe, 6 is shutdown. An iPhone
  /// translates its own into it.
  final int heat;
}

/// Decides when the phone may work, so that lending it never harms it.
class LendingRules {
  const LendingRules({this.onlyWhileCharging = true});

  final bool onlyWhileCharging;

  static const coolingDown = 'Cooling down';

  static const _tooWarm = 43.0;
  static const _coolAgain = 39.5;
  static const _severe = 3;
  static const _lowBattery = 30;

  /// Why the phone must rest, or null if it may work.
  ///
  /// A phone that is already [cooling] has to get well below the limit first;
  /// otherwise it would stop and start all the time.
  String? reasonToRest(PhoneStatus? status, {bool cooling = false}) {
    if (status == null) return 'Reading the battery';
    final limit = cooling ? _coolAgain : _tooWarm;
    if (status.heat >= (cooling ? _severe - 1 : _severe) ||
        (status.celsius ?? 0) >= limit) {
      return coolingDown;
    }
    if (onlyWhileCharging && !status.charging) return 'Waiting for a charger';
    if (!status.charging && status.battery < _lowBattery) {
      return 'Battery below $_lowBattery%';
    }
    return null;
  }
}

/// What the app needs from the device it runs on. Tests replace it.
abstract interface class Phone {
  /// What to call the device in a sentence.
  String get noun;

  /// Whether it has a camera to scan with, and a battery and heat to mind.
  bool get isHandheld;

  /// Whether the app goes on when it is not on screen.
  bool get worksInBackground;

  /// A null stands for a tap on Stop in the notification.
  Stream<PhoneStatus?> get status;
  Future<String> name();
  Future<void> askToNotify();
  Future<void> keepAwake(String notification);
  Future<void> letSleep();

  /// Lets announcements from other devices through while [on].
  Future<void> hearOthers({required bool on});
}

/// A Mac or a Windows PC. It has a fan, so there is nothing to protect.
class Computer implements Phone {
  @override
  String get noun => 'computer';

  @override
  bool get isHandheld => false;

  @override
  bool get worksInBackground => true;

  @override
  Stream<PhoneStatus?> get status => Stream.value(
    const PhoneStatus(battery: 100, charging: true, celsius: 25),
  );

  @override
  Future<String> name() async => Platform.localHostname.split('.').first;

  @override
  Future<void> askToNotify() async {}

  @override
  Future<void> keepAwake(String notification) async {}

  @override
  Future<void> letSleep() async {}

  @override
  Future<void> hearOthers({required bool on}) async {}
}

/// A phone whose native part answers on the channels below.
abstract class _NativePhone implements Phone {
  static const _lending = MethodChannel('smolflock/lending');
  static const _status = EventChannel('smolflock/status');

  @override
  String get noun => 'phone';

  @override
  bool get isHandheld => true;

  @override
  late final Stream<PhoneStatus?> status = _status.receiveBroadcastStream().map(
    (event) => switch (event) {
      {
        'battery': final int battery,
        'charging': final bool charging,
        'heat': final int heat,
      } =>
        PhoneStatus(
          battery: battery,
          charging: charging,
          celsius: event['celsius'] as double?,
          heat: heat,
        ),
      _ => null,
    },
  );

  @override
  Future<String> name() async =>
      await _lending.invokeMethod<String>('phoneName') ?? 'phone';

  @override
  Future<void> keepAwake(String notification) =>
      _lending.invokeMethod('start', {'text': notification});

  @override
  Future<void> letSleep() => _lending.invokeMethod('stop');
}

class AndroidPhone extends _NativePhone {
  @override
  bool get worksInBackground => true;

  @override
  Future<void> askToNotify() =>
      _NativePhone._lending.invokeMethod('askToNotify');

  @override
  Future<void> hearOthers({required bool on}) =>
      _NativePhone._lending.invokeMethod('hearOthers', on);
}

/// iOS pauses an app that is not on screen. So an iPhone only helps while the
/// app is open, keeps its screen on meanwhile, and needs no notification.
class IPhone extends _NativePhone {
  @override
  bool get worksInBackground => false;

  @override
  Future<void> askToNotify() async {}

  @override
  Future<void> hearOthers({required bool on}) async {}
}
