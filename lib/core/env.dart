import 'package:flutter/foundation.dart';

/// Build-time configuration. Supply values with
/// `flutter run --dart-define-from-file=env.json` (see env.example.json).
///
/// Only the Supabase *publishable/anon* key belongs here — it is designed to be
/// public and every table is protected by Row Level Security. Never put the
/// service-role key in the client.
class Env {
  const Env._();

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const _mobileRedirect = String.fromEnvironment(
    'AUTH_REDIRECT_URL',
    defaultValue: 'io.mangaverse.app://auth-callback',
  );

  /// Optional: where the web build is hosted, used for share links from mobile.
  static const publicWebUrl = String.fromEnvironment('PUBLIC_WEB_URL');

  static bool get hasBackend => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Where Supabase sends users back after email confirmation / password reset.
  static String get authRedirect => kIsWeb ? Uri.base.origin : _mobileRedirect;

  static const anilistEndpoint = 'https://graphql.anilist.co';
}
