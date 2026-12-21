import 'dart:convert';

import 'package:yaml/yaml.dart';

import 'job.dart';
import 'yaml_folder.dart';

/// Something the flock can do, described in one `skill.yaml` file.
///
/// A skill is only data: a prompt, how to split the input and how to check
/// the answers. The format is described in docs/skills.md.
class Skill {
  Skill._({
    required this.name,
    required this.description,
    required this.ability,
    required this.system,
    required this.prompt,
    required this.split,
    required this.maxWords,
    required this.joinWith,
    required this.finish,
    required this.maxTokens,
    required this.temperature,
    required this.defaults,
    required List<_Check> checks,
  }) : _checks = checks;

  final String name;
  final String description;

  /// Which expert should do it, such as `translate`.
  final String ability;
  final String system;
  final String prompt;
  final SplitBy split;

  /// The size of one piece when splitting by `words`.
  final int maxWords;
  final String joinWith;

  /// A second prompt that merges the pieces of one document, if any.
  final String? finish;
  final int maxTokens;
  final double temperature;

  /// Parameters and their defaults; a null default means it must be given.
  final Map<String, String?> defaults;
  final List<_Check> _checks;

  static Skill parse(String source) {
    final yaml = YamlFields.parse(source, 'skill.yaml', const {
      'name', 'description', 'ability', 'system', 'prompt', 'split', //
      'max_words', 'join', 'finish', 'max_tokens', 'temperature', 'params',
      'checks',
    });
    final name = yaml.name();
    final ability = yaml.read<String>('ability') ?? generalAbility;
    if (!isPlainName(ability)) {
      throw FormatException('"$ability" is not a valid ability.');
    }
    final prompt = yaml.need<String>('prompt');
    if (!prompt.contains('{{input}}')) {
      throw const FormatException('"prompt" must contain {{input}}.');
    }
    final finish = yaml.read<String>('finish');
    if (finish != null && !finish.contains('{{input}}')) {
      throw const FormatException('"finish" must contain {{input}}.');
    }
    final split = yaml.read<String>('split') ?? 'none';
    return Skill._(
      name: name,
      ability: ability,
      description: yaml.need<String>('description'),
      system: yaml.read<String>('system')?.trim() ?? '',
      prompt: prompt.trim(),
      split:
          SplitBy.values.asNameMap()[split] ??
          (throw FormatException(
            '"split" must be one of ${SplitBy.values.asNameMap().keys.join(', ')}.',
          )),
      maxWords: yaml.read<int>('max_words') ?? 600,
      joinWith: yaml.read<String>('join') ?? '\n',
      finish: finish?.trim(),
      maxTokens: yaml.read<int>('max_tokens') ?? 512,
      temperature: yaml.read<num>('temperature')?.toDouble() ?? 0.2,
      defaults: {
        for (final MapEntry(:key, :value)
            in (yaml.read<YamlMap>('params') ?? YamlMap()).entries)
          '$key': value == null ? null : '$value',
      },
      checks: [
        for (final check in yaml.read<YamlList>('checks') ?? YamlList())
          _Check.parse(check),
      ],
    );
  }

  /// Cuts [input] into jobs whose ids start with [source].
  List<Job> jobsFor(
    String input, {
    required String source,
    Map<String, String> params = const {},
  }) {
    final values = _resolve(params);
    final pieces = splitText(input, split, maxWords: maxWords);
    return [
      for (final (i, piece) in pieces.indexed)
        _job(
          pieces.length == 1 ? source : '$source:${i + 1}',
          prompt,
          piece,
          values,
        ),
    ];
  }

  /// The job that merges the answers for one document, or null if joining
  /// them is enough.
  Job? finishJob(
    List<String> answers, {
    required String source,
    Map<String, String> params = const {},
  }) {
    if (finish == null || answers.length < 2) return null;
    return _job(
      '$source:finish',
      finish!,
      answers.join('\n'),
      _resolve(params),
    );
  }

