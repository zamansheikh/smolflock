import 'dart:async';
import 'dart:math';

import 'chat.dart';
import 'engine.dart';
import 'expert.dart';
import 'job.dart';
import 'languages.dart';
import 'scheduler.dart';
import 'web.dart';
import 'worker.dart';

/// One part of a job, for one expert.
class TeamStep {
  const TeamStep(this.ability, this.text, {this.to});

  final String ability;

  /// What to do, or for a translation the text. `[1]` stands for the result of
  /// the first step.
  final String text;

  /// The language of a translation.
  final String? to;

  @override
  String toString() => '$ability${to == null ? '' : ' to $to'}: $text';
}

/// A step and what came out of it.
class TeamStepResult {
  TeamStepResult(this.step, this.job, this.result);

  final TeamStep step;
  final JobResult job;

  /// The result without the way to it, such as the number at the end of a
  /// calculation.
  final String? result;

  String get text => job.answer?.text.trim() ?? '';
}

class TeamReport {
  TeamReport(this.steps, this.results, this.elapsed);

  final List<TeamStep> steps;

  /// Shorter than [steps] if a step failed, because the next ones need it.
  final List<TeamStepResult> results;
  final Duration elapsed;

  bool get isComplete =>
      results.length == steps.length &&
      results.every((r) => r.job.outcome != Outcome.failed);
}

sealed class TeamEvent {}

/// [device] starts to split the job into steps.
class TeamPlanning extends TeamEvent {
  TeamPlanning(this.device);
  final String device;
}

/// The job is split into [steps]; [by] did that, or nobody if it was not needed.
class TeamPlanned extends TeamEvent {
  TeamPlanned(this.steps, this.by);
  final List<TeamStep> steps;
  final String? by;
}

/// [device] works on a step. It is another one than before if that one left or
/// gave a bad answer.
class TeamStepStarted extends TeamEvent {
  TeamStepStarted(this.number, this.device);

  /// Starts at 1.
  final int number;
  final String device;
}

class TeamStepDone extends TeamEvent {
  TeamStepDone(this.number, this.result);

  /// Starts at 1.
  final int number;
  final TeamStepResult result;
}

/// Progress in words, such as a device that left.
class TeamNote extends TeamEvent {
  TeamNote(this.message);
  final String message;
}

/// Lets several experts do [job] together.
///
/// One device splits the job into steps. Each step goes to the best expert for
/// it, and every expert sees **the whole job and what is already done**, not only
/// its own line: without that, prices, rules and names get lost on the way
/// (docs/benchmarks.md).
Future<TeamReport> runTeam({
  required String job,
  required Scheduler scheduler,
  void Function(TeamEvent event)? onEvent,
  CancelToken? cancel,
}) async {
  final run = _Runner(scheduler, onEvent, cancel);
  final (steps, by) = await planTeam(job, scheduler.workers(), run.plan);
  return _work(job, steps, by, run);
}

/// Like [askFlock] or `askWithWeb`, which is [alone], but experts do it together
/// if the last message needs them.
///
/// Planning takes a while on a phone, so a message that has nothing to do with
/// the experts of this flock goes to [alone] at once.
Stream<ChatEvent> askWithTeam(
  List<ChatMessage> conversation, {
  required Scheduler scheduler,
  required Stream<ChatEvent> Function() alone,
}) async* {
  if (!mayNeedTeam(conversation, scheduler.workers())) {
    yield* alone();
    return;
  }
  final cancel = CancelToken();
  final events = StreamController<ChatEvent>();
  final run = _Runner(scheduler, (e) => events.add(ChatTeam(e)), cancel);
  var isDone = false;

  Future<void> work() async {
    final job = conversation.last.text;
    final (steps, by) = await planTeam(job, scheduler.workers(), run.plan);
    // An ordinary question, after all.
    if (steps.length == 1 && steps.single.ability == generalAbility) return;
    final report = await _work(_withContext(conversation), steps, by, run);
    isDone = report.isComplete;
  }

  try {
    unawaited(
      work().then((_) {}, onError: events.addError).whenComplete(events.close),
    );
    yield* events.stream;
  } finally {
    cancel.cancel();
  }
  // One device is better than half an answer.
  if (!isDone) yield* alone();
}

