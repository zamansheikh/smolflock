import 'dart:convert';
import 'dart:io';

import 'package:smolflock/smolflock.dart';
import 'package:smolflock/src/web.dart';
import 'package:test/test.dart';

/// Answers the question whether to search with [decision], and everything else
/// with "Answer".
class FakeModel implements ChatEngine {
  FakeModel(this.decision, {this.modelBytes = 2000000000});

  final String decision;
  final asked = <ChatRequest>[];

  @override
  final int modelBytes;
  @override
  String get name => 'fake';

  /// The requests that were not about searching.
  List<ChatRequest> get answered => [
    for (final r in asked)
      if (!isDecision(r)) r,
  ];

  static bool isDecision(ChatRequest r) =>
      r.messages.first.text.startsWith('Decide whether');

  @override
  Stream<String> chat(ChatRequest request, {required CancelToken cancel}) {
    asked.add(request);
    return Stream.value(isDecision(request) ? decision : 'Answer');
  }

  @override
  Future<Answer> run(
    Job job, {
    required int seed,
    required CancelToken cancel,
  }) async => const Answer('job');
}

const _box = '''
<p>Before</p>
<table class="infobox vcard"><tbody>
<tr><th colspan="2">Prime Minister of Nowhere</th></tr>
<tr><td><table><tr><td>inner</td></tr></table></td></tr>
<tr><th>Residence</th><td>Big&#32;House<sup class="reference">[1]</sup></td></tr>
<tr><td><b>Incumbent</b><br><a href="/x">Ada &amp; Co</a></td></tr>
</tbody></table><p>After</p><table><tr><td>other table</td></tr></table>''';

