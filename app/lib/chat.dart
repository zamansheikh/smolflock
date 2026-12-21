import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:smolflock/smolflock.dart';

import 'settings.dart';

/// The part of one expert in an answer.
class ChatStep {
  ChatStep({
    required this.ability,
    this.to,
    this.device,
    this.text,
    this.result,
    this.problem,
  });

  /// Such as `math`.
  final String ability;

  /// The language of a translation.
  final String? to;

  /// Who does it, as soon as somebody has started.
  String? device;

  /// What came out, when it is done.
  String? text;

  /// Only the result, if [text] also has the way to it.
  String? result;

  /// Why it may be wrong.
  String? problem;

  bool get isDone => text != null;

  Map<String, Object?> toJson() => {
    'ability': ability,
    'to': ?to,
    'device': ?device,
    'text': ?text,
    'result': ?result,
    'problem': ?problem,
  };

  static ChatStep? fromJson(Object? json) => switch (json) {
    {'ability': final String ability} && final Map<String, Object?> map =>
      ChatStep(
        ability: ability,
        to: map['to'] as String?,
        device: map['device'] as String?,
        text: map['text'] as String?,
        result: map['result'] as String?,
        problem: map['problem'] as String?,
      ),
    _ => null,
  };
}

/// One message as it is shown and kept.
class ChatTurn {
  ChatTurn(
    this.role,
    this.text, {
    this.device,
    this.model,
    this.problem,
    this.search,
    this.sources = const [],
    this.calculation,
    this.steps = const [],
  });

  final ChatRole role;
  String text;

  /// Who wrote the answer, and with which model.
  String? device;
  String? model;

  /// Why there is no complete answer.
  String? problem;

  /// What was searched for on the web, and what was found.
  String? search;
  List<({String title, String url})> sources;

  /// What a calculator worked out for the answer, such as `3*12-5 = 31`.
  String? calculation;

  /// Who did what, if several experts worked on it.
  List<ChatStep> steps;

  /// Who splits the question into steps right now. Not kept.
  String? planner;

  Map<String, Object?> toJson() => {
    'role': role.name,
    'text': text,
    'device': ?device,
    'model': ?model,
    'problem': ?problem,
    'search': ?search,
    'calculation': ?calculation,
    if (sources.isNotEmpty)
      'sources': [
        for (final s in sources) {'title': s.title, 'url': s.url},
      ],
    if (steps.isNotEmpty) 'steps': [for (final s in steps) s.toJson()],
  };

  static ChatTurn fromJson(Object? json) {
    final message = ChatMessage.fromJson(json);
    final map = json! as Map<String, Object?>;
    return ChatTurn(
      message.role,
      message.text,
      device: map['device'] as String?,
      model: map['model'] as String?,
      problem: map['problem'] as String?,
      search: map['search'] as String?,
      calculation: map['calculation'] as String?,
      sources: [
        if (map['sources'] case final List<Object?> sources)
          for (final source in sources)
            if (source case {
              'title': final String title,
              'url': final String url,
            })
              (title: title, url: url),
      ],
      steps: [
        if (map['steps'] case final List<Object?> steps)
          for (final step in steps) ?ChatStep.fromJson(step),
      ],
    );
  }
}

class Conversation {
  Conversation({
    required this.id,
    required this.updated,
    this.name,
    List<ChatTurn>? turns,
  }) : turns = turns ?? [];

  final String id;
  DateTime updated;
  final List<ChatTurn> turns;

  /// The name the user gave this chat, if any. Without one, the first
  /// question is the name.
  String? name;

  String get title {
    final name = this.name?.trim();
    if (name != null && name.isNotEmpty) return name;
    final first = turns
        .where((t) => t.role == ChatRole.user)
        .firstOrNull
        ?.text
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    return first == null || first.isEmpty ? 'New chat' : first;
  }

  /// The whole chat as Markdown, to save to a file or send to somebody:
  /// the title, then every message with who wrote it. Sources an answer
  /// used are listed under it.
  String asMarkdown() {
    final out = StringBuffer('# ${title.replaceAll(RegExp(r'\s+'), ' ')}\n');
    for (final turn in turns) {
      if (turn.role == ChatRole.system) continue;
      out.write(
        '\n**${turn.role == ChatRole.user ? 'You' : 'SmolFlock'}**\n\n',
      );
      if (turn.text.trim().isNotEmpty) out.write('${turn.text.trim()}\n');
      if (turn.problem case final problem? when turn.text.trim().isEmpty) {
        out.write('_${problem}_\n');
      }
      if (turn.sources.isNotEmpty) {
        out.write('\nSources:\n');
        for (final source in turn.sources) {
          out.write('- [${source.title}](${source.url})\n');
        }
      }
    }
    return out.toString();
  }

