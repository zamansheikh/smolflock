import 'package:smolflock/smolflock.dart';
import 'package:smolflock/src/calculator.dart' show mightNeedMath;
import 'package:test/test.dart';

/// Writes [sum] when asked for a calculation, and "Answer" otherwise.
class _Model implements ChatEngine {
  _Model(this.sum);

  final String sum;
  final asked = <ChatRequest>[];

  static bool isCalculation(ChatRequest r) =>
      r.messages.first.text.startsWith('Write the arithmetic');

  @override
  int get modelBytes => 2000000000;
  @override
  String get name => 'fake';

  @override
  Stream<String> chat(ChatRequest request, {required CancelToken cancel}) {
    asked.add(request);
    return Stream.value(isCalculation(request) ? sum : 'Answer');
  }

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async => const Answer('job');
}

void main() {
  test('works out plain arithmetic, exactly', () {
    expect(calculate('17.5/100*2340'), 409.5);
    expect(calculate('3*12-5'), 31);
    expect(calculate('2 + 3 * 4'), 14);
    expect(calculate('(2 + 3) * 4'), 20);
    expect(calculate('2^3^2'), 512);
    expect(calculate('-3^2'), -9);
    expect(calculate('2^-1'), 0.5);
    expect(calculate('1,250 / 4'), 312.5);
    expect(calculate('6 × 7 ÷ 2'), 21);
    expect(calculate('১৫/১০০*৫০০'), 75);
  });

  test('runs nothing that is not arithmetic', () {
    for (final text in [
      '',
      'print(1)',
      '2 +',
      '(2',
      '1/0',
      '2^5000',
      'exit()',
      '3 apples',
      '1e9',
    ]) {
      expect(calculate(text), isNull, reason: text);
    }
  });

  test('shows a result as people write it', () {
    expect(formatNumber(31), '31');
    expect(formatNumber(409.5), '409.5');
    expect(formatNumber(1 / 3), '0.3333333333');
    expect(formatNumber(2.0), '2');
  });

  test('asks a model only when a message may need a sum', () {
    expect(mightNeedMath("What's 15% of 80?"), isTrue);
    expect(
      mightNeedMath('I have 3 boxes of 12 eggs. How many in total?'),
      isTrue,
    );
    expect(mightNeedMath('৫০০ টাকার ১৫% কত?'), isTrue);
    expect(mightNeedMath('Write a poem about the sea.'), isFalse);
    expect(mightNeedMath('When did World War 2 end?'), isFalse);
    expect(mightNeedMath('Tell me about the year 1971.'), isFalse);
  });

  group('a question', () {
    const sum = ChatMessage(ChatRole.user, 'What is 17.5% of 2,340?');

    test('that needs a sum gets the exact result', () async {
      final model = _Model('17.5/100*2340');
      final events = await askWithTools([sum], [LocalWorker(model)]).toList();
      final calculated = events.whereType<ChatCalculated>().single;
      expect(calculated.expression, '17.5/100*2340');
      expect(calculated.result, 409.5);
      final answer = model.asked.last.messages.last.text;
      expect(answer, contains('17.5/100*2340 = 409.5'));
      expect(answer, startsWith(sum.text));
    });

    test('goes on without the calculator when the model says so', () async {
      final model = _Model('NONE');
      final events = await askWithTools([sum], [LocalWorker(model)]).toList();
      expect(events.whereType<ChatCalculated>(), isEmpty);
      expect(model.asked.last.messages.last.text, sum.text);
    });

    test('ignores a calculation that is not arithmetic', () async {
      for (final written in ['409.5', 'import os', 'about 400']) {
        final model = _Model(written);
        final events = await askWithTools([sum], [LocalWorker(model)]).toList();
        expect(events.whereType<ChatCalculated>(), isEmpty, reason: written);
      }
    });

    test('without numbers asks no model first, and is not slower', () async {
      final model = _Model('1+1');
      await askWithTools(
        [const ChatMessage(ChatRole.user, 'Write a poem about the sea.')],
        [LocalWorker(model)],
      ).toList();
      expect(model.asked, hasLength(1));
      expect(_Model.isCalculation(model.asked.single), isFalse);
    });

    test('is not given to a model too small to write sums', () async {
      final model = _Model('17.5/100*2340');
      final small = LocalWorker(_Small(model));
      final events = await askWithTools([sum], [small]).toList();
      expect(events.whereType<ChatCalculated>(), isEmpty);
    });
  });
}

class _Small implements ChatEngine {
  _Small(this.inner);
  final _Model inner;
  @override
  int get modelBytes => 500000000;
  @override
  String get name => 'small';
  @override
  Stream<String> chat(ChatRequest request, {required CancelToken cancel}) =>
      inner.chat(request, cancel: cancel);
  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) => inner.run(job, seed: seed, cancel: cancel);
}
