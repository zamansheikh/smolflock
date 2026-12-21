import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

/// Whether [bytes] are a PDF, whatever the file is called.
bool isPdf(List<int> bytes) =>
    bytes.length > 4 &&
    bytes[0] == 0x25 && // %PDF
    bytes[1] == 0x50 &&
    bytes[2] == 0x44 &&
    bytes[3] == 0x46;

/// The text of a PDF, page by page, read on this device. Empty for a scanned
/// document, which has pictures of pages instead of text.
///
/// Throws a [FormatException] if the file cannot be opened, for example
/// because it is damaged or needs a password.
Future<String> pdfText(Uint8List bytes) async {
  await pdfrxFlutterInitialize();
  final PdfDocument document;
  try {
    document = await PdfDocument.openData(
      bytes,
      firstAttemptByEmptyPassword: true,
      passwordProvider: () => null,
    );
  } on Exception catch (e) {
    throw FormatException('This PDF cannot be opened: $e');
  }
  try {
    final pages = <String>[];
    for (final page in document.pages) {
      final text = (await page.loadText())?.fullText.trim() ?? '';
      if (text.isNotEmpty) pages.add(text);
    }
    return pages.join('\n\n');
  } finally {
    await document.dispose();
  }
}
