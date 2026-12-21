// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get welcomeTitle => 'Your own AI.\nFree and private.';

  @override
  String welcomeLead(String noun) {
    String _temp0 = intl.Intl.selectLogic(noun, {
      'phone': 'phone',
      'computer': 'computer',
      'other': 'device',
    });
    return 'Chat on this $_temp0, even without internet. Add your other phones and computers, and they help each other. Everything stays on devices you own.';
  }

  @override
  String get start => 'Start';

  @override
  String get joinMyDevices => 'Join my other devices';

  @override
  String get typeAJoinCode => 'Type a join code';

  @override
  String get cameraNotAllowed =>
      'SmolFlock may not use the camera. Allow it in the phone\'s settings, or go back and type the code.';

  @override
  String get cameraMissing =>
      'The camera is not available. Go back and type the code.';

  @override
  String get notOurCode =>
      'That is not a SmolFlock code. On your other device, choose \"Add another device\".';

  @override
  String get scanHint =>
      'On your other device, choose \"Add another device\" and point the camera at the code.';

  @override
  String get typeTheJoinCode => 'Type the join code';

  @override
  String get cancel => 'Cancel';

  @override
  String get join => 'Join';

  @override
  String get chat => 'Chat';

  @override
  String get work => 'Work';

  @override
  String get devices => 'Devices';

  @override
  String get more => 'More';

  @override
  String get showJoinCode => 'Show the join code';

  @override
  String get joinAnotherFlock => 'Join another flock';

  @override
  String get joinAnotherFlockQuestion => 'Join another flock?';

  @override
  String leavesFlock(String noun) {
    String _temp0 = intl.Intl.selectLogic(noun, {
      'phone': 'phone',
      'computer': 'computer',
      'other': 'device',
    });
    return 'This $_temp0 leaves its current flock first. Your chats and models stay here.';
  }

  @override
  String get stay => 'Stay';

  @override
  String get leave => 'Leave';
}
