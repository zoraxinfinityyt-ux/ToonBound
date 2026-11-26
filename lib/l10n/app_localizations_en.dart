// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get navHome => 'Home';

  @override
  String get navDiscover => 'Discover';

  @override
  String get navLibrary => 'Library';

  @override
  String get navCommunity => 'Community';

  @override
  String get navProfile => 'Profile';

  @override
  String get statusReading => 'Reading';

  @override
  String get statusWantToRead => 'Want to Read';

  @override
  String get statusCompleted => 'Completed';

  @override
  String get statusDropped => 'Dropped';

  @override
  String get addToLibrary => 'Add to Library';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get themeDark => 'Sumi (dark)';

  @override
  String get themeLight => 'Washi (light)';

  @override
  String get themeSystem => 'System';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get languageSystem => 'System default';

  @override
  String get settingsAccount => 'Account';

  @override
  String get editProfile => 'Edit profile';

  @override
  String get email => 'Email';

  @override
  String get changePassword => 'Change password';

  @override
  String get changePasswordHint => 'We\'ll email you a secure reset link';

  @override
  String resetLinkSent(String email) {
    return 'Reset link sent to $email';
  }

  @override
  String get settingsModeration => 'Moderation';

  @override
  String get moderationQueue => 'Moderation queue';

  @override
  String get moderationQueueHint => 'Review reported posts and profiles';

  @override
  String get settingsPrivacy => 'Privacy & safety';

  @override
  String get blockedReaders => 'Blocked readers';

  @override
  String get blockedReadersHint => 'People whose posts you have hidden';

  @override
  String get deleteAccount => 'Delete account';

  @override
  String get deleteAccountHint => 'Permanently remove your account and data';

  @override
  String get settingsAbout => 'About';

  @override
  String get termsOfService => 'Terms of Service';

  @override
  String get privacyPolicy => 'Privacy Policy';

  @override
  String get signOut => 'Sign out';

  @override
  String get signOutConfirmTitle => 'Sign out?';

  @override
  String get signOutConfirmBody => 'You can sign back in anytime.';

  @override
  String get logIn => 'Log in';

  @override
  String get signUp => 'Sign up';

  @override
  String get createAccount => 'Create an account';

  @override
  String get password => 'Password';

  @override
  String get username => 'Username';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get newHere => 'New to ToonBound?';

  @override
  String get alreadyMember => 'Already a member?';

  @override
  String get backToLogin => 'Back to log in';

  @override
  String get agreeTermsPrefix => 'I agree to the ';

  @override
  String get agreeTermsAnd => ' and ';

  @override
  String get agreeTermsSuffix => '';

  @override
  String get acceptTermsError => 'Please accept the terms to create an account';

  @override
  String get tryAgain => 'Try again';

  @override
  String get retry => 'Retry';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get offlineTitle => 'You\'re offline';

  @override
  String get somethingWentWrong => 'Something went wrong';

  @override
  String get notFound => 'Not found';

  @override
  String get seeAll => 'See all';

  @override
  String get badgeTierBronze => 'Bronze';

  @override
  String get badgeTierSilver => 'Silver';

  @override
  String get badgeTierGold => 'Gold';

  @override
  String get badgeTierInk => 'Ink';

  @override
  String get badgeLocked => 'Locked';

  @override
  String get getAndroidApp => 'Get the Android app';

  @override
  String get getAndroidAppHint => 'Install ToonBound on your phone';

  @override
  String get supportToonBound => 'Support ToonBound';

  @override
  String get supportToonBoundHint =>
      'Tip the developer and help keep ToonBound free and ad-free';

  @override
  String get statusWatching => 'Watching';

  @override
  String get statusWantToWatch => 'Want to Watch';

  @override
  String get statusCompletedWatching => 'Completed';

  @override
  String get mediaManga => 'Manga';

  @override
  String get mediaAnime => 'Anime';
}
