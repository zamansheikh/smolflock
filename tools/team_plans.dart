// Measures how well a model splits jobs between experts.
//
//   llama-server -m model.gguf --port 8099 -c 4096 --reasoning off
//   dart run tools/team_plans.dart http://localhost:8099/v1
//
// The instructions in lib/src/team.dart were written without looking at these
// jobs. Please keep it that way, or the numbers mean nothing.
import 'dart:io';

import 'package:smolflock/smolflock.dart';

/// A job and the plans that make sense for it.
const jobs = {
  // One expert is enough.
  'What is 18% of 4,350?': ['math'],
  'A pool loses 12 liters a day. How much is gone after 3 weeks?': ['math'],
  'How many seconds are in 2.5 hours?': ['math'],
  'I sold 14 cakes for 350 taka each and spent 2,900 taka. What is my profit?':
      ['math'],
  'Write a Python function that counts the vowels in a text.': ['code'],
  'Fix this: for i in range(10) print(i)': ['code'],
  'I need an SQL query for the ten newest customers.': ['code'],
  'Translate to Bengali: The shop is closed on Friday.': ['translate'],
  'How do you say "Where is the station?" in Japanese?': ['translate'],
  'Translate "আমি আগামীকাল ঢাকা যাব" into English.': ['translate'],
  'Who wrote Hamlet?': ['general'],
  'Give me three ideas for a birthday present for my father.': ['general'],
  'Why do leaves turn red in autumn?': ['general'],
  'Write a short poem about rain.': ['general'],
  'Is it better to learn to swim or to ride a bike first?': ['general'],
  'ঢাকা শহর সম্পর্কে দুই লাইন লেখো।': ['general', 'general>translate'],
  // Two.
  'A ticket costs 85 taka. How much are 23 tickets? Write it to my friend in Spanish: "The tickets cost ... taka."':
      ['math>translate'],
  'Write a short invitation to my wedding and translate it into Arabic.': [
    'general>translate',
  ],
  'Write a Java function that checks whether a year is a leap year, and tell me in simple words how it works.':
      ['code>general', 'code'],
  'Our bill is 7,350 taka for 6 people. How much does each pay? Then tell them in Hindi: "Please send me ... taka."':
      ['math>translate'],
  'Explain what inflation is, in English and in Bengali.': [
    'general>translate',
    'general',
  ],
  'A car uses 6 liters per 100 km. How many liters does it need for 450 km? Also write a Python function that calculates this for any distance.':
      ['math>code'],
  'Write a polite message to my landlord that the heating is broken. I need it in German.':
      ['general>translate'],
  'How long does a 360 km trip take at 80 km/h? Write to my mother in Bengali: "I will arrive in ... hours."':
      ['math>translate'],
  // Three.
  'A room costs 1,200 taka a night, with 10% off for more than 4 nights. What do 6 nights cost? Write a Python function for any number of nights. Then tell the guest in French: "Your stay costs ... taka."':
      ['math>code>translate', 'math>translate>code'],
  'Write a product description for a wooden chair, and translate it into Spanish and into German.':
      ['general>translate>translate'],
  'Add up 1,250, 3,475 and 890. Tell my boss the sum in English and in Chinese: "The total is ... dollars."':
      ['math>translate', 'math>general>translate', 'math>translate>translate'],
  'Calculate 15% tip on 2,460 taka, write a JavaScript function tip(amount) for it, and explain in two sentences when people give a tip.':
      ['math>code>general'],
  'Write a thank-you message for a nurse in English, then in Bengali, then in Hindi.':
      ['general>translate>translate'],
  'A farmer plants 24 rows of 35 trees, and 5% of the trees die. How many are left? Tell him in Bengali: "You have ... trees." And give one tip for healthy trees.':
      ['math>translate>general', 'math>general>translate'],
};

Future<void> main(List<String> args) async {
  final verbose = args.contains('-v');
  final model = LocalWorker(
    OpenAiEngine(Uri.parse(args.first)),
    experts: [
      Expert(
        name: 'planner',
        abilities: const {generalAbility: 0, planAbility: 0},
      ),
    ],
  );
  // Only says that there are experts; nobody works here.
  final experts = LocalWorker(
    OpenAiEngine(Uri.parse(args.first)),
    experts: [
      Expert(
        name: 'experts',
        abilities: const {'math': 1, 'code': 1, 'translate': 1},
      ),
    ],
  );
  final scheduler = Scheduler(workers: () => [model]);
  final right = <int, int>{}, total = <int, int>{};
  final watch = Stopwatch()..start();
  for (final MapEntry(key: job, value: wanted) in jobs.entries) {
    final (steps, _) = await planTeam(job, [
      model,
      experts,
    ], (j) async => (await scheduler.run([j])).results.single);
    final plan = steps.map((s) => s.ability).join('>');
    final count = wanted.first.split('>').length;
    total[count] = (total[count] ?? 0) + 1;
    final ok = wanted.contains(plan);
    if (ok) right[count] = (right[count] ?? 0) + 1;
    if (verbose || !ok) {
      stdout.writeln('${ok ? 'ok   ' : 'WRONG'} $job');
      for (final step in steps) {
        stdout.writeln('        $step');
      }
    }
  }
  for (final n in total.keys) {
    stdout.writeln(
      '${right[n] ?? 0} of ${total[n]} jobs with $n '
      '${n == 1 ? 'expert' : 'experts'}',
    );
  }
  stdout.writeln(
    '${(watch.elapsedMilliseconds / jobs.length / 1000).toStringAsFixed(1)} s '
    'per plan',
  );
  exit(0);
}
