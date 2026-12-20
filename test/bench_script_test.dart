import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('the multi-phone measurement is scripted and documented', () {
    final script = File('tools/bench-phones.sh');
    expect(script.existsSync(), isTrue, reason: 'tools/bench-phones.sh');
    final source = script.readAsStringSync();

    // The same workload as the issue asks for, on the lending computer only.
    expect(source, contains('run summarize'));
    expect(source, contains('--param sentences=2'));
    expect(source, isNot(contains('--url')));
    expect(source, isNot(contains('--cmd')));

    // Repeats, cool-down and the battery levels it asks to post.
    expect(source, contains('--cooldown'));
    expect(source, contains('battery_before'));
    expect(source, contains('battery_after'));

    final benchmarks = File('docs/benchmarks.md').readAsStringSync();
    expect(benchmarks, contains('Several similar phones'));
    expect(benchmarks, contains('tools/bench-phones.sh'));
    expect(benchmarks, contains('not measured yet'));
  });
}
