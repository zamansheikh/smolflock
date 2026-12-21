// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Bengali Bangla (`bn`).
class AppLocalizationsBn extends AppLocalizations {
  AppLocalizationsBn([String locale = 'bn']) : super(locale);

  @override
  String get welcomeTitle => 'আপনার নিজের এআই।\nফ্রি আর প্রাইভেট।';

  @override
  String welcomeLead(String noun) {
    String _temp0 = intl.Intl.selectLogic(noun, {
      'phone': 'ফোনে',
      'computer': 'কম্পিউটারে',
      'other': 'ডিভাইসে',
    });
    return 'ইন্টারনেট ছাড়াই এই $_temp0 চ্যাট করুন। আপনার অন্য ফোন আর কম্পিউটার যোগ করুন, তারা একে অপরকে সাহায্য করবে। সবকিছু থাকে আপনার নিজের ডিভাইসেই।';
  }

  @override
  String get start => 'শুরু করুন';

  @override
  String get joinMyDevices => 'আমার অন্য ডিভাইসে যোগ দিন';

  @override
  String get typeAJoinCode => 'জয়েন কোড টাইপ করুন';

  @override
  String get cameraNotAllowed =>
      'SmolFlock ক্যামেরা ব্যবহার করতে পারছে না। ফোনের সেটিংসে অনুমতি দিন, অথবা ফিরে গিয়ে কোডটি টাইপ করুন।';

  @override
  String get cameraMissing =>
      'ক্যামেরা পাওয়া যাচ্ছে না। ফিরে গিয়ে কোডটি টাইপ করুন।';

  @override
  String get notOurCode =>
      'এটা SmolFlock-এর কোড নয়। আপনার অন্য ডিভাইসে \"Add another device\" বেছে নিন।';

  @override
  String get scanHint =>
      'আপনার অন্য ডিভাইসে \"Add another device\" বেছে নিন, তারপর ক্যামেরা কোডের দিকে ধরুন।';

  @override
  String get typeTheJoinCode => 'জয়েন কোড টাইপ করুন';

  @override
  String get cancel => 'বাতিল';

  @override
  String get join => 'যোগ দিন';

  @override
  String get chat => 'চ্যাট';

  @override
  String get work => 'কাজ';

  @override
  String get devices => 'ডিভাইস';

  @override
  String get more => 'আরও';

  @override
  String get showJoinCode => 'জয়েন কোড দেখান';

  @override
  String get joinAnotherFlock => 'অন্য ফ্লকে যোগ দিন';

  @override
  String get joinAnotherFlockQuestion => 'অন্য ফ্লকে যোগ দেবেন?';

  @override
  String leavesFlock(String noun) {
    String _temp0 = intl.Intl.selectLogic(noun, {
      'phone': 'ফোনটি',
      'computer': 'কম্পিউটারটি',
      'other': 'ডিভাইসটি',
    });
    return 'এই $_temp0 আগে তার বর্তমান ফ্লক ছেড়ে দেবে। আপনার চ্যাট আর মডেল এখানেই থাকবে।';
  }

  @override
  String get stay => 'থাকুন';

  @override
  String get leave => 'ছেড়ে দিন';
}
