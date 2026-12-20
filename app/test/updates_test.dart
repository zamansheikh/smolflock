import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';
import 'package:smolflock_app/settings.dart';
import 'package:smolflock_app/update_view.dart';
import 'package:smolflock_app/updates.dart';

/// Downloads nothing and reports [steps].
class FakeInstaller extends Installer {
  FakeInstaller(this.steps) : super('fake');

  final List<Object> steps;
  int installed = 0;

  @override
  Stream<double> install(
    AppRelease release,
    Future<void> Function() prepare,
  ) async* {
    for (final step in steps) {
      if (step is! double) throw step;
      yield step;
    }
    await prepare();
    installed++;
  }
}

AppRelease version(String version) => AppRelease(
  version: version,
  news: const ['It can fly.'],
  files: const {'fake': ReleaseFile(url: '', bytes: 62000000, sha256: '')},
);

void main() {
  late Directory folder;
  late Settings settings;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('smolflock');
    settings = Settings.load(folder);
  });
  tearDown(() => folder.deleteSync(recursive: true));

  test('the app knows its version and its key', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('\nversion: $appVersion+'));
    expect(
      File('../pubspec.yaml').readAsStringSync(),
      contains('\nversion: $appVersion\n'),
    );
    expect(
      File('macos/Runner/Info.plist').readAsStringSync(),
      contains('<string>${AppRelease.usualKey}</string>'),
    );
  });

  test('only a newer version for this system is news', () async {
    AppRelease? found;
    final updates = Updates(
      settings: settings,
      installer: FakeInstaller([]),
      version: '1.2.0',
      find: () async => found,
    );
    Future<bool> news(AppRelease? release) async {
      found = release;
      await updates.look();
      return updates.hasNews;
    }

    expect(await news(null), isFalse);
    expect(await news(version('1.2.0')), isFalse);
    expect(await news(version('1.1.9')), isFalse);
    expect(await news(const AppRelease(version: '2.0.0', files: {})), isFalse);
    expect(await news(version('1.3.0')), isTrue);
    updates.later();
    expect(await news(version('1.3.0')), isFalse);
    expect(await news(version('1.4.0')), isTrue);
    updates.turn(on: false);
    expect(updates.hasNews, isFalse);
    expect(await news(version('1.4.0')), isFalse);
    // Looking by hand works all the same.
    await updates.look(asked: true);
    expect(updates.hasNews, isTrue);
    expect(Settings.load(folder).lookForUpdates, isFalse);
    updates.dispose();
  });

  test('an AppImage is replaced and started again', () async {
    final content = List.generate(5000, (i) => i % 256);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      request.response
        ..add(content)
        ..close();
    });
    final image = File('${folder.path}/SmolFlock.AppImage')
      ..writeAsStringSync('old');
    final started = <String>[];
    var prepared = false;
    final release = AppRelease(
      version: '9.0.0',
      files: {
        'linux-x64': ReleaseFile(
          url: 'http://localhost:${server.port}/',
          bytes: content.length,
          sha256: (await Sha256().hash(content)).bytes
              .map((b) => b.toRadixString(16).padLeft(2, '0'))
              .join(),
        ),
      },
    );
    HttpOverrides.global = null;
    await AppImageInstaller(
      image,
      'linux-x64',
      restart: (image) async => started.add(image.path),
    ).install(release, () async => prepared = true).drain<void>();
    expect(prepared, isTrue);
    expect(image.readAsBytesSync(), content);
    expect(image.statSync().modeString(), 'rwxr-xr-x');
    expect(started, [image.path]);
    expect(folder.listSync().map((f) => f.path), isNot(contains('.new')));
    await server.close(force: true);
  }, skip: Platform.isWindows);

  testWidgets('one tap updates, and a failure can be tried again', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final steps = <Object>[0.5, UpdateException('The connection was lost.')];
    final installer = FakeInstaller(steps);
    final updates = Updates(
      settings: settings,
      installer: installer,
      find: () async => version('9.0.0'),
    );
    var stopped = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              UpdateBanner(updates, prepare: () async => stopped++),
              UpdateCard(updates),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Update'), findsNothing);
    await updates.look();
    await tester.pump();
    expect(find.text('SmolFlock 9.0.0'), findsOneWidget);

    await tester.tap(find.text('See what is new'));
    await tester.pumpAndSettle();
    expect(find.text('It can fly.'), findsOneWidget);
    await tester.tapAt(const Offset(160, 20));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Update'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('The connection was lost.'), findsOneWidget);
    expect(installer.installed, 0);
    expect(stopped, 0);

    steps.removeLast();
    await tester.tap(find.text('Update'));
    await tester.pump();
    await tester.pump();
    expect(installer.installed, 1);
    expect(stopped, 1);
    updates.dispose();
  });

  testWidgets('looking by hand always has an answer', (tester) async {
    AppRelease? found;
    var isOnline = false;
    final updates = Updates(
      settings: settings,
      installer: FakeInstaller([]),
      version: '1.0.0',
      find: () async =>
          isOnline ? found : throw UpdateException('No connection.'),
    );
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: UpdateCard(updates))),
    );
    Future<void> look() async {
      await tester.tap(find.byIcon(Icons.refresh_rounded));
      await tester.pumpAndSettle();
    }

    await look();
    expect(find.textContaining('cannot be reached'), findsOneWidget);
    isOnline = true;
    await look();
    expect(find.text('You have the newest version.'), findsOneWidget);
    found = version('1.1.0');
    await look();
    expect(find.textContaining('1.1.0 is ready'), findsOneWidget);
    updates.dispose();
  });
}
