import 'package:supabase_flutter/supabase_flutter.dart';

import 'env.dart';
import 'errors.dart';

/// Access to the Supabase client. Throws [BackendNotConfigured] when the app
/// was built without credentials so callers surface a clear message.
SupabaseClient get sb {
  if (!Env.hasBackend) throw const BackendNotConfigured();
  return Supabase.instance.client;
}

String? get currentUid => Env.hasBackend ? Supabase.instance.client.auth.currentUser?.id : null;

String requireUid() {
  final id = currentUid;
  if (id == null) throw const AuthRequired();
  return id;
}

/// Runs [body] and maps any failure to an [AppException].
Future<T> guard<T>(Future<T> Function() body) async {
  try {
    return await body();
  } catch (e) {
    throw AppException.from(e);
  }
}
