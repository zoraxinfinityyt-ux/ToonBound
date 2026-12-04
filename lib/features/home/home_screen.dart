import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/env.dart';
import '../../core/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/manga.dart';
import '../../data/models/social.dart';
import '../../state/providers.dart';
import '../../state/recommendations.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';
import '../shell/app_shell.dart';
import '../messages/messages_screens.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(homeFeedProvider);
    ref.invalidate(recentReviewsProvider);
    ref.invalidate(hotDiscussionsProvider);
    ref.invalidate(recommendationsProvider);
    if (ref.read(uidProvider) != null) ref.invalidate(libraryProvider);
    try {
      await ref.read(homeFeedProvider.future);
    } catch (_) {
      // Error state is rendered by the feed itself.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(homeFeedProvider);
    final anime = ref.watch(mediaKindProvider) == MediaKind.anime;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => _refresh(ref),
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(child: SafeArea(bottom: false, child: _Greeting())),
            const SliverToBoxAdapter(
              child: MaxWidth(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(Space.gutter, Space.xs, Space.gutter, Space.xs),
                  child: MediaKindSwitch(),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: _QuickActions()),
            SliverToBoxAdapter(
              child: feed.when(
                loading: () => const _HeroSkeleton(),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.only(top: Space.xl),
                  child: ErrorState(error: e, onRetry: () => ref.invalidate(homeFeedProvider)),
                ),
                data: (f) => f.trending.isEmpty ? const SizedBox.shrink() : FeaturedCarousel(items: _featured(f.trending)),
              ),
            ),
            const SliverToBoxAdapter(child: _ContinueLibrary()),
            if (feed.hasValue) ...[
              SliverToBoxAdapter(
                child: SectionHeader(
                  kicker: 'Trending',
                  jp: '話題',
                  title: 'Hot this week',
                  onSeeAll: () => Routes.collection(context, 'trendingNow'),
                ),
              ),
              SliverToBoxAdapter(child: MangaRail(items: feed.value!.trending, heroPrefix: 'trend', ranked: true)),
            ] else if (feed.isLoading)
              const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.only(top: Space.xl), child: CoverRailSkeleton())),
            const SliverToBoxAdapter(child: _Recommended()),
            const SliverToBoxAdapter(child: _CommunityActivity()),
            if (feed.hasValue) ...[
              SliverToBoxAdapter(
                child: SectionHeader(
                  kicker: anime ? 'This season' : 'New & noteworthy',
                  jp: anime ? '今期' : '新作',
                  title: anime ? 'Airing this season' : 'Just launched',
                  subtitle: anime ? 'The most popular shows of the current season' : 'Recently started series readers are picking up',
                  onSeeAll: anime ? null : () => Routes.collection(context, 'recentlyAdded'),
                ),
              ),
              SliverToBoxAdapter(child: MangaRail(items: feed.value!.fresh, heroPrefix: 'fresh')),
            ],
            const SliverToBoxAdapter(child: _Attribution()),
          ],
        ),
      ),
    );
  }

  /// Rotates daily through trending titles that have banner art.
  static List<Manga> _featured(List<Manga> trending) {
    final withBanner = trending.where((m) => m.bannerUrl != null).toList();
    final pool = withBanner.length >= 3 ? withBanner : trending;
    final day = DateTime.now().difference(DateTime(2024)).inDays;
    final start = day % pool.length;
    return [for (var i = 0; i < pool.length && i < 5; i++) pool[(start + i) % pool.length]];
  }
}

