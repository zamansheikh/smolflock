import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';
import 'package:smolflock_app/chat.dart';
import 'package:smolflock_app/chat_screen.dart';
import 'package:smolflock_app/lender.dart';
import 'package:smolflock_app/local_model.dart';
import 'package:smolflock_app/main.dart';
import 'package:smolflock_app/phone.dart';
import 'package:smolflock_app/phone_model.dart';
import 'package:smolflock_app/settings.dart';
import 'package:smolflock_app/updates.dart';

import 'fakes.dart';

void main() {
  late Directory folder;
  late Settings settings;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('smolflock');
    settings = Settings.load(folder);
  });
  tearDown(() => folder.deleteSync(recursive: true));

  ChatStore store() => ChatStore(Directory('${folder.path}/chats'));

  /// A model on this device that answers with [engine].
  LocalModel modelWith(
    FakeEngine engine, {
    Duration unloadAfter = const Duration(minutes: 3),
    PhoneModel? which,
  }) {
    final files = ModelStore(folder, models: testModels);
    final chosen = which ?? testModels.first;
    files.file(chosen).writeAsStringSync('');
    settings.modelId = chosen.id;
    return LocalModel(
      settings: settings,
      store: files,
      load: (_) async => engine,
      unloadAfter: unloadAfter,
    );
  }

  group('conversations', () {
    FlockChat chatWith(List<Worker> workers) =>
        FlockChat(store: store(), settings: settings, team: () => workers);

    test('are answered, kept and can be continued later', () async {
      final engine = FakeEngine(reply: 'Dhaka is the capital.');
      final chat = chatWith([LocalWorker(engine, name: 'Mac')]);
      await chat.send('  Capital of Bangladesh? ');
      expect(chat.current.turns.last.text, 'Dhaka is the capital.');
      expect(chat.current.turns.last.device, 'Mac');

      final later = chatWith([LocalWorker(engine)]);
      expect(later.history.single.title, 'Capital of Bangladesh?');
      later.open(later.history.single);
      await later.send('And its river?');
      expect(
        [for (final m in engine.asked!.messages) m.text],
        [
          contains('${DateTime.now().year}'),
          'Capital of Bangladesh?',
          'Dhaka is the capital.',
          'And its river?',
        ],
      );
      later.delete(later.history.single);
      expect(chatWith([]).history, isEmpty);
    });

    test('keep what was written when stopped', () async {
      final engine = FakeEngine(
        reply: 'one two',
        hold: Completer<void>().future,
      );
      final chat = chatWith([LocalWorker(engine)]);
      final sent = chat.send('Count');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(chat.isWriting, isTrue);
      chat.stop();
      await sent;
      expect(chat.isWriting, isFalse);
      expect(chat.current.turns.last.text, 'one two');
    });

    test('explain a failure and can try again', () async {
      final workers = <Worker>[];
      final chat = chatWith(workers);
      await chat.send('Hello');
      expect(chat.current.turns.last.problem, isNotNull);
      workers.add(LocalWorker(FakeEngine(reply: 'Hi there')));
      await chat.retry();
      expect(chat.current.turns, hasLength(2));
      expect(chat.current.turns.last.text, 'Hi there');
      expect(chat.current.turns.last.problem, isNull);
    });

    test('go to the chosen device, or another if it is away', () {
      final workers = <Worker>[
        LocalWorker(FakeEngine(), name: 'big'),
        LocalWorker(FakeEngine(), name: 'small'),
      ];
      final chat = chatWith(workers);
      expect(chat.order.first.name, 'big');
      chat.choose('small');
      expect([for (final w in chat.order) w.name], ['small', 'big']);
      workers.removeLast();
      expect([for (final w in chat.order) w.name], ['big']);
    });

    test(
      'can be renamed, and an empty name brings back the first question',
      () async {
        final chat = chatWith([LocalWorker(FakeEngine(reply: 'Dhaka.'))]);
        await chat.send('Capital of Bangladesh?');
        chat.rename(chat.current, '  Geography  ');
        expect(chat.current.title, 'Geography');

        // The name is still there after a restart.
        final later = chatWith([]);
        expect(later.history.single.title, 'Geography');
        later.rename(later.history.single, ' ');
        expect(later.history.single.title, 'Capital of Bangladesh?');
        expect(chatWith([]).history.single.title, 'Capital of Bangladesh?');
      },
    );

    test('saved before renaming still open', () {
      final s = store()..folder.createSync();
      File('${s.folder.path}/1.json').writeAsStringSync(
        '{"updated": "2026-12-12", "turns": '
        '[{"role": "user", "text": "Hello"},'
        ' {"role": "assistant", "text": "Hi"}]}',
      );
      final chat = s.load().single;
      expect(chat.title, 'Hello');
      expect(chat.turns, hasLength(2));
    });

    test('survive a damaged file', () {
      final s = store()..folder.createSync();
      File('${s.folder.path}/1.json').writeAsStringSync('{"turns": [1');
      File('${s.folder.path}/2.json').writeAsStringSync('{"turns": [{}]}');
      File(
        '${s.folder.path}/3.json',
      ).writeAsStringSync('{"updated": "2026-12-12", "turns": [{"role": 1}]}');
      expect(s.load(), isEmpty);
    });
  });

  group('a question that needs the web', () {
    late HttpServer server;
    var requests = 0;

    setUp(() async {
      requests = 0;
      // Flutter's tests answer every request with an error, even to localhost.
      HttpOverrides.global = null;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) {
        requests++;
        final q = request.uri.queryParameters;
        request.response.write(
          jsonEncode({
            'query': {
              if (q['list'] == 'search')
                'search': [
                  {'pageid': 7},
                ]
              else
                'pages': [
                  {
                    'displaytitle': 'Nowhere',
                    'fullurl': 'https://en.wikipedia.org/wiki/Nowhere',
                    'extract':
                        'Nowhere is a country. Its leader is Ada since 2026.',
                    'revisions': [
                      {'timestamp': '2026-12-01T10:00:00Z'},
                    ],
                  },
                ],
            },
          }),
        );
        unawaited(request.response.close());
      });
    });
    tearDown(() => server.close(force: true));

    FlockChat chatWith(FakeEngine engine) => FlockChat(
      store: store(),
      settings: settings,
      team: () => [LocalWorker(engine)],
      wikipedia: Wikipedia(
        api: Uri.parse('http://localhost:${server.port}/w/api.php'),
      ),
    );
    FakeEngine curious() => FakeEngine(
      reply: 'Ada leads it.',
      modelBytes: 2000000000,
      search: 'leader of Nowhere',
    );

    test('asks for permission once and keeps its sources', () async {
      final chat = chatWith(curious());
      final sent = chat.send('Who leads Nowhere?');
      while (chat.wantsToSearch == null) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(chat.wantsToSearch, 'leader of Nowhere');
      expect(requests, 0);
      chat.allowWeb(true);
      await sent;
      expect(requests, greaterThan(0));
      await chat.send('And now?');
      expect(chat.wantsToSearch, isNull);

      final turn = store().load().single.turns[1];
      expect(turn.text, 'Ada leads it.');
      expect(turn.search, 'leader of Nowhere');
      expect(turn.sources.single.title, 'Nowhere');
      expect(turn.sources.single.url, 'https://en.wikipedia.org/wiki/Nowhere');
    });

    test('is answered from memory when the web is off', () async {
      final engine = curious();
      final chat = chatWith(engine)..allowWeb(false);
      await chat.send('Who leads Nowhere?');
      expect(requests, 0);
      expect(chat.current.turns.last.search, isNull);
      expect(chat.current.turns.last.text, 'Ada leads it.');
      expect(engine.asked!.messages.last.text, 'Who leads Nowhere?');
    });

    test('can be stopped while it waits for the permission', () async {
      final chat = chatWith(curious());
      final sent = chat.send('Who leads Nowhere?');
      while (chat.wantsToSearch == null) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      chat.stop();
      await sent;
      expect(chat.wantsToSearch, isNull);
      // Stopping is not an answer.
      expect(settings.webSearch, isNull);
      expect(requests, 0);
    });
  });

  group('the model on this device', () {
    test('is loaded once and does one thing at a time', () async {
      final engine = FakeEngine();
      final model = modelWith(engine);
      final (lent, chat) = await (model.borrow(), model.borrow()).wait;
      await Future.wait([
        for (var i = 0; i < 3; i++)
          lent.run(
            Job(id: '$i', prompt: ''),
            seed: 1,
            cancel: CancelToken(),
          ),
        (chat as ChatEngine)
            .chat(const ChatRequest([]), cancel: CancelToken())
            .drain<void>(),
      ]);
      expect(engine.mostBusy, 1);
      await lent.dispose();
      await chat.dispose();
      model.dispose();
    });

    test('leaves the memory when nobody needs it', () async {
      final engine = FakeEngine();
      final model = modelWith(
        engine,
        unloadAfter: const Duration(milliseconds: 50),
      );
      final first = await model.borrow();
      final second = await model.borrow();
      await first.dispose();
      await first.dispose(); // Giving back twice counts once.
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(engine.disposed, isFalse);
      await second.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(engine.disposed, isTrue);
    });

    test('can be tried again after it failed to load', () async {
      final files = ModelStore(folder, models: testModels);
      files.file(testModels.first).writeAsStringSync('');
      settings.modelId = testModels.first.id;
      var broken = true;
      final model = LocalModel(
        settings: settings,
        store: files,
        load: (_) async =>
            broken ? throw EngineException('no memory') : FakeEngine(),
      );
      await expectLater(model.borrow(), throwsA(isA<EngineException>()));
      broken = false;
      await (await model.borrow()).dispose();
      model.dispose();
    });
  });

  test('formulas become plain text, and money stays money', () {
    expect(
      plainFormulas(r'Let $P$ be $100\% - 20\% = 80\%$.'),
      'Let P be 100% - 20% = 80%.',
    );
    expect(
      plainFormulas(r'$$ \text{Price} = \frac{800}{0.80} \times 1 $$'),
      'Price = 800/0.80 × 1',
    );
    expect(
      plainFormulas(
        'So:\n\\[\n45 \\times 12 = 540\n\\]\nIt is \\boxed{540} taka.',
      ),
      'So:\n45 × 12 = 540\nIt is **540** taka.',
    );
    for (final same in [
      r'It costs $5 and $6 today.',
      r'From $5 to $10.',
      r'Run `echo $A$B` now.',
      '```\necho \$A\$B\n```',
      '```\nno end: \$A\$B',
    ]) {
      expect(plainFormulas(same), same);
    }
  });

  testWidgets('a person chats, and nothing is loaded from the internet', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 760)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final engine = FakeEngine(
      reply:
          '**Sure.** See ![a cat](https://example.com/spy.png) and '
          '[this](https://example.com).\n\n```\ncode here\n```',
    );
    final model = modelWith(engine);
    final key = (await tester.runAsync(FlockKey.generate))!;
    await tester.pumpWidget(
      SmolFlockApp(
        settings: settings,
        lender: Lender(phone: Computer(), settings: settings, announce: false),
        model: model,
        chats: store(),
        updates: Updates(settings: settings),
        initialKey: key,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('What can I do for you?'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Show me a cat');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Show me a cat'), findsWidgets);
    expect(find.textContaining('Sure.', findRichText: true), findsWidgets);
    expect(find.textContaining('code here', findRichText: true), findsWidgets);
    // The picture is only its description.
    expect(find.text('a cat'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(find.text('This computer'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });

  testWidgets('a person is asked before anything is looked up', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 700)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final engine = FakeEngine(
      reply: 'Ada.',
      modelBytes: 2000000000,
      search: 'leader of Nowhere',
    );
    final model = modelWith(
      engine,
      which: testModels.firstWhere((m) => m.bytes > 1000000000),
    );
    final key = (await tester.runAsync(FlockKey.generate))!;
    await tester.pumpWidget(
      SmolFlockApp(
        settings: settings,
        lender: Lender(phone: FakePhone(), settings: settings, announce: false),
        model: model,
        chats: store(),
        updates: Updates(settings: settings),
        initialKey: key,
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await settle();
    await tester.enterText(find.byType(TextField).first, 'Who leads Nowhere?');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await settle();
    expect(find.text('Look this up in Wikipedia?'), findsOneWidget);
    expect(find.textContaining('“leader of Nowhere”'), findsOneWidget);
    await tester.tap(find.text('Stay offline'));
    await settle();
    expect(find.text('Look this up in Wikipedia?'), findsNothing);
    expect(find.textContaining('Ada.', findRichText: true), findsWidgets);
    expect(settings.webSearch, isFalse);
    expect(find.byTooltip('Web search is off'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });

  test('a chat is found by its title or any message, ignoring case', () {
    final chat = Conversation(
      id: 'a',
      updated: DateTime(2026),
      name: 'Trip plans',
      turns: [
        ChatTurn(ChatRole.user, 'Capital of Bangladesh?'),
        ChatTurn(ChatRole.assistant, 'Dhaka is the capital.'),
      ],
    );
    expect(chat.matches('trip'), isTrue);
    expect(chat.matches('DHAKA'), isTrue);
    expect(chat.matches('  bangladesh '), isTrue);
    expect(chat.matches(''), isTrue);
    expect(chat.matches('Tokyo'), isFalse);
  });

  test(
    'a chat saved to a file keeps the title, who wrote what, and sources',
    () {
      final chat = Conversation(
        id: 'a',
        updated: DateTime(2026),
        name: 'Trip plans',
        turns: [
          ChatTurn(ChatRole.user, 'Capital of Bangladesh?'),
          ChatTurn(
            ChatRole.assistant,
            'Dhaka is the capital.',
            sources: [
              (title: 'Dhaka', url: 'https://en.wikipedia.org/wiki/Dhaka'),
            ],
          ),
          ChatTurn(ChatRole.user, 'And its population?'),
          ChatTurn(ChatRole.assistant, '', problem: 'Stopped.'),
        ],
      );
      expect(
        chat.asMarkdown(),
        '# Trip plans\n'
        '\n**You**\n\nCapital of Bangladesh?\n'
        '\n**SmolFlock**\n\nDhaka is the capital.\n'
        '\nSources:\n- [Dhaka](https://en.wikipedia.org/wiki/Dhaka)\n'
        '\n**You**\n\nAnd its population?\n'
        '\n**SmolFlock**\n\n_Stopped._\n',
      );
    },
  );
}