  /// Whether [query] is in the title or in any message, ignoring case.
  /// An empty query matches every chat.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return title.toLowerCase().contains(q) ||
        turns.any((t) => t.text.toLowerCase().contains(q));
  }
}

/// Keeps conversations on this device, one file each, and nowhere else.
class ChatStore {
  ChatStore(this.folder);

  final Directory folder;

  File _file(String id) => File(p.join(folder.path, '$id.json'));

  /// All conversations, the latest first. A damaged one is left out.
  List<Conversation> load() {
    if (!folder.existsSync()) return [];
    final all = <Conversation>[];
    for (final file in folder.listSync().whereType<File>()) {
      if (p.extension(file.path) != '.json') continue;
      try {
        if (jsonDecode(file.readAsStringSync())
            case {
                  'updated': final String updated,
                  'turns': final List<Object?> turns,
                } &&
                final Map<String, Object?> map) {
          all.add(
            Conversation(
              id: p.basenameWithoutExtension(file.path),
              updated: DateTime.parse(updated),
              // Chats saved before renaming have no name.
              name: switch (map['name']) {
                final String name when name.trim().isNotEmpty => name,
                _ => null,
              },
              turns: [for (final turn in turns) ChatTurn.fromJson(turn)],
            ),
          );
        }
      } on FormatException {
        // Damaged.
      } on FileSystemException {
        // Not readable.
      }
    }
    return all..sort((a, b) => b.updated.compareTo(a.updated));
  }

  void save(Conversation chat) {
    folder.createSync(recursive: true);
    // Renaming is atomic, so a crash cannot leave half a file.
    File('${_file(chat.id).path}.new')
      ..writeAsStringSync(
        jsonEncode({
          'updated': chat.updated.toIso8601String(),
          'name': ?chat.name,
          'turns': [for (final turn in chat.turns) turn.toJson()],
        }),
        flush: true,
      )
      ..renameSync(_file(chat.id).path);
  }

  void delete(String id) {
    final file = _file(id);
    if (file.existsSync()) file.deleteSync();
  }
}

/// The conversations and the answer that is being written.
class FlockChat extends ChangeNotifier {
  FlockChat({
    required this.store,
    required this.settings,
    required this.team,
    this.teamChanges,
    Wikipedia? wikipedia,
  }) : history = store.load(),
       _wikipedia = wikipedia ?? Wikipedia();

  final ChatStore store;
  final Settings settings;

  /// Every device that can help right now, experts too.
  final List<Worker> Function() team;

  /// Fires when [team] may have changed.
  final Stream<void> Function()? teamChanges;

  /// Whether devices here are good at different things.
  bool get hasExperts => team().any((w) => !w.isGeneral);

  /// Who can answer alone, the strongest first.
  List<Worker> partners() => byStrength(team());

  final Wikipedia _wikipedia;
  final List<Conversation> history;
  Conversation _current = _newChat();
  StreamSubscription<ChatEvent>? _writing;
  Completer<void>? _answered;
  Completer<bool>? _permission;

  /// What the model wants to search for, while it waits for the permission.
  String? get wantsToSearch => _wantsToSearch;
  String? _wantsToSearch;

  /// Whether a device here has a model that can decide when to search.
  bool get canSearch => partners().any(canDecide);

  Conversation get current => _current;
  bool get isWriting => _writing != null;

  static Conversation _newChat() {
    final now = DateTime.now();
    return Conversation(id: '${now.microsecondsSinceEpoch}', updated: now);
  }

  /// The order in which devices are asked: the one the user chose, if it is
  /// here, and then the others in case it leaves.
  List<Worker> get order {
    final all = partners();
    final chosen = settings.chatDevice;
    return [
      for (final w in all)
        if (w.name == chosen) w,
      for (final w in all)
        if (w.name != chosen) w,
    ];
  }

  void choose(String? device) {
    settings.chatDevice = device;
    notifyListeners();
  }

  /// Answers the question whether the chat may use the web, or changes it later.
  void allowWeb(bool value) {
    settings.webSearch = value;
    final permission = _permission;
    _permission = null;
    _wantsToSearch = null;
    permission?.complete(value);
    notifyListeners();
  }

  Future<bool> _mayISearch(String query) {
    if (settings.webSearch case final decided?) return Future.value(decided);
    _wantsToSearch = query;
    notifyListeners();
    return (_permission = Completer()).future;
  }

  void startNew() {
    stop();
    _current = _newChat();
    notifyListeners();
  }

  void open(Conversation chat) {
    stop();
    _current = chat;
    notifyListeners();
  }

  void delete(Conversation chat) {
    if (chat == _current) startNew();
    history.remove(chat);
    store.delete(chat.id);
    notifyListeners();
  }

