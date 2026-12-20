import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';
import 'package:smolflock_app/abilities.dart';
import 'package:smolflock_app/chat.dart';
import 'package:smolflock_app/chat_screen.dart';
import 'package:smolflock_app/flock_bird.dart';
import 'package:smolflock_app/lender.dart';
import 'package:smolflock_app/link.dart';
import 'package:smolflock_app/local_model.dart';
import 'package:smolflock_app/model_setup.dart';
import 'package:smolflock_app/phone_model.dart';
import 'package:smolflock_app/report_sheet.dart';
import 'package:smolflock_app/settings.dart';

import 'fakes.dart';

/// A device whose model answers jobs with a function.
class _Device extends LocalWorker {
  _Device(String name, String Function(Job job) answer, Map<String, int> can)
    : super(
        _Model(answer),
        name: name,
        experts: [Expert(name: name.toLowerCase(), abilities: can)],
      );

  @override
  String get id => name;
}

class _Model extends FakeEngine {
  _Model(this.answer) : super(reply: 'Just me.');

  final String Function(Job job) answer;

  /// Keeps the next job open until it completes.
  static Completer<void>? gate;

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async {
    if (gate case final gate? when job.ability != planAbility) {
      await Future.any([gate.future, cancel.whenCancelled]);
    }
    return Answer(answer(job));
  }
}

const _question =
    'A pen costs 12 taka. What do 5 cost? Tell Ana in Spanish: '
    '"The pens cost ... taka."';

List<Worker> _team() => [
  _Device(
    'Laptop',
    (job) => job.ability == planAbility
        ? 'math: What do 5 cost?\ntranslate to Spanish: [1]'
        : 'fine',
    {generalAbility: 0, planAbility: 90},
  ),
  _Device('Pixel', (_) => '12 × 5 = 60\nANSWER: 60', {'math': 80}),
  _Device('Galaxy', (_) => 'Los bolígrafos cuestan 60 taka.', {
    'translate': 56,
  }),
];