class _Greeting extends ConsumerWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final session = ref.watch(sessionProvider);
    final profile = session.profile;
    final unread = ref.watch(unreadCountProvider);
    final h = DateTime.now().hour;
    final greet = h < 5 ? 'Up late' : h < 12 ? 'Good morning' : h < 18 ? 'Good afternoon' : 'Good evening';
    final narrow = !Breakpoints.isWide(context);
    return MaxWidth(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.md, Space.sm),
        child: Row(children: [
          if (narrow) ...[const BrandMark(size: 28, showWord: false), const SizedBox(width: Space.md)],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Two lines so long names never get cut off on phones.
              Text(
                profile != null ? '$greet,' : '$greet — welcome to',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall?.copyWith(color: c.inkMuted),
              ),
              Text(
                profile?.name ?? 'ToonBound',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.headlineSmall,
              ),
            ]),
          ),
          IconButton(tooltip: 'Search', onPressed: () => Routes.search(context), icon: const Icon(Icons.search_rounded)),
          if (session.signedIn) ...[
            const MessagesIconButton(),
            IconButton(
              tooltip: 'Notifications',
              onPressed: () => Routes.notifications(context),
              icon: Badge(
                isLabelVisible: unread > 0,
                label: Text(unread > 99 ? '99+' : '$unread'),
                backgroundColor: c.accent,
                textColor: c.onAccent,
                child: const Icon(Icons.notifications_none_rounded),
              ),
            ),
            const SizedBox(width: 4),
            Avatar(profile: profile, size: 34, onTap: () => context.go('/profile')),
            const SizedBox(width: Space.sm),
          ] else if (Env.hasBackend)
            Padding(
              padding: const EdgeInsets.only(left: 4, right: 8),
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
                onPressed: () => Routes.login(context),
                child: const Text('Sign in'),
              ),
            ),
        ]),
      ),
    );
  }
}

class _QuickActions extends ConsumerWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = <(IconData, String, VoidCallback)>[
      (Icons.explore_outlined, 'Discover', () => context.go('/discover')),
      (Icons.search_rounded, 'Search', () => Routes.search(context)),
      (Icons.collections_bookmark_outlined, 'Library', () => context.go('/library')),
      (Icons.rate_review_outlined, 'Write a review', () async {
        if (await requireAuth(context, ref, reason: 'to write reviews') && context.mounted) Routes.writeReview(context);
      }),
      (Icons.add_comment_outlined, 'Start a discussion', () async {
        if (await requireAuth(context, ref, reason: 'to start discussions') && context.mounted) Routes.newDiscussion(context);
      }),
    ];
    return MaxWidth(
      child: SizedBox(
        height: 52,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter, vertical: 8),
          itemCount: actions.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final (icon, label, onTap) = actions[i];
            return ActionChip(avatar: Icon(icon, size: 17), label: Text(label), onPressed: onTap);
          },
        ),
      ),
    );
  }
}

class _HeroSkeleton extends StatelessWidget {
  const _HeroSkeleton();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 0),
        child: MaxWidth(child: Skeleton(height: 360, radius: Radii.r10)),
      );
}

/// Large editorial hero: banner art, cover, description and actions.
class FeaturedCarousel extends StatefulWidget {
  const FeaturedCarousel({super.key, required this.items});
  final List<Manga> items;

  @override
  State<FeaturedCarousel> createState() => _FeaturedCarouselState();
}

class _FeaturedCarouselState extends State<FeaturedCarousel> {
  final _page = PageController();
  int _index = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final wide = Breakpoints.isWide(context);
    return MaxWidth(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 0),
        child: Column(children: [
          SizedBox(
            height: wide ? 380 : 420,
            child: PageView.builder(
              controller: _page,
              itemCount: widget.items.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => _FeaturedCard(manga: widget.items[i]),
            ),
          ),
          const SizedBox(height: Space.md),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < widget.items.length; i++)
              GestureDetector(
                onTap: () => _page.animateToPage(i, duration: Motion.slow, curve: Motion.curve),
                child: AnimatedContainer(
                  duration: Motion.base,
                  width: i == _index ? 22 : 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(color: i == _index ? c.accent : c.line, borderRadius: Radii.r4),
                ),
              ),
          ]),
        ]),
      ),
    );
  }
}