/// Whether the last message may need an expert that is better than the device
/// which would answer alone. A guess from the words, because asking a model
/// takes many seconds on a phone.
bool mayNeedTeam(List<ChatMessage> conversation, List<Worker> workers) {
  final text = conversation.last.text;
  // "And now in German" needs what was said before, which planners do not see.
  if (conversation.length > 1 && text.length < 60) return false;
  final alone = byStrength(workers).firstOrNull;
  if (alone == null) return false;
  final abilities = {
    for (final worker in workers)
      for (final expert in worker.experts) ...expert.abilities.keys,
  }..removeAll(const {planAbility, generalAbility});
  return abilities.any(
    (ability) =>
        suited(ability, workers).first.id != alone.id &&
        switch (ability) {
          'math' => numbersIn(text).length > 1,
          'translate' => mentionsLanguage(text),
          'code' => _codeWords.hasMatch(text),
          // We do not know its words, so a model has to decide.
          _ => true,
        },
  );
}

final _codeWords = RegExp(
  r'```|\b(?:code|coding|function|script|program|programming|algorithm|regex'
  r'|bug|python|javascript|typescript|java|kotlin|swift|dart|flutter|rust|php'
  r'|sql|html|css|bash)\b|\bc(?:\+\+|#)|কোড|প্রোগ্রাম|পাইথন',
  caseSensitive: false,
);

/// The last message, with the beginning of what was said before.
String _withContext(List<ChatMessage> conversation) {
  final job = conversation.last.text;
  final before = [
    for (final m in conversation.reversed.skip(1).take(4))
      '${m.role == ChatRole.user ? 'User' : 'Assistant'}: '
          '${_shorten(m.text, 100)}',
  ].reversed;
  return before.isEmpty
      ? job
      : 'Earlier in this conversation:\n${before.join('\n')}\n\nNow:\n$job';
}

/// Runs the jobs of a team one after the other, and tells what happens.
class _Runner {
  _Runner(this.scheduler, this.onEvent, this.cancel);

  final Scheduler scheduler;
  final void Function(TeamEvent event)? onEvent;
  final CancelToken? cancel;
  final watch = Stopwatch()..start();

  Future<JobResult> call(Job job, {void Function(Worker by)? onStart}) async =>
      (await scheduler.run(
        [job],
        cancel: cancel,
        onEvent: (e) => onEvent?.call(TeamNote(e.message)),
        onStart: (_, worker) => onStart?.call(worker),
      )).results.single;

  Future<JobResult> plan(Job job) =>
      call(job, onStart: (by) => onEvent?.call(TeamPlanning(by.name)));
}

/// Does the [steps], one after the other, because each one may need the last.
Future<TeamReport> _work(
  String job,
  List<TeamStep> planned,
  String? by,
  _Runner run,
) async {
  final _Runner(:scheduler, :onEvent) = run;
  var steps = planned;

  // An expert that does not know the language of the user gets the job in
  // English, if somebody here can translate it.
  final language = guessLanguage(job);
  final foreign = {
    for (final step in steps)
      if (suited(
            step.ability,
            scheduler.workers(),
          ).firstOrNull?.expertFor(step.ability)
          case final expert? when !expert.understands(language))
        step.ability,
  };
  String? english;
  if (foreign.isNotEmpty) {
    english = (await run(
      _translation(id: 'the job in English', text: job, to: 'English'),
    )).answer?.text.trim();
    if (english != null &&
        steps.length == 1 &&
        steps.single.ability == 'math') {
      steps = [
        ...steps,
        TeamStep('translate', 'The answer is [1].', to: languageName(language)),
      ];
    }
  }
  onEvent?.call(TeamPlanned(steps, by));

  final results = <TeamStepResult>[];
  for (final (i, step) in steps.indexed) {
    // Read again, because devices come and go.
    final experts = scheduler.workers().expand((w) => w.experts).toList();
    final done = await run(
      _jobFor(
        foreign.contains(step.ability) ? english ?? job : job,
        steps,
        i,
        results,
        experts,
      ),
      onStart: (by) => onEvent?.call(TeamStepStarted(i + 1, by.name)),
    );
    final result = TeamStepResult(
      step,
      done,
      _resultOf(step.ability, done.answer?.text ?? '', experts),
    );
    results.add(result);
    onEvent?.call(TeamStepDone(i + 1, result));
    if (done.outcome == Outcome.failed) break;
  }
  return TeamReport(steps, results, run.watch.elapsed);
}

