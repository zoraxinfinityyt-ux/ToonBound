import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/env.dart';
import '../../core/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/anilist/manga_query.dart';
import '../../data/models/social.dart';
import '../../data/repositories/community_repository.dart';
import '../../state/providers.dart';
import 'badges.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';
import '../community/community_screen.dart';
import '../library/library_screen.dart';
import '../reviews/review_screens.dart';
import '../shelves/shelves_screens.dart';
import '../fan_art/fan_art_widgets.dart';
import '../messages/messages_screens.dart';

class MyProfileScreen extends ConsumerWidget {
  const MyProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    if (!s.signedIn) {
      return Scaffold(
        appBar: AppBar(actions: [
          IconButton(tooltip: 'Settings', onPressed: () => Routes.settings(context), icon: const Icon(Icons.settings_outlined)),
        ]),
        body: EmptyState(
          glyph: '我',
          title: 'Your manga identity',
          message: Env.hasBackend
              ? 'Create a profile to show off your favorites, stats, reviews and discussions.'
              : 'Profiles need the Supabase backend. Configure env.json to enable accounts.',
          actionLabel: Env.hasBackend ? 'Sign in' : null,
          onAction: Env.hasBackend ? () => Routes.login(context) : null,
        ),
      );
    }
    if (s.profile == null) {
      return Scaffold(
        body: s.profileError != null
            ? ErrorState(error: s.profileError!, onRetry: () => ref.read(sessionProvider.notifier).reloadProfile())
            : const ListSkeleton(),
      );
    }
    return ProfileView(profile: s.profile!, isMe: true);
  }
}

class UserProfileScreen extends ConsumerWidget {
  const UserProfileScreen({super.key, required this.username});
  final String username;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(myProfileProvider);
    if (me != null && me.username.toLowerCase() == username.toLowerCase()) {
      return ProfileView(profile: me, isMe: true, standalone: true);
    }
    return ref.watch(profileByUsernameProvider(username)).when(
          loading: () => Scaffold(appBar: AppBar(leading: const BackOrHome()), body: const ListSkeleton()),
          error: (e, _) => Scaffold(appBar: AppBar(leading: const BackOrHome()), body: ErrorState(error: e, onRetry: () => ref.invalidate(profileByUsernameProvider(username)))),
          data: (p) => ProfileView(profile: p, isMe: false, standalone: true),
        );
  }
}

class ProfileView extends ConsumerStatefulWidget {
  const ProfileView({super.key, required this.profile, required this.isMe, this.standalone = false});
  final Profile profile;
  final bool isMe;
  final bool standalone;

