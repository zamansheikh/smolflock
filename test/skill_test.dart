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

    test('splits Chinese and Japanese at sentence ends, losing nothing', () {
      for (final sentence in ['鸟群一起飞行。', '鳥の群れが一緒に飛びます。']) {
        final text = sentence * 400;
        final pieces = splitText(text, SplitBy.words, maxWords: 100);
        expect(pieces.length, greaterThan(1), reason: sentence);
        expect(pieces.join(), text, reason: sentence);
        for (final piece in pieces) {
          expect(piece, endsWith('。'), reason: sentence);
          // Two characters count as one word, plus the sentence ends.
          expect(piece.runes.length, lessThanOrEqualTo(2 * 100 + 40));
        }
      }
    });

    test('splits Thai, which has spaces only between phrases', () {
      final text = 'นกบินไปด้วยกัน ' * 1000;
      final pieces = splitText(text, SplitBy.words, maxWords: 100);
      expect(pieces.length, greaterThan(1));
      expect(pieces.join(' '), text.trim());
      for (final piece in pieces) {
        // Two characters count as one word, plus the spaces between phrases.
        expect(piece.runes.length, lessThanOrEqualTo(2 * 100 + 20));
      }
    });

    test('a spaceless text with no sentence ends is still cut', () {
      final text = '字' * 3000;
      final pieces = splitText(text, SplitBy.words, maxWords: 600);
      expect(pieces.join(), text);
      for (final piece in pieces) {
        expect(piece.runes.length, lessThanOrEqualTo(2 * 600));
      }
    });

    test('Korean has spaces, so it splits as spaced text always has', () {
      final text = '새들이 함께 날아갑니다. 서로 도와줍니다. ' * 20;
      final pieces = splitText(text, SplitBy.words, maxWords: 30);
      expect(pieces, hasLength(4));
      expect(pieces.join('\n\n'), isNot(contains('날아갑니다.서로')));
      final space = RegExp(r'\s+');
      expect(pieces.join(' ').split(space), text.trim().split(space));
    });

    test('closing quotes and ？！ stay with their sentence', () {
      const text = '老师说：“今天我们学习鸟类。”学生问：“它们为什么一起飞？！”老师笑了。';
      final pieces = splitText(text, SplitBy.words, maxWords: 10);
      expect(pieces, ['老师说：“今天我们学习鸟类。”', '学生问：“它们为什么一起飞？！”老师笑了。']);
      expect(pieces.join(), text);
    });

    test('a mixed text keeps the space after a sentence', () {
      final text =
          'The birds fly together 鸟 today. They help each other 鸟 now. ' * 20;
      final pieces = splitText(text, SplitBy.words, maxWords: 30);
      expect(pieces.join('\n\n'), isNot(contains('today.They')));
      expect(pieces.join('\n\n'), contains('today.\n\nThey'));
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
    // 3,000 Chinese characters are about 1,500 words, not one.
    expect(problems('  - max_words: 50', '字' * 3000), hasLength(1));
    expect(problems('  - max_words: 50', '字' * 100), isEmpty);
    expect(problems('  - min_words: 50', '字' * 100), isEmpty);
  });

  test('an answer can be held to the length of its text', () {
    List<String> problems(String checks, String text, String answer) => _skill(
      'checks:\n$checks',
    ).jobsFor(text, source: 'x').single.problemsWith(answer);

    final text = 'The shop opens at nine and closes at six on weekdays.';
    expect(problems('  - max_ratio: 1.5', text, text), isEmpty);
    expect(problems('  - max_ratio: 1.5', text, '$text $text'), [
      '2.0 times as long as the text, the limit is 1.5',
    ]);
    expect(problems('  - min_ratio: 0.5', text, 'Open at nine.'), hasLength(1));
    expect(problems('  - min_ratio: 1', text, text), isEmpty);
    // Spaces do not count, so Thai and Chinese compare fairly.
    expect(problems('  - max_ratio: 1.2', '字' * 50, '字 ' * 50), isEmpty);
    // A heading may well grow when it is corrected.
    expect(problems('  - max_ratio: 1.5', 'Intro', 'Introduction'), isEmpty);
    expect(
      () => _skill('checks:\n  - max_ratio: none').jobsFor('a', source: 'x'),
      throwsFormatException,
    );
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
      expect(skill.system, contains('Keep British or American spelling'));
      expect(skill.system, contains('the way dates are written'));
    },
  );

  test('the quiz skill asks for questions with answers, and merges them', () {
    final skill = SkillLibrary([Directory('skills')]).find('quiz');
    final jobs = skill.jobsFor('The river is long.', source: 'x');
    expect(jobs.single.prompt, contains('Write 5 questions'));
    expect(jobs.single.prompt, contains('The river is long.'));
    expect(jobs.single.problemsWith('1. Where?\n   Answer: here'), isEmpty);
    expect(jobs.single.problemsWith('I cannot do that.'), hasLength(1));
    final more = skill.jobsFor('a', source: 'x', params: {'count': '3'});
    expect(more.single.prompt, contains('Write 3 questions'));
  });

  test('the tone skill needs a tone and keeps each paragraph', () {
    final skill = SkillLibrary([Directory('skills')]).find('tone');
    expect(() => skill.jobsFor('Hi.', source: 'x'), throwsFormatException);
    final jobs = skill.jobsFor(
      'hey, send me the file.\n\nthanks',
      source: 'x',
      params: {'tone': 'formal'},
    );
    expect(jobs, hasLength(2));
    expect(jobs.first.prompt, contains('sounds formal'));
    expect(jobs.first.system, contains('Keep the meaning'));
  });

  test('the simplify skill works paragraph by paragraph', () {
    final skill = SkillLibrary([Directory('skills')]).find('simplify');
    final jobs = skill.jobsFor(
      'Pay by 1 May 2026.\n\nAsk Mrs. Ito.',
      source: 'x',
      params: {'language': 'English'},
    );
    expect(jobs, hasLength(2));
    expect(jobs.first.prompt, contains('simple English'));
    expect(jobs.first.prompt, contains('short sentences'));
    expect(jobs.first.prompt, contains('date, time, amount'));
    expect(jobs.first.prompt, contains('Pay by 1 May 2026.'));
    expect(jobs.last.prompt, contains('Ask Mrs. Ito.'));
  });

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
