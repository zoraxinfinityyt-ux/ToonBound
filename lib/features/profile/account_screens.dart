import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/env.dart';
import '../../core/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../state/providers.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/states.dart';

/// Settings → Blocked readers.
class BlockedUsersScreen extends ConsumerWidget {
  const BlockedUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(blockedUsersProvider);
    return Scaffold(
      appBar: AppBar(leading: const BackOrHome(), title: const Text('Blocked readers')),
      body: list.when(
        loading: () => const ListSkeleton(count: 4, height: 56),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(blockedUsersProvider)),
        data: (items) => items.isEmpty
            ? const EmptyState(
                glyph: '静',
                title: 'No one blocked',
                message: "Readers you block won't appear in your feeds and can't notify you. Block someone from the ⋯ menu on their posts or profile.",
              )
            : MaxWidth(
                max: 720,
                child: ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => Divider(height: 1, color: context.mv.line),
                  itemBuilder: (_, i) {
                    final p = items[i];
                    return ListTile(
                      leading: Avatar(profile: p),
                      title: Text(p.name),
                      subtitle: Text('@${p.username}'),
                      onTap: () => Routes.user(context, p.username),
                      trailing: OutlinedButton(onPressed: () => unblockUser(context, ref, p), child: const Text('Unblock')),
                    );
                  },
                ),
              ),
      ),
    );
  }
}

/// Account deletion. Reachable from Settings and as a public web page
/// (/account/delete) so it can be linked from the Play Store listing.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _delete(String username) async {
    setState(() => _busy = true);
    try {
      await ref.read(profileRepoProvider).deleteAccount();
      if (!mounted) return;
      context.go('/');
      showSnack(context, 'Your account and data have been deleted.');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final session = ref.watch(sessionProvider);
    final profile = session.profile;
    const deleted = [
      'Your profile, avatar, bio and favourites',
      'Your library, ratings and reviews',
      'Your discussions and replies',
      'Your likes, follows, blocks and notifications',
      'Reports you filed',
    ];
    return Scaffold(
      appBar: AppBar(leading: const BackOrHome(), title: const Text('Delete account')),
      body: ListView(padding: const EdgeInsets.all(Space.gutter), children: [
        MaxWidth(
          max: 620,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Kicker('Account', jp: '退会'),
            const SizedBox(height: Space.sm),
            Text('DELETE YOUR TOONBOUND ACCOUNT', style: MvType.display(c.ink, size: 30)),
            const SizedBox(height: Space.md),
            Text(
              'This permanently deletes your account and everything linked to it. '
              "It can't be undone, and we can't restore it later.",
              style: context.text.bodyMedium?.copyWith(color: c.inkMuted),
            ),
            const SizedBox(height: Space.lg),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('What gets deleted', style: context.text.titleSmall),
                const SizedBox(height: Space.sm),
                for (final d in deleted)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.remove_circle_outline, size: 16, color: c.danger),
                      const SizedBox(width: 8),
                      Expanded(child: Text(d, style: context.text.bodySmall?.copyWith(color: c.ink))),
                    ]),
                  ),
                const SizedBox(height: Space.sm),
                Text(
                  'Likes and replies you left on other people\'s posts are removed too, and their counts update. '
                  'Manga information from AniList is not personal data and is not affected.',
                  style: context.text.bodySmall,
                ),
              ]),
            ),
            const SizedBox(height: Space.xl),
            if (!Env.hasBackend)
              const Text('Accounts are not enabled in this build.')
            else if (!session.signedIn || profile == null)
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Sign in to the account you want to delete.', style: context.text.bodyMedium),
                const SizedBox(height: Space.md),
                FilledButton(
                  onPressed: () => context.push('/auth/login?from=${Uri.encodeComponent('/account/delete')}'),
                  child: const Text('Sign in to continue'),
                ),
              ])
            else ...[
              Text.rich(TextSpan(style: context.text.bodyMedium, children: [
                const TextSpan(text: 'To confirm, type your username '),
                TextSpan(text: profile.username, style: const TextStyle(fontWeight: FontWeight.w800)),
                const TextSpan(text: ' below.'),
              ])),
              const SizedBox(height: Space.md),
              TextField(
                controller: _confirm,
                autocorrect: false,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(prefixText: '@', hintText: 'username'),
              ),
              const SizedBox(height: Space.lg),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
                onPressed: _busy || _confirm.text.trim().toLowerCase() != profile.username.toLowerCase()
                    ? null
                    : () => _delete(profile.username),
                child: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Permanently delete my account'),
              ),
            ],
          ]),
        ),
      ]),
    );
  }
}