  @override
  ConsumerState<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends ConsumerState<ProfileView> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 5, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final p = widget.profile;
    final stats = ref.watch(profileStatsProvider(p.id));
    final blocked = !widget.isMe && ref.watch(isBlockedProvider(p.id));
    return Scaffold(
      body: NestedScrollView(
        headerSliverBuilder: (_, _) => [
          SliverAppBar(leading: widget.standalone ? const BackOrHome() : null, 
            pinned: true,
            automaticallyImplyLeading: widget.standalone,
            title: Text('@${p.username}', style: context.text.titleMedium),
            actions: [
              IconButton(
                tooltip: 'Share profile',
                onPressed: () => shareText(context, '${p.name} on ToonBound', '/u/${p.username}'),
                icon: const Icon(Icons.ios_share_rounded, size: 20),
              ),
              if (widget.isMe)
                IconButton(tooltip: 'Settings', onPressed: () => Routes.settings(context), icon: const Icon(Icons.settings_outlined))
              else
                PopupMenuButton<String>(
                  tooltip: 'More',
                  onSelected: (v) {
                    switch (v) {
                      case 'report':
                        showReportSheet(context, ref, ReportTarget.profile, p.id);
                      case 'block':
                        blockUser(context, ref, p);
                      case 'unblock':
                        unblockUser(context, ref, p);
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'report', child: Text('Report profile')),
                    if (blocked)
                      PopupMenuItem(value: 'unblock', child: Text('Unblock @${p.username}'))
                    else
                      PopupMenuItem(value: 'block', child: Text('Block @${p.username}')),
                  ],
                ),
            ],
          ),
          SliverToBoxAdapter(child: MaxWidth(child: _ProfileHeader(profile: p, isMe: widget.isMe, stats: stats.value, blocked: blocked))),
          if (blocked)
            SliverToBoxAdapter(
              child: MaxWidth(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
                  child: Panel(
                    borderColor: context.mv.danger.withValues(alpha: 0.5),
                    child: Row(children: [
                      Icon(Icons.block_rounded, color: context.mv.danger),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Text("You've blocked @${p.username}. Their reviews and posts are hidden from you.",
                            style: context.text.bodySmall?.copyWith(color: context.mv.ink)),
                      ),
                      TextButton(onPressed: () => unblockUser(context, ref, p), child: const Text('Unblock')),
                    ]),
                  ),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: MaxWidth(
              child: TabBar(
                controller: _tabs,
                isScrollable: true,
                padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                tabs: const [Tab(text: 'Overview'), Tab(text: 'Library'), Tab(text: 'Reviews'), Tab(text: 'Discussions'), Tab(text: 'Art')],
              ),
            ),
          ),
        ],
        body: TabBarView(controller: _tabs, children: [
          _Overview(profile: p, stats: stats),
          _ProfileLibrary(profile: p, isMe: widget.isMe),
          ReviewFeedList(
            args: (mangaId: null, userId: p.id, sort: ReviewSort.recent),
            emptyTitle: widget.isMe ? 'No reviews yet' : '${p.name} hasn\'t reviewed anything',
            emptyMessage: widget.isMe ? 'Rate and review manga you\'ve read — they show up here.' : 'Check back later.',
          ),
          DiscussionFeedList(
            args: (sort: DiscussionSort.latest, category: null, mangaId: null, userId: p.id, search: null),
            emptyTitle: widget.isMe ? 'No discussions yet' : 'No discussions',
            emptyMessage: widget.isMe ? 'Start a thread in the Community tab.' : '${p.name} hasn\'t started any threads.',
          ),
          FanArtGallery(
            args: fanArtArgs(userId: p.id),
            emptyMessage: widget.isMe ? 'Art you post shows up here.' : '${p.name} hasn\'t posted fan art yet.',
            onPost: widget.isMe ? () => postFanArt(context, ref) : null,
          ),
        ]),
      ),
      backgroundColor: c.bg,
    );
  }
}

class _ProfileHeader extends ConsumerWidget {
  const _ProfileHeader({required this.profile, required this.isMe, this.stats, this.blocked = false});
  final Profile profile;
  final bool isMe;
  final ProfileStats? stats;
  final bool blocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final p = profile;
    return Stack(children: [
      Positioned.fill(child: Halftone(color: c.accent.withValues(alpha: 0.16), fade: HalftoneFade.down, spacing: 7)),
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, Space.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.accent, width: 2)),
              child: Avatar(profile: p, size: 82),
            ),
            const SizedBox(width: Space.lg),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: context.text.headlineSmall),
                Text('@${p.username}', style: context.text.bodySmall),
                if (p.createdAt != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(children: [
                      Icon(Icons.calendar_month_outlined, size: 14, color: c.inkFaint),
                      const SizedBox(width: 4),
                      Text('Joined ${DateFormat.yMMMM().format(p.createdAt!.toLocal())}', style: context.text.labelSmall?.copyWith(color: c.inkFaint)),
                    ]),
                  ),
                if (p.isModerator) ...[const SizedBox(height: 6), Tag('Moderator', color: c.success, icon: Icons.shield_outlined)],
              ]),
            ),
          ]),
          if (p.bio?.trim().isNotEmpty ?? false) ...[
            const SizedBox(height: Space.md),
            Text(p.bio!, style: context.text.bodyMedium),
          ],
          const SizedBox(height: Space.md),
          Row(children: [
            _Count(value: stats?.followers, label: 'Followers', onTap: () => Routes.follows(context, p.username, followers: true)),
            const SizedBox(width: Space.xl),
            _Count(value: stats?.following, label: 'Following', onTap: () => Routes.follows(context, p.username, followers: false)),
            const Spacer(),
            if (isMe)
              OutlinedButton.icon(onPressed: () => Routes.editProfile(context), icon: const Icon(Icons.edit_outlined, size: 16), label: const Text('Edit profile'))
            else if (!blocked) ...[
              IconButton.outlined(tooltip: 'Message', onPressed: () => openChatWith(context, ref, p), icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18)),
              const SizedBox(width: Space.sm),
              _FollowButton(targetId: p.id),
            ],
          ]),
        ]),
      ),
    ]);
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.value, required this.label, required this.onTap});
  final int? value;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: RichText(
            text: TextSpan(children: [
              TextSpan(text: value == null ? '–' : compactNumber(value!), style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
              TextSpan(text: '  $label', style: context.text.bodySmall),
            ]),
          ),
        ),
      );
}