  /// Gives [chat] a new name. An empty name brings back the first question.
  /// Renaming does not make the chat the latest one.
  void rename(Conversation chat, String name) {
    final trimmed = name.trim();
    chat.name = trimmed.isEmpty ? null : trimmed;
    store.save(chat);
    notifyListeners();
  }

  /// The answer of one device, with the calculator or a look at the web if it
  /// needs one.
  Stream<ChatEvent> _askOne(List<ChatMessage> messages) => askWithTools(
    messages,
    order,
    wikipedia: settings.webSearch == false ? null : _wikipedia,
    allow: _mayISearch,
  );

  /// Asks [text] and completes when the answer is finished or stopped.
  Future<void> send(String text) async {
    if (isWriting || text.trim().isEmpty) return;
    _current.turns.add(ChatTurn(ChatRole.user, text.trim()));
    await _answer();
  }

  /// Asks the last question again.
  Future<void> retry() async {
    if (isWriting) return;
    while (_current.turns.lastOrNull?.role == ChatRole.assistant) {
      _current.turns.removeLast();
    }
    if (_current.turns.isNotEmpty) await _answer();
  }

  /// Stops the device and keeps what it has written.
  void stop() {
    final writing = _writing;
    if (writing == null) return;
    unawaited(writing.cancel());
    _finish();
  }

  Future<void> _answer() {
    final chat = _current;
    final messages = [
      for (final turn in chat.turns)
        if (turn.text.isNotEmpty) ChatMessage(turn.role, turn.text),
    ];
    // Whoever chooses a device wants its answer, not that of a team.
    final events = order.any((w) => w.name == settings.chatDevice)
        ? _askOne(messages)
        : askWithTeam(
            messages,
            scheduler: Scheduler(
              workers: team,
              changes: teamChanges?.call() ?? const Stream.empty(),
            ),
            alone: () => _askOne(messages),
          );
    final turn = ChatTurn(ChatRole.assistant, '');
    chat.turns.add(turn);
    _save(chat);
    final answered = _answered = Completer<void>();
    _writing = events.listen(
      (event) {
        switch (event) {
          case ChatStarted(:final worker):
            turn
              ..device = worker.name
              ..model = worker.modelName
              ..text = ''
              ..planner = null
              ..steps = const [];
          case ChatText(:final text):
            turn.text += text;
          case ChatSearching(:final query):
            turn.search = query;
          case ChatCalculated(:final expression, :final result):
            turn.calculation = '$expression = ${formatNumber(result)}';
          case ChatSources(:final sources):
            turn.sources = [
              for (final s in sources) (title: s.title, url: '${s.url}'),
            ];
          case ChatTeam(:final event):
            _onTeam(turn, event);
        }
        notifyListeners();
      },
      onError: (Object e) {
        turn.problem = '$e';
        _finish();
      },
      onDone: _finish,
      cancelOnError: true,
    );
    notifyListeners();
    return answered.future;
  }

  void _onTeam(ChatTurn turn, TeamEvent event) {
    switch (event) {
      case TeamPlanning(:final device):
        turn.planner = device;
      case TeamPlanned(:final steps):
        turn
          ..planner = null
          ..steps = [
            for (final step in steps)
              ChatStep(ability: step.ability, to: step.to),
          ];
      case TeamStepStarted(:final number, :final device):
        turn.steps[number - 1].device = device;
        final models = {
          for (final step in turn.steps)
            for (final worker in team())
              if (worker.name == step.device) worker.modelName,
        };
        turn.model = models.join(', ');
      case TeamStepDone(:final number, :final result):
        turn.steps[number - 1]
          ..device = result.job.worker
          ..text = result.text
          ..result = result.result
          ..problem = result.job.outcome == Outcome.passed
              ? null
              : result.job.problems.join('; ');
        // What the next question and the copy button see.
        turn.text = [
          for (final step in turn.steps)
            if (step.text case final text? when text.isNotEmpty) text,
        ].join('\n\n');
      case TeamNote():
        break;
    }
  }

  void _finish() {
    if (_writing == null) return;
    _writing = null;
    _wantsToSearch = null;
    // Without an answer nothing is sent.
    _permission?.complete(false);
    _permission = null;
    final last = _current.turns.lastOrNull;
    if (last != null && last.role == ChatRole.assistant) {
      last
        ..text = last.text.trim()
        ..planner = null;
      if (last.text.isEmpty) last.problem ??= 'Stopped.';
    }
    _save(_current);
    _answered?.complete();
    _answered = null;
    notifyListeners();
  }

  void _save(Conversation chat) {
    chat.updated = DateTime.now();
    history
      ..remove(chat)
      ..insert(0, chat);
    store.save(chat);
  }

  @override
  void dispose() {
    unawaited(_writing?.cancel());
    super.dispose();
  }
}
