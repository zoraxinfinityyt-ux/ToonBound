import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/env.dart';
import '../../core/l10n.dart';
import '../../core/errors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../state/providers.dart';
import '../../widgets/primitives.dart';
import '../../widgets/states.dart';
import 'welcome_screen.dart';

class Validators {
  const Validators._();

  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final username = RegExp(r'^[a-zA-Z0-9_]{3,20}$');

  static String? email(String? v) {
    if (v == null || v.trim().isEmpty) return 'Enter your email';
    if (!_email.hasMatch(v.trim())) return 'That email looks off';
    return null;
  }

  static String? password(String? v) {
    if (v == null || v.isEmpty) return 'Enter a password';
    if (v.length < 8) return 'Use at least 8 characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) return 'Mix letters and numbers';
    return null;
  }

  static String? usernameRule(String? v) {
    if (v == null || v.isEmpty) return 'Pick a username';
    if (!username.hasMatch(v)) return '3–20 letters, numbers or underscores';
    return null;
  }
}

/// Split layout: art on the left for wide screens, form card otherwise.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.title, required this.kicker, required this.child, this.subtitle});
  final String title;
  final String kicker;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final wide = Breakpoints.isDesktop(context);
    final form = SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Space.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Kicker(kicker),
              const SizedBox(height: Space.md),
              Text(title.toUpperCase(), style: MvType.display(c.ink, size: 44)),
              if (subtitle != null) ...[
                const SizedBox(height: Space.sm),
                Text(subtitle!, style: context.text.bodyMedium?.copyWith(color: c.inkMuted)),
              ],
              const SizedBox(height: Space.xl),
              if (!Env.hasBackend) ...[
                const _BackendMissing(),
                const SizedBox(height: Space.lg),
              ],
              child,
            ]),
          ),
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(leading: const BackOrHome(), backgroundColor: Colors.transparent),
      extendBodyBehindAppBar: wide,
      body: wide
          ? Row(children: [const Expanded(child: CoverCollage()), Expanded(child: form)])
          : form,
    );
  }
}

class _BackendMissing extends StatelessWidget {
  const _BackendMissing();

  @override
  Widget build(BuildContext context) => Panel(
        borderColor: context.mv.gold,
        child: Text(
          'Accounts are disabled: this build has no SUPABASE_URL / SUPABASE_ANON_KEY. '
          'Run with --dart-define-from-file=env.json (see README).',
          style: context.text.bodySmall?.copyWith(color: context.mv.ink),
        ),
      );
}

class FormErrorBanner extends StatelessWidget {
  const FormErrorBanner(this.message, {super.key});
  final String? message;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return AnimatedSize(
      duration: Motion.base,
      child: message == null
          ? const SizedBox(width: double.infinity)
          : Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: Space.lg),
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(
                color: c.danger.withValues(alpha: 0.1),
                borderRadius: Radii.r6,
                border: Border.all(color: c.danger.withValues(alpha: 0.5)),
              ),
              child: Row(children: [
                Icon(Icons.error_outline, color: c.danger, size: 18),
                const SizedBox(width: 10),
                Expanded(child: Text(message!, style: context.text.bodySmall?.copyWith(color: c.ink))),
              ]),
            ),
    );
  }
}

class BusyButton extends StatelessWidget {
  const BusyButton({super.key, required this.label, required this.busy, required this.onPressed});
  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: busy ? null : onPressed,
          child: busy
              ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: context.mv.ink))
              : Text(label),
        ),
      );
}

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.controller, this.label = 'Password', this.validator, this.onSubmitted, this.autofill});
  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofill;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: widget.controller,
        obscureText: _obscure,
        validator: widget.validator,
        autofillHints: widget.autofill,
        onFieldSubmitted: widget.onSubmitted,
        decoration: InputDecoration(
          labelText: widget.label,
          prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(
            tooltip: _obscure ? 'Show password' : 'Hide password',
            icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
        ),
      );
}

