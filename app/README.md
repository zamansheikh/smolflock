# The SmolFlock app

For Android, iPhone, Mac, Windows and Linux. It lends the device to your flock, by running
a small model with llama.cpp, and it gives your flock work.

```bash
flutter run
```

Debug builds have a practice model, so you can try everything else without a
download. Its answers mean nothing.

| File in `lib` | What it does |
|---|---|
| `lender.dart` | Lends the phone and takes it back |
| `phone.dart` | Battery and heat, and the rules for when to rest |
| `phone_engine.dart` | Runs the model |
| `phone_model.dart` | The models, and downloading and checking them |
| `chat.dart` | Conversations, and answers of one device or a team |
| `abilities.dart` | Who in the flock is the best at what |
| `work.dart` | Gives the flock work |
| `home_screen.dart`, `chat_screen.dart`, `devices_screen.dart`, `about_screen.dart`, `welcome_screen.dart`, `work_panel.dart` | What you see |

On Android, the service that keeps the app running in the background is in
`android/app/src/main/kotlin`. The small native part for the iPhone is in
`ios/Runner/AppDelegate.swift`.

## iPhone

You need a Mac with Xcode. On the simulator, `flutter run` is enough. For a real iPhone
with iOS 16.4 or newer, open `ios/Runner.xcworkspace` in Xcode once, choose your team
under **Signing & Capabilities**, and change the bundle identifier to one of your own.
Please do not commit these two changes.

- iOS pauses apps that are not on screen. So an iPhone helps the others only while the app
  is open, and it starts again by itself when you come back.
- The way SmolFlock finds other devices, multicast, needs
  [a special permission](https://developer.apple.com/contact/request/networking-multicast)
  from Apple on a real iPhone, which we do not have yet. Until then, turn on
  **Connect over the internet** on each of your devices. The simulator does not need it.

## When the phone rests

- It is hot: the battery is at 43 °C, or Android reports severe heat. It starts
  again below 39.5 °C.
- It is not charging, unless you allow that.
- The battery is below 30% and it is not charging.

An iPhone does not tell apps its temperature, only whether it is too hot.

## Installers

```bash
packaging/macos/build_dmg.sh             # on a Mac
packaging/windows/build_installer.ps1    # on Windows, with Inno Setup 7
packaging/android/build_apk.sh           # with the release key
```

[docs/releasing.md](../docs/releasing.md) explains how a release is made.

## Translate the app

The texts are in [`lib/l10n`](lib/l10n), one `.arb` file per language, and the app speaks
the language of the device when there is a file for it. English and Bengali are there so
far, for the first screen and the main menus; the other screens still have their texts
in the code ([#5](https://github.com/zamansheikh/smolflock/issues/5)).

To add a language, copy `app_en.arb` to `app_<code>.arb`, for example `app_es.arb`, and
translate the values, not the names. `flutter gen-l10n` checks it, and `flutter run`
shows it on a device in that language.

## Add a model

The list comes from the `expert.yaml` files in [`experts/`](../experts).
[docs/experts.md](../docs/experts.md) explains them. Also tell us which phone you tried it
on and how fast it was.

The font, Plus Jakarta Sans, is under the
[SIL Open Font License](https://openfontlicense.org).
