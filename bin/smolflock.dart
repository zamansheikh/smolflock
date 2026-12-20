import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:smolflock/smolflock.dart';

Future<void> main(List<String> arguments) async {
  final runner =
      CommandRunner<int>(
          'smolflock',
          'Turn the phones and computers you already own into one AI team.',
        )
        ..addCommand(InitCommand())
        ..addCommand(JoinCommand())
        ..addCommand(CodeCommand())
        ..addCommand(ServeCommand())
        ..addCommand(DevicesCommand())
        ..addCommand(SkillsCommand())
        ..addCommand(ExpertsCommand())
        ..addCommand(ChatCommand())
        ..addCommand(RunCommand())
        ..addCommand(TeamCommand())
        ..addCommand(RelayCommand())
        ..addCommand(ReportsCommand())
        ..addCommand(DemoCommand());
  try {
    exitCode = await runner.run(arguments) ?? 0;
  } on UsageException catch (e) {
    stderr.writeln(e);
    exitCode = 64;
  } on FormatException catch (e) {
    stderr.writeln(e.message);
    exitCode = 64;
  } on FileSystemException catch (e) {
    stderr.writeln('${e.message}: ${e.path}');
    exitCode = 66;
  } on SocketException catch (e) {
    stderr.writeln('Network problem: ${e.message}');
    exitCode = 69;
  }
  // Closed connections may keep timers for a moment; we are done.
  await stdout.flush();
  exit(exitCode);
}

// ---------------------------------------------------------------- key file

File get _keyFile {
  final home =
      Platform.environment['SMOLFLOCK_HOME'] ??
      p.join(
        Platform.environment['HOME'] ??
            Platform.environment['USERPROFILE'] ??
            '.',
        '.smolflock',
      );
  return File(p.join(home, 'flock.key'));
}

Future<FlockKey> _loadKey() {
  if (!_keyFile.existsSync()) {
    throw const FormatException(
      'This device is not in a flock yet. Run "smolflock init" to start one, '
      'or "smolflock join <code>" to join one.',
    );
  }
  return FlockKey.parse(_keyFile.readAsStringSync().trim());
}

Future<void> _saveKey(FlockKey key, {required bool replace}) async {
  if (_keyFile.existsSync() && !replace) {
    if (await _loadKey() == key) return;
    throw const FormatException(
      'This device is already in a flock. Use --replace to leave it.',
    );
  }
  _keyFile.parent.createSync(recursive: true);
  _keyFile.writeAsStringSync('');
  if (!Platform.isWindows) {
    final result = await Process.run('chmod', ['600', _keyFile.path]);
    if (result.exitCode != 0) {
      throw FileSystemException('Could not protect the key', _keyFile.path);
    }
  }
  _keyFile.writeAsStringSync('${key.joinCode}\n');
}

class InitCommand extends Command<int> {
  InitCommand() {
    argParser.addFlag(
      'replace',
      negatable: false,
      help: 'Leave the current flock and start a new one.',
    );
  }

  @override
  final name = 'init';
  @override
  final description = 'Start a new flock and show its join code.';

  @override
  Future<int> run() async {
    final key = await FlockKey.generate();
    await _saveKey(key, replace: argResults!.flag('replace'));
    stdout.writeln('''
Your flock is ready. On each of your other devices, run:

  smolflock join ${key.joinCode}

Treat this code like a password: anyone who has it can read the jobs you send
and use your devices. Show it again with "smolflock code".''');
    return 0;
  }
}

class JoinCommand extends Command<int> {
  JoinCommand() {
    argParser.addFlag(
      'replace',
      negatable: false,
      help: 'Leave the current flock first.',
    );
  }

  @override
  final name = 'join';
  @override
  final description = 'Join a flock with the code from another device.';
  @override
  final invocation = 'smolflock join <code>';

  @override
  Future<int> run() async {
    final code = argResults!.rest.join();
    if (code.isEmpty) usageException('Give the join code.');
    await _saveKey(
      await FlockKey.parse(code),
      replace: argResults!.flag('replace'),
    );
    stdout.writeln('Joined. Lend this device with "smolflock serve".');
    return 0;
  }
}