// ------------------------------------------------------------------ planning

/// The ability to split a job into steps.
const planAbility = 'plan';

/// The abilities we know how to ask for. An expert may bring others; then its
/// description tells the planner what it is for.
const _known = <String, ({String does, String how, int maxTokens})>{
  'math': (
    does: 'calculates with the numbers in the job',
    how: 'Think step by step. End with a line "ANSWER: " and only the number.',
    maxTokens: 900,
  ),
  'code': (
    does: 'writes program code',
    how:
        'Think briefly about special cases. Then write one code block with the '
        'complete code.',
    maxTokens: 1200,
  ),
  'translate': (
    does: 'translates a text',
    how: 'Reply with the translation only.',
    maxTokens: 1024,
  ),
  generalAbility: (
    does: 'everything else, such as explaining and writing texts',
    how: '',
    maxTokens: 1024,
  ),
};

/// Splits [job] into steps for the experts of [workers], and says who did it.
///
/// There is only one step if nobody here is an expert, if the same device is the
/// best at everything, or if no device could make a plan that works.
Future<(List<TeamStep>, String?)> planTeam(
  String job,
  List<Worker> workers,
  Future<JobResult> Function(Job job) run,
) async {
  final whole = [TeamStep(generalAbility, job)];
  final abilities = {
    for (final worker in workers)
      for (final expert in worker.experts)
        for (final ability in expert.abilities.keys)
          if (ability != planAbility && ability != generalAbility)
            ability: _known[ability]?.does ?? expert.description,
  };
  final best = {
    for (final ability in abilities.keys) suited(ability, workers).first,
  };
  if (best.isEmpty || best.length == 1 && best.single.isGeneral) {
    return (whole, null);
  }
  final planned = await run(
    Job(
      id: 'plan',
      ability: planAbility,
      system: _planPrompt(abilities),
      prompt: 'Job: $job',
      maxTokens: 400,
      temperature: 0.1,
      check: (answer) =>
          _planProblems(job, parsePlan(answer, abilities.keys), abilities.keys),
    ),
  );
  final steps = _withoutUseless(
    job,
    _withExactTexts(job, parsePlan(planned.answer?.text ?? '', abilities.keys)),
  );
  if (_planProblems(job, steps, abilities.keys).isNotEmpty) {
    return (whole, planned.worker);
  }
  // One expert for all of it gets the words of the user, not those of the
  // planner. Only a translator has to know what exactly to translate.
  if (steps.every((s) => s.to == null && s.ability == steps.first.ability)) {
    final ability = steps.first.ability;
    return (
      [
        TeamStep(
          // Without a number in it, it is hardly a calculation.
          ability == 'math' && numbersIn(job).isEmpty
              ? generalAbility
              : ability,
          job,
        ),
      ],
      planned.worker,
    );
  }
  // The planner copied the instructions instead of the text to translate.
  if (steps.length == 1 && steps.single.text.length > 0.9 * job.length) {
    return (whole, planned.worker);
  }
  return (steps, planned.worker);
}

const _maxSteps = 6;

/// The steps in the [answer] of a planner. Lines that are no step are left out.
List<TeamStep> parsePlan(String answer, Iterable<String> abilities) {
  final names = {...abilities, generalAbility}.map(RegExp.escape).join('|');
  // Models like to add numbers, bullets and bold letters.
  final start = RegExp(
    '^[\\s\\d.)*#-]*($names)\\b\\**(?: (?:in)?to ([^:*]{2,30}))?\\**\\s*:\\**(.*)\$',
    caseSensitive: false,
  );
  final steps = <TeamStep>[];
  for (final line in answer.split('\n')) {
    final match = start.firstMatch(line);
    if (match != null) {
      steps.add(
        TeamStep(
          match[1]!.toLowerCase(),
          match[3]!.trim(),
          to: match[2]?.trim(),
        ),
      );
    } else if (steps.isNotEmpty && line.trim().isNotEmpty) {
      // A text to translate can have several lines.
      final last = steps.removeLast();
      steps.add(
        TeamStep(last.ability, '${last.text}\n${line.trim()}', to: last.to),
      );
    }
  }
  return steps;
}

