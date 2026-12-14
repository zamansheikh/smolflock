import 'dart:io';

import 'package:smolflock/smolflock.dart';
import 'package:test/test.dart';

Skill _skill(String extra, {String prompt = 'Do {{input}}'}) => Skill.parse('''
name: test
description: A test.
prompt: "$prompt"
$extra
''');

void main() {
  group('splitText', () {
    test('keeps every word', () {
      final text = List.generate(
        40,
        (i) => List.generate(i * 7 % 90 + 1, (j) => 'w$i-$j').join(' '),
      ).join('\n\n');
      final pieces = splitText(text, SplitBy.words, maxWords: 50);
      final space = RegExp(r'\s+');
      expect(pieces.join(' ').split(space), text.split(space));
      for (final piece in pieces) {
        expect(piece.split(space).length, lessThanOrEqualTo(50));
      }
    });

    test('cuts a long paragraph at a sentence', () {
      expect(
        splitText('One two three. Four five six.', SplitBy.words, maxWords: 4),
        ['One two three.', 'Four five six.'],
      );
    });

    test('ignores empty lines and Windows line ends', () {
      expect(splitText('a\r\n\r\nb\n', SplitBy.lines), ['a', 'b']);
      expect(splitText('a\r\n\r\nb', SplitBy.paragraphs), ['a', 'b']);
      expect(splitText('  \n ', SplitBy.none), isEmpty);
    });
  });

  test('text in the input is never treated as a placeholder', () {
    final skill = _skill('params: {to: French}', prompt: '{{to}}: {{input}}');
    final job = skill.jobsFor('say {{to}} {{other}}', source: 'x').single;
    expect(job.prompt, 'French: say {{to}} {{other}}');
  });

  test('a required parameter must be given', () {
    final skill = _skill('params: {to: }', prompt: '{{to}}: {{input}}');
    expect(() => skill.jobsFor('a', source: 'x'), throwsFormatException);
    expect(
      () => skill.jobsFor('a', source: 'x', params: {'to': 'x', 'typo': 'y'}),
      throwsFormatException,
    );
  });

  test('checks report what is wrong', () {
    List<String> problems(String checks, String answer) => _skill(
      'checks:\n$checks',
    ).jobsFor('a', source: 'x').single.problemsWith(answer);

    expect(problems('  - max_words: 2', 'one two'), isEmpty);
    expect(problems('  - max_words: 2', 'one two three'), hasLength(1));
    expect(problems('  - min_words: 2', 'one'), hasLength(1));
    expect(problems('  - json', '{"a": 1}'), isEmpty);
    expect(problems('  - json', 'Sure! {"a": 1}'), ['not valid JSON']);
    expect(problems('  - json_keys: a, b', '{"a": 1}'), ['missing b']);
    expect(problems('  - json_keys: a', '[1]'), ['not a JSON object']);
    expect(problems('  - one_of: good, bad', 'good'), isEmpty);
    expect(problems('  - one_of: good, bad', 'Good!'), hasLength(1));
    expect(problems(r"  - matches: '^\d+$'", '12'), isEmpty);
    expect(problems("  - not_matches: 'sorry'", 'so sorry'), hasLength(1));
    expect(problems('  - max_words: 2', '  '), ['the answer is empty']);
  });

  test('mistakes in a skill file are explained', () {
    for (final extra in [
      'colour: red',
      'split: sentences',
      'max_words: many',
      'checks: [spelling]',
      'checks: [{max_words: x}]',
    ]) {
      expect(() => _skill(extra), throwsFormatException, reason: extra);
    }
    expect(() => _skill('', prompt: 'no input'), throwsFormatException);
    expect(() => Skill.parse('just text'), throwsFormatException);
    expect(() => Skill.parse('a: [b'), throwsFormatException);
  });

  test('the example in the documentation works', () {
    final docs = File('docs/skills.md').readAsStringSync();
    final yaml = RegExp(r'```yaml\n(.*?)```', dotAll: true).firstMatch(docs)!;
    final skill = Skill.parse(yaml[1]!);
    final job = skill
        .jobsFor('Nice!', source: 'x', params: {'labels': 'good, bad'})
        .single;
    expect(job.problemsWith('good'), isEmpty);
    expect(job.problemsWith('great'), hasLength(1));
  });

  test(
    'the proofread skill corrects each paragraph and keeps correct text',
    () {
      final skill = SkillLibrary([Directory('skills')]).find('proofread');
      final jobs = skill.jobsFor(
        'Their going to teh park.\n\nThis sentence is already correct.',
        source: 'x',
      );
      expect(jobs, hasLength(2));
      expect(jobs[0].prompt, contains('Their going to teh park.'));
      expect(jobs[0].prompt, contains('already correct'));
      expect(jobs[0].prompt, contains('return it unchanged'));
      expect(jobs[0].prompt, contains('corrected text only'));
      expect(jobs[1].prompt, contains('This sentence is already correct.'));
      expect(skill.joinWith, '\n\n');
    },
  );

  test('every skill in the repository is valid and usable', () {
    final skills = SkillLibrary([Directory('skills')]).all();
    expect(skills, hasLength(greaterThanOrEqualTo(4)));
    for (final skill in skills) {
      final params = {
        for (final MapEntry(:key, :value) in skill.defaults.entries)
          key: value ?? 'a, b',
      };
      final jobs = skill.jobsFor('Hello.', source: 'x', params: params);
      expect(jobs.single.prompt, contains('Hello.'), reason: skill.name);
      expect(jobs.single.prompt, isNot(contains('{{')), reason: skill.name);
      skill.finishJob(['a', 'b'], source: 'x', params: params);
    }
  });
}