class CodeCommand extends Command<int> {
  CodeCommand() {
    argParser.addFlag(
      'qr',
      negatable: false,
      help: 'Also show a QR code to scan with the phone app.',
    );
  }

  @override
  final name = 'code';
  @override
  final description = 'Show the join code of this flock.';

  @override
  Future<int> run() async {
    final key = await _loadKey();
    if (argResults!.flag('qr')) {
      // White on black whatever the theme: phones cannot read inverted codes.
      final (on, off) = stdout.supportsAnsiEscapes
          ? ('\x1b[97;40m', '\x1b[0m')
          : ('', '');
      for (final line in qrText(key.link).split('\n')) {
        stdout.writeln('$on$line$off');
      }
    }
    stdout.writeln(key.joinCode);
    return 0;
  }
}

// ----------------------------------------------------------------- engines

void _addEngineOptions(Command<int> command) {
  command.argParser
    ..addOption(
      'url',
      help:
          'A model server with the OpenAI API, such as\n'
          'http://localhost:8080/v1 (llama.cpp) or\n'
          'http://localhost:11434/v1 (Ollama).',
    )
    ..addOption('model', help: 'The model to ask that server for.')
    ..addOption('cmd', help: 'A program to run for each job instead.')
    ..addOption(
      'slots',
      help: 'How many jobs to run at the same time.',
      defaultsTo: '1',
    );
}

Engine? _engineFrom(Command<int> command) {
  final args = command.argResults!;
  final url = args.option('url');
  final cmd = args.option('cmd');
  if (url != null && cmd != null) {
    command.usageException('Use either --url or --cmd.');
  }
  if (url != null) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.isScheme('http') && !uri.isScheme('https')) {
      command.usageException('"$url" is not a web address.');
    }
    return OpenAiEngine(
      uri,
      model: args.option('model') ?? 'default',
      apiKey: Platform.environment['SMOLFLOCK_API_KEY'],
    );
  }
  return cmd == null ? null : CommandEngine(cmd);
}

int _positive(Command<int> command, String option) {
  final value = int.tryParse(command.argResults!.option(option)!);
  if (value == null || value < 1) {
    command.usageException('--$option must be a number above 0.');
  }
  return value;
}

class ServeCommand extends Command<int> {
  ServeCommand() {
    _addEngineOptions(this);
    _addRelayOption(this);
    argParser
      ..addOption(
        'name',
        help: 'What to call this device.',
        defaultsTo: Platform.localHostname.split('.').first,
      )
      ..addOption('port', help: 'The port to listen on.', defaultsTo: '47475')
      ..addMultiOption(
        'expert',
        help:
            'What your model is, so that it gets the jobs it is good at.\n'
            'See "smolflock experts". Can be repeated.',
      )
      ..addOption('experts', help: 'A folder with your own experts.')
      ..addFlag(
        'announce',
        defaultsTo: true,
        help: 'Let other devices find this one on the network.',
      );
  }

  @override
  final name = 'serve';
  @override
  final description = 'Lend this device and its model to your flock.';

  @override
  Future<int> run() async {
    final engine = _engineFrom(this);
    if (engine == null) usageException('Choose a model with --url or --cmd.');
    final library = ExpertLibrary(
      await _folders('experts', argResults!.option('experts')),
    );
    final experts = [
      for (final name in argResults!.multiOption('expert')) library.find(name),
    ];
    final key = await _loadKey();
    final server = WorkerServer(
      key: key,
      experts: experts,
      relay: _relayFrom(this, key),
      engine: engine,
      name: argResults!.option('name')!,
      slots: _positive(this, 'slots'),
      port: _positive(this, 'port'),
      announce: argResults!.flag('announce'),
      log: (message) => stdout.writeln('${_clock()}  $message'),
    );
    await server.start();
    stdout.writeln(
      '${server.name} is lending '
      '${experts.isEmpty ? engine.name : experts.map((e) => e.name).join(', ')} '
      'on port ${server.boundPort}. '
      'Press Ctrl+C to stop.',
    );
    await ProcessSignal.sigint.watch().first;
    await server.stop();
    return 0;
  }
}

