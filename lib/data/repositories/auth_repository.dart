import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/backend.dart';
import '../../core/env.dart';
import '../../core/errors.dart';

class SignUpResult {
  const SignUpResult({required this.needsEmailConfirmation});
  final bool needsEmailConfirmation;
}

class AuthRepository {
  Stream<AuthState> get changes => sb.auth.onAuthStateChange;

  Future<bool> usernameAvailable(String username) => guard(() async {
        final res = await sb.rpc('username_available', params: {'name': username});
        return res == true;
      });

  Future<SignUpResult> signUp({required String email, required String password, required String username, bool acceptedTerms = false}) =>
      guard(() async {
        if (!await usernameAvailable(username)) {
          throw const AppException('That username is already taken.', kind: AppErrorKind.auth);
        }
        final res = await sb.auth.signUp(
          email: email.trim(),
          password: password,
          data: {'username': username, 'display_name': username, 'accepted_terms': acceptedTerms},
          emailRedirectTo: Env.authRedirect,
        );
        // Supabase returns a user with no identities when the email already exists.
        if (res.user != null && (res.user!.identities?.isEmpty ?? false)) {
          throw const AppException('An account with this email already exists.', kind: AppErrorKind.auth);
        }
        return SignUpResult(needsEmailConfirmation: res.session == null);
      });

  Future<void> signIn({required String email, required String password}) =>
      guard(() => sb.auth.signInWithPassword(email: email.trim(), password: password));

  Future<void> signOut() => guard(() => sb.auth.signOut());

  Future<void> sendPasswordReset(String email) =>
      guard(() => sb.auth.resetPasswordForEmail(email.trim(), redirectTo: Env.authRedirect));

  Future<void> updatePassword(String password) =>
      guard(() => sb.auth.updateUser(UserAttributes(password: password)));
}
