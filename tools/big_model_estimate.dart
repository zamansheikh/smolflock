// Estimates how long one answer takes when a model is split across a chain
// of devices (issue #24). A rough guide, not a measurement.
//
//   dart run tools/big_model_estimate.dart --active-gb 10 --hop-ms 10
//
// Each word travels through every link of the chain once, and every link
// reads its part of the weights the word needs. A small model that guesses
// ahead lets one trip give several words (--per-trip).
import 'dart:io';

import 'package:args/args.dart';

void main(List<String> arguments) {
  final parser = ArgParser()
    ..addOption('model-gb', defaultsTo: '200', help: 'Size of the model.')
    ..addOption(
      'active-gb',
      defaultsTo: '200',
      help:
          'Weights read for each word: all of them, or less for a '
          'mixture-of-experts model.',
    )
    ..addOption('memory-gb', defaultsTo: '4', help: 'Free memory per device.')
    ..addOption('hop-ms', defaultsTo: '50', help: 'Time between two devices.')
    ..addOption(
      'read-gbps',
      defaultsTo: '40',
      help: 'How fast a device reads its memory (phones about 40).',
    )
    ..addOption(
      'per-trip',
      defaultsTo: '1',
      help: 'Words per trip. About 2.1 measured with a guessing model.',
    )
    ..addOption(
      'link-mbps',
      defaultsTo: '100',
      help: 'Network speed between two devices, in megabits per second.',
    )
    ..addOption(
      'kb-per-word',
      defaultsTo: '0',
      help:
          'Data sent for each word, in kilobytes (about 196 when the end of '
          'the model stays on the asking device, 1300 otherwise). 0 leaves '
          'the sending time out.',
    )
    ..addOption('words', defaultsTo: '300', help: 'Length of the answer.')
    ..addFlag('help', abbr: 'h', negatable: false);
  final options = parser.parse(arguments);
  if (options.flag('help')) {
    stdout.writeln(parser.usage);
    return;
  }
  double read(String name) => double.parse(options.option(name)!);

  final links = (read('model-gb') / read('memory-gb')).ceil();
  final network = links * read('hop-ms') / 1000;
  final computing = read('active-gb') / read('read-gbps');
  // Every link of the chain sends the data once. Kilobytes × 8 bits ÷
  // (megabits per second × 1000) gives seconds.
  final sending =
      links *
      read('kb-per-word') *
      read('per-trip') *
      8 /
      (read('link-mbps') * 1000);
  final trip = network + computing + sending;
  // About 1.3 tokens per English word.
  final tokens = read('words') * 1.3;
  final seconds = tokens / read('per-trip') * trip;
  final perWord = seconds / read('words');

  stdout
    ..writeln('Devices in the chain: $links')
    ..writeln(
      'One trip: ${trip.toStringAsFixed(2)} s '
      '(network ${network.toStringAsFixed(2)} s, '
      'computing ${computing.toStringAsFixed(2)} s, '
      'sending ${sending.toStringAsFixed(2)} s)',
    )
    ..writeln('First word after: ${trip.toStringAsFixed(2)} s')
    ..writeln(
      '${options.option('words')} words: ${_time(seconds)}, '
      '${(1 / perWord).toStringAsFixed(1)} words per second',
    );
}

String _time(double seconds) => seconds < 120
    ? '${seconds.round()} seconds'
    : seconds < 7200
    ? '${(seconds / 60).round()} minutes'
    : '${(seconds / 3600).toStringAsFixed(1)} hours';