void _addRelayOption(Command<int> command) => command.argParser.addOption(
  'relay',
  help:
      'Also connect over the internet, through this relay\n'
      '(such as wss://relay.example.com). It cannot read anything.',
  defaultsTo: Platform.environment['SMOLFLOCK_RELAY'],
);

/// An open connection to the relay, or null if none is wanted.
RelayClient? _relayFrom(Command<int> command, FlockKey key) {
  final url = command.argResults!.option('relay');
  if (url == null || url.isEmpty) return null;
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.isScheme('ws') && !uri.isScheme('wss')) {
    command.usageException('"$url" must start with wss://');
  }
  return RelayClient(uri, key)..open();
}

class RelayCommand extends Command<int> {
  RelayCommand() {
    argParser
      ..addOption('port', help: 'The port to listen on.', defaultsTo: '47480')
      ..addOption(
        'address',
        help: 'The address to listen on.',
        defaultsTo: '0.0.0.0',
      )
      ..addOption(
        'max-devices',
        help: 'How many devices may be connected at the same time.',
        defaultsTo: '1000',
      )
      ..addFlag(
        'behind-proxy',
        negatable: false,
        help: 'A web server in front sets X-Forwarded-For.',
      );
  }

  @override
  final name = 'relay';
  @override
  final description =
      'Run a relay, so that devices can connect over the internet.\n\n'
      'It passes encrypted data on and cannot read it. Put a web server with\n'
      'HTTPS in front of it.';

  @override
  Future<int> run() async {
    final relay = RelayServer(
      address: argResults!.option('address')!,
      port: _positive(this, 'port'),
      maxDevices: _positive(this, 'max-devices'),
      trustProxy: argResults!.flag('behind-proxy'),
    );
    await relay.start();
    stdout.writeln('Relay on port ${relay.boundPort}. Press Ctrl+C to stop.');
    // Only how many, never who.
    final report = Timer.periodic(const Duration(hours: 1), (_) {
      stdout.writeln('${relay.devices} devices in ${relay.rooms} flocks');
    });
    await Future.any([
      ProcessSignal.sigint.watch().first,
      // How a server stops its services.
      if (!Platform.isWindows) ProcessSignal.sigterm.watch().first,
    ]);
    report.cancel();
    await relay.stop();
    return 0;
  }
}

class ReportsCommand extends Command<int> {
  ReportsCommand() {
    argParser
      ..addOption('port', help: 'The port to listen on.', defaultsTo: '47481')
      ..addOption(
        'address',
        help: 'The address to listen on.',
        defaultsTo: '127.0.0.1',
      )
      ..addOption('folder', help: 'Where to keep them.', mandatory: true)
      ..addFlag(
        'behind-proxy',
        negatable: false,
        help: 'A web server in front sets X-Forwarded-For.',
      );
  }

  @override
  final name = 'reports';
  @override
  final description =
      'Take reports of harmful answers. Only for those who publish the app.';
  @override
  final hidden = true;

  @override
  Future<int> run() async {
    final server = ReportServer(
      folder: Directory(argResults!.option('folder')!),
      address: argResults!.option('address')!,
      port: _positive(this, 'port'),
      trustProxy: argResults!.flag('behind-proxy'),
    );
    await server.start();
    stdout.writeln('Taking reports on port ${server.boundPort}.');
    await Future.any([
      ProcessSignal.sigint.watch().first,
      if (!Platform.isWindows) ProcessSignal.sigterm.watch().first,
    ]);
    await server.stop();
    return 0;
  }
}

String _clock() => DateTime.now().toIso8601String().substring(11, 19);

// ------------------------------------------------------------------- asking

void _addFlockOptions(Command<int> command) {
  _addRelayOption(command);
  command.argParser
    ..addMultiOption(
      'peer',
      help: 'A device at a known address (host:port). Can be repeated.',
    )
    ..addOption(
      'wait',
      help: 'Seconds to look for devices before starting.',
      defaultsTo: '4',
    );
}