/// Leaves out steps that nobody asked for. Small models like to copy one from
/// the examples, or to end with the translation of a bare number.
List<TeamStep> _withoutUseless(String job, List<TeamStep> steps) {
  final kept = <TeamStep>[];
  // The new number of each step.
  final numbers = <int, int>{};
  for (final (i, step) in steps.indexed) {
    final isCopied =
        _exampleSteps.contains(step.text) && !job.contains(step.text);
    if (isCopied || _isBare(step, steps)) continue;
    kept.add(step);
    numbers[i + 1] = kept.length;
  }
  return [
    for (final step in kept)
      TeamStep(
        step.ability,
        step.text.replaceAllMapped(
          _reference,
          (m) => switch (numbers[int.parse(m[1]!)]) {
            null => m[0]!,
            final number => '[$number]',
          },
        ),
        to: step.to,
      ),
  ];
}

/// Whether [step] translates nothing but a number or a program.
bool _isBare(TeamStep step, List<TeamStep> steps) {
  final only = RegExp(r'^\[(\d)\]\W*$').firstMatch(step.text);
  final from = only == null ? -1 : int.parse(only[1]!) - 1;
  return step.to != null &&
      from >= 0 &&
      from < steps.length &&
      const {'math', 'code'}.contains(steps[from].ability);
}

/// Gives the translators the words of the user where there are any, and the
/// language that the user named.
///
/// Small planners often write "Write the message in Bengali" instead of the
/// message, and then the translator translates exactly that.
List<TeamStep> _withExactTexts(String job, List<TeamStep> steps) {
  List<String> quotes(String text) => [
    for (final m in RegExp('"([^"]{12,})"|“([^”]{12,})”').allMatches(text))
      (m[1] ?? m[2])!,
  ];
  final inJob = quotes(job);
  // The language is also in the words of the user.
  final asked = languagesNamedIn(job);
  final isOnlyOne =
      asked.length == 1 && steps.where((s) => s.to != null).length == 1;
  return [
    for (final (i, step) in steps.indexed)
      if (step.to == null)
        step
      else
        TeamStep(
          step.ability,
          // The text may be what another expert writes.
          _reference.stringMatch(step.text) == step.text &&
                  !(_isBare(step, steps) && inJob.length == 1)
              ? step.text
              : _filled(
                  inJob.length == 1
                      ? inJob.single
                      : quotes(step.text).firstOrNull ?? step.text,
                  steps
                      .take(i)
                      .toList()
                      .lastIndexWhere((s) => s.ability == 'math'),
                ),
          to: isOnlyOne ? languageName(asked.single) : step.to,
        ),
  ];
}

/// Puts `[n]` into the gap that a user left for a result, such as `...` or
/// `[the result]`. [from] is the index of the step with that result, or -1.
String _filled(String text, int from) {
  if (from < 0 || _reference.hasMatch(text)) return text;
  return text.replaceFirst(
    RegExp(r'\[[^\]\d][^\]]{0,30}\]|\{[^}]{0,30}\}|_{2,}|(?:\.{3}|…)(?=\s*\S)'),
    '[${from + 1}]',
  );
}

List<String> _planProblems(
  String job,
  List<TeamStep> steps,
  Iterable<String> abilities,
) => [
  if (steps.isEmpty) 'the plan has no steps',
  // An expert for numbers or code cannot write to somebody in Spanish.
  if (steps.isNotEmpty &&
      abilities.contains('translate') &&
      steps.every((s) => s.ability == 'math' || s.ability == 'code') &&
      languagesNamedIn(job).any((code) => code != 'en'))
    'nobody writes in ${languagesNamedIn(job).map(languageName).join(', ')}',
  if (steps.length > _maxSteps) 'the plan has ${steps.length} steps',
  for (final (i, step) in steps.indexed) ...[
    if (step.text.isEmpty) 'step ${i + 1} is empty',
    if (step.ability == 'translate' && step.to == null)
      'step ${i + 1} does not name a language',
    // Elsewhere it may be code, such as `list[1]`.
    if (step.to != null && _references(step.text).any((n) => n < 1 || n > i))
      'step ${i + 1} needs a result that is not there yet',
  ],
];

final _reference = RegExp(r'\[(\d)\]');

Iterable<int> _references(String text) =>
    _reference.allMatches(text).map((m) => int.parse(m[1]!));

