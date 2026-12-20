import 'package:yaml/yaml.dart';

import 'job.dart';
import 'languages.dart';
import 'worker.dart';
import 'yaml_folder.dart';

/// A model and what it is good at, described in one `expert.yaml` file.
///
/// An expert is only data: where the model comes from, how it wants to be asked
/// and how well it did in our exam. A device that lends an expert tells the
/// others all of this, so they can use it without having the file.
/// The format is described in docs/experts.md.
class Expert {
  Expert({
    required this.name,
    required this.abilities,
    String? title,
    this.description = '',
    this.system,
    this.prompt,
    this.temperature,
    this.result,
    this.templateArgs = const {},
    this.languages = const {},
    this.model,
  }) : title = title ?? name;

  final String name;

  /// The name for people, such as `Qwen3.5 2B`.
  final String title;
  final String description;

  /// What it can do, and how much of our exam for this it got right, from 0 to
  /// 100. It is 0 if nobody has measured it.
  final Map<String, int> abilities;

  /// Replaces the instructions of a job.
  final String? system;

  /// How it wants to be asked. `{{task}}` stands for the task, without our usual
  /// words about the form of the answer. An expert that should only see its own
  /// material uses other parts of the job, such as `{{text}}` and `{{to}}`.
  final String? prompt;
  final double? temperature;

  /// What comes right before and right after the result in its answers, if it
  /// marks the result.
  final ({String after, String before})? result;

  /// Values for the chat template of the model, made like [prompt].
  final Map<String, String> templateArgs;

  /// The codes of the languages it understands, or none if it knows many. A job
  /// in another language is translated for it first.
  final Set<String> languages;

  /// The file to download, if it is known.
  final ExpertModel? model;

  static Expert parse(String source) {
    final yaml = YamlFields.parse(source, 'expert.yaml', const {
      'name', 'title', 'description', 'abilities', 'system', 'prompt', //
      'temperature', 'result', 'template_args', 'languages', 'model',
    });
    final abilities = {
      for (final MapEntry(:key, :value)
          in yaml.need<YamlMap>('abilities').entries)
        '$key': switch (value) {
          null => 0,
          final int score when score >= 0 && score <= 100 => score,
          _ => throw FormatException(
            'The score of "$key" must be from 0 to 100, or empty.',
          ),
        },
    };
    for (final ability in abilities.keys) {
      if (!isPlainName(ability)) {
        throw FormatException('"$ability" is not a valid ability.');
      }
    }
    if (abilities.isEmpty) {
      throw const FormatException('"abilities" must name at least one.');
    }
    return Expert(
      name: yaml.name(),
      title: yaml.read<String>('title'),
      description: yaml.need<String>('description').trim(),
      abilities: abilities,
      system: yaml.read<String>('system')?.trim(),
      prompt: switch (yaml.read<String>('prompt')?.trim()) {
        null => null,
        final prompt
            when prompt.contains('{{task}}') || prompt.contains('{{text}}') =>
          prompt,
        _ => throw const FormatException(
          '"prompt" must contain {{task}} or {{text}}.',
        ),
      },
      temperature: yaml.read<num>('temperature')?.toDouble(),
      result: switch (yaml.read<YamlMap>('result')) {
        null => null,
        {'after': final String after, 'before': final String before} => (
          after: after,
          before: before,
        ),
        _ => throw const FormatException(
          '"result" needs the texts "after" and "before".',
        ),
      },
      templateArgs: {
        for (final MapEntry(:key, :value)
            in (yaml.read<YamlMap>('template_args') ?? YamlMap()).entries)
          '$key': '$value',
      },
      languages: {
        for (final name in yaml.read<YamlList>('languages') ?? YamlList())
          languageCode('$name') ??
              (throw FormatException('Unknown language "$name".')),
      },
      model: switch (yaml.read<YamlMap>('model')) {
        null => null,
        {
          'url': final String url,
          'bytes': final int bytes,
          'sha256': final String sha256,
          'license': final String license,
        } =>
          ExpertModel(url: url, bytes: bytes, sha256: sha256, license: license),
        _ => throw const FormatException(
          '"model" needs "url", "bytes", "sha256" and "license".',
        ),
      },
    );
  }

  static const _maxText = 4000;

  /// What other devices need to know to ask this expert.
  Map<String, Object?> toJson() => {
    'name': name,
    if (title != name) 'title': title,
    'description': description,
    'abilities': abilities,
    'system': ?system,
    'prompt': ?prompt,
    'temperature': ?temperature,
    if (result case (:final after, :final before)) 'result': [after, before],
    if (templateArgs.isNotEmpty) 'template_args': templateArgs,
    if (languages.isNotEmpty) 'languages': [...languages],
  };

  /// The expert that another device described, or null if it makes no sense.
  static Expert? fromJson(Object? json) {
    if (json case {
      'name': final String name,
      'abilities': final Map<String, Object?> abilities,
    } when isPlainName(name) && abilities.isNotEmpty) {
      String? text(String key) => switch (json[key]) {
        final String text when text.length <= _maxText => text,
        _ => null,
      };
      return Expert(
        name: _short(name),
        title: switch (text('title')) {
          null => null,
          final title => _short(title.replaceAll(RegExp(r'\s+'), ' ')),
        },
        // It ends up in a prompt, so it stays on one line.
        description: _short(
          (text('description') ?? '').replaceAll(RegExp(r'\s+'), ' '),
          200,
        ),
        abilities: {
          for (final MapEntry(:key, :value) in abilities.entries.take(16))
            if (isPlainName(key) && value is int)
              _short(key): value.clamp(0, 100),
        },
        system: text('system'),
        prompt: text('prompt'),
        temperature: switch (json['temperature']) {
          final num t => t.toDouble().clamp(0, 2),
          _ => null,
        },
        result: switch (json['result']) {
          [final String after, final String before]
              when after.length <= 40 && before.length <= 40 =>
            (after: after, before: before),
          _ => null,
        },
        templateArgs: templateArgsFrom(json['template_args']),
        languages: {
          if (json['languages'] case final List<Object?> languages)
            for (final name in languages.take(100))
              if (name is String) ?languageCode(name),
        },
      );
    }
    return null;
  }

