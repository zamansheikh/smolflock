import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';
import 'package:smolflock_app/chat.dart';
import 'package:smolflock_app/lender.dart';
import 'package:smolflock_app/link.dart';
import 'package:smolflock_app/local_model.dart';
import 'package:smolflock_app/main.dart';
import 'package:smolflock_app/phone.dart';
import 'package:smolflock_app/phone_model.dart';
import 'package:smolflock_app/settings.dart';
import 'package:smolflock_app/updates.dart';
import 'package:smolflock_app/work.dart';
import 'package:smolflock_app/work_panel.dart';

import 'fakes.dart';

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('smolflock'));
  tearDown(() => folder.deleteSync(recursive: true));

  test('the app has the skills of the command line', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final skills = await loadSkills();
    final onDisk = SkillLibrary([Directory('../skills')]).all();
    expect({for (final s in skills) s.name}, {for (final s in onDisk) s.name});
  });

  test('a lent device helps with its own work', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final key = await FlockKey.generate();
    final lender = Lender(
      phone: FakePhone(),
      settings: Settings.load(folder),
      announce: false,
    );
    final link = FlockLink(
      flockKey: key,
      lender: lender,
      model: LocalModel(
        settings: lender.settings,
        store: ModelStore(folder, models: testModels),
      ),
      discover: false,
    );
    final work = FlockWork(link);
    await link.open();
    expect(link.devices, isEmpty);

    final joined = Completer<void>();
    link.addListener(() {
      if (link.devices.isNotEmpty && !joined.isCompleted) joined.complete();
    });
    (lender.phone as FakePhone).set();
    await lender.start(key, () async => FakeEngine());
    await joined.future.timeout(const Duration(seconds: 3));
    expect(link.devices.single.name, 'Test phone');
    // It is not one of the others.
    expect(link.others, isEmpty);

    final translate = (await loadSkills())[1];
    await work.run(translate, {'letter': 'One.\n\nTwo.'}, {'to': 'French'});
    expect(work.isRunning, isFalse);
    expect(work.report!.documents.single.text, 'ok\n\nok');
    expect(lender.jobsNow, 2);

    await work.run(translate, {'letter': 'One.'}, {});
    expect(work.problem, contains('to'));
    await lender.stop();
    await link.close();
  });

  test(
    'saving the results writes them, and cancelling writes nothing',
    () async {
      final target = File('${folder.path}/results.txt');
      expect(
        await saveTextFile(
          '# a.txt\n\none\n\n# b.txt\n\ntwo',
          chooseLocation: () async => FileSaveLocation(target.path),
        ),
        isTrue,
      );
      expect(target.readAsStringSync(), '# a.txt\n\none\n\n# b.txt\n\ntwo');

      final cancelled = File('${folder.path}/cancelled.txt');
      expect(
        await saveTextFile('one', chooseLocation: () async => null),
        isFalse,
      );
      expect(cancelled.existsSync(), isFalse);
    },
  );

  testWidgets('files dropped on a computer are added like chosen ones', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 760)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = (await tester.runAsync(FlockKey.generate))!;
    final settings = Settings.load(folder);
    File('${folder.path}/notes.txt').writeAsStringSync('Buy milk.');
    File('${folder.path}/photo.png').writeAsBytesSync([0x89, 0x50, 0xff, 0xfe]);
    File('test/files/two-pages.pdf').copySync('${folder.path}/letter.pdf');
    File('test/files/scanned.pdf').copySync('${folder.path}/scan.pdf');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => folder.path,
    );
    await tester.pumpWidget(
      SmolFlockApp(
        settings: settings,
        lender: Lender(phone: Computer(), settings: settings, announce: false),
        model: LocalModel(
          settings: settings,
          store: ModelStore(folder, models: testModels),
        ),
        chats: ChatStore(folder),
        updates: Updates(settings: settings),
        initialKey: key,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Work').first);
    await tester.pumpAndSettle();

    // What the system sends when files are dragged in and let go.
    Future<void> system(String method, Object arguments) =>
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'desktop_drop',
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, arguments),
          ),
          (_) {},
        );
    await system('entered', [300.0, 300.0]);
    await tester.pump();
    expect(find.text('Drop text or PDF files to add them'), findsOneWidget);
    await tester.runAsync(() async {
      await system('performOperation', [
        '${folder.path}/notes.txt',
        '${folder.path}/photo.png',
        '${folder.path}/letter.pdf',
        '${folder.path}/scan.pdf',
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pumpAndSettle();
    expect(find.text('Drop text or PDF files to add them'), findsNothing);
    expect(find.widgetWithText(InputChip, 'notes.txt'), findsOneWidget);
    expect(find.widgetWithText(InputChip, 'letter.pdf'), findsOneWidget);
    expect(find.textContaining('Not a text file: photo.png'), findsOneWidget);
    expect(find.textContaining('No text in scan.pdf'), findsOneWidget);
  });

  for (final size in [const Size(1080, 760), const Size(420, 560)]) {
    testWidgets('the computer layout fits in $size', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = (await tester.runAsync(FlockKey.generate))!;
      final settings = Settings.load(folder);
      await tester.pumpWidget(
        SmolFlockApp(
          settings: settings,
          lender: Lender(
            phone: Computer(),
            settings: settings,
            announce: false,
          ),
          model: LocalModel(
            settings: settings,
            store: ModelStore(folder, models: testModels),
          ),
          chats: ChatStore(folder),
          updates: Updates(settings: settings),
          initialKey: key,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Devices').first);
      await tester.pumpAndSettle();
      // A computer has no battery to look after.
      expect(find.text('Lend only while charging'), findsNothing);
      await tester.tap(find.text('Work').first);
      await tester.pumpAndSettle();
      // The skills are read from real files.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Translate'));
      await tester.pumpAndSettle();
      expect(find.text('Into which language?'), findsOneWidget);
      final start = find.widgetWithText(FilledButton, 'Start');
      await tester.scrollUntilVisible(
        start,
        100,
        scrollable: find
            .descendant(
              of: find.byType(WorkPanel),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      // Nothing to do yet, and nobody to do it.
      expect(tester.widget<FilledButton>(start).onPressed, isNull);
    });
  }
}