  Map<String, String> _resolve(Map<String, String> params) {
    for (final name in params.keys) {
      if (!defaults.containsKey(name)) {
        throw FormatException(
          'The skill "${this.name}" has no parameter "$name".',
        );
      }
    }
    return {
      for (final MapEntry(key: name, value: fallback) in defaults.entries)
        name:
            params[name] ??
            fallback ??
            (throw FormatException(
              'The skill "${this.name}" needs --param $name=...',
            )),
    };
  }

  Job _job(
    String id,
    String template,
    String input,
    Map<String, String> values,
  ) {
    String fill(String text, {String? input}) => fillTemplate(
      text,
      {...values, 'input': ?input},
      missing: (key) => throw FormatException(
        'The skill "$name" uses {{$key}} but does not define it.',
      ),
    );
    final checks = [for (final check in _checks) check.fill(fill)];
    return Job(
      id: id,
      system: fill(system),
      prompt: fill(template, input: input),
      maxTokens: maxTokens,
      temperature: temperature,
      ability: ability,
      parts: {...values, 'text': input},
      check: (answer) => [
        if (answer.trim().isEmpty)
          'the answer is empty'
        else
          for (final check in checks) ?check.problem(answer.trim(), input),
      ],
    );
  }
}

enum SplitBy { none, lines, paragraphs, words }

/// Cuts [text] into pieces that can be handled on their own.
///
/// `words` keeps paragraphs together where they fit into [maxWords], and
/// otherwise prefers to cut at the end of a sentence.
List<String> splitText(String text, SplitBy by, {int maxWords = 600}) {
  List<String> clean(Iterable<String> parts) => [
    for (final part in parts)
      if (part.trim().isNotEmpty) part.trim(),
  ];
  final paragraphs = clean(text.split(RegExp(r'\r?\n[ \t]*\r?\n')));
  switch (by) {
    case SplitBy.none:
      return clean([text]);
    case SplitBy.lines:
      return clean(const LineSplitter().convert(text));
    case SplitBy.paragraphs:
      return paragraphs;
    case SplitBy.words:
      final space = RegExp(r'\s+');
      // Each part carries the separator to put before it when it is merged
      // into a piece with the part before it. Paragraphs keep their blank
      // line; spaceless sentences join with nothing, as they were written.
      final parts = <(String, String)>[];
      for (final paragraph in paragraphs) {
        if (_wordCount(paragraph) <= maxWords) {
          parts.add((paragraph, '\n\n'));
          continue;
        }
        // Sentences, and as a last resort plain runs of words. Chinese and
        // Japanese sentences end without a following space, so 。！？ cut
        // on their own; the other endings still need whitespace after them.
        final sentences = paragraph.split(
          RegExp(r'(?<=[.!?।])\s+|(?<=[。！？][。！？」』”’）]*)(?![。！？」』”’）])\s*'),
        );
        var first = true;
        var previous = '';
        for (final sentence in sentences) {
          if (sentence.trim().isEmpty) continue;
          // The separator depends on how the sentence before it ended:
          // nothing after 。！？ (and any closing quotes), and the blank
          // line as before after `.` `!` `?` and a space. A mixed text
          // with a Chinese word in it keeps its sentence spacing.
          final separator = first
              ? '\n\n'
              : (_endsWithoutSpace(previous) ? '' : '\n\n');
          first = false;
          previous = sentence.trim();
          if (_wordCount(sentence) <= maxWords) {
            parts.add((sentence.trim(), separator));
          } else if (!_hasSpaceless(sentence)) {
            final list = sentence.split(space);
            for (var i = 0; i < list.length; i += maxWords) {
              parts.add((
                list.skip(i).take(maxWords).join(' '),
                i == 0 ? separator : '\n\n',
              ));
            }
          } else {
            final chunks = _cutLong(sentence.trim(), maxWords);
            // Thai and its neighbours put spaces between phrases, so a
            // cut there keeps its space; CJK cuts join with nothing.
            final chunkSeparator =
                sentence.runes.any((r) => r >= 0x1000 && r <= 0x17FF)
                ? ' '
                : '';
            for (final (i, chunk) in chunks.indexed) {
              parts.add((chunk, i == 0 ? separator : chunkSeparator));
            }
          }
        }
      }
      String joinParts(List<(String, String)> group) => [
        for (final (i, (part, separator)) in group.indexed)
          i == 0 ? part : '$separator$part',
      ].join();
      final pieces = <String>[];
      var current = <(String, String)>[];
      var size = 0;
      for (final part in parts) {
        final n = _wordCount(part.$1);
        if (size + n > maxWords && current.isNotEmpty) {
          pieces.add(joinParts(current));
          current = [];
          size = 0;
        }
        current.add(part);
        size += n;
      }
      if (current.isNotEmpty) pieces.add(joinParts(current));
      return pieces;
  }
}

