import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:smolflock/smolflock.dart';

import 'settings.dart';

/// The version of this app. A test keeps it equal to the one in pubspec.yaml.
const appVersion = String.fromEnvironment(
  'SMOLFLOCK_VERSION',
  defaultValue: '0.4.1',
);

/// Whether this copy comes from an app store, which then keeps it up to date.
/// Google forbids apps from its store to update themselves, and an iPhone app
/// never can.
final isFromStore =
    const bool.fromEnvironment('SMOLFLOCK_STORE') || Platform.isIOS;

/// Looks for new versions and installs them.
class Updates extends ChangeNotifier {
  Updates({
    required this.settings,
    Installer? installer,
    this.find = AppRelease.latest,
    this.version = appVersion,
  }) : installer = installer ?? Installer.forThisDevice();

  final Settings settings;

  /// Null if this copy of the app cannot replace itself.
  final Installer? installer;

  /// Asks for the newest version.
  final Future<AppRelease?> Function() find;
  final String version;

  Timer? _daily;
  bool _later = false;

  /// The new version, or null.
  AppRelease? release;

  /// From 0 to 1 while a new version is on its way.
  double? progress;

  /// Why it did not work, for the user.
  String? problem;

  bool get isOn => settings.lookForUpdates;

  /// Whether to tell the user about [release].
  bool get hasNews => release != null && !_later;

  ReleaseFile? get file => release?.files[installer?.system];

  /// Looks now, and then once a day.
  void start() {
    _daily?.cancel();
    if (!isOn || installer == null) return;
    _daily = Timer.periodic(const Duration(days: 1), (_) => unawaited(look()));
    final first = look();
    // For packaging/windows/try_update.ps1, which cannot tap.
    if (const bool.fromEnvironment('SMOLFLOCK_TRY_UPDATE')) {
      unawaited(first.then((_) => install(() async {})));
    }
  }

  void turn({required bool on}) {
    settings.lookForUpdates = on;
    _daily?.cancel();
    if (on) {
      start();
    } else if (progress == null) {
      release = null;
    }
    notifyListeners();
  }

  /// Whether the last look got an answer.
  bool couldAsk = true;

  /// Looks for a new version. When the user [asked] for it, also if the daily
  /// look is off.
  Future<void> look({bool asked = false}) async {
    if (progress != null) return;
    try {
      final found = await find();
      couldAsk = true;
      if (!isOn && !asked || progress != null) return;
      if (found == null ||
          !found.isNewerThan(version) ||
          !found.files.containsKey(installer?.system)) {
        return;
      }
      if (asked || release?.version != found.version) _later = false;
      release = found;
      notifyListeners();
    } on UpdateException {
      // Without internet there is nothing to tell. It looks again tomorrow.
      couldAsk = false;
    }
  }

  /// Hides the news until the next start.
  void later() {
    _later = true;
    problem = null;
    notifyListeners();
  }

  /// Installs the new version after [prepare] has stopped all work. On a
  /// computer, the app then starts again by itself.
  Future<void> install(Future<void> Function() prepare) async {
    final (next, by) = (release, installer);
    if (next == null || by == null || progress != null) return;
    progress = 0;
    problem = null;
    notifyListeners();
    try {
      await for (final value in by.install(next, prepare)) {
        progress = value;
        notifyListeners();
      }
    } on UpdateException catch (e) {
      problem = e.message;
    } on Exception catch (e) {
      problem = 'The update could not be installed: $e';
    }
    // Still here: it failed, or Android asks the user in its own window.
    progress = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _daily?.cancel();
    super.dispose();
  }
}

/// Replaces this app by a new version, in the way of its system.
abstract class Installer {
  const Installer(this.system);

  /// Null if this copy cannot replace itself, such as one that was built from
  /// the code.
  static Installer? forThisDevice() {
    if (!kReleaseMode || isFromStore) return null;
    if (Platform.isAndroid) return const _AndroidInstaller();
    if (Platform.isMacOS) return _MacInstaller();
    if (Platform.isWindows) return const _WindowsInstaller();
    final image = Platform.environment['APPIMAGE'];
    if (Platform.isLinux && image != null) {
      return AppImageInstaller(
        File(image),
        Abi.current() == Abi.linuxArm64 ? 'linux-arm64' : 'linux-x64',
      );
    }
    return null;
  }

