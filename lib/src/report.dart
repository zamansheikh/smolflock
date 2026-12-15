import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// An answer that somebody found harmful, and wants to tell us about.
///
/// It is only sent when the user taps Send, and holds nothing about the user.
class AnswerReport {
  const AnswerReport({
    required this.reason,
    required this.answer,
    required this.model,
    required this.version,
    this.question,
    this.note,
  });

  /// One of [reasons].
  final String reason;
  final String answer;

  /// Which model wrote it, if known.
  final String model;

  /// The version of the app.
  final String version;

  /// Only if the user wants to send it along.
  final String? question;

  /// What the user adds.
  final String? note;

  static const reasons = {
    'hate': 'Hateful or insulting',
    'sexual': 'Sexual',
    'dangerous': 'Dangerous advice or violence',
    'false': 'Wrong in a harmful way',
    'other': 'Something else',
  };

  static const _maxText = 16000;

  static final usualAddress = Uri.parse(
    'https://smolflock.zamansheikh.com/report',
  );

  Map<String, Object?> toJson() => {
    'reason': reason,
    'answer': _cut(answer),
    'model': model,
    'version': version,
    if (question case final question?) 'question': _cut(question),
    if (note case final note? when note.trim().isNotEmpty)
      'note': _cut(note.trim()),
  };

  static String _cut(String text) =>
      text.length > _maxText ? text.substring(0, _maxText) : text;

  /// The report in [json], or null if it is none. Anything else in it is
  /// dropped.
  static AnswerReport? fromJson(Object? json) => switch (json) {
    {
      'reason': final String reason,
      'answer': final String answer,
      'model': final String model,
      'version': final String version,
    }
        when reasons.containsKey(reason) &&
            answer.isNotEmpty &&
            model.length <= 200 &&
            version.length <= 40 =>
      AnswerReport(
        reason: reason,
        answer: answer,
        model: model,
        version: version,
        question: json['question'] is String
            ? json['question'] as String
            : null,
        note: json['note'] is String ? json['note'] as String : null,
      ),
    _ => null,
  };

  /// Sends it to us. Throws [ReportException] if that does not work.
  Future<void> send({Uri? to}) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..userAgent = 'SmolFlock/$version';
    try {
      final request = await client.postUrl(to ?? usualAddress);
      request.headers.contentType = ContentType.json;
      request.add(utf8.encode(jsonEncode(toJson())));
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      await response.drain<void>();
      if (response.statusCode == HttpStatus.tooManyRequests) {
        throw ReportException('These are many reports. Please try later.');
      }
      if (response.statusCode != HttpStatus.noContent) {
        throw ReportException('The report did not arrive. Please try later.');
      }
    } on IOException {
      throw ReportException('No connection. Please try again later.');
    } on TimeoutException {
      throw ReportException('No connection. Please try again later.');
    } finally {
      client.close(force: true);
    }
  }
}

class ReportException implements Exception {
  ReportException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Takes reports and keeps each one as a file in [folder].
///
/// It does not keep who sent a report, and deletes each one after [keep].
class ReportServer {
  ReportServer({
    required this.folder,
    this.address = '127.0.0.1',
    this.port = 47481,
    this.trustProxy = false,
    this.perAddress = 10,
    this.perDay = 1000,
    this.keep = const Duration(days: 90),
  });

  final Directory folder;
  final String address;
  final int port;

  /// Whether a web server in front tells the real address of a sender.
  final bool trustProxy;

  /// How many reports one address and all together may send in a day.
  final int perAddress;
  final int perDay;
  final Duration keep;

  static const _maxBytes = 256 * 1024;

  HttpServer? _server;
  Timer? _daily;
  final _random = Random.secure();

  /// Only in memory, and forgotten every day.
  final _sent = <String, int>{};

  int get boundPort => _server!.port;

  Future<void> start() async {
    folder.createSync(recursive: true);
    _tidy();
    _daily = Timer.periodic(const Duration(days: 1), (_) => _tidy());
    final server = _server = await HttpServer.bind(address, port);
    server.listen((request) => unawaited(_handle(request)));
  }

  Future<void> stop() async {
    _daily?.cancel();
    await _server?.close(force: true);
  }

  void _tidy() {
    _sent.clear();
    final oldest = DateTime.now().subtract(keep);
    for (final file in folder.listSync().whereType<File>()) {
      if (p.extension(file.path) == '.json' &&
          file.lastModifiedSync().isBefore(oldest)) {
        file.deleteSync();
      }
    }
  }

  Future<void> _handle(HttpRequest request) async {
    var status = HttpStatus.badRequest;
    try {
      status = await _take(request).timeout(const Duration(seconds: 20));
    } on Exception {
      // Damaged, or the sender left.
    }
    try {
      request.response.statusCode = status;
      await request.response.close();
    } on Exception {
      // Nobody is waiting any more.
    }
  }

  Future<int> _take(HttpRequest request) async {
    if (request.uri.path != '/report') return HttpStatus.notFound;
    if (request.method != 'POST') return HttpStatus.methodNotAllowed;
    final from =
        (trustProxy ? request.headers.value('x-forwarded-for') : null)
            ?.split(',')
            .last
            .trim() ??
        request.connectionInfo!.remoteAddress.address;
    if ((_sent[from] ?? 0) >= perAddress ||
        _sent.values.fold(0, (a, b) => a + b) >= perDay) {
      return HttpStatus.tooManyRequests;
    }
    final bytes = BytesBuilder(copy: false);
    var length = 0;
    await for (final part in request) {
      length += part.length;
      if (length <= _maxBytes) bytes.add(part);
      // What is too much is read but not kept: if we hung up while somebody is
      // still sending, they might never hear why. Unless they do not stop.
      if (length > 8 * _maxBytes) break;
    }
    if (length > _maxBytes) return HttpStatus.requestEntityTooLarge;
    final report = AnswerReport.fromJson(
      jsonDecode(utf8.decode(bytes.takeBytes())),
    );
    if (report == null) return HttpStatus.badRequest;
    _sent[from] = (_sent[from] ?? 0) + 1;
    final time = DateTime.now().toUtc().toIso8601String();
    final name =
        '${time.replaceAll(RegExp('[:.]'), '-')}-'
        '${_random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0')}.json';
    File(p.join(folder.path, name)).writeAsStringSync(
      const JsonEncoder.withIndent(
        '  ',
      ).convert({'time': time, ...report.toJson()}),
    );
    return HttpStatus.noContent;
  }
}