List<({String host, int port})> _peers(Command<int> command) => [
  for (final peer in command.argResults!.multiOption('peer'))
    switch (Uri.tryParse('tcp://$peer')) {
      final Uri uri when uri.host.isNotEmpty => (
        host: uri.host,
        port: uri.hasPort ? uri.port : 47475,
      ),
      _ => command.usageException('"$peer" is not host:port.'),
    },
];

/// The flock with everything the options ask for, already looking for devices.
Future<Flock> _flockFrom(Command<int> command, {Worker? local}) async {
  final key = await _loadKey();
  final flock = Flock(
    key: key,
    peers: _peers(command),
    relay: _relayFrom(command, key),
    // The local network has had its head start when --wait is half over.
    relayDelay: const Duration(seconds: 1),
    local: local,
  );
  await flock.open();
  return flock;
}

class DevicesCommand extends Command<int> {
  DevicesCommand() {
    _addFlockOptions(this);
  }

  @override
  final name = 'devices';
  @override
  final description = 'Show which devices of your flock are reachable.';

  @override
  Future<int> run() async {
    final flock = await _flockFrom(this);
    await Future<void>.delayed(Duration(seconds: _positive(this, 'wait')));
    final workers = flock.workers;
    for (final w in workers) {
      stdout.writeln(
        '${w.name.padRight(22)} ${w.modelName.padRight(24)} '
        '${w.slots} ${w.slots == 1 ? 'job' : 'jobs'} at a time'
        '${w is RemoteWorker && w.isRemote ? ', over the internet' : ''}',
      );
      for (final expert in w.experts) {
        stdout.writeln('${' ' * 23}${_abilities(expert)}');
      }
    }
    if (workers.isEmpty) {
      stdout.writeln(
        'No devices found. Is "smolflock serve" running on one, on the same '
        'network? Some networks block discovery: try --peer host:port.',
      );
    }
    for (final address in flock.refused) {
      stdout.writeln('$address refused the connection: different join code?');
    }
    await flock.close();
    return workers.isEmpty ? 1 : 0;
  }
}

/// Where skills or experts are: the folder of the user first, then ours.
Future<List<Directory>> _folders(String what, String? extra) async {
  final package = await Isolate.resolvePackageUri(
    Uri.parse('package:smolflock/smolflock.dart'),
  );
  final exeFolder = p.dirname(Platform.resolvedExecutable);
  return [
    if (extra != null) Directory(extra),
    Directory(p.join(_keyFile.parent.path, what)),
    if (package != null)
      Directory(p.join(p.dirname(p.dirname(package.toFilePath())), what)),
    // Next to a compiled program, or next to its bin folder.
    if (package == null) ...[
      Directory(p.join(exeFolder, what)),
      Directory(p.join(p.dirname(exeFolder), what)),
    ],
  ];
}

Future<SkillLibrary> _library(String? extra) async =>
    SkillLibrary(await _folders('skills', extra));

void _addSkillsOption(Command<int> command) => command.argParser.addOption(
  'skills',
  help: 'A folder with your own skills.',
);

class SkillsCommand extends Command<int> {
  SkillsCommand() {
    _addSkillsOption(this);
  }

  @override
  final name = 'skills';
  @override
  final description = 'List what your flock can do.';

  @override
  Future<int> run() async {
    for (final s in (await _library(argResults!.option('skills'))).all()) {
      final params = [
        for (final MapEntry(:key, :value) in s.defaults.entries)
          value == null ? '--param $key=...' : '[--param $key=$value]',
      ].join(' ');
      stdout.writeln('${s.name.padRight(12)} ${s.description}');
      if (params.isNotEmpty) stdout.writeln('${' ' * 13}$params');
    }
    return 0;
  }
}

String _abilities(Expert expert) => [
  for (final MapEntry(:key, :value) in expert.abilities.entries)
    value == 0 ? key : '$key $value',
].join(', ');

class ExpertsCommand extends Command<int> {
  ExpertsCommand() {
    argParser.addOption('experts', help: 'A folder with your own experts.');
  }

  @override
  final name = 'experts';
  @override
  final description =
      'List models that are good at something.\n\n'
      'The numbers say how well they did in our exam, from 0 to 100.';