class _FollowButton extends ConsumerWidget {
  const _FollowButton({required this.targetId});
  final String targetId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final following = ref.watch(followProvider(targetId)).value ?? false;
    Future<void> toggle() async {
      if (!await requireAuth(context, ref, reason: 'to follow readers')) return;
      try {
        await ref.read(followProvider(targetId).notifier).toggle();
      } catch (e) {
        if (context.mounted) showError(context, e);
      }
    }

    return AnimatedSwitcher(
      duration: Motion.fast,
      child: following
          ? OutlinedButton.icon(key: const ValueKey(1), onPressed: toggle, icon: const Icon(Icons.check, size: 16), label: const Text('Following'))
          : FilledButton.icon(key: const ValueKey(0), onPressed: toggle, icon: const Icon(Icons.person_add_alt_1, size: 16), label: const Text('Follow')),
    );
  }
}

class _Overview extends ConsumerWidget {
  const _Overview({required this.profile, required this.stats});
  final Profile profile;
  final AsyncValue<ProfileStats> stats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final favIds = profile.favoriteManga.join(',');
    final favs = ref.watch(mangaByIdsProvider(favIds));
    return ListView(padding: const EdgeInsets.only(bottom: Space.xxxl), children: [
      MaxWidth(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 0),
            child: stats.when(
              loading: () => const Skeleton(height: 170),
              error: (e, _) => InlineError(error: e, onRetry: () => ref.invalidate(profileStatsProvider(profile.id))),
              data: (s) => _StatsPanel(stats: s),
            ),
          ),
          if (profile.favoriteGenres.isNotEmpty) ...[
            const SectionHeader(kicker: 'Taste', jp: '好み', title: 'Favorite genres'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final g in profile.favoriteGenres) Tag(g, color: Genres.info(g).color, filled: true, onTap: () => Routes.genre(context, g)),
              ]),
            ),
          ],
          if (profile.favoriteManga.isNotEmpty) ...[
            const SectionHeader(kicker: 'Favorites', jp: '推し', title: 'Favorite manga'),
            favs.when(
              loading: () => const CoverRailSkeleton(itemWidth: 110),
              error: (e, _) => InlineError(error: e, onRetry: () => ref.invalidate(mangaByIdsProvider(favIds))),
              data: (list) => MangaRail(items: list, itemWidth: 110, heroPrefix: 'fav'),
            ),
          ],
          _ProfileShelves(profile: profile),
          ProfileBadges(profile: profile),
          if (profile.favoriteGenres.isEmpty && profile.favoriteManga.isEmpty)
            Padding(
              padding: const EdgeInsets.all(Space.gutter),
              child: Text('No favorites picked yet.', style: context.text.bodySmall?.copyWith(color: c.inkFaint)),
            ),
        ]),
      ),
    ]);
  }
}

class _StatsPanel extends StatelessWidget {
  const _StatsPanel({required this.stats});
  final ProfileStats stats;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final total = stats.total;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$total', style: MvType.display(c.ink, size: 44)),
          const SizedBox(width: Space.sm),
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('titles in library', style: context.text.bodySmall)),
          const Spacer(),
          _Mini(value: stats.reviews, label: 'Reviews'),
          const SizedBox(width: Space.lg),
          _Mini(value: stats.discussions, label: 'Threads'),
        ]),
        const SizedBox(height: Space.md),
        // Proportional status bar.
        ClipRRect(
          borderRadius: Radii.r4,
          child: SizedBox(
            height: 10,
            child: total == 0
                ? ColoredBox(color: c.surfaceHigh)
                : Row(children: [
                    for (final s in LibraryStatus.values)
                      if ((stats.byStatus[s] ?? 0) > 0) Expanded(flex: stats.byStatus[s]!, child: ColoredBox(color: s.color(c))),
                  ]),
          ),
        ),
        const SizedBox(height: Space.md),
        Wrap(spacing: Space.lg, runSpacing: Space.sm, children: [
          for (final s in LibraryStatus.values)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: s.color(c), shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text('${s.label} ', style: context.text.labelMedium),
              Text('${stats.byStatus[s] ?? 0}', style: context.text.labelMedium?.copyWith(color: c.ink, fontWeight: FontWeight.w900)),
            ]),
        ]),
      ]),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({required this.value, required this.label});
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text('$value', style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
        Text(label, style: context.text.labelSmall),
      ]);
}