class _FeaturedCard extends ConsumerWidget {
  const _FeaturedCard({required this.manga});
  final Manga manga;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final wide = Breakpoints.isWide(context);
    final details = ref.watch(mangaDetailsProvider(manga.id)).value;
    final blurb = details?.description;
    const fg = Colors.white;
    return GestureDetector(
      onTap: () => Routes.manga(context, manga),
      child: ClipRRect(
        borderRadius: Radii.r10,
        child: Stack(fit: StackFit.expand, children: [
          MvImage(url: manga.bannerUrl ?? manga.coverUrl, placeholderColor: parseHex(manga.coverColor)),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x33000000), Color(0xAA000000), Color(0xF2000000)],
                stops: [0, 0.45, 1],
              ),
            ),
          ),
          const Positioned.fill(child: Halftone(color: Color(0x22FFFFFF), fade: HalftoneFade.up, spacing: 6)),
          Positioned(
            right: 18,
            top: 16,
            child: Transform.rotate(
              angle: 0.08,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(border: Border.all(color: c.accent, width: 2), borderRadius: Radii.r4, color: Colors.black26),
                child: Text('注目 FEATURED', style: MvType.kicker(c.accent)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(Space.xl),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (wide) ...[
                SizedBox(width: 150, child: MangaCover(manga: manga, memWidth: 300)),
                const SizedBox(width: Space.xl),
              ],
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    if (manga.score10 != null) ...[ScoreBadge(manga.score10, onDark: true, size: 13), const SizedBox(width: 12)],
                    if (manga.statusLabel != null)
                      Text(manga.statusLabel!.toUpperCase(), style: MvType.kicker(Colors.white70)),
                    const SizedBox(width: 12),
                    Text(manga.typeLabel.toUpperCase(), style: MvType.kicker(Colors.white70)),
                  ]),
                  const SizedBox(height: Space.sm),
                  Text(manga.displayTitle.toUpperCase(),
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: MvType.display(fg, size: wide ? 46 : 36)),
                  if (manga.distinctNativeTitle != null) Text(manga.distinctNativeTitle!, style: MvType.native(Colors.white70)),
                  const SizedBox(height: Space.sm),
                  AnimatedSwitcher(
                    duration: Motion.base,
                    child: Text(
                      blurb ?? manga.genres.join(' · '),
                      key: ValueKey(blurb == null),
                      maxLines: wide ? 3 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.82)),
                    ),
                  ),
                  const SizedBox(height: Space.sm),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final g in manga.genres.take(3)) Tag(g, color: Colors.white),
                  ]),
                  const SizedBox(height: Space.lg),
                  Row(children: [
                    LibraryButton(manga: manga),
                    const SizedBox(width: Space.sm),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)),
                      onPressed: () => Routes.manga(context, manga),
                      child: const Text('View details'),
                    ),
                  ]),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ContinueLibrary extends ConsumerWidget {
  const _ContinueLibrary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lib = ref.watch(libraryProvider).value ?? const <LibraryEntry>[];
    final kind = ref.watch(mediaKindProvider);
    final items = lib
        .where((e) => e.manga.kind == kind)
        .where((e) => e.status == LibraryStatus.reading || e.status == LibraryStatus.wantToRead)
        .take(16)
        .toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final c = context.mv;
    return MaxWidth(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader(
          kicker: 'Your shelf',
          jp: '本棚',
          title: 'Continue exploring',
          subtitle: kind == MediaKind.anime ? 'Anime you\'re watching or saved for later' : 'Manga you\'re reading or saved for later',
          onSeeAll: () => context.go('/library'),
        ),
        SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: Space.md),
            itemBuilder: (_, i) {
              final e = items[i];
              return SizedBox(
                width: 260,
                child: Panel(
                  padding: const EdgeInsets.all(10),
                  onTap: () => Routes.manga(context, e.manga),
                  child: Row(children: [
                    SizedBox(width: 62, child: MangaCover(manga: e.manga, memWidth: 120)),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e.manga.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                        const SizedBox(height: 6),
                        Row(children: [
                          Icon(e.statusIcon, size: 14, color: e.status.color(c)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(e.progressLabel ?? e.statusLabel,
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: context.text.labelSmall?.copyWith(color: e.status.color(c))),
                          ),
                        ]),
                        const SizedBox(height: 4),
                        if (e.progressFraction != null)
                          ClipRRect(
                            borderRadius: Radii.r4,
                            child: LinearProgressIndicator(value: e.progressFraction, minHeight: 4),
                          )
                        else
                          Text('Updated ${ago(e.updatedAt)}', style: context.text.labelSmall?.copyWith(color: c.inkFaint)),
                      ]),
                    ),
                    if (e.status == LibraryStatus.reading)
                      IconButton(
                        tooltip: e.manga.isAnime ? 'Watched one more episode' : 'Read one more chapter',
                        onPressed: () async {
                          final next = (e.progressChapters ?? 0) + 1;
                          if (e.manga.progressTotal != null && next > e.manga.progressTotal!) return;
                          try {
                            await ref.read(libraryProvider.notifier).setProgress(e.manga.id, chapters: next);
                            if (context.mounted) showSnack(context, '${e.manga.displayTitle}: ${e.manga.isAnime ? 'episode' : 'chapter'} $next');
                          } catch (err) {
                            if (context.mounted) showError(context, err);
                          }
                        },
                        icon: Text('+1', style: context.text.titleSmall?.copyWith(color: c.accent)),
                      ),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _Recommended extends ConsumerWidget {
  const _Recommended();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recs = ref.watch(recommendationsProvider);
    final signedIn = ref.watch(uidProvider) != null;
    return MaxWidth(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader(
          kicker: 'For you',
          jp: 'おすすめ',
          title: 'Recommended for you',
          subtitle: switch (recs.value) {
            final r? when r.personalized && r.becauseOf != null => 'More like ${r.becauseOf}, tuned to your taste',
            final r? when r.personalized && r.topGenres.isNotEmpty => 'Tuned to ${r.topGenres.join(', ')}',
            final _? => signedIn
                ? 'Popular picks — rate a few ${ref.watch(mediaKindProvider) == MediaKind.anime ? 'anime' : 'manga'} to personalize this'
                : 'Popular picks — sign in for personal recommendations',
            null => null,
          },
          onSeeAll: () => Routes.browse(context),
          seeAllLabel: 'Explore',
        ),
        recs.when(
          loading: () => const CoverRailSkeleton(),
          error: (e, _) => InlineError(error: e, onRetry: () => ref.invalidate(recommendationsProvider)),
          data: (r) => MangaRail(items: r.items, heroPrefix: 'rec'),
        ),
      ]),
    );
  }
}