  @override
  Future<int> run() async {
    final library = ExpertLibrary(
      await _folders('experts', argResults!.option('experts')),
    );
    for (final expert in library.all()) {
      stdout.writeln('${expert.name.padRight(16)} ${_abilities(expert)}');
      stdout.writeln('${' ' * 17}${expert.description}');
      if (expert.model case final model?) {
        stdout.writeln(
          '${' ' * 17}${model.size}, ${model.license}\n'
          '${' ' * 17}${model.url}',
        );
      }
    }
    return 0;
  }
}

class ChatCommand extends Command<int> {
  ChatCommand() {
    _addFlockOptions(this);
    argParser.addFlag(
      'web',
      negatable: false,
      help:
          'Let the model look things up in Wikipedia when it needs to. This\n'
          'sends search words, but not your chat, to Wikipedia.',
    );
  }

  @override
  final name = 'chat';
  @override
  final description = 'Chat with the strongest device of your flock.';

  @override
  Future<int> run() async {
    final flock = await _flockFrom(this);
    await Future<void>.delayed(Duration(seconds: _positive(this, 'wait')));
    final messages = <ChatMessage>[];
    final lines = stdin.transform(utf8.decoder).transform(const LineSplitter());
    final wikipedia = Wikipedia();
    stderr.writeln('Type a message, or nothing to leave.');
    stderr.write('> ');
    await for (final line in lines) {
      if (line.trim().isEmpty) break;
      messages.add(ChatMessage(ChatRole.user, line));
      final answer = StringBuffer();
      try {
        final events = argResults!.flag('web')
            ? askWithWeb(messages, byStrength(flock.workers), wikipedia)
            : askFlock(
                // The time is new for every question.
                ChatRequest([
                  ChatMessage(ChatRole.system, chatInstructions()),
                  ...messages,
                ]),
                byStrength(flock.workers),
              );
        await for (final event in events) {
          switch (event) {
            case ChatStarted(:final worker):
              if (answer.isNotEmpty) stdout.writeln();
              answer.clear();
              stderr.writeln('[${worker.name}, ${worker.modelName}]');
            case ChatText(:final text):
              answer.write(text);
              stdout.write(text);
            case ChatSearching(:final query):
              stderr.writeln('[searching for "$query"]');
            case ChatSources(:final sources):
              for (final (i, source) in sources.indexed) {
                stderr.writeln('[${i + 1}] ${source.title}: ${source.url}');
              }
            case ChatTeam():
              break; // Only with askWithTeam.
          }
        }
        messages.add(ChatMessage(ChatRole.assistant, '$answer'));
        stdout.writeln();
      } on ChatException catch (e) {
        messages.removeLast();
        stderr.writeln('$e');
      }
      stderr.write('> ');
    }
    await flock.close();
    return 0;
  }
}

class RunCommand extends Command<int> {
  RunCommand() {
    _addFlockOptions(this);
    _addEngineOptions(this);
    _addSkillsOption(this);
    argParser
      ..addMultiOption(
        'param',
        splitCommas: false,
        help: 'A value for the skill, such as to=French. Can be repeated.',
      )
      ..addOption('out', help: 'Write results to this file as JSON lines.')
      ..addFlag(
        'recursive',
        negatable: false,
        help: 'Also read the .txt and .md files in folders inside a folder.',
      )
      ..addFlag('quiet', negatable: false, help: 'Do not show progress.');
  }

  @override
  final name = 'run';
  @override
  final description =
      'Do a job with your flock.\n\n'
      'Reads the files, or standard input if there are none. A folder\n'
      'stands for the .txt and .md files in it, sorted by name;\n'
      '--recursive also looks in the folders inside it. With --url or\n'
      '--cmd, this device works too.';
  @override
  final invocation = 'smolflock run <skill> [files or folders]';

