// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get navHome => 'ホーム';

  @override
  String get navDiscover => 'さがす';

  @override
  String get navLibrary => '本棚';

  @override
  String get navCommunity => 'コミュニティ';

  @override
  String get navProfile => 'プロフィール';

  @override
  String get statusReading => '読んでいる';

  @override
  String get statusWantToRead => '読みたい';

  @override
  String get statusCompleted => '読了';

  @override
  String get statusDropped => '中断';

  @override
  String get addToLibrary => '本棚に追加';

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsAppearance => '外観';

  @override
  String get themeDark => 'ダーク';

  @override
  String get themeLight => 'ライト';

  @override
  String get themeSystem => 'システム';

  @override
  String get settingsLanguage => '言語';

  @override
  String get languageSystem => 'システムの設定';

  @override
  String get settingsAccount => 'アカウント';

  @override
  String get editProfile => 'プロフィールを編集';

  @override
  String get email => 'メールアドレス';

  @override
  String get changePassword => 'パスワードを変更';

  @override
  String get changePasswordHint => '安全なリセット用リンクをメールでお送りします';

  @override
  String resetLinkSent(String email) {
    return '$email にリセット用リンクを送信しました';
  }

  @override
  String get settingsModeration => 'モデレーション';

  @override
  String get moderationQueue => 'モデレーションキュー';

  @override
  String get moderationQueueHint => '通報された投稿とプロフィールを確認';

  @override
  String get settingsPrivacy => 'プライバシーと安全';

  @override
  String get blockedReaders => 'ブロックした読者';

  @override
  String get blockedReadersHint => '投稿を非表示にしたユーザー';

  @override
  String get deleteAccount => 'アカウントを削除';

  @override
  String get deleteAccountHint => 'アカウントとデータを完全に削除します';

  @override
  String get settingsAbout => 'このアプリについて';

  @override
  String get termsOfService => '利用規約';

  @override
  String get privacyPolicy => 'プライバシーポリシー';

  @override
  String get signOut => 'ログアウト';

  @override
  String get signOutConfirmTitle => 'ログアウトしますか？';

  @override
  String get signOutConfirmBody => 'いつでも再ログインできます。';

  @override
  String get logIn => 'ログイン';

  @override
  String get signUp => '新規登録';

  @override
  String get createAccount => 'アカウントを作成';

  @override
  String get password => 'パスワード';

  @override
  String get username => 'ユーザー名';

  @override
  String get forgotPassword => 'パスワードをお忘れですか？';

  @override
  String get newHere => 'ToonBoundは初めてですか？';

  @override
  String get alreadyMember => 'すでにアカウントをお持ちですか？';

  @override
  String get backToLogin => 'ログインに戻る';

  @override
  String get agreeTermsPrefix => '以下に同意します：';

  @override
  String get agreeTermsAnd => '・';

  @override
  String get agreeTermsSuffix => '';

  @override
  String get acceptTermsError => 'アカウントを作成するには規約に同意してください';

  @override
  String get tryAgain => 'もう一度試す';

  @override
  String get retry => '再試行';

  @override
  String get cancel => 'キャンセル';

  @override
  String get save => '保存';

  @override
  String get offlineTitle => 'オフラインです';

  @override
  String get somethingWentWrong => '問題が発生しました';

  @override
  String get notFound => '見つかりません';

  @override
  String get seeAll => 'すべて見る';

  @override
  String get badgeTierBronze => 'ブロンズ';

  @override
  String get badgeTierSilver => 'シルバー';

  @override
  String get badgeTierGold => 'ゴールド';

  @override
  String get badgeTierInk => '墨';

  @override
  String get badgeLocked => '未獲得';

  @override
  String get getAndroidApp => 'Androidアプリを入手';

  @override
  String get getAndroidAppHint => 'スマホにToonBoundをインストール';

  @override
  String get supportToonBound => 'ToonBoundを応援する';

  @override
  String get supportToonBoundHint => '開発者にチップを送って、ToonBoundを無料・広告なしに保つ手助けを';

  @override
  String get statusWatching => '視聴中';

  @override
  String get statusWantToWatch => '見たい';

  @override
  String get statusCompletedWatching => '視聴完了';

  @override
  String get mediaManga => 'マンガ';

  @override
  String get mediaAnime => 'アニメ';
}