// -----------------------------------------------------------------------------

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.from});
  final String? from;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepoProvider).signIn(email: _email.text, password: _password.text);
      await ref.read(welcomeSeenProvider.notifier).markSeen();
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return AuthScaffold(
      kicker: 'おかえり · Welcome back',
      title: tr.logIn,
      subtitle: 'Pick up where your library left off.',
      child: AutofillGroup(
        child: Form(
          key: _form,
          child: Column(children: [
            FormErrorBanner(_error),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              validator: Validators.email,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: tr.email, prefixIcon: const Icon(Icons.alternate_email)),
            ),
            const SizedBox(height: Space.md),
            PasswordField(
              controller: _password,
              autofill: const [AutofillHints.password],
              validator: (v) => (v == null || v.isEmpty) ? 'Enter your password' : null,
              onSubmitted: (_) => _submit(),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => context.push('/auth/forgot'), child: Text(tr.forgotPassword)),
            ),
            const SizedBox(height: Space.sm),
            BusyButton(label: tr.logIn, busy: _busy, onPressed: Env.hasBackend ? _submit : null),
            const SizedBox(height: Space.lg),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(tr.newHere, style: context.text.bodyMedium?.copyWith(color: c.inkMuted)),
              TextButton(onPressed: () => context.pushReplacement('/auth/signup'), child: Text(tr.createAccount)),
            ]),
          ]),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

enum _NameCheck { idle, checking, available, taken }

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _sent = false;
  bool _agreed = false;
  bool _showAgreeError = false;
  Timer? _debounce;
  _NameCheck _name = _NameCheck.idle;

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [_username, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  void _checkName(String v) {
    _debounce?.cancel();
    if (Validators.usernameRule(v) != null || !Env.hasBackend) {
      setState(() => _name = _NameCheck.idle);
      return;
    }
    setState(() => _name = _NameCheck.checking);
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final ok = await ref.read(authRepoProvider).usernameAvailable(v);
        if (mounted && _username.text == v) setState(() => _name = ok ? _NameCheck.available : _NameCheck.taken);
      } catch (_) {
        if (mounted) setState(() => _name = _NameCheck.idle);
      }
    });
  }

  Future<void> _submit() async {
    final valid = _form.currentState!.validate();
    setState(() => _showAgreeError = !_agreed);
    if (!valid || !_agreed) return;
    if (_name == _NameCheck.taken) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await ref.read(authRepoProvider).signUp(
            email: _email.text,
            password: _password.text,
            username: _username.text.trim(),
            acceptedTerms: _agreed,
          );
      await ref.read(welcomeSeenProvider.notifier).markSeen();
      if (res.needsEmailConfirmation && mounted) setState(() => _sent = true);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    if (_sent) {
      return AuthScaffold(
        kicker: '確認 · Confirm',
        title: 'Check your inbox',
        subtitle: 'We sent a confirmation link to ${_email.text.trim()}. Open it on this device to finish creating your account.',
        child: Column(children: [
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(onPressed: () => context.pushReplacement('/auth/login'), child: Text(tr.backToLogin)),
          ),
        ]),
      );
    }
    final nameSuffix = switch (_name) {
      _NameCheck.checking => const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))),
      _NameCheck.available => Icon(Icons.check_circle, color: c.success),
      _NameCheck.taken => Icon(Icons.cancel, color: c.danger),
      _NameCheck.idle => null,
    };
    return AuthScaffold(
      kicker: 'はじめまして · Join',
      title: tr.createAccount,
      subtitle: 'Your library, your ratings, your manga identity.',
      child: AutofillGroup(
        child: Form(
          key: _form,
          child: Column(children: [
            FormErrorBanner(_error),
            TextFormField(
              controller: _username,
              autofillHints: const [AutofillHints.newUsername],
              onChanged: _checkName,
              validator: (v) => Validators.usernameRule(v) ?? (_name == _NameCheck.taken ? 'That username is taken' : null),
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: tr.username,
                prefixIcon: const Icon(Icons.alternate_email),
                suffixIcon: nameSuffix,
                helperText: _name == _NameCheck.taken ? null : 'Shown on your profile as @username',
                errorText: _name == _NameCheck.taken ? 'That username is taken' : null,
              ),
            ),
            const SizedBox(height: Space.md),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              validator: Validators.email,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: tr.email, prefixIcon: const Icon(Icons.mail_outline)),
            ),
            const SizedBox(height: Space.md),
            PasswordField(controller: _password, validator: Validators.password, autofill: const [AutofillHints.newPassword]),
            const SizedBox(height: Space.md),
            PasswordField(
              controller: _confirm,
              label: 'Confirm password',
              validator: (v) => v != _password.text ? "Passwords don't match" : null,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: Space.md),
            _TermsCheckbox(
              value: _agreed,
              showError: _showAgreeError && !_agreed,
              onChanged: (v) => setState(() {
                _agreed = v;
                if (v) _showAgreeError = false;
              }),
            ),
            const SizedBox(height: Space.lg),
            BusyButton(label: tr.createAccount, busy: _busy, onPressed: Env.hasBackend ? _submit : null),
            const SizedBox(height: Space.lg),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(tr.alreadyMember, style: context.text.bodyMedium?.copyWith(color: c.inkMuted)),
              TextButton(onPressed: () => context.pushReplacement('/auth/login'), child: Text(tr.logIn)),
            ]),
          ]),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepoProvider).sendPasswordReset(_email.text);
      if (mounted) setState(() => _sent = true);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      kicker: '再設定 · Reset',
      title: _sent ? 'Link sent' : 'Forgot password',
      subtitle: _sent
          ? 'If an account exists for ${_email.text.trim()}, a reset link is on its way. Open it to choose a new password.'
          : "Enter your account email and we'll send you a reset link.",
      child: _sent
          ? SizedBox(
              width: double.infinity,
              child: OutlinedButton(onPressed: () => context.pop(), child: Text(tr.backToLogin)),
            )
          : Form(
              key: _form,
              child: Column(children: [
                FormErrorBanner(_error),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  validator: Validators.email,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(labelText: tr.email, prefixIcon: const Icon(Icons.mail_outline)),
                ),
                const SizedBox(height: Space.xl),
                BusyButton(label: 'Send reset link', busy: _busy, onPressed: Env.hasBackend ? _submit : null),
              ]),
            ),
    );
  }
}

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepoProvider).updatePassword(_password.text);
      ref.read(sessionProvider.notifier).finishRecovery();
      if (mounted) {
        showSnack(context, 'Password updated');
        context.go('/');
      }
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.watch(sessionProvider.select((s) => s.user != null));
    return AuthScaffold(
      kicker: '新しい · New password',
      title: 'Set a new password',
      subtitle: signedIn ? 'Choose something you haven’t used before.' : 'Open the reset link from your email to continue.',
      child: Form(
        key: _form,
        child: Column(children: [
          FormErrorBanner(_error),
          PasswordField(controller: _password, label: 'New password', validator: Validators.password),
          const SizedBox(height: Space.md),
          PasswordField(
            controller: _confirm,
            label: 'Confirm new password',
            validator: (v) => v != _password.text ? "Passwords don't match" : null,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: Space.xl),
          BusyButton(label: 'Update password', busy: _busy, onPressed: signedIn ? _submit : null),
        ]),
      ),
    );
  }
}