  @override
  Future<int> run() async {
    final args = argResults!;
    if (args.rest.isEmpty) usageException('Choose a skill.');
    final skill = (await _library(args.option('skills'))).find(args.rest.first);
    final params = <String, String>{};
    for (final param in args.multiOption('param')) {
      final i = param.indexOf('=');
      if (i < 1) usageException('"$param" is not name=value.');
      params[param.substring(0, i)] = param.substring(i + 1);
    }
    final files = args.rest.skip(1).toList();
    final inputs = files.isEmpty
        ? {'input': await utf8.decodeStream(stdin)}
        : await readRunInputs(files, recursive: args.flag('recursive'));
    // Says what is missing before it looks for devices.
    for (final text in inputs.values) {
      skill.jobsFor(text, source: '', params: params);
    }

    final engine = _engineFrom(this);
    final flock = await _flockFrom(
      this,
      local: engine == null
          ? null
          : LocalWorker(engine, slots: _positive(this, 'slots')),
    );
    final quiet = args.flag('quiet');
    void say(String message) {
      if (!quiet) stderr.writeln(message);
    }

    // Others may join later, but a short wait gives everyone a fair start.
    await Future<void>.delayed(Duration(seconds: _positive(this, 'wait')));
    say('Devices: ${flock.workers.map((w) => w.name).join(', ')}');
    for (final address in flock.refused) {
      say('$address refused the connection: different join code?');
    }
    final scheduler = Scheduler(
      workers: () => flock.workers,
      changes: flock.changes,
    );
    final report = await runSkill(
      skill: skill,
      inputs: inputs,
      params: params,
      scheduler: scheduler,
      onEvent: (e) => say('[${e.finished}/${e.total}] ${e.message}'),
    );
    await flock.close();

    final out = args.option('out');
    final sink = out == null ? null : File(out).openWrite();
    for (final document in report.documents) {
      if (sink != null) {
        sink.writeln(
          jsonEncode({
            'source': document.source,
            'outcome': document.outcome.name,
            'text': document.text,
            if (document.problems.isNotEmpty) 'problems': document.problems,
          }),
        );
      } else {
        if (inputs.length > 1) stdout.writeln('== ${document.source}');
        stdout.writeln(document.text);
      }
    }
    await sink?.close();
    if (!quiet) report.runs.forEach(_printReport);
    final failed = report.documents.any((d) => d.outcome == Outcome.failed);
    return failed ? 1 : 0;
  }
}

class TeamCommand extends Command<int> {
  TeamCommand() {
    _addFlockOptions(this);
    argParser
      ..addFlag(
        'json',
        negatable: false,
        help: 'Write the steps and their results as JSON.',
      )
      ..addFlag('quiet', negatable: false, help: 'Do not show progress.');
  }

  @override
  final name = 'team';
  @override
  final description =
      'Let the experts of your flock do one job together.\n\n'
      'One device splits the job into steps. Each step goes to the device with\n'
      'the best expert for it, which sees the whole job and what is already\n'
      'done. Reads standard input if there is no text.';
  @override
  final invocation = 'smolflock team "<what to do>"';

  @override
  Future<int> run() async {
    final args = argResults!;
    final job =
        (args.rest.isEmpty
                ? await utf8.decodeStream(stdin)
                : args.rest.join(' '))
            .trim();
    if (job.isEmpty) usageException('Say what to do.');
    void say(String message) {
      if (!args.flag('quiet')) stderr.writeln(message);
    }

    final flock = await _flockFrom(this);
    await Future<void>.delayed(Duration(seconds: _positive(this, 'wait')));
    final json = args.flag('json');
    final report = await runTeam(
      job: job,
      scheduler: Scheduler(
        workers: () => flock.workers,
        changes: flock.changes,
      ),
      onEvent: (event) {
        switch (event) {
          case TeamPlanned(:final steps, :final by):
            if (steps.length == 1) {
              say('One device is enough: ${steps.single.ability}');
            } else {
              say('The plan of $by:');
              for (final (i, step) in steps.indexed) {
                say('  ${i + 1}. $step');
              }
            }
          case TeamStepDone(:final number, :final result):
            final worker = result.job.worker;
            say(
              '\n[$number] ${result.step.ability}'
              '${worker == null ? '' : ', by $worker'}'
              '${result.job.outcome == Outcome.passed ? '' : ', please check: '
                        '${result.job.problems.join('; ')}'}',
            );
            if (!json) stdout.writeln(result.text);
          case TeamNote(:final message):
            say('  $message');
          case TeamPlanning() || TeamStepStarted():
            break; // The notes say enough.
        }
      },
    );
    await flock.close();
    if (json) {
      stdout.writeln(
        jsonEncode({
          'seconds': report.elapsed.inMilliseconds / 1000,
          'steps': [
            for (final step in report.steps)
              {'ability': step.ability, 'text': step.text, 'to': ?step.to},
          ],
          'results': [
            for (final r in report.results)
              {
                'outcome': r.job.outcome.name,
                'device': ?r.job.worker,
                'text': r.text,
                'result': ?r.result,
                if (r.job.problems.isNotEmpty) 'problems': r.job.problems,
              },
          ],
        }),
      );
    }
    return report.isComplete ? 0 : 1;
  }
}

