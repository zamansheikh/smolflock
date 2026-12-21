import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';
import 'package:smolflock_app/about_screen.dart';
import 'package:smolflock_app/chat.dart';
import 'package:smolflock_app/devices_screen.dart';
import 'package:smolflock_app/lender.dart';
import 'package:smolflock_app/local_model.dart';
import 'package:smolflock_app/main.dart';
import 'package:smolflock_app/phone_model.dart';
import 'package:smolflock_app/settings.dart';
import 'package:smolflock_app/updates.dart';

import 'fakes.dart';

void main() {
  late Directory folder;
  late Settings settings;
  late FakePhone phone;
  late Lender lender;
  late FlockKey key;

  Future<void> open(WidgetTester tester, {required bool joined}) async {
    // A small phone with large text: the hardest layout.
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.runAsync(() async {
      folder = await Directory.systemTemp.createTemp('smolflock');
      key = await FlockKey.generate();
    });
    addTearDown(() => folder.deleteSync(recursive: true));
    settings = Settings.load(folder);
    phone = FakePhone();
    await tester.pumpWidget(
      SmolFlockApp(
        settings: settings,
        lender: lender = Lender(
          phone: phone,
          settings: settings,
          announce: false,
        ),
        model: LocalModel(
          settings: settings,
          store: ModelStore(folder, models: testModels),
        ),
        chats: ChatStore(Directory('${folder.path}/chats')),
        updates: Updates(settings: settings),
        initialKey: joined ? key : null,
      ),
    );
    phone.set();
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('a phone joins by typing the code', (tester) async {
    await open(tester, joined: false);
    await tester.scrollUntilVisible(find.text('Type a join code'), 100);
    await tester.tap(find.text('Type a join code'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'ABC');
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(find.textContaining('25 characters'), findsOneWidget);

    await tester.enterText(find.byType(TextField), key.joinCode.toLowerCase());
    await tester.runAsync(() async {
      await tester.tap(find.text('Join'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.text('Your own AI'), findsOneWidget);
    expect(settings.joinCode, key.joinCode);
  });

  testWidgets('the app speaks the language of the device', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('bn', 'BD')];
    await open(tester, joined: false);
    expect(find.text('শুরু করুন'), findsOneWidget);
    expect(find.textContaining('ইন্টারনেট ছাড়াই এই ফোনে'), findsOneWidget);
    expect(find.text('Start'), findsNothing);
  });

  testWidgets('a language without a translation gets English', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('sw')];
    await open(tester, joined: false);
    expect(find.text('Start'), findsOneWidget);
  });

  testWidgets('a new user starts without any other device', (tester) async {
    await open(tester, joined: false);
    await tester.scrollUntilVisible(find.text('Start'), 100);
    await tester.runAsync(() async {
      await tester.tap(find.text('Start'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(settings.joinCode, isNotNull);
    expect(find.text('Your own AI'), findsOneWidget);
    await tester.ensureVisible(find.text('Choose a model'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose a model'));
    await tester.pumpAndSettle();
    expect(find.textContaining('533 MB'), findsOneWidget);
  });

  testWidgets('every part of the devices screen fits', (tester) async {
    await open(tester, joined: true);
    await tester.tap(find.text('Devices'));
    await tester.pumpAndSettle();
    expect(find.text('Resting'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('jobs so far'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(DevicesScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('80%'), findsOneWidget);
  });

  testWidgets('an iPhone says that the app must stay open', (tester) async {
    await open(tester, joined: true);
    phone
      ..worksInBackground = false
      ..set(celsius: null);
    await tester.tap(find.text('Devices'));
    await tester.pumpAndSettle();
    final hint = find.textContaining('Keep SmolFlock open');
    expect(hint, findsNothing);

    await tester.runAsync(() async {
      await lender.start(key, () async => FakeEngine());
    });
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ready to help'), findsOneWidget);
    expect(hint, findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('jobs so far'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(DevicesScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('temperature'), findsNothing);
    await tester.runAsync(lender.stop);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets(
    'only an iPhone closes the keyboard with a tap next to the text',
    (tester) async {
      await open(tester, joined: true);
      await tester.tap(find.text('Work'));
      await tester.pumpAndSettle();
      final field = find.widgetWithText(TextField, 'Text');
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.tap(field);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);

      // The title of the page, where nothing else reacts to a tap.
      await tester.tapAt(tester.getCenter(find.text('Work').first));
      await tester.pump();
      expect(
        tester.testTextInput.isVisible,
        defaultTargetPlatform != TargetPlatform.iOS,
      );
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets('About tells the version, and where to find more', (
    tester,
  ) async {
    await open(tester, joined: true);
    await tester.tap(find.byTooltip('All chats'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Version $appVersion'), findsOneWidget);
    final page = find
        .descendant(
          of: find.byType(AboutScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Report a problem'),
      200,
      scrollable: page,
    );
    await tester.scrollUntilVisible(
      find.textContaining('TranslateGemma 4B: Gemma'),
      200,
      scrollable: page,
    );
  });

  testWidgets('joining another flock forgets the code', (tester) async {
    await open(tester, joined: true);
    settings.joinCode = key.joinCode;
    await tester.tap(find.text('Devices'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Join another flock'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(settings.joinCode, isNull);
    expect(find.text('Start'), findsOneWidget);
  });
}
