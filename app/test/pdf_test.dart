import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smolflock_app/pdf_text.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  // The app gets its temporary folder from the system.
  final temporary = Directory.systemTemp.createTempSync('pdf');
  binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('plugins.flutter.io/path_provider'),
    (_) async => temporary.path,
  );
  tearDownAll(() => temporary.deleteSync(recursive: true));

  test('a PDF is known by its first bytes, not its name', () {
    expect(isPdf(File('test/files/two-pages.pdf').readAsBytesSync()), isTrue);
    expect(isPdf('Hello'.codeUnits), isFalse);
    expect(isPdf([]), isFalse);
  });

  test('the text of every page is read, in order', () async {
    final text = await pdfText(
      File('test/files/two-pages.pdf').readAsBytesSync(),
    );
    expect(text, 'The library opens at nine.\n\nIt closes at six on Sundays.');
  });

  test('a scanned page has no text', () async {
    expect(await pdfText(File('test/files/scanned.pdf').readAsBytesSync()), '');
  });

  test('a damaged PDF says so', () async {
    final bytes = File('test/files/two-pages.pdf').readAsBytesSync();
    expect(
      () => pdfText(bytes.sublist(0, 60)),
      throwsA(isA<FormatException>()),
    );
  });
}
