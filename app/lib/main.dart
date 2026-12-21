import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:smolflock/smolflock.dart';

import 'chat.dart';
import 'flock_bird.dart';
import 'home_screen.dart';
import 'l10n/app_localizations.dart';
import 'lender.dart';
import 'local_model.dart';
import 'phone.dart';
import 'phone_model.dart';
import 'settings.dart';
import 'updates.dart';
import 'welcome_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final folder = await getApplicationSupportDirectory();
  final settings = Settings.load(folder);
  FlockKey? key;
  if (settings.joinCode case final code?) {
    try {
      key = await FlockKey.parse(code);
    } on FormatException {
      settings.joinCode = null;
    }
  }
  runApp(
    SmolFlockApp(
      settings: settings,
      initialKey: key,
      lender: Lender(
        phone: Platform.isAndroid
            ? AndroidPhone()
            : Platform.isIOS
            ? IPhone()
            : Computer(),
        settings: settings,
      ),
      model: LocalModel(
        settings: settings,
        store: ModelStore(
          Directory(p.join(folder.path, 'models')),
          models: await loadModels(),
        ),
      ),
      chats: ChatStore(Directory(p.join(folder.path, 'chats'))),
      updates: Updates(settings: settings)..start(),
    ),
  );
}

class SmolFlockApp extends StatefulWidget {
  const SmolFlockApp({
    super.key,
    required this.settings,
    required this.lender,
    required this.model,
    required this.chats,
    required this.updates,
    this.initialKey,
  });

  final Settings settings;
  final Lender lender;
  final LocalModel model;
  final ChatStore chats;
  final Updates updates;
  final FlockKey? initialKey;

  @override
  State<SmolFlockApp> createState() => _SmolFlockAppState();
}

class _SmolFlockAppState extends State<SmolFlockApp> {
  late FlockKey? _key = widget.initialKey;

  void _join(FlockInvite invite) {
    widget.settings
      ..joinCode = invite.key.joinCode
      ..relay = invite.relay;
    setState(() => _key = invite.key);
  }

  void _leave() {
    unawaited(widget.lender.stop());
    widget.settings.joinCode = null;
    setState(() => _key = null);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'SmolFlock',
    // The language of the device, where there is a translation.
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    debugShowCheckedModeBanner: false,
    theme: _theme(),
    scrollBehavior: const _Scrolling(),
    builder: (context, child) => AnnotatedRegion(
      value: SystemUiOverlayStyle.light.copyWith(
        systemNavigationBarColor: Colors.transparent,
        statusBarColor: Colors.transparent,
      ),
      child: DecoratedBox(
        decoration: Brand.background,
        child: _ClosesKeyboard(child: child!),
      ),
    ),
    home: switch (_key) {
      null => WelcomeScreen(phone: widget.lender.phone, onJoin: _join),
      final key => HomeScreen(
        // A new flock starts with a new connection.
        key: ValueKey(key.joinCode),
        flockKey: key,
        lender: widget.lender,
        model: widget.model,
        chats: widget.chats,
        updates: widget.updates,
        onLeave: _leave,
      ),
    },
  );
}

/// An iPhone has no Back button to close the keyboard. There, a tap next to the
/// text field does it, and so does scrolling.
class _ClosesKeyboard extends StatelessWidget {
  const _ClosesKeyboard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      defaultTargetPlatform != TargetPlatform.iOS
      ? child
      : GestureDetector(
          behavior: HitTestBehavior.translucent,
          excludeFromSemantics: true,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: child,
        );
}

class _Scrolling extends MaterialScrollBehavior {
  const _Scrolling();

  @override
  ScrollViewKeyboardDismissBehavior getKeyboardDismissBehavior(
    BuildContext context,
  ) => defaultTargetPlatform == TargetPlatform.iOS
      ? ScrollViewKeyboardDismissBehavior.onDrag
      : super.getKeyboardDismissBehavior(context);
}

ThemeData _theme() {
  const scheme = ColorScheme.dark(
    primary: Brand.sun,
    onPrimary: Brand.ink,
    secondary: Brand.coral,
    onSecondary: Brand.ink,
    surface: Brand.card,
    onSurface: Brand.cream,
    onSurfaceVariant: Brand.mist,
    outline: Brand.line,
    error: Brand.coral,
    onError: Brand.ink,
  );
  final base = ThemeData(
    colorScheme: scheme,
    fontFamily: 'Plus Jakarta Sans',
    scaffoldBackgroundColor: Colors.transparent,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(18));
  const buttonText = TextStyle(
    fontFamily: 'Plus Jakarta Sans',
    fontSize: 17,
    fontWeight: FontWeight.w700,
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(58),
        shape: shape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(58),
        foregroundColor: Brand.cream,
        side: const BorderSide(color: Brand.line, width: 2),
        shape: shape,
        textStyle: buttonText,
      ),
    ),
    dialogTheme: const DialogThemeData(backgroundColor: Brand.ink),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Brand.ink,
      showDragHandle: true,
    ),
  );
}