/// Whether [rune] is from a script that is written without spaces between
/// words: Chinese, Japanese, Thai, Lao, Khmer and Myanmar. Korean is not
/// one of them; it puts spaces between words.
bool _isSpaceless(int rune) =>
    (rune >= 0x1000 && rune <= 0x109F) || // Myanmar
    (rune >= 0x0E00 && rune <= 0x0E7F) || // Thai
    (rune >= 0x0E80 && rune <= 0x0EFF) || // Lao
    (rune >= 0x1780 && rune <= 0x17FF) || // Khmer
    (rune >= 0x3040 && rune <= 0x30FF) || // Hiragana and katakana
    (rune >= 0x3400 && rune <= 0x4DBF) || // CJK extension A
    (rune >= 0x4E00 && rune <= 0x9FFF) || // CJK
    (rune >= 0xF900 && rune <= 0xFAFF) || // CJK compatibility
    (rune >= 0x20000 && rune <= 0x2FA1F); // CJK extensions B and beyond

bool _hasSpaceless(String s) => s.runes.any(_isSpaceless);

/// Whether [s] ends with 。！？, possibly followed by more of them or by
/// closing quotes and brackets, so the next sentence joins with nothing.
bool _endsWithoutSpace(String s) => RegExp(r'[。！？][。！？」』”’）]*$').hasMatch(s);

final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _whitespace = RegExp(r'\s');

/// The size of [s] in half-words: a word set off by spaces counts as two,
/// and so do two characters of a script without spaces. Half-words keep
/// the counting exact without fractions.
int _halfWords(String s) {
  var units = 0;
  var inWord = false;
  for (final rune in s.runes) {
    final char = String.fromCharCode(rune);
    if (_whitespace.hasMatch(char)) {
      inWord = false;
    } else if (_isSpaceless(rune)) {
      units++;
      inWord = false;
    } else if (_letterOrDigit.hasMatch(char) && !inWord) {
      units += 2;
      inWord = true;
    }
  }
  return units;
}

/// How many words [s] holds. Text with spaces counts exactly as it always
/// has; characters of a script without spaces count two to a word, so a
/// long Chinese, Japanese or Thai text is no longer "one word".
int _wordCount(String s) {
  if (!_hasSpaceless(s)) return s.split(RegExp(r'\s+')).length;
  return (_halfWords(s) + 1) ~/ 2;
}

/// Cuts one over-long [sentence] that contains spaceless script into pieces
/// of at most [maxWords] words, preferring to cut at a space (Thai puts
/// spaces between phrases) and otherwise between characters. Nothing is
/// dropped apart from spaces at the cuts.
List<String> _cutLong(String sentence, int maxWords) {
  final limit = maxWords * 2;
  final pieces = <String>[];
  var rest = sentence;
  while (_halfWords(rest) > limit) {
    final runes = rest.runes.toList();
    var units = 0;
    var inWord = false;
    var cut = runes.length;
    var lastSpace = -1;
    for (var i = 0; i < runes.length; i++) {
      final rune = runes[i];
      final char = String.fromCharCode(rune);
      if (_whitespace.hasMatch(char)) {
        if (units > 0) lastSpace = i;
        inWord = false;
        continue;
      }
      final add = _isSpaceless(rune)
          ? 1
          : (_letterOrDigit.hasMatch(char) && !inWord ? 2 : 0);
      if (units + add > limit) {
        cut = i;
        break;
      }
      units += add;
      inWord = !_isSpaceless(rune) && (_letterOrDigit.hasMatch(char) || inWord);
    }
    // Prefer the last space before the limit, unless it is so early that
    // the piece would be mostly empty.
    if (lastSpace > 0 &&
        lastSpace < cut &&
        _halfWords(String.fromCharCodes(runes.take(lastSpace))) * 2 >= limit) {
      cut = lastSpace;
    }
    if (cut == 0) cut = 1; // maxWords below 1: still make progress.
    final piece = String.fromCharCodes(runes.take(cut)).trim();
    if (piece.isNotEmpty) pieces.add(piece);
    rest = String.fromCharCodes(runes.skip(cut)).trimLeft();
    if (rest.isEmpty) break;
  }
  if (rest.isNotEmpty) pieces.add(rest);
  return pieces;
}

