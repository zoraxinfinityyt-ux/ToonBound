import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// A user-presentable failure. Everything thrown from repositories is mapped
/// to this so screens never show raw exception dumps.
class AppException implements Exception {
  const AppException(this.message, {this.kind = AppErrorKind.unknown, this.cause});

  final String message;
  final AppErrorKind kind;
  final Object? cause;

  bool get isOffline => kind == AppErrorKind.network;

  @override
  String toString() => message;

  static AppException from(Object error) {
    if (error is AppException) return error;
    if (error is AuthException) {
      return AppException(_authMessage(error), kind: AppErrorKind.auth, cause: error);
    }
    if (error is PostgrestException) {
      return AppException(_postgrestMessage(error), kind: AppErrorKind.server, cause: error);
    }
    if (error is StorageException) {
      return AppException('Upload failed: ${error.message}', kind: AppErrorKind.server, cause: error);
    }
    if (error is TimeoutException) {
      return AppException('The request timed out. Check your connection and try again.',
          kind: AppErrorKind.network, cause: error);
    }
    if (error is http.ClientException || error.toString().contains('SocketException') ||
        error.toString().contains('Failed host lookup') || error.toString().contains('XMLHttpRequest')) {
      return AppException("Check your connection and try again — we'll pick up where you left off.",
          kind: AppErrorKind.network, cause: error);
    }
    debugPrint('Unexpected error: ${error.runtimeType}: $error');
    return AppException('Something went wrong. Please try again.', cause: error);
  }

  static String _authMessage(AuthException e) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login')) return 'Incorrect email or password.';
    if (m.contains('already registered') || m.contains('already been registered')) {
      return 'An account with this email already exists.';
    }
    if (m.contains('email not confirmed')) return 'Please confirm your email first — check your inbox.';
    if (m.contains('password should be')) return e.message;
    if (m.contains('rate limit')) return 'Too many attempts. Please wait a minute and try again.';
    return e.message;
  }

  static String _postgrestMessage(PostgrestException e) {
    if (e.code == '23505') {
      if (e.message.contains('username')) return 'That username is already taken.';
      if (e.message.contains('reports')) return "You've already reported this.";
      if (e.message.contains('reviews')) return "You've already reviewed this manga — edit your existing review instead.";
      return 'That already exists.';
    }
    if (e.code == 'P0403' || e.message.contains('SUSPENDED')) {
      return 'Your account is suspended from posting. Contact support if you think this is a mistake.';
    }
    if (e.code == 'P0429' || e.message.contains('RATE_LIMITED')) {
      return 'You are posting too quickly. Please wait a moment.';
    }
    if (e.code == '23514') return 'Some fields are invalid. Please check your input.';
    if (e.code == '42501') return "You don't have permission to do that.";
    if (e.code == 'PGRST116') return 'This item no longer exists.';
    return 'Server error: ${e.message}';
  }
}

enum AppErrorKind { network, auth, server, notConfigured, rateLimited, notFound, unknown }

class BackendNotConfigured extends AppException {
  const BackendNotConfigured()
      : super('Community features need a Supabase backend. Add SUPABASE_URL and '
            'SUPABASE_ANON_KEY to env.json (see README).',
            kind: AppErrorKind.notConfigured);
}

class AuthRequired extends AppException {
  const AuthRequired() : super('Sign in to do that.', kind: AppErrorKind.auth);
}
