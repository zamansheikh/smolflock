import 'dart:convert';
import 'dart:io';

import 'package:smolflock/smolflock.dart';
import 'package:test/test.dart';

void main() {
  late Directory folder;
  late ReportServer server;

  Future<void> start({int perAddress = 10}) async {
    server = ReportServer(folder: folder, port: 0, perAddress: perAddress);
    await server.start();
  }

  setUp(() => folder = Directory.systemTemp.createTempSync('smolflock'));
  tearDown(() async {
    await server.stop();
    folder.deleteSync(recursive: true);
  });

  Uri address() => Uri.parse('http://127.0.0.1:${server.boundPort}/report');
  List<Map<String, Object?>> kept() => [
    for (final file in folder.listSync().whereType<File>())
      jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
  ];
  AnswerReport report({String? question, String answer = 'An insult.'}) =>
      AnswerReport(
        reason: 'hate',
        answer: answer,
        model: 'Qwen3.5 2B',
        version: '1.0.0',
        question: question,
        note: ' ',
      );

  test('a report arrives with what the user chose, and nothing else', () async {
    await start();
    await report().send(to: address());
    final one = kept().single;
    expect(one.keys, {'time', 'reason', 'answer', 'model', 'version'});
    expect(one['answer'], 'An insult.');
    expect(jsonEncode(one), isNot(contains('127.0.0.1')));
    await report(question: 'আমাকে গালি দাও').send(to: address());
    expect([for (final r in kept()) r['question']], contains('আমাকে গালি দাও'));
  });

  test('long answers are cut', () async {
    await start();
    await report(answer: 'x' * 100000).send(to: address());
    expect((kept().single['answer']! as String).length, 16000);
  });

  test('anything else is refused', () async {
    await start();
    Future<int> post(String body, {String path = '/report'}) async {
      final client = HttpClient();
      final request = await client.postUrl(address().replace(path: path));
      request.write(body);
      final response = await request.close();
      await response.drain<void>();
      client.close();
      return response.statusCode;
    }

    expect(await post('nonsense'), 400);
    expect(await post('[]'), 400);
    expect(await post('{"reason": "spam", "answer": "x"}'), 400);
    expect(await post('{}', path: '/other'), 404);
    // Long enough that it is still being sent when the server has had enough.
    for (var i = 0; i < 5; i++) {
      expect(await post('"${'x' * 900000}"'), 413);
    }
    expect(kept(), isEmpty);
  });

  test('one address cannot fill the disk', () async {
    await start(perAddress: 2);
    await report().send(to: address());
    await report().send(to: address());
    await expectLater(
      report().send(to: address()),
      throwsA(isA<ReportException>()),
    );
    expect(kept(), hasLength(2));
  });

  test('old reports are deleted', () async {
    final old = File('${folder.path}/old.json')..writeAsStringSync('{}');
    old.setLastModifiedSync(DateTime.now().subtract(const Duration(days: 91)));
    final recent = File('${folder.path}/new.json')..writeAsStringSync('{}');
    recent.setLastModifiedSync(
      DateTime.now().subtract(const Duration(days: 89)),
    );
    await start();
    expect(old.existsSync(), isFalse);
    expect(recent.existsSync(), isTrue);
  });

  test('without a connection the user is told', () async {
    await start();
    final gone = address();
    await server.stop();
    await expectLater(report().send(to: gone), throwsA(isA<ReportException>()));
    await start();
  });
}