  /// The name of the download that fits, as in [AppRelease.files].
  final String system;

  /// Yields the progress of the download. [prepare] is called right before the
  /// app is replaced.
  Stream<double> install(AppRelease release, Future<void> Function() prepare);

  /// Downloads to a folder that holds nothing else.
  static Stream<double> _fetch(ReleaseFile file, File target) async* {
    if (target.parent.existsSync()) {
      await target.parent.delete(recursive: true);
    }
    yield* file.download(target);
  }

  static Future<File> _place(String name) async => File(
    p.join((await getApplicationCacheDirectory()).path, 'updates', name),
  );
}

const _channel = MethodChannel('smolflock/updates');

/// Android checks that the new version is signed with the same key, and asks
/// the user.
class _AndroidInstaller extends Installer {
  const _AndroidInstaller() : super('android');

  @override
  Stream<double> install(
    AppRelease release,
    Future<void> Function() prepare,
  ) async* {
    final target = await Installer._place('SmolFlock.apk');
    yield* Installer._fetch(release.files[system]!, target);
    try {
      await _channel.invokeMethod<void>('install', target.path);
    } on PlatformException catch (e) {
      throw UpdateException(e.message ?? 'Android cannot install the update.');
    }
  }
}

class _WindowsInstaller extends Installer {
  const _WindowsInstaller() : super('windows');

  @override
  Stream<double> install(
    AppRelease release,
    Future<void> Function() prepare,
  ) async* {
    final target = await Installer._place('SmolFlock-Setup.exe');
    yield* Installer._fetch(release.files[system]!, target);
    await prepare();
    // With /UPDATE=1 it starts the app again at the end: see smolflock.iss.
    await Process.start(target.path, const [
      '/SILENT',
      '/SUPPRESSMSGBOXES',
      '/NORESTART',
      '/UPDATE=1',
    ], mode: ProcessStartMode.detached);
    exit(0);
  }
}

/// An AppImage is a single file, so a new one takes its place.
class AppImageInstaller extends Installer {
  const AppImageInstaller(this.image, super.system, {this.restart = _restart});

  final File image;
  final Future<void> Function(File image) restart;

  static Future<void> _restart(File image) async {
    await Process.start(image.path, const [], mode: ProcessStartMode.detached);
    exit(0);
  }

  @override
  Stream<double> install(
    AppRelease release,
    Future<void> Function() prepare,
  ) async* {
    // Next to the old one, because renaming only works on the same disk.
    final next = File('${image.path}.new');
    yield* release.files[system]!.download(next);
    final made = await Process.run('chmod', ['755', next.path]);
    if (made.exitCode != 0) {
      throw UpdateException('The update could not be made ready to start.');
    }
    await prepare();
    await next.rename(image.path);
    await restart(image);
  }
}

/// Leaves everything to Sparkle: see Updates.swift.
class _MacInstaller extends Installer {
  _MacInstaller() : super('macos');

  @override
  Stream<double> install(AppRelease release, Future<void> Function() prepare) {
    final progress = StreamController<double>();
    _channel.setMethodCallHandler((call) async {
      if (progress.isClosed) return;
      switch (call.method) {
        case 'progress':
          progress.add(call.arguments as double);
        case 'failed':
          progress.addError(UpdateException(call.arguments as String));
          unawaited(progress.close());
      }
    });
    unawaited(() async {
      try {
        await prepare();
        await _channel.invokeMethod<void>(
          'install',
          Uri.parse(AppRelease.usualPage).resolve('appcast.xml').toString(),
        );
      } on PlatformException catch (e) {
        progress.addError(
          UpdateException(e.message ?? 'The update could not be installed.'),
        );
        unawaited(progress.close());
      }
    }());
    return progress.stream;
  }
}
