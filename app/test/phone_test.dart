import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smolflock_app/phone.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final calls = <String>[];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(
      const MethodChannel('smolflock/lending'),
      (call) async {
        calls.add(call.method);
        return call.method == 'phoneName' ? 'iPhone' : null;
      },
    );
  });

  void report(Object? event) => messenger.setMockStreamHandler(
    const EventChannel('smolflock/status'),
    MockStreamHandler.inline(onListen: (_, events) => events.success(event)),
  );

  test('an iPhone tells its battery and heat, but no temperature', () async {
    report({'battery': 70, 'charging': true, 'heat': 3});
    final status = (await IPhone().status.first)!;
    expect(status.battery, 70);
    expect(status.charging, isTrue);
    expect(status.celsius, isNull);
    expect(const LendingRules().reasonToRest(status), LendingRules.coolingDown);
  });

  test('an Android phone also tells its temperature', () async {
    report({'battery': 70, 'charging': true, 'celsius': 31.5, 'heat': 0});
    expect((await AndroidPhone().status.first)!.celsius, 31.5);
  });

  test('a tap on Stop arrives as null', () async {
    report(null);
    expect(await AndroidPhone().status.first, isNull);
  });

  test('an iPhone asks its system only for what it has', () async {
    final phone = IPhone();
    expect(await phone.name(), 'iPhone');
    await phone.askToNotify();
    await phone.hearOthers(on: true);
    await phone.keepAwake('Ready to help');
    await phone.letSleep();
    expect(calls, ['phoneName', 'start', 'stop']);
  });
}