  static String _short(String text, [int max = 40]) =>
      text.length > max ? text.substring(0, max) : text;

  /// Whether it understands the language [code], as far as we know.
  bool understands(String code) =>
      languages.isEmpty || languages.contains(code);

  /// [job] in the words this expert wants. It stays as it is if it lacks a part
  /// that the expert needs.
  Job fit(Job job) {
    final text = job.parts['text'];
    final to = job.parts['to'];
    final from = job.parts['from'];
    final values = {
      'task': job.prompt,
      ...job.parts,
      'to_code': ?(to == null ? null : languageCode(to)),
      'from_code':
          ?((from == null ? null : languageCode(from)) ??
          (text == null ? null : guessLanguage(text))),
    };
    var complete = true;
    String fill(String template) =>
        template.replaceAllMapped(RegExp(r'\{\{(\w+)\}\}'), (m) {
          final value = values[m[1]];
          if (value == null) complete = false;
          return value ?? '';
        });
    final asked = Job(
      id: job.id,
      system: system ?? (prompt == null ? job.system : ''),
      prompt: prompt == null ? job.prompt : fill(prompt!),
      maxTokens: job.maxTokens,
      temperature: temperature ?? job.temperature,
      ability: job.ability,
      parts: job.parts,
      templateArgs: {
        for (final MapEntry(:key, :value) in templateArgs.entries)
          key: fill(value),
      },
      check: job.check,
    );
    return complete ? asked : job;
  }

  /// The marked result in [answer], or null if there is none.
  String? resultIn(String answer) {
    if (result case (:final after, :final before)) {
      final start = answer.lastIndexOf(after);
      if (start < 0) return null;
      final rest = answer.substring(start + after.length);
      final end = rest.indexOf(before);
      return end < 0 ? null : rest.substring(0, end).trim();
    }
    return null;
  }
}

/// The values for a chat template in a message from another device.
Map<String, String> templateArgsFrom(Object? json) => {
  if (json is Map<String, Object?>)
    for (final MapEntry(:key, :value) in json.entries.take(16))
      if (value is String && key.length <= 40 && value.length <= 200)
        key: value,
};

/// Where the model of an expert comes from.
///
/// The address names an exact revision and the file has to match [sha256], so
/// what runs is what was tested.
class ExpertModel {
  const ExpertModel({
    required this.url,
    required this.bytes,
    required this.sha256,
    required this.license,
  });

  final String url;
  final int bytes;
  final String sha256;
  final String license;

  String get size => bytes >= 1000000000
      ? '${(bytes / 1e9).toStringAsFixed(1)} GB'
      : '${(bytes / 1e6).round()} MB';
}

/// Loads experts from folders that each contain an `expert.yaml`.
class ExpertLibrary extends YamlLibrary<Expert> {
  ExpertLibrary(super.directories)
    : super(what: 'expert', parse: Expert.parse, nameOf: (e) => e.name);
}

/// Whether a model with these [experts] can be asked for everything.
bool areGeneral(List<Expert> experts) =>
    experts.isEmpty ||
    experts.any((e) => e.abilities.containsKey(generalAbility));

extension WorkerAbilities on Worker {
  /// Whether it has a model for everything. A device that does not name its
  /// experts has one model and is asked for everything.
  bool get isGeneral => areGeneral(experts);

  /// Its best expert for [ability], or null.
  Expert? expertFor(String ability) {
    Expert? best;
    for (final expert in experts) {
      final score = expert.abilities[ability];
      if (score != null && score > (best?.abilities[ability] ?? -1)) {
        best = expert;
      }
    }
    return best;
  }

  /// Whether it is meant for jobs that take [ability].
  bool can(String ability) =>
      expertFor(ability) != null || ability == generalAbility && isGeneral;

  /// What to call its model. A model server often only says `default`.
  String get modelName =>
      experts.length == 1 ? experts.single.title : engineName;

  /// How well its expert for [ability] did in our exam, or 0.
  int scoreFor(String ability) => expertFor(ability)?.abilities[ability] ?? 0;
}

/// The devices that should do a job that takes [ability], the best first: those
/// with an expert for it, or else those with a general model. It is empty if
/// there are only experts for other things.
List<Worker> suited(String ability, Iterable<Worker> workers) {
  for (final fits in <bool Function(Worker)>[
    (w) => w.can(ability),
    (w) => w.isGeneral,
  ]) {
    final found = [
      for (final w in workers)
        if (fits(w)) w,
    ];
    if (found.isEmpty) continue;
    // Sorting alone does not keep the order of equals.
    final order = {for (final (i, w) in found.indexed) w: i};
    return found..sort((a, b) {
      final byScore = b.scoreFor(ability) - a.scoreFor(ability);
      return byScore != 0 ? byScore : order[a]! - order[b]!;
    });
  }
  return [];
}