class _ProfileLibrary extends ConsumerStatefulWidget {
  const _ProfileLibrary({required this.profile, required this.isMe});
  final Profile profile;
  final bool isMe;

  @override
  ConsumerState<_ProfileLibrary> createState() => _ProfileLibraryState();
}

class _ProfileLibraryState extends ConsumerState<_ProfileLibrary> {
  LibraryStatus? _status;

  @override
  Widget build(BuildContext context) {
    if (!widget.isMe && !widget.profile.libraryPublic) {
      return const EmptyState(glyph: '秘', title: 'Private library', message: 'This reader keeps their library private.');
    }
    final lib = widget.isMe ? ref.watch(libraryProvider) : ref.watch(userLibraryProvider(widget.profile.id));
    return lib.when(
      loading: () => const CoverGridSkeleton(),
      error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(userLibraryProvider(widget.profile.id))),
      data: (everything) {
        final kind = ref.watch(mediaKindProvider);
        final all = everything.where((e) => e.manga.kind == kind).toList();
        final items = applyLibraryView(all, status: _status);
        return CustomScrollView(slivers: [
          const SliverToBoxAdapter(
            child: MaxWidth(
              child: Padding(
                padding: EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 0),
                child: Align(alignment: Alignment.centerLeft, child: MediaKindSwitch()),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: MaxWidth(
              child: SizedBox(
                height: 54,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(Space.gutter, 12, Space.gutter, 0),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(label: Text('All ${all.length}'), selected: _status == null, onSelected: (_) => setState(() => _status = null)),
                    ),
                    for (final s in LibraryStatus.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('${s.labelFor(kind)} ${all.where((e) => e.status == s).length}'),
                          selected: _status == s,
                          onSelected: (_) => setState(() => _status = s),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: Space.lg)),
          if (items.isEmpty)
            const SliverFillRemaining(hasScrollBody: false, child: EmptyState(glyph: '棚', title: 'Nothing here', message: 'Nothing in this part of the shelf yet.', compact: true))
          else
            SliverMangaGrid(
              items: [for (final e in items) e.manga],
              heroPrefix: 'plib',
              statusFor: (m) {
                final e = items.firstWhere((x) => x.manga.id == m.id);
                return e.myRating != null ? '${e.statusLabel} · ${e.myRating}/10' : e.statusLabel;
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: Space.xxxl)),
        ]);
      },
    );
  }
}

/// Public shelves on a profile (all shelves on your own).
class _ProfileShelves extends ConsumerWidget {
  const _ProfileShelves({required this.profile});
  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shelves = ref.watch(shelvesForUserProvider(profile.id)).value ?? const [];
    if (shelves.isEmpty) return const SizedBox.shrink();
    final isMe = ref.watch(uidProvider) == profile.id;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader(
        kicker: 'Shelves',
        jp: '棚',
        title: isMe ? 'My shelves' : 'Shelves',
        onSeeAll: () => context.push(isMe ? '/shelves' : '/u/${profile.username}/shelves'),
      ),
      SizedBox(
        height: 190,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          itemCount: shelves.length,
          separatorBuilder: (_, _) => const SizedBox(width: Space.lg),
          itemBuilder: (_, i) {
            final s = shelves[i];
            return InkWell(
              onTap: () => context.push('/shelf/${s.id}'),
              child: SizedBox(
                width: 130,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ShelfCoverStack(shelf: s, width: 130),
                  const SizedBox(height: 8),
                  Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                  Text('${s.items.length} manga', style: context.text.labelSmall),
                ]),
              ),
            );
          },
        ),
      ),
    ]);
  }
}
