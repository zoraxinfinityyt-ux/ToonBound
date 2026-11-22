import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/env.dart';
import '../../core/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../state/providers.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final mode = ref.watch(themeModeProvider);
    final session = ref.watch(sessionProvider);
    Widget header(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, Space.sm),
          child: Text(t.toUpperCase(), style: MvType.kicker(c.inkFaint)),
        );
    return Scaffold(
      appBar: AppBar(leading: const BackOrHome(), title: const Text('Settings')),
      body: MaxWidth(
        max: 720,
        child: ListView(children: [
          header('Appearance'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined), label: Text('Sumi (dark)')),
                ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined), label: Text('Washi (light)')),
                ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_outlined), label: Text('System')),
              ],
              selected: {mode},
              onSelectionChanged: (s) => ref.read(themeModeProvider.notifier).set(s.first),
            ),
          ),
          if (session.signedIn) ...[
            header('Account'),
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Edit profile'),
              subtitle: Text('@${session.profile?.username ?? ''}'),
              onTap: () => Routes.editProfile(context),
            ),
            ListTile(
              leading: const Icon(Icons.mail_outline),
              title: const Text('Email'),
              subtitle: Text(session.user?.email ?? ''),
            ),
            ListTile(
              leading: const Icon(Icons.password_rounded),
              title: const Text('Change password'),
              subtitle: const Text('We\'ll email you a secure reset link'),
              onTap: () async {
                final email = session.user?.email;
                if (email == null) return;
                try {
                  await ref.read(authRepoProvider).sendPasswordReset(email);
                  if (context.mounted) showSnack(context, 'Reset link sent to $email');
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
            ListTile(
              leading: Icon(Icons.logout_rounded, color: c.danger),
              title: Text('Sign out', style: TextStyle(color: c.danger)),
              onTap: () async {
                if (!await confirm(context, title: 'Sign out?', message: 'You can sign back in anytime.', action: 'Sign out', destructive: false)) return;
                try {
                  await ref.read(authRepoProvider).signOut();
                  if (context.mounted) context.go('/');
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
            header('Privacy & safety'),
            ListTile(
              leading: const Icon(Icons.block_rounded),
              title: const Text('Blocked readers'),
              subtitle: const Text('People whose posts you have hidden'),
              onTap: () => context.push('/settings/blocked'),
            ),
            ListTile(
              leading: Icon(Icons.delete_forever_outlined, color: c.danger),
              title: Text('Delete account', style: TextStyle(color: c.danger)),
              subtitle: const Text('Permanently remove your account and data'),
              onTap: () => context.push('/account/delete'),
            ),
          ] else if (Env.hasBackend) ...[
            header('Account'),
            ListTile(leading: const Icon(Icons.login_rounded), title: const Text('Sign in'), onTap: () => Routes.login(context)),
            ListTile(leading: const Icon(Icons.person_add_alt), title: const Text('Create account'), onTap: () => Routes.signup(context)),
          ],
          header('Data'),
          ListTile(
            leading: const Icon(Icons.history_toggle_off_rounded),
            title: const Text('Clear search history'),
            onTap: () async {
              await ref.read(recentSearchesProvider.notifier).clear();
              if (context.mounted) showSnack(context, 'Search history cleared');
            },
          ),
          header('About'),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('ToonBound'),
            subtitle: const Text('Manga discovery, collections, reviews and community. ToonBound does not host or display manga chapters.'),
          ),
          ListTile(
            leading: const Icon(Icons.dataset_outlined),
            title: const Text('Metadata source'),
            subtitle: const Text('Titles, covers and details are provided by the AniList public API.'),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Terms of Service'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/legal/terms'),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy Policy'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/legal/privacy'),
          ),
          ListTile(
            leading: Icon(Env.hasBackend ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, color: Env.hasBackend ? c.success : c.gold),
            title: const Text('Community backend'),
            subtitle: Text(Env.hasBackend ? 'Connected to Supabase' : 'Not configured — browse-only mode'),
          ),
          const SizedBox(height: Space.xxl),
        ]),
      ),
    );
  }
}