/// Answer tokens per second of work, with reading the prompt and the network
/// included.
String _speed(WorkerStats w) =>
    (w.tokens * 1000 / max(1, w.busy.inMilliseconds)).toStringAsFixed(1);

void _printReport(RunReport report) {
  String seconds(Duration d) =>
      '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';
  stderr.writeln(
    '\n${report.results.length} jobs in ${seconds(report.elapsed)}: '
    '${report.count(Outcome.passed)} passed, '
    '${report.count(Outcome.flagged)} flagged, '
    '${report.count(Outcome.failed)} failed. '
    '${report.retries} retries, ${report.backups} backups.',
  );
  for (final w in report.workers.values) {
    stderr.writeln(
      '  ${w.name.padRight(22)} ${'${w.answers}'.padLeft(4)} good  '
      '${'${w.rejected}'.padLeft(3)} rejected  ${'${w.lost}'.padLeft(3)} lost  '
      'busy ${seconds(w.busy)}'
      '${w.tokens == 0 ? '' : '  ${_speed(w)} tokens/s'}',
    );
  }
}

class DemoCommand extends Command<int> {
  DemoCommand() {
    argParser
      ..addOption('devices', help: 'How many devices.', defaultsTo: '4')
      ..addOption('jobs', help: 'How many jobs.', defaultsTo: '40');
  }

  @override
  final name = 'demo';
  @override
  final description =
      'Watch a simulated flock lose a device and recover.\n\n'
      'The devices and their answers are simulated. The connections,\n'
      'encryption, scheduling and recovery are the real code.';

  @override
  Future<int> run() async {
    final count = _positive(this, 'devices');
    final key = await FlockKey.generate();
    final servers = [
      for (var i = 0; i < count; i++)
        WorkerServer(
          key: key,
          name: 'sim-phone-${i + 1}',
          announce: false,
          engine: SimulatedEngine(
            seed: i,
            // Each one slower than the last, and the second one sloppy.
            delay: Duration(milliseconds: 250 + 150 * i),
            badAnswerRate: i == 1 ? 0.2 : 0.02,
          ),
        ),
    ];
    for (final server in servers) {
      await server.start();
    }
    final flock = Flock(
      key: key,
      discover: false,
      peers: [for (final s in servers) (host: '127.0.0.1', port: s.boundPort)],
    );
    await flock.open();
    await flock.waitForWorkers(count, const Duration(seconds: 5));
    stderr.writeln(
      'SIMULATION: ${flock.workers.length} pretend phones, real network code.',
    );
    final jobs = [
      for (var i = 1; i <= _positive(this, 'jobs'); i++)
        Job(
          id: 'page-$i',
          prompt: 'Summarize page $i',
          check: (a) => [if (a.isEmpty) 'the answer is empty'],
        ),
    ];
    var unplugged = count < 2;
    final report =
        await Scheduler(
          workers: () => flock.workers,
          changes: flock.changes,
        ).run(
          jobs,
          onEvent: (e) {
            stderr.writeln('[${e.finished}/${e.total}] ${e.message}');
            if (!unplugged && e.finished >= jobs.length ~/ 3) {
              unplugged = true;
              stderr.writeln(
                '>>> Unplugging ${servers.first.name}, the fastest',
              );
              unawaited(servers.first.stop());
            }
          },
        );
    _printReport(report);
    await flock.close();
    for (final server in servers) {
      await server.stop();
    }
    return report.count(Outcome.passed) == jobs.length ? 0 : 1;
  }
}
