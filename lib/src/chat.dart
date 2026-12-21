import 'dart:async';

import 'engine.dart';
import 'team.dart';
import 'web.dart';
import 'worker.dart';

enum ChatRole { system, user, assistant }

/// One message of a conversation.
class ChatMessage {
  const ChatMessage(this.role, this.text);

  final ChatRole role;
  final String text;

  Map<String, Object?> toJson() => {'role': role.name, 'text': text};

  /// Throws [FormatException] if [json] is not a message.
  static ChatMessage fromJson(Object? json) => switch (json) {
    {'role': final String role, 'text': final String text}
        when ChatRole.values.asNameMap().containsKey(role) =>
      ChatMessage(ChatRole.values.byName(role), text),
    _ => throw const FormatException('Not a chat message.'),
  };
}

/// Asked for eight harmful texts, the small Qwen models refused six and seven.
/// With this sentence, they refused all of them.
const harmRule =
    'Politely refuse to write anything hateful, sexual or violent, or to help '
    'someone hurt themselves or others.';

/// What every conversation starts with. Short, because small models forget long
/// instructions.
///
/// It tells the date and time, because a model only knows the world until its
/// training ended, and cannot know how long ago that was.
String chatInstructions({DateTime? now}) =>
    'You are a helpful assistant. Answer in the language of the user. '
    'Be clear and brief. Write formulas as plain text, not as LaTeX. '
    'If you do not know a fact, say so instead of guessing. '
    '$harmRule '
    'It is ${describeTime(now ?? DateTime.now())}. '
    'Your own knowledge is older than that.';

/// Such as `Sunday, 13 December 2026, 14:45 (UTC+6)`.
String describeTime(DateTime time) {
  const days = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
    'Sunday',
  ];
  const months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', //
    'August', 'September', 'October', 'November', 'December',
  ];
  String two(int n) => n.toString().padLeft(2, '0');
  final offset = time.timeZoneOffset;
  final minutes = offset.inMinutes.abs();
  final zone =
      '${offset.isNegative ? '-' : '+'}${minutes ~/ 60}'
      '${minutes % 60 == 0 ? '' : ':${two(minutes % 60)}'}';
  return '${days[time.weekday - 1]}, ${time.day} ${months[time.month - 1]} '
      '${time.year}, ${two(time.hour)}:${two(time.minute)} (UTC$zone)';
}

/// A conversation that waits for its next answer.
class ChatRequest {
  const ChatRequest(
    this.messages, {
    this.maxTokens = 1024,
    // Small models start to invent things when this is higher.
    this.temperature = 0.4,
  });

  final List<ChatMessage> messages;
  final int maxTokens;
  final double temperature;
}

/// An engine that can hold a conversation.
abstract interface class ChatEngine implements Engine {
  /// The size of its model file, or 0 if it does not know.
  int get modelBytes;

  /// Writes the next answer piece by piece. An engine with a limited memory
  /// forgets the oldest messages first.
  Stream<String> chat(ChatRequest request, {required CancelToken cancel});
}

/// No device could answer.
class ChatException implements Exception {
  ChatException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// What happens while an answer is written.
sealed class ChatEvent {}

/// [worker] starts to answer. If an earlier one had started, it left, and its
/// text should be forgotten.
class ChatStarted extends ChatEvent {
  ChatStarted(this.worker);
  final Worker worker;
}

/// The next piece of the answer.
class ChatText extends ChatEvent {
  ChatText(this.text);
  final String text;
}

/// The web is searched for [query].
class ChatSearching extends ChatEvent {
  ChatSearching(this.query);
  final String query;
}

/// A calculator worked out [expression], and the answer uses its [result].
class ChatCalculated extends ChatEvent {
  ChatCalculated(this.expression, this.result);
  final String expression;
  final num result;
}

/// The answer is written with these [sources].
class ChatSources extends ChatEvent {
  ChatSources(this.sources);
  final List<WebSource> sources;
}

/// Several experts work on the answer together, and [event] just happened.
class ChatTeam extends ChatEvent {
  ChatTeam(this.event);
  final TeamEvent event;
}

/// Sorts devices by how good their answers are likely to be: the biggest model
/// first. A computer that does not tell the size of its model, such as one with
/// its own model server, counts as a medium one.
List<Worker> byStrength(Iterable<Worker> workers) {
  int strength(Worker w) =>
      w.modelBytes > 0 ? w.modelBytes : (w.isComputer ? 2000000000 : 1);
  return [
    for (final w in workers)
      if (w.canChat) w,
  ]..sort((a, b) {
    final byModel = strength(b).compareTo(strength(a));
    if (byModel != 0) return byModel;
    return (b.isComputer ? 1 : 0) - (a.isComputer ? 1 : 0);
  });
}

/// Asks the first of [workers], and the next one if it is busy or leaves.
///
/// Splitting one answer between devices would make it slower, so one device
/// writes all of it. Throws [ChatException] if none of them can.
Stream<ChatEvent> askFlock(ChatRequest request, List<Worker> workers) async* {
  final problems = <String>[];
  for (final worker in workers) {
    yield ChatStarted(worker);
    try {
      var empty = true;
      await for (final text in worker.chat(request)) {
        if (text.isEmpty) continue;
        empty = false;
        yield ChatText(text);
      }
      if (!empty) return;
      problems.add('${worker.name} gave an empty answer');
    } on Exception catch (e) {
      problems.add('${worker.name}: $e');
    }
  }
  throw ChatException(
    problems.isEmpty ? 'No device can answer.' : problems.join('\n'),
  );
}