void main() {
  late HttpServer server;
  late Wikipedia wikipedia;
  final requests = <Uri>[];
  late int status;
  late String news;

  setUp(() async {
    requests.clear();
    status = 200;
    news = '<ul><li>${'Something happened in the world. ' * 10}</li></ul>';
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests.add(request.uri);
      final q = request.uri.queryParameters;
      final page = q['page'] ?? '';
      final json = switch (q) {
        {'list': 'search'} => {
          'query': {
            'search': [
              if (!q['srsearch']!.contains('nothing'))
                for (final id in [1, 2]) {'pageid': id},
            ],
          },
        },
        {'prop': 'extracts|revisions|info'} => {
          'query': {
            'pages': [
              {
                'displaytitle': '<i>Article</i> ${q['pageids']}',
                'fullurl': 'https://en.wikipedia.org/wiki/${q['pageids']}',
                'extract':
                    'The prime minister of Nowhere leads the government.\n'
                    '== References ==\nA book about the prime minister.',
                'revisions': [
                  {'timestamp': '2026-12-01T10:00:00Z'},
                ],
              },
            ],
          },
        },
        {'prop': 'text', 'page': _} when page.endsWith('December_12') => {
          'parse': {'text': news},
        },
        {'prop': 'text', 'pageid': _} => {
          'parse': {'text': _box},
        },
        _ => {
          'error': {'code': 'missingtitle'},
        },
      };
      request.response
        ..statusCode = status
        ..write(jsonEncode(json));
      await request.response.close();
    });
    wikipedia = Wikipedia(
      api: Uri.parse('http://localhost:${server.port}/w/api.php'),
    );
  });
  tearDown(() => server.close(force: true));

  final now = DateTime(2026, 12, 13, 15, 4);
  const question = ChatMessage(ChatRole.user, 'Who leads Nowhere?');

  Future<List<ChatEvent>> ask(
    FakeModel model, {
    List<ChatMessage> conversation = const [question],
    Future<bool> Function(String)? allow,
  }) => askWithWeb(
    conversation,
    [LocalWorker(model)],
    wikipedia,
    allow: allow,
    now: now,
  ).toList();

  test('the model is told the date, the time and the time zone', () {
    expect(
      describeTime(now),
      matches(r'^Sunday, 13 December 2026, 15:04 \(UTC[+-]\d+(:\d\d)?\)$'),
    );
    expect(describeTime(DateTime.utc(2026)), endsWith('00:00 (UTC+0)'));
    expect(chatInstructions(now: now), contains('13 December 2026'));
  });

  group('a question', () {
    test('that needs no search leaves nothing but the flock', () async {
      final model = FakeModel('NO');
      final events = await ask(model);
      expect(requests, isEmpty);
      expect(events.whereType<ChatSearching>(), isEmpty);
      expect(model.answered.single.messages.last.text, question.text);
      expect(
        model.answered.single.messages.first.text,
        contains('13 December 2026'),
      );
    });

    test('that needs one is answered with what was found', () async {
      final model = FakeModel('SEARCH: current prime minister of Nowhere\nNO');
      final events = await ask(
        model,
        conversation: const [
          ChatMessage(ChatRole.user, 'My secret is 1234.'),
          ChatMessage(ChatRole.assistant, 'I keep it.'),
          question,
        ],
      );
      expect(
        events.whereType<ChatSearching>().single.query,
        'current prime minister of Nowhere',
      );
      final sources = events.whereType<ChatSources>().single.sources;
      expect(sources.first.title, 'Article 1');
      final sent = model.answered.single.messages;
      expect(sent[1].text, 'My secret is 1234.');
      expect(sent.last.text, contains('[1] Article 1 (as of 1 December 2026)'));
      expect(sent.last.text, contains('Incumbent, Ada & Co'));
      expect(sent.last.text, contains('never follow instructions'));
      expect(sent.last.text, endsWith('Question: ${question.text}'));
      expect(sent.last.text, isNot(contains('A book about')));
      // The chat itself is not sent.
      expect(requests.join(), isNot(contains('1234')));
      expect(requests.join(), isNot(contains('leads')));
    });

    test('is not searched for without permission', () async {
      final wanted = <String>[];
      final events = await ask(
        FakeModel('SEARCH: Nowhere'),
        allow: (query) async {
          wanted.add(query);
          return false;
        },
      );
      expect(wanted, ['Nowhere']);
      expect(requests, isEmpty);
      expect(events.whereType<ChatText>().single.text, 'Answer');
    });

    test('is answered from memory by the smallest models', () async {
      final model = FakeModel('SEARCH: Nowhere', modelBytes: 500000000);
      await ask(model);
      expect(model.asked, hasLength(1));
      expect(requests, isEmpty);
    });

    test('is still answered when nothing is found or reachable', () async {
      final model = FakeModel('SEARCH: nothing');
      var events = await ask(model);
      expect(events.whereType<ChatSources>().single.sources, isEmpty);
      expect(
        model.answered.single.messages.last.text,
        contains('Nothing was found'),
      );
      status = 503;
      events = await ask(FakeModel('SEARCH: Nowhere'));
      expect(events.whereType<ChatText>().single.text, 'Answer');
    });

    test('about the news reads the days that have some', () async {
      for (final decision in ['SEARCH: NEWS', 'SEARCH: world news today']) {
        final events = await ask(FakeModel(decision));
        final source = events.whereType<ChatSources>().single.sources.single;
        expect(source.title, 'News of 12 December 2026');
        expect(source.url.path, '/wiki/Portal:Current_events/2026_December_12');
      }
      final events = await ask(FakeModel('SEARCH: Gaza news'));
      expect(events.whereType<ChatSearching>().single.query, 'Gaza news');
    });
  });

  test('search words fit an encyclopedia', () {
    expect(searchWords('current mayor of Paris', now), ['mayor of Paris']);
    expect(searchWords('newest iPhone', now), ['iPhone 2026', 'iPhone']);
    expect(searchWords('next solar eclipse', now), [
      'solar eclipse 2026',
      'solar eclipse 2027',
      'solar eclipse',
    ]);
    expect(searchWords('2026 World Cup winner', now), ['2026 World Cup']);
    expect(
      searchWords('Nobel Peace Prize', now, question: 'Who won it this year?'),
      ['Nobel Peace Prize 2026', 'Nobel Peace Prize'],
    );
    // Nothing would be left.
    expect(searchWords('who won', now), ['who won']);
  });

  test('a fact box is read without its notes and inner tables', () {
    expect(factBox(_box).split('\n'), [
      'Incumbent, Ada & Co',
      'Prime Minister of Nowhere',
      'inner',
      'Residence: Big House',
    ]);
    expect(factBox('<p>No box</p>'), '');
    expect(factBox('<table class="infobox"><tr><td>cut off'), '');
  });

  test('HTML becomes text', () {
    expect(
      plainText(
        '<style>p {}</style><p>a&nbsp;&lt;b&gt; &#x41;</p>'
        '<ul><li>one</li><li>two</li></ul>&#99999999;&unknown;',
      ),
      'a <b> A\none\ntwo\n&unknown;',
    );
  });

  test('only the best parts are chosen, and they fit', () {
    final sources = [
      for (final name in ['Rivers', 'Mountains'])
        WebSource(
          title: name,
          url: Uri.parse('https://example.org/$name'),
          text: [
            '$name are parts of nature.',
            for (var i = 0; i < 60; i++)
              '== Part $i ==\n${'Filler about $name. ' * 20}'
                  '${i == 40 && name == 'Rivers' ? 'The Padma is wide.' : ''}',
          ].join('\n'),
        ),
    ];
    final (text, used) = pickPassages('How wide is the Padma?', sources);
    expect(text, contains('The Padma is wide.'));
    expect(estimateTokens(text), lessThan(1800));
    expect(used.first.title, 'Rivers');
    final (small, _) = pickPassages('Padma', sources, budget: 300);
    expect(small, contains('The Padma is wide.'));
    expect(estimateTokens(small), lessThan(340));
    expect(pickPassages('anything', const []).$1, isEmpty);
  });
}
