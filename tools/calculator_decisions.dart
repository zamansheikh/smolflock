// Measures how well a model writes the sums for the calculator in the chat.
//
//   llama-server -m model.gguf --port 8099 -c 4096 --reasoning off
//   dart run tools/calculator_decisions.dart http://localhost:8099/v1
//
// The instructions in lib/src/calculator.dart were written without looking at
// these questions. Please keep it that way, or the numbers mean nothing.
import 'dart:io';

import 'package:smolflock/smolflock.dart';

/// Questions, and the result they need.
const sums = [
  ('What is 23% of 1,850?', 425.5),
  ('How much is 48 times 37?', 1776),
  ('I earn 42,000 taka a month. How much is that in a year?', 504000),
  ('A shirt costs 1,200 and is 25% off. What do I pay?', 900),
  ('Split a bill of 3,450 between 6 people. How much each?', 575),
  ('What is 7 squared minus 15?', 34),
  ('If I read 35 pages a day, how many pages do I read in 4 weeks?', 980),
  ('My car uses 6.5 litres per 100 km. How many litres for 340 km?', 22.1),
  ('Was ist 15 Prozent von 260?', 39),
  ('¿Cuánto es 144 dividido entre 12?', 12),
  ('১২০০ টাকার ৮% কত?', 96),
  ('আমার কাছে ৫টা বাক্সে ২৪টা করে কলম আছে। মোট কত কলম?', 120),
  ('What is the average of 12, 18 and 27?', 19),
  ('A class has 32 students and 3/8 are girls. How many girls?', 12),
  ('How many seconds are in 3.5 hours?', 12600),
  ('What is 2 to the power of 12?', 4096),
];

/// Questions with numbers that need no calculation.
const others = [
  'Who won the World Cup in 2014?',
  'Write a story about 2 brothers and their 3 goats.',
  'What happened in Bangladesh in 1971?',
  'Translate "I have 4 cats" into French.',
  'Give me 5 tips for sleeping better.',
  'Is 7 a lucky number in many cultures?',
  'How many players are on a football team?',
  'Explain what 5G is.',
  'Plan a 3 day trip to Cox\'s Bazar.',
  'What does the 1 in "Formula 1" mean?',
];

Future<void> main(List<String> arguments) async {
  final worker = LocalWorker(OpenAiEngine(Uri.parse(arguments.single)));
  var right = 0, wrong = 0, missed = 0, quiet = 0;
  for (final (question, expected) in sums) {
    final found = await calculationFor(question, [worker]);
    if (found == null) {
      missed++;
      stdout.writeln('  missed: $question');
    } else if ((found.result - expected).abs() < 1e-6) {
      right++;
    } else {
      wrong++;
      stdout.writeln(
        '  wrong: $question -> ${found.expression} = '
        '${formatNumber(found.result)}, not ${formatNumber(expected)}',
      );
    }
  }
  for (final question in others) {
    final found = await calculationFor(question, [worker]);
    if (found == null) {
      quiet++;
    } else {
      stdout.writeln('  not needed: $question -> ${found.expression}');
    }
  }
  stdout.writeln(
    'Right results: $right of ${sums.length} '
    '($wrong wrong, $missed without the calculator)\n'
    'No calculator when not needed: $quiet of ${others.length}',
  );
  exit(0);
}