/// "I agree to the Terms and Privacy Policy" — required to create an account.
class _TermsCheckbox extends StatelessWidget {
  const _TermsCheckbox({required this.value, required this.onChanged, this.showError = false});
  final bool value;
  final bool showError;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final link = context.text.bodySmall?.copyWith(color: c.accent, fontWeight: FontWeight.w700);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Checkbox(
          value: value,
          onChanged: (v) => onChanged(v ?? false),
          activeColor: c.accent,
          side: BorderSide(color: showError ? c.danger : c.inkMuted, width: 1.5),
        ),
        Expanded(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(tr.agreeTermsPrefix, style: context.text.bodySmall?.copyWith(color: c.ink)),
            InkWell(onTap: () => context.push('/legal/terms'), child: Text(tr.termsOfService, style: link)),
            Text(tr.agreeTermsAnd, style: context.text.bodySmall?.copyWith(color: c.ink)),
            InkWell(onTap: () => context.push('/legal/privacy'), child: Text(tr.privacyPolicy, style: link)),
            if (tr.agreeTermsSuffix.isNotEmpty) Text(tr.agreeTermsSuffix, style: context.text.bodySmall?.copyWith(color: c.ink)),
          ]),
        ),
      ]),
      if (showError)
        Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Text(tr.acceptTermsError, style: context.text.bodySmall?.copyWith(color: c.danger)),
        ),
    ]);
  }
}