/// Jobs with a good plan, and the experts each one needs. Small models split too
/// much, so most examples have one step.
const _examples = [
  (['math'], 'What is 12 percent of 250?', 'math: What is 12 percent of 250?'),
  (<String>[], 'Why is the sky blue?', 'general: Why is the sky blue?'),
  (
    ['code'],
    'Write a Ruby program that counts the files in a folder.',
    'code: Write a Ruby program that counts the files in a folder.',
  ),
  (
    ['code'],
    'My CSS does not center the title. What is wrong?',
    'code: My CSS does not center the title. What is wrong?',
  ),
  (
    <String>[],
    'মন ভালো করার তিনটা উপায় বলো।',
    'general: মন ভালো করার তিনটা উপায় বলো।',
  ),
  (
    ['translate'],
    'Say "Good night, sleep well" in Turkish.',
    'translate to Turkish: Good night, sleep well',
  ),
  (
    ['math'],
    'A train leaves at 9:40 and needs 85 minutes. When does it arrive?',
    'math: A train leaves at 9:40 and needs 85 minutes. When does it arrive?',
  ),
  (
    <String>[],
    'What should I pack for a week in the mountains?',
    'general: What should I pack for a week in the mountains?',
  ),
  (
    ['math', 'translate'],
    'A taxi costs 40 euros plus 2 euros per km. What do 15 km cost? Then tell '
        'my guest in French: "Your taxi costs ... euros. It comes at 8."',
    'math: What do 15 km cost?\n'
        'translate to French: Your taxi costs [1] euros. It comes at 8.',
  ),
  (
    ['code'],
    'I need a JavaScript function that reverses a word. Also explain to a '
        'child what it does.',
    'code: I need a JavaScript function that reverses a word.\n'
        'general: Explain to a child what it does.',
  ),
  (
    ['translate'],
    'Write a postcard from the beach to my aunt, in Greek.',
    'general: Write a postcard from the beach to my aunt in English.\n'
        'translate to Greek: [1]',
  ),
  (
    ['translate'],
    'Write a short thank-you note to my teacher, in German and in Hindi.',
    'general: Write a short thank-you note to my teacher in English.\n'
        'translate to German: [1]\n'
        'translate to Hindi: [1]',
  ),
];

final _exampleSteps = {
  for (final (needed, _, plan) in _examples)
    for (final step in parsePlan(plan, needed))
      if (_references(step.text).isEmpty) step.text,
};

String _planPrompt(Map<String, String> abilities) {
  final examples = [
    for (final (needed, job, plan) in _examples)
      if (needed.every(abilities.containsKey)) 'Job: $job\n$plan',
  ];
  final experts = [
    for (final MapEntry(key: name, value: does) in abilities.entries)
      name == 'translate'
          ? 'translate to <language>: $does. Write the complete text after the '
                'colon, in English.'
          : '$name: $does',
    '$generalAbility: ${_known[generalAbility]!.does}',
  ];
  return '''
You lead a team of experts. Split the job into steps and give each step to one expert.
Write one line for each step, in the order they must be done: the expert, a colon, and what to do.

The experts:
${experts.join('\n')}

[1] stands for the result of step 1. Use it where a later step needs that result.
Most jobs need only one expert. Then write one line and copy the job into it. Only add a step for something the job asks for, and use the words of the job.

${examples.join('\n\n')}''';
}

// ------------------------------------------------------------------- working

/// How much room there is for what the others did. Phones remember 4,096 tokens
/// in total.
const _notesBudget = 1200;

