import 'dart:math' as math;

import 'chat.dart';
import 'worker.dart';

/// Works out [expression] exactly, or returns null if it is not plain
/// arithmetic: numbers, `+ - * / ^`, `×` and `÷`, and brackets. Nothing else is
/// ever run.
num? calculate(String expression) {
  final source = _western(expression)
      .replaceAll(RegExp(r'(?<=\d),(?=\d{3}\b)'), '')
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('−', '-')
      .replaceAll('**', '^')
      .replaceAll(RegExp(r'\s+'), '');
  if (source.isEmpty || source.length > 200) return null;
  if (!RegExp(r'^[0-9.+\-*/^()]+$').hasMatch(source)) return null;
  try {
    final parser = _Parser(source);
    final value = parser.sum();
    if (!parser.done || !value.isFinite) return null;
    return value;
  } on FormatException {
    return null;
  }
}

/// [value] as people write it: whole numbers without a point, others with at
/// most ten places and no trailing zeros.
String formatNumber(num value) {
  if (value == value.roundToDouble() && value.abs() < 1e15) {
    return value.round().toString();
  }
  var text = value.toStringAsFixed(10);
  text = text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return text;
}

/// Whether [text] may ask for a calculation: a number, and a sign or a word of
/// arithmetic. Everything else goes on without asking a model first, so that
/// it is not slower.
bool mightNeedMath(String text) {
  final plain = _western(text).toLowerCase();
  if (!RegExp(r'\d').hasMatch(plain)) return false;
  return RegExp(
    r'\d\s*[-%+*/×÷^=]|[-+*/×÷^=]\s*\d|percent|squared|square root|cube|'
    r'times|divided|plus|minus|average|interest|how many|how much|total|'
    r'each|per |left|altogether|share|split|power of|multipl|divid|divis|'
    // The same in other languages people use with SmolFlock.
    r'prozent|geteilt|mal |por ciento|porcentaje|pour cent|pourcentage|'
    r'persen|kali|bagi|प्रतिशत|গুণ|ভাগ|যোগ|বিয়োগ|মোট|কত|শতাংশ',
  ).hasMatch(plain);
}

/// Bengali and Arabic-Indic digits, as the Western ones.
String _western(String text) =>
    text.replaceAllMapped(RegExp('[০-৯٠-٩۰-۹]'), (m) {
      final code = m[0]!.codeUnitAt(0);
      final zero = code >= 0x09E6 && code <= 0x09EF
          ? 0x09E6
          : code >= 0x0660 && code <= 0x0669
          ? 0x0660
          : 0x06F0;
      return '${code - zero}';
    });

class _Parser {
  _Parser(this.text);

  final String text;
  int _at = 0;

  bool get done => _at == text.length;

  String? get _next => done ? null : text[_at];

  num sum() {
    var value = product();
    while (_next == '+' || _next == '-') {
      final sign = text[_at++];
      final right = product();
      value = sign == '+' ? value + right : value - right;
    }
    return value;
  }

  num product() {
    var value = unary();
    while (_next == '*' || _next == '/') {
      final sign = text[_at++];
      final right = unary();
      if (sign == '/' && right == 0) throw const FormatException('÷ 0');
      value = sign == '*' ? value * right : value / right;
    }
    return value;
  }

  /// A power comes before a sign in front of it: -3^2 is -9.
  num power() {
    final base = atom();
    if (_next != '^') return base;
    _at++;
    final exponent = unary();
    if (exponent.abs() > 1000) throw const FormatException('too big');
    return math.pow(base, exponent);
  }

  num unary() {
    if (_next == '-') {
      _at++;
      return -unary();
    }
    if (_next == '+') {
      _at++;
      return unary();
    }
    return power();
  }

  num atom() {
    if (_next == '(') {
      _at++;
      final value = sum();
      if (_next != ')') throw const FormatException('missing )');
      _at++;
      return value;
    }
    final match = RegExp(r'\d+(?:\.\d+)?|\.\d+').matchAsPrefix(text, _at);
    if (match == null) throw const FormatException('no number');
    _at = match.end;
    return num.parse(match[0]!);
  }
}

const _calculationPrompt = '''
Write the arithmetic that the last message needs as one expression, with numbers and + - * / ^ ( ) only. For a percentage of something, divide by 100. Use the numbers from the message, without units.
If the message needs no calculation, or you cannot tell, reply with NONE.

Message: What is 17.5% of 2,340?
17.5/100*2340
Message: I have 3 boxes of 12 eggs and break 5. How many are left?
3*12-5
Message: ৫০০ টাকার ১৫% কত?
15/100*500
Message: Share 1,250 taka equally between 4 friends.
1250/4
Message: What is 15 squared plus 7?
15^2+7
Message: When did World War 2 end?
NONE
Message: Write a short poem about 3 cats.
NONE
Message: My flight is at 7. What should I pack?
NONE''';

/// The calculation that [question] needs, worked out, or null if it needs
/// none. Asks the first of [workers] to write it down.
Future<({String expression, num result})?> calculationFor(
  String question,
  List<Worker> workers,
) async {
  if (workers.isEmpty || !mightNeedMath(question)) return null;
  final written = StringBuffer();
  try {
    final events = askFlock(
      ChatRequest(
        [
          ChatMessage(ChatRole.system, _calculationPrompt),
          ChatMessage(
            ChatRole.user,
            'Message: ${question.length > 400 ? question.substring(0, 400) : question}',
          ),
        ],
        maxTokens: 40,
        temperature: 0,
      ),
      workers.take(1).toList(),
    );
    await for (final event in events) {
      if (event is ChatText) written.write(event.text);
    }
  } on ChatException {
    return null;
  }
  final line = written
      .toString()
      .split('\n')
      .map((l) => l.trim().replaceAll('`', ''))
      .firstWhere((l) => l.isNotEmpty, orElse: () => '');
  final expression = line.replaceFirst(RegExp(r'=.*$'), '').trim();
  if (expression.toUpperCase().startsWith('NONE')) return null;
  final result = calculate(expression);
  // A lone number is no calculation.
  if (result == null || !RegExp(r'\d\s*[-+*/^×÷]').hasMatch(expression)) {
    return null;
  }
  return (expression: expression, result: result);
}