/// One rule for an answer, such as `max_words: 60`.
class _Check {
  _Check(this.kind, this.value);

  final String kind;
  final Object? value;

  static const _numbers = {'max_words', 'min_words'};
  static const _ratios = {'max_ratio', 'min_ratio'};

  /// Shorter texts change length too much to compare, such as a heading.
  static const _shortest = 40;
  static const _texts = {'matches', 'not_matches', 'one_of', 'json_keys'};

  static _Check parse(Object? source) {
    if (source == 'json') return _Check('json', null);
    if (source is YamlMap && source.length == 1) {
      final MapEntry(key: kind, :value) = source.entries.first;
      if (_numbers.contains(kind) && value is int) {
        return _Check(kind as String, value);
      }
      if (_texts.contains(kind) && value is String) {
        return _Check(kind as String, value);
      }
      if (_ratios.contains(kind) && value is num && value > 0) {
        return _Check(kind as String, value.toDouble());
      }
    }
    throw FormatException(
      'Unknown check "$source". Use json, '
      '${[..._numbers, ..._ratios, ..._texts].map((k) => '$k: ...').join(', ')}.',
    );
  }

  _Check fill(String Function(String) fill) =>
      value is String ? _Check(kind, fill(value! as String)) : this;

  static List<String> _list(Object? value) => [
    for (final item in (value! as String).split(',')) item.trim(),
  ];

  /// Letters and signs, without spaces: comparable across languages, also
  /// those that do not put spaces between words.
  static int _length(String text) =>
      text.runes.where((r) => String.fromCharCode(r).trim().isNotEmpty).length;

  String? problem(String answer, String input) {
    int words() => _wordCount(answer);
    switch (kind) {
      case 'max_ratio' || 'min_ratio':
        final text = _length(input);
        if (text < _shortest) return null;
        final ratio = _length(answer) / text;
        final limit = value! as double;
        final wrong = kind == 'max_ratio' ? ratio > limit : ratio < limit;
        return wrong
            ? '${ratio.toStringAsFixed(1)} times as long as the text, '
                  'the ${kind == 'max_ratio' ? 'limit' : 'minimum'} is $limit'
            : null;
      case 'max_words':
        final n = words();
        return n > (value! as int) ? '$n words, the limit is $value' : null;
      case 'min_words':
        final n = words();
        return n < (value! as int) ? '$n words, the minimum is $value' : null;
      case 'matches':
        return RegExp(value! as String, dotAll: true).hasMatch(answer)
            ? null
            : 'does not match $value';
      case 'not_matches':
        return RegExp(value! as String, dotAll: true).hasMatch(answer)
            ? 'matches $value'
            : null;
      case 'one_of':
        return _list(value).contains(answer) ? null : 'not one of $value';
      case 'json' || 'json_keys':
        final Object? decoded;
        try {
          decoded = jsonDecode(answer);
        } on FormatException {
          return 'not valid JSON';
        }
        if (kind == 'json') return null;
        if (decoded is! Map<String, Object?>) return 'not a JSON object';
        final keys = decoded.keys.toSet();
        final missing = _list(value).where((k) => !keys.contains(k));
        return missing.isEmpty ? null : 'missing ${missing.join(', ')}';
    }
    throw StateError('Unhandled check $kind');
  }
}

/// Loads skills from folders that each contain a `skill.yaml`.
class SkillLibrary extends YamlLibrary<Skill> {
  SkillLibrary(super.directories)
    : super(what: 'skill', parse: Skill.parse, nameOf: (skill) => skill.name);
}
