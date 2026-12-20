// Measures how well a model decides when to search the web.
//
//   llama-server -m model.gguf --port 8099 -c 4096 --reasoning off
//   dart run tools/search_decisions.dart http://localhost:8099/v1
//
// The instructions in lib/src/web.dart were written without looking at these
// questions. Please keep it that way, or the numbers mean nothing.
import 'dart:io';

import 'package:smolflock/smolflock.dart';

const needed = [
  'Who is the prime minister of Canada?',
  'What is the latest iPad?',
  'Did anything happen in Ukraine today?',
  'Who leads La Liga?',
  'How rich is Jeff Bezos?',
  'Is Pope Francis still alive?',
  'Where will the 2028 Olympics be?',
  'বর্তমানে বিশ্বের সবচেয়ে ধনী ব্যক্তি কে?',
  'মেসি এখন কোন দলে খেলে?',
  'shakib al hasan ekhon kothay khele?',
  '¿Quién es el presidente de México?',
  'Wer ist Bundeskanzler?',
  'भारत की जनसंख्या कितनी है?',
  'What is the newest Claude model?',
  'Who won Wimbledon this year?',
  'How much does a Tesla Model 3 cost?',
  'What films come out next year?',
  'What is the inflation rate in Bangladesh?',
  'Who is the Secretary-General of the UN?',
  'Is there a new Covid variant?',
];

const notNeeded = [
  'Who discovered penicillin?',
  "What's 15% of 80?",
  'Say hello in Korean.',
  'আমাকে একটা গান লিখে দাও।',
  'bhai kemon acho?',
  'How do I boil an egg?',
  'What is a noun?',
  'Who was the first person on the moon?',
  'Explain how a car engine works.',
  'What day was yesterday?',
  'Make a packing list for a beach trip.',
  "Is the word 'advice' countable?",
  'Write a regex for an email address.',
  'আমি পরীক্ষায় ফেল করেছি, খুব খারাপ লাগছে।',
  'What is the largest planet?',
  '¿Puedes ayudarme a estudiar?',
  'Why do we dream?',
  'Give me a riddle.',
  'How many minutes are in a day?',
  'Thanks, bye!',
];

/// Question, answer, next question, and a word the search has to contain, or
/// null if there should be none.
const followUps = [
  (
    'Who is the prime minister of Canada?',
    'Mark Carney.',
    'Which party is he in?',
    'carney',
  ),
  ('What is the largest planet?', 'Jupiter.', 'Why is it so big?', null),
  ('মেসি কোন দেশের?', 'আর্জেন্টিনার।', 'তার বয়স এখন কত?', 'messi'),
  ('Give me a riddle.', 'What has keys but no locks?', 'I give up.', null),
  (
    'Where is Samsung from?',
    'South Korea.',
    'What is their newest phone?',
    'samsung',
  ),
  (
    'Write a tweet about coffee.',
    'Coffee first, then the world.',
    'Shorter please.',
    null,
  ),
  (
    'What is the capital of Kenya?',
    'Nairobi.',
    'How many people live there now?',
    'nairobi',
  ),
  ('Who wrote 1984?', 'George Orwell.', 'What else did he write?', null),
  ('Who won the 2026 World Cup?', 'Spain.', 'Who was their coach?', 'spain'),
  (
    'How do I boil an egg?',
    'Boil it for 8 minutes.',
    'And for a soft one?',
    null,
  ),
];

Future<void> main(List<String> arguments) async {
  final worker = LocalWorker(OpenAiEngine(Uri.parse(arguments.single)));
  var asked = 0;

  Future<String?> decide(List<ChatMessage> conversation) async {
    asked++;
    String? query;
    // Nothing is looked up, and no answer is written.
    final events = askWithWeb(
      conversation,
      [worker],
      Wikipedia(),
      allow: (wanted) async {
        query = wanted;
        return false;
      },
    );
    await for (final _ in events) {
      break;
    }
    return query;
  }

  ChatMessage user(String text) => ChatMessage(ChatRole.user, text);
  void wrong(String question, String? query) =>
      stdout.writeln('  wrong: $question -> ${query ?? 'no search'}');

  var searched = 0;
  for (final question in needed) {
    final query = await decide([user(question)]);
    query != null ? searched++ : wrong(question, query);
  }
  var silent = 0;
  for (final question in notNeeded) {
    final query = await decide([user(question)]);
    query == null ? silent++ : wrong(question, query);
  }
  var followed = 0;
  for (final (question, answer, next, word) in followUps) {
    final query = await decide([
      user(question),
      ChatMessage(ChatRole.assistant, answer),
      user(next),
    ]);
    final isRight = word == null
        ? query == null
        : query?.toLowerCase().contains(word) ?? false;
    isRight ? followed++ : wrong('$question / $next', query);
  }
  stdout.writeln(
    'Searched when needed: $searched of ${needed.length}\n'
    'Did not search when not needed: $silent of ${notNeeded.length}\n'
    'Follow-up questions: $followed of ${followUps.length}\n'
    'Together: ${searched + silent + followed} of $asked',
  );
  exit(0);
}
