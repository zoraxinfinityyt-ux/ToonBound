import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/android_app_link.dart';
import '../../core/env.dart';
import '../../core/l10n.dart';
import '../../core/routes.dart';
import '../../core/support_link.dart';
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
    final l = context.l10n;
    final locale = ref.watch(localeProvider);
    Widget header(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, Space.sm),
          child: Text(t.toUpperCase(), style: MvType.kicker(c.inkFaint)),
        );
    return Scaffold(
      appBar: AppBar(leading: const BackOrHome(), title: Text(l.settingsTitle)),
      body: MaxWidth(
        max: 720,
        child: ListView(children: [
          header(l.settingsAppearance),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment(value: ThemeMode.dark, icon: const Icon(Icons.dark_mode_outlined), label: Text(l.themeDark)),
                ButtonSegment(value: ThemeMode.light, icon: const Icon(Icons.light_mode_outlined), label: Text(l.themeLight)),
                ButtonSegment(value: ThemeMode.system, icon: const Icon(Icons.brightness_auto_outlined), label: Text(l.themeSystem)),
              ],
              selected: {mode},
              onSelectionChanged: (s) => ref.read(themeModeProvider.notifier).set(s.first),
            ),
          ),
          header(l.settingsLanguage),
          RadioGroup<String>(
            groupValue: locale?.languageCode ?? '',
            onChanged: (v) => ref.read(localeProvider.notifier).set(v == null || v.isEmpty ? null : v),
            child: Column(children: [
              for (final (code, name) in appLanguages)
                RadioListTile<String>(
                  value: code ?? '',
                  title: Text(code == null ? l.languageSystem : name),
                ),
            ]),
          ),
          if (session.signedIn) ...[
            header(l.settingsAccount),
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(l.editProfile),
              subtitle: Text('@${session.profile?.username ?? ''}'),
              onTap: () => Routes.editProfile(context),
            ),
            ListTile(
              leading: const Icon(Icons.mail_outline),
              title: Text(l.email),
              subtitle: Text(session.user?.email ?? ''),
            ),
            ListTile(
              leading: const Icon(Icons.password_rounded),
              title: Text(l.changePassword),
              subtitle: Text(l.changePasswordHint),
              onTap: () async {
                final email = session.user?.email;
                if (email == null) return;
                try {
                  await ref.read(authRepoProvider).sendPasswordReset(email);
                  if (context.mounted) showSnack(context, l.resetLinkSent(email));
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
            ListTile(
              leading: Icon(Icons.logout_rounded, color: c.danger),
              title: Text(l.signOut, style: TextStyle(color: c.danger)),
              onTap: () async {
                if (!await confirm(context, title: l.signOutConfirmTitle, message: l.signOutConfirmBody, action: l.signOut, destructive: false)) return;
                try {
                  await ref.read(authRepoProvider).signOut();
                  if (context.mounted) context.go('/');
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
            if (ref.watch(myProfileProvider)?.isModerator ?? false) ...[
              header(l.settingsModeration),
              ListTile(
                leading: const Icon(Icons.shield_outlined),
                title: Text(l.moderationQueue),
                subtitle: Text(l.moderationQueueHint),
                onTap: () => context.push('/moderation'),
              ),
            ],
            header(l.settingsPrivacy),
            ListTile(
              leading: const Icon(Icons.block_rounded),
              title: Text(l.blockedReaders),
              subtitle: Text(l.blockedReadersHint),
              onTap: () => context.push('/settings/blocked'),
            ),
            ListTile(
              leading: Icon(Icons.delete_forever_outlined, color: c.danger),
              title: Text(l.deleteAccount, style: TextStyle(color: c.danger)),
              subtitle: Text(l.deleteAccountHint),
              onTap: () => context.push('/account/delete'),
            ),
          ] else if (Env.hasBackend) ...[
            header(l.settingsAccount),
            ListTile(leading: const Icon(Icons.login_rounded), title: Text(l.logIn), onTap: () => Routes.login(context)),
            ListTile(leading: const Icon(Icons.person_add_alt), title: Text(l.createAccount), onTap: () => Routes.signup(context)),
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
          header(l.settingsAbout),
          if (showSupportLink)
            ListTile(
              leading: Icon(Icons.favorite_rounded, color: c.accent),
              title: Text(l.supportToonBound),
              subtitle: Text(l.supportToonBoundHint),
              trailing: const Icon(Icons.open_in_new_rounded, size: 18),
              onTap: openSupportPage,
            ),
          if (showAndroidAppLink)
            ListTile(
              leading: Icon(Icons.android_rounded, color: c.accent),
              title: Text(l.getAndroidApp),
              subtitle: Text(l.getAndroidAppHint),
              trailing: const Icon(Icons.open_in_new_rounded, size: 18),
              onTap: openAndroidDownloadPage,
            ),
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
            title: Text(l.termsOfService),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/legal/terms'),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(l.privacyPolicy),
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