void main() {
  late Directory folder;
  late Settings settings;
  late FlockChat chat;
  late List<Worker> team;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('smolflock');
    settings = Settings.load(folder)..webSearch = false;
    team = _team();
    chat = FlockChat(
      store: ChatStore(Directory('${folder.path}/chats')),
      settings: settings,
      team: () => team,
    );
  });
  tearDown(() {
    _Model.gate = null;
    chat.dispose();
    folder.deleteSync(recursive: true);
  });

  /// The answer as it is found after a restart.
  ChatTurn kept() =>
      ChatStore(Directory('${folder.path}/chats')).load().first.turns.last;

  group('a question for several experts', () {
    test('is answered by the team, and everyone is named', () async {
      await chat.send(_question);
      final turn = kept();
      expect(
        [for (final s in turn.steps) '${s.ability} ${s.device}'],
        ['math Pixel', 'translate Galaxy'],
      );
      expect(turn.steps.first.result, '60');
      expect(turn.steps.last.to, 'Spanish');
      expect(turn.text, endsWith('Los bolígrafos cuestan 60 taka.'));
      expect(turn.problem, isNull);
      expect(turn.model, 'pixel, galaxy');
    });

    test('goes to one device if the user has chosen it', () async {
      chat.choose('Laptop');
      await chat.send(_question);
      expect(kept().steps, isEmpty);
      expect(kept().text, 'Just me.');
      // Unless that device has left.
      chat.choose('Old phone');
      await chat.retry();
      expect(kept().steps, hasLength(2));
    });

    test('can be stopped in the middle', () async {
      _Model.gate = Completer();
      final sent = chat.send(_question);
      while (chat.current.turns.last.steps.firstOrNull?.device == null) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      chat.stop();
      await sent;
      expect(chat.isWriting, isFalse);
      expect(kept().problem, 'Stopped.');
      expect(kept().planner, isNull);
    });
  });

  test('an ordinary question is answered by one device', () async {
    await chat.send('Why is the sky blue?');
    expect(kept().steps, isEmpty);
    expect(kept().device, 'Laptop');
    expect(kept().text, 'Just me.');
  });

  test('a model works for its own chats without being lent', () async {
    final math = testModels.firstWhere((m) => m.id == 'qwen2.5-math');
    final store = ModelStore(folder, models: testModels);
    store.file(math).writeAsStringSync('');
    settings.modelId = math.id;
    final model = LocalModel(
      settings: settings,
      store: store,
      load: (_) async => _Model((_) => r'It is \boxed{60}.'),
    );
    final worker = LocalChatWorker(
      model,
      name: 'This phone',
      isComputer: false,
    );
    expect(worker.canChat, isFalse);
    expect(bestAt('math', [worker])?.name, 'This phone');
    expect(bestAt('code', [worker]), isNull);
    final report = await Scheduler(workers: () => [worker])
        .run([Job(id: 'a', prompt: 'p', ability: 'math')]);
    expect(report.results.single.answer!.text, r'It is \boxed{60}.');
    model.dispose();
  });

  group('on screen', () {
    late LocalModel model;
    late FlockLink link;
    late ModelSetup setup;

    Future<void> open(WidgetTester tester, {Widget? instead}) async {
      tester.view
        ..physicalSize = const Size(360, 700)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      model = LocalModel(
        settings: settings,
        store: ModelStore(folder, models: testModels),
      );
      link = FlockLink(
        flockKey: (await tester.runAsync(FlockKey.generate))!,
        lender: Lender(phone: FakePhone(), settings: settings),
        model: model,
      );
      setup = ModelSetup(model, beforeChange: () async {}, others: () => team);
      var isAboutOpen = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorScheme: const ColorScheme.dark(primary: Brand.sun),
          ),
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              drawer: ChatDrawer(
                chat,
                version: '1.2.3',
                onAbout: () => setState(() => isAboutOpen = true),
              ),
              body: isAboutOpen
                  ? const Text('About is open')
                  : instead ?? ChatScreen(chat: chat, link: link, setup: setup),
            ),
          ),
        ),
      );
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('the user sees who does what', (tester) async {
      _Model.gate = Completer();
      await open(tester);
      await tester.enterText(find.byType(TextField), _question);
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await settle(tester);
      expect(find.textContaining('Math  Pixel'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Translation into Spanish'), findsOneWidget);

      _Model.gate!.complete();
      await settle(tester);
      expect(find.text('60'), findsOneWidget);
      expect(find.textContaining('Spanish  Galaxy'), findsOneWidget);
      expect(
        find.textContaining('Los bolígrafos', findRichText: true),
        findsWidgets,
      );
      // The way to the result is there for those who want it.
      expect(find.textContaining('12 × 5', findRichText: true), findsNothing);
      await tester.ensureVisible(find.text('Show the steps'));
      await tester.pump();
      await tester.tap(find.text('Show the steps'));
      await tester.pump();
      expect(find.textContaining('12 × 5', findRichText: true), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a harmful answer can be reported', (tester) async {
      await tester.runAsync(() => chat.send('Why is the sky blue?'));
      await open(tester);
      await tester.tap(find.byTooltip('Report this answer'));
      await tester.pumpAndSettle();
      expect(find.text('Report this answer'), findsOneWidget);
      // Nothing can be sent before the user has said what is wrong.
      final send = find.widgetWithText(FilledButton, 'Send');
      await tester.scrollUntilVisible(
        send,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(tester.widget<FilledButton>(send).onPressed, isNull);
    });

    testWidgets('a report holds only what the user chose', (tester) async {
      final sent = <AnswerReport>[];
      var isOnline = false;
      await open(
        tester,
        instead: ReportSheet(
          answer: ChatTurn(
            ChatRole.assistant,
            'An insult.',
            device: 'My phone',
            model: 'Qwen3.5 2B',
          ),
          question: 'Insult me',
          send: (report) async {
            if (!isOnline) throw ReportException('No connection.');
            sent.add(report);
          },
        ),
      );
      Future<void> tap(Finder what) async {
        await tester.scrollUntilVisible(
          what,
          100,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(what);
        await tester.pumpAndSettle();
        await tester.tap(what);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('Hateful or insulting'));
      await tester.pump();
      await tap(find.text('Send'));
      expect(find.text('No connection.'), findsOneWidget);
      isOnline = true;
      await tap(find.text('Send'));
      expect(find.text('Thank you'), findsOneWidget);
      final json = sent.single.toJson();
      expect(json['reason'], 'hate');
      expect(json['answer'], 'An insult.');
      expect(json['model'], 'Qwen3.5 2B');
      expect(json.keys, isNot(contains('question')));
      expect('$json', isNot(contains('My phone')));
    });

    testWidgets('old chats are in a drawer', (tester) async {
      await tester.runAsync(() => chat.send('Why is the sky blue?'));
      chat.startNew();
      await open(tester);
      expect(find.text('Why is the sky blue?'), findsNothing);
      await tester.tap(find.byTooltip('All chats'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      expect(find.text('1.2.3'), findsOneWidget);
      await tester.tap(find.text('Why is the sky blue?'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(find.textContaining('Just me.', findRichText: true), findsWidgets);

      await tester.tap(find.byTooltip('All chats'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('About'));
      await tester.pumpAndSettle();
      expect(find.text('About is open'), findsOneWidget);
    });

    testWidgets('missing experts are pointed out', (tester) async {
      team = [team.first, team[1]];
      await open(
        tester,
        instead: Builder(
          builder: (context) => ListView(
            children: [
              FlockAbilities(
                team: team,
                onMissing: () => unawaited(setup.ask(context, noun: 'phone')),
              ),
            ],
          ),
        ),
      );
      expect(find.text('Pixel'), findsOneWidget);
      expect(find.text('Add an expert'), findsNWidgets(2));
      await tester.tap(find.text('Translation'));
      await tester.pumpAndSettle();
      final sheet = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(
        find.textContaining('Pixel is as good at this', findRichText: true),
        200,
        scrollable: sheet,
      );
      await tester.scrollUntilVisible(
        find.text('TranslateGemma 4B'),
        200,
        scrollable: sheet,
      );
      expect(
        find.textContaining('Missing in your flock', findRichText: true),
        findsWidgets,
      );
    });
  });
}
