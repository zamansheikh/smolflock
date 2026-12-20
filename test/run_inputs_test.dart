import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:smolflock/smolflock.dart';
import 'package:test/test.dart';

void main() {
  late Directory folder;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('smolflock-run-inputs');
    addTearDown(() => folder.delete(recursive: true));
    Future<void> write(String name, String text) async {
      final file = File(p.join(folder.path, name));
      await file.parent.create(recursive: true);
      await file.writeAsString(text);
    }

    await write('b.txt', 'second');
    await write('a.md', 'first');
    await write('notes.MD', 'third');
    await write('photo.png', 'not text');
    await write(p.join('inside', 'c.txt'), 'nested');
  });

  test('a folder stands for its .txt and .md files, sorted by name', () async {
    final inputs = await readRunInputs([folder.path]);
    expect(inputs.keys.map(p.basename), ['a.md', 'b.txt', 'notes.MD']);
    expect(inputs.values, ['first', 'second', 'third']);
  });

  test('--recursive also reads the folders inside', () async {
    final inputs = await readRunInputs([folder.path], recursive: true);
    expect(inputs.keys.map(p.basename), ['a.md', 'b.txt', 'c.txt', 'notes.MD']);
  });

  test('files and folders can be mixed, in the order given', () async {
    final single = File(p.join(folder.path, 'inside', 'c.txt'));
    final inputs = await readRunInputs([single.path, folder.path]);
    expect(inputs.keys.map(p.basename), ['c.txt', 'a.md', 'b.txt', 'notes.MD']);
  });

  test('an empty folder gives a clear message', () async {
    final empty = await Directory(
      p.join(folder.path, 'empty'),
    ).create(recursive: true);
    await File(p.join(empty.path, 'photo.png')).writeAsString('not text');
    expect(
      () => readRunInputs([empty.path]),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          allOf(contains('No .txt or .md files'), contains('--recursive')),
        ),
      ),
    );
  });
}