class _CommunityActivity extends ConsumerWidget {
  const _CommunityActivity();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!Env.hasBackend) return const SizedBox.shrink();
    final reviews = ref.watch(recentReviewsProvider);
    final discussions = ref.watch(hotDiscussionsProvider);
    final wide = Breakpoints.isDesktop(context);

    final reviewList = reviews.when(
      loading: () => const ListSkeleton(count: 2, height: 160),
      error: (e, _) => InlineError(error: e, onRetry: () => ref.invalidate(recentReviewsProvider)),
      data: (list) => list.isEmpty
          ? EmptyState(
              compact: true,
              glyph: '評',
              title: 'No reviews yet',
              message: 'Be the first to review a manga you love.',
              actionLabel: 'Write a review',
              onAction: () async {
                if (await requireAuth(context, ref, reason: 'to write reviews') && context.mounted) Routes.writeReview(context);
              },
            )
          : SizedBox(
              height: 270,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(width: Space.md),
                itemBuilder: (_, i) => SizedBox(width: 320, child: ReviewCard(review: list[i], showManga: true)),
              ),
            ),
    );

    final discussionList = discussions.when(
      loading: () => const ListSkeleton(count: 2, height: 140),
      error: (e, _) => InlineError(error: e, onRetry: () => ref.invalidate(hotDiscussionsProvider)),
      data: (list) => list.isEmpty
          ? EmptyState(
              compact: true,
              glyph: '話',
              title: 'Quiet in here',
              message: 'Start the first conversation — theories, recs, hot takes.',
              actionLabel: 'Start a discussion',
              onAction: () async {
                if (await requireAuth(context, ref, reason: 'to start discussions') && context.mounted) Routes.newDiscussion(context);
              },
            )
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              child: Column(children: [
                for (final d in list.take(wide ? 4 : 3)) ...[DiscussionCard(discussion: d), const SizedBox(height: Space.md)],
              ]),
            ),
    );

    return MaxWidth(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SectionHeader(kicker: 'Community', jp: '仲間', title: 'Fresh reviews', onSeeAll: () => context.go('/community')),
        reviewList,
        SectionHeader(kicker: 'Discussions', jp: '議論', title: 'Talk of the town', onSeeAll: () => context.go('/community')),
        discussionList,
      ]),
    );
  }
}

class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xxl, Space.gutter, Space.xxl),
        child: Center(
          child: Text('Manga metadata provided by AniList', style: context.text.labelSmall?.copyWith(color: context.mv.inkFaint)),
        ),
      );
}