Job _jobFor(
  String job,
  List<TeamStep> steps,
  int index,
  List<TeamStepResult> done,
  List<Expert> experts,
) {
  final step = steps[index];
  final needed = {
    for (final n in _references(step.text))
      if (n <= done.length) done[n - 1].result ?? done[n - 1].text,
  };
  final text = step.text.replaceAllMapped(_reference, (m) {
    final n = int.parse(m[1]!);
    return n <= done.length ? done[n - 1].result ?? done[n - 1].text : m[0]!;
  });
  final known = _known[step.ability];
  // A planner that puts the question in its own words often changes it, and the
  // math expert sees the job anyway.
  final isOnlyMath =
      step.ability == 'math' &&
      steps.where((s) => s.ability == 'math').length == 1;
  final String task;
  if (step.to case final to?) {
    return _translation(
      id: _idOf(index, step),
      text: text,
      to: to,
      check: (answer) sync* {
        yield* _problems(step, answer, needed, experts);
        // Translators know more texts from India than from Bangladesh.
        if (_taka.hasMatch(text) && _rupees.hasMatch(answer)) {
          yield 'taka are not rupees';
        }
      },
    );
  } else if (steps.length == 1) {
    task = job;
  } else {
    task = [
      'The whole job:\n$job',
      for (final (i, r) in done.indexed)
        'Part ${i + 1} is done (${r.step}). The result:\n'
            '${_shorten(r.text, _notesBudget ~/ done.length)}',
      'Now do only this part: '
          '${isOnlyMath ? 'Do the calculation that the job asks for.' : text}',
    ].join('\n\n');
  }
  return Job(
    id: _idOf(index, step),
    ability: step.ability,
    system: step.ability == generalAbility ? harmRule : '',
    prompt: [
      task,
      if (known != null && known.how.isNotEmpty) known.how,
    ].join('\n\n'),
    parts: {'task': task, 'text': text},
    maxTokens: known?.maxTokens ?? 1024,
    temperature: 0.3,
    check: (answer) => [
      if (answer.trim().isEmpty)
        'the answer is empty'
      else
        ..._problems(step, answer, needed, experts),
    ],
  );
}

String _idOf(int index, TeamStep step) => 'step ${index + 1} (${step.ability})';

Job _translation({
  required String id,
  required String text,
  required String to,
  Iterable<String> Function(String answer)? check,
}) {
  final known = _known['translate']!;
  final task = 'Translate this text into $to.\n\n$text';
  return Job(
    id: id,
    ability: 'translate',
    prompt: '$task\n\n${known.how}',
    parts: {'task': task, 'text': text, 'to': to},
    maxTokens: known.maxTokens,
    temperature: 0,
    check: (answer) => [
      if (answer.trim().isEmpty) 'the answer is empty',
      if (languageCode(to) case final code? when !couldBe(code, answer))
        'it is not in $to',
      ...?check?.call(answer),
    ],
  );
}

final _taka = RegExp(r'টাকা|\btaka\b', caseSensitive: false);
final _rupees = RegExp(r'\brupees?\b|रुपय|रुपये', caseSensitive: false);

Iterable<String> _problems(
  TeamStep step,
  String answer,
  Set<String> needed,
  List<Expert> experts,
) sync* {
  switch (step.ability) {
    case 'math':
      if (_resultOf('math', answer, experts) == null) {
        yield 'there is no result at the end';
      }
    case 'code':
      if (!answer.contains('```')) yield 'there is no code';
    case 'translate':
      // The numbers of the others must survive, in whatever digits.
      final numbers = numbersIn(answer);
      for (final result in needed) {
        if (result.length > 40) continue;
        for (final number in numbersIn(result)) {
          if (!numbers.contains(number)) yield 'the number $number is missing';
        }
      }
  }
}

/// The result at the end of a calculation, or null if there is none. Other
/// answers have no shorter form.
String? _resultOf(String ability, String answer, List<Expert> experts) {
  if (ability != 'math') return null;
  final found = [
    for (final expert in experts) ?expert.resultIn(answer),
    // What we ask models for that have no way of their own.
    ?RegExp(r'ANSWER\W*?:[\s*]*(.+)').allMatches(answer).lastOrNull?[1]?.trim(),
  ].firstOrNull;
  if (found == null) return null;
  final plain = found
      .replaceAll(RegExp(r'\\text\{([^}]*)\}?'), '')
      .replaceAll(RegExp(r'\\[,;! ]'), '')
      .replaceAll('{,}', ',')
      .replaceAll(RegExp(r'[\\$*`]'), '')
      .trim();
  // "3850 taka" is 3850, because the text around it has the unit already.
  final numbers = RegExp(r'-?\d[\d,]*(?:\.\d+)?%?').allMatches(plain).toList();
  if (numbers.length == 1) {
    return numbers.single[0]!.replaceAll(RegExp(r',$'), '');
  }
  return numbers.isEmpty ? null : plain;
}

/// The beginning and the end of [text], if all of it is too long. Results stand
/// at the end.
String _shorten(String text, int tokens) {
  final cost = estimateTokens(text);
  if (cost <= tokens) return text;
  final keep = (text.length * tokens / cost).floor();
  final end = min(keep ~/ 2, 400);
  return '${text.substring(0, keep - end)}\n...\n'
      '${text.substring(text.length - end)}';
}
