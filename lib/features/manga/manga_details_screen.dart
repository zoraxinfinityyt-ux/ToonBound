import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/env.dart';
import '../../core/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/anilist/manga_query.dart';
import '../../data/models/manga.dart';
import '../../data/models/social.dart';
import '../../data/repositories/community_repository.dart';
import '../../state/providers.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';
import '../shelves/shelves_screens.dart';
import '../fan_art/fan_art_widgets.dart';

class MangaDetailsScreen extends ConsumerWidget {
  const MangaDetailsScreen({super.key, required this.id, this.initial});
  final int id;
  final Manga? initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(mangaDetailsProvider(id));
    final manga = details.value?.manga ?? initial;

    if (manga == null) {
      return Scaffold(
        appBar: AppBar(leading: const BackOrHome()),
        body: details.when(
          loading: () => const _DetailsSkeleton(),
          error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(mangaDetailsProvider(id))),
          data: (_) => const SizedBox.shrink(),
        ),
      );
    }

    return Scaffold(
      body: CustomScrollView(slivers: [
        _Header(manga: manga, details: details.value),
        SliverToBoxAdapter(
          child: MaxWidth(
            max: 1040,
            child: details.when(
              loading: () => const Padding(padding: EdgeInsets.only(top: Space.xl), child: ListSkeleton(count: 3, height: 120)),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(mangaDetailsProvider(id))),
              data: (d) => _Body(details: d),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: Space.xxxl)),
      ]),
    );
  }
}

class _DetailsSkeleton extends StatelessWidget {
  const _DetailsSkeleton();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.all(Space.gutter),
        child: Column(children: [
          Row(children: [
            SizedBox(width: 120, child: AspectRatio(aspectRatio: 2 / 3, child: Skeleton())),
            SizedBox(width: Space.lg),
            Expanded(child: Column(children: [Skeleton(height: 28), SizedBox(height: 10), Skeleton(height: 14), SizedBox(height: 10), Skeleton(height: 14)])),
          ]),
          SizedBox(height: Space.xl),
          Skeleton(height: 120),
        ]),
      );
}

class _Header extends ConsumerWidget {
  const _Header({required this.manga, this.details});
  final Manga manga;
  final MangaDetails? details;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final wide = Breakpoints.isWide(context);
    final stats = ref.watch(ratingStatsProvider(manga.id)).value;
    final banner = manga.bannerUrl ?? manga.coverUrl;
    final coverW = wide ? 190.0 : 124.0;

    return SliverAppBar(
      pinned: true,
      stretch: true,
      expandedHeight: wide ? 470 : 390,
      backgroundColor: c.bg,
      leading: Padding(
        padding: const EdgeInsets.all(6),
        child: IconButton.filledTonal(
          style: IconButton.styleFrom(backgroundColor: Colors.black38, foregroundColor: Colors.white),
          tooltip: 'Back',
          onPressed: () => context.canPop() ? context.pop() : context.go('/'),
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      actions: [
        IconButton.filledTonal(
          style: IconButton.styleFrom(backgroundColor: Colors.black38, foregroundColor: Colors.white),
          tooltip: 'Share',
          onPressed: () => shareText(context, 'Check out ${manga.displayTitle} on ToonBound', '/manga/${manga.id}'),
          icon: const Icon(Icons.ios_share_rounded, size: 20),
        ),
        const SizedBox(width: Space.sm),
      ],
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.parallax,
        background: Stack(fit: StackFit.expand, children: [
          MvImage(url: banner, placeholderColor: parseHex(manga.coverColor)),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black.withValues(alpha: 0.35), c.bg.withValues(alpha: 0.75), c.bg],
                stops: const [0, 0.55, 1],
              ),
            ),
          ),
          Halftone(color: c.bg.withValues(alpha: 0.5), fade: HalftoneFade.up, spacing: 5, maxRadius: 2),
          Align(
            alignment: Alignment.bottomCenter,
            child: MaxWidth(
              max: 1040,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.lg),
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  SizedBox(width: coverW, child: MangaCover(manga: manga, memWidth: 380)),
                  const SizedBox(width: Space.lg),
                  Expanded(
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        [
                          manga.typeLabel,
                          if (manga.seasonLabel != null) manga.seasonLabel! else if (manga.startYear != null) '${manga.startYear}',
                          ?manga.statusLabel,
                        ].join('  ·  ').toUpperCase(),
                        style: MvType.kicker(c.accent),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        manga.displayTitle.toUpperCase(),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: MvType.display(c.ink, size: wide ? 48 : 30),
                      ),
                      if (manga.altTitle != null)
                        Text(manga.altTitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                      if (manga.distinctNativeTitle != null)
                        Text(manga.distinctNativeTitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: MvType.native(c.inkMuted)),
                      const SizedBox(height: Space.md),
                      Wrap(spacing: Space.lg, runSpacing: Space.sm, children: [
                        if (manga.score10 != null) _Stat(value: manga.score10!.toStringAsFixed(1), label: 'AniList', icon: Icons.star_rounded, color: c.gold),
                        if (stats != null && stats.count > 0)
                          _Stat(value: stats.average!.toStringAsFixed(1), label: 'ToonBound · ${stats.count}', icon: Icons.local_fire_department_rounded, color: c.accent),
                        if (manga.popularity != null) _Stat(value: compactNumber(manga.popularity!), label: manga.audienceLabel, icon: Icons.people_alt_outlined, color: c.inkMuted),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.icon, required this.color});
  final String value;
  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 4),
        Text(value, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(width: 4),
        Text(label, style: context.text.labelSmall),
      ]);
}

class _Body extends ConsumerWidget {
  const _Body({required this.details});
  final MangaDetails details;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = details.manga;
    final wide = Breakpoints.isDesktop(context);
    final main = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Actions(manga: m),
      if (m.isAnime) _WatchPanel(details: details),
      _ProgressPanel(manga: m),
      _MyRating(manga: m),
      if (details.description != null) _Synopsis(text: details.description!),
      _Genres(details: details),
      if (!wide) _InfoGrid(details: details),
      if (details.relations.isNotEmpty) ...[
        SectionHeader(kicker: 'Related', jp: '関連', title: m.isAnime ? 'Related anime & manga' : 'Related manga & anime'),
        _RelatedRail(items: details.relations),
      ],
      if (details.recommendations.isNotEmpty) ...[
        SectionHeader(kicker: 'If you like this', jp: '類似', title: 'Similar ${m.noun}'),
        MangaRail(items: details.recommendations, heroPrefix: 'sim-${m.id}', itemWidth: 116),
      ],
      _ReviewsSection(manga: m),
      if (Env.hasBackend) FanArtSection(manga: m),
      _DiscussionsSection(manga: m),
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, 0),
        child: Text('Metadata from AniList', style: context.text.labelSmall?.copyWith(color: context.mv.inkFaint)),
      ),
    ]);
    if (!wide) return main;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: main),
      SizedBox(width: 320, child: Padding(padding: const EdgeInsets.only(top: Space.lg, right: Space.gutter), child: _InfoGrid(details: details, sidebar: true))),
    ]);
  }
}

class _Actions extends ConsumerWidget {
  const _Actions({required this.manga});
  final Manga manga;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(myReviewProvider(manga.id)).value;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 0),
      child: Column(children: [
        Row(children: [
          Expanded(child: LibraryButton(manga: manga, expanded: true)),
          const SizedBox(width: Space.sm),
          SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: () => showAddToShelfSheet(context, ref, manga),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.bookmark_add_outlined, size: 18), SizedBox(width: 6), Text('Shelf')]),
            ),
          ),
        ]),
        const SizedBox(height: Space.sm),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () async {
                if (!await requireAuth(context, ref, reason: 'to write reviews') || !context.mounted) return;
                Routes.writeReview(context, manga: manga, editId: mine?.id);
              },
              icon: Icon(mine == null ? Icons.rate_review_outlined : Icons.edit_note_rounded, size: 18),
              label: Text(mine == null ? 'Write review' : 'Edit review'),
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () async {
                if (!await requireAuth(context, ref, reason: 'to start discussions') || !context.mounted) return;
                Routes.newDiscussion(context, manga: manga);
              },
              icon: const Icon(Icons.add_comment_outlined, size: 18),
              label: const Text('Discuss'),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _MyRating extends ConsumerWidget {
  const _MyRating({required this.manga});
  final Manga manga;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!Env.hasBackend) return const SizedBox.shrink();
    final c = context.mv;
    final signedIn = ref.watch(uidProvider) != null;
    final rating = ref.watch(myRatingProvider(manga.id));
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 0),
      child: Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Your rating', style: context.text.titleMedium),
            const Spacer(),
            if (rating.value != null)
              TextButton(
                onPressed: () async {
                  try {
                    await ref.read(myRatingProvider(manga.id).notifier).remove();
                    if (context.mounted) showSnack(context, 'Rating removed');
                  } catch (e) {
                    if (context.mounted) showError(context, e);
                  }
                },
                style: TextButton.styleFrom(foregroundColor: c.inkMuted),
                child: const Text('Remove'),
              ),
          ]),
          const SizedBox(height: Space.sm),
          if (!signedIn)
            Row(children: [
              Expanded(child: Text('Sign in to rate this ${manga.noun}.', style: context.text.bodySmall)),
              TextButton(onPressed: () => requireAuth(context, ref, reason: 'to rate ${manga.noun}'), child: const Text('Sign in')),
            ])
          else
            RatingMeter(
              value: rating.value,
              onChanged: (v) async {
                try {
                  await ref.read(myRatingProvider(manga.id).notifier).set(manga, v);
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
        ]),
      ),
    );
  }
}

class _Synopsis extends StatefulWidget {
  const _Synopsis({required this.text});
  final String text;

  @override
  State<_Synopsis> createState() => _SynopsisState();
}

class _SynopsisState extends State<_Synopsis> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final long = widget.text.length > 320;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Kicker('Synopsis', jp: 'あらすじ'),
        const SizedBox(height: Space.md),
        AnimatedSize(
          duration: Motion.base,
          alignment: Alignment.topCenter,
          child: Text(
            widget.text,
            maxLines: _open || !long ? null : 5,
            overflow: _open || !long ? null : TextOverflow.fade,
            style: context.text.bodyLarge?.copyWith(color: context.mv.ink.withValues(alpha: 0.9)),
          ),
        ),
        if (long)
          TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 36), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
            onPressed: () => setState(() => _open = !_open),
            child: Text(_open ? 'Show less' : 'Read more')),
      ]),
    );
  }
}

class _Genres extends StatefulWidget {
  const _Genres({required this.details});
  final MangaDetails details;

  @override
  State<_Genres> createState() => _GenresState();
}

class _GenresState extends State<_Genres> {
  bool _spoilers = false;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final d = widget.details;
    final tags = d.tags.where((t) => !t.category.toLowerCase().contains('demographic') && t.rank >= 50).toList();
    final visible = tags.where((t) => !t.isSpoiler || _spoilers).take(14).toList();
    final hiddenCount = tags.where((t) => t.isSpoiler).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final g in d.manga.genres) Tag(g, color: Genres.info(g).color, filled: true, onTap: () => Routes.genre(context, g)),
        ]),
        if (visible.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in visible) Tag(t.isSpoiler ? '${t.name} (spoiler)' : t.name, color: t.isSpoiler ? c.danger : c.inkMuted),
            if (hiddenCount > 0 && !_spoilers)
              Tag('+$hiddenCount spoiler tags', icon: Icons.visibility_off_outlined, color: c.inkFaint, onTap: () => setState(() => _spoilers = true)),
          ]),
        ],
      ]),
    );
  }
}

class _InfoGrid extends StatelessWidget {
  const _InfoGrid({required this.details, this.sidebar = false});
  final MangaDetails details;
  final bool sidebar;

  @override
  Widget build(BuildContext context) {
    final m = details.manga;
    String names(List<dynamic> s) => s.map((e) => e.name as String).toSet().join(', ');
    final rows = m.isAnime ? _animeRows(details) : <(String, String)>[
      if (details.authors.isNotEmpty) ('Story', names(details.authors)),
      if (details.artists.isNotEmpty) ('Art', names(details.artists)),
      ('Type', m.typeLabel),
      if (m.statusLabel != null) ('Status', m.statusLabel!),
      if (details.demographic != null) ('Demographic', details.demographic!),
      if (m.startYear != null) ('Published', details.endYear != null && details.endYear != m.startYear ? '${m.startYear} – ${details.endYear}' : '${m.startYear}${m.status == 'RELEASING' ? ' – present' : ''}'),
      if (m.chapters != null) ('Chapters', '${m.chapters}'),
      if (m.volumes != null) ('Volumes', '${m.volumes}'),
      if (details.source != null && details.source != 'ORIGINAL') ('Source', _title(details.source!)),
      if (m.popularity != null) ('Popularity', '${compactNumber(m.popularity!)} readers'),
      if (m.favourites != null) ('Favorites', compactNumber(m.favourites!)),
    ];
    final c = context.mv;
    return Padding(
      padding: EdgeInsets.fromLTRB(sidebar ? 0 : Space.gutter, Space.xl, sidebar ? 0 : Space.gutter, 0),
      child: Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Kicker('Information', jp: '情報'),
          const SizedBox(height: Space.md),
          for (final (k, v) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 104, child: Text(k, style: context.text.labelMedium?.copyWith(color: c.inkFaint))),
                Expanded(child: Text(v, style: context.text.bodyMedium)),
              ]),
            ),
          if (details.synonyms.isNotEmpty) ...[
            const Divider(height: 24),
            Text('Also known as', style: context.text.labelMedium?.copyWith(color: c.inkFaint)),
            const SizedBox(height: 6),
            Text(details.synonyms.take(6).join('\n'), style: context.text.bodySmall?.copyWith(color: c.ink)),
          ],
        ]),
      ),
    );
  }

  static String _title(String s) => s.split('_').map((w) => w[0] + w.substring(1).toLowerCase()).join(' ');

  static List<(String, String)> _animeRows(MangaDetails d) {
    final m = d.manga;
    final aired = m.startYear == null
        ? null
        : d.endYear != null && d.endYear != m.startYear
            ? '${m.startYear} – ${d.endYear}'
            : '${m.startYear}${m.status == 'RELEASING' ? ' – present' : ''}';
    final eps = m.episodes != null
        ? (m.status == 'RELEASING' && m.chapters != null ? '${m.chapters} of ${m.episodes} aired' : '${m.episodes}')
        : (m.chapters != null ? '${m.chapters} aired' : null);
    return [
      if (d.studios.isNotEmpty) ('Studio', d.studios.join(', ')),
      ('Format', m.typeLabel),
      if (m.statusLabel != null) ('Status', m.statusLabel!),
      if (m.seasonLabel != null) ('Season', m.seasonLabel!),
      if (aired != null) ('Aired', aired),
      if (eps != null) ('Episodes', eps),
      if (m.duration != null) ('Length', '${m.duration} min per episode'),
      if (d.source != null && d.source != 'ORIGINAL') ('Source', _title(d.source!)),
      if (m.popularity != null) ('Popularity', '${compactNumber(m.popularity!)} watchers'),
      if (m.favourites != null) ('Favorites', compactNumber(m.favourites!)),
    ];
  }
}

/// Anime only: next-episode countdown, trailer and legal places to watch.
class _WatchPanel extends StatelessWidget {
  const _WatchPanel({required this.details});
  final MangaDetails details;

  static Future<void> _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  static String _until(DateTime at) {
    final d = at.difference(DateTime.now());
    if (d.isNegative) return 'any moment now';
    if (d.inDays >= 1) return 'in ${d.inDays} day${d.inDays == 1 ? '' : 's'}';
    if (d.inHours >= 1) return 'in ${d.inHours} hour${d.inHours == 1 ? '' : 's'}';
    return 'in ${d.inMinutes.clamp(1, 59)} min';
  }

  @override
  Widget build(BuildContext context) {
    final m = details.manga;
    final c = context.mv;
    final hasNext = m.nextEpisode != null && m.nextAiringAt != null;
    if (!hasNext && details.trailer == null && details.streaming.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 0),
      child: Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (hasNext) ...[
            Row(children: [
              Icon(Icons.schedule_rounded, size: 18, color: c.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Episode ${m.nextEpisode} airs ${_until(m.nextAiringAt!)}',
                    style: context.text.titleSmall),
              ),
            ]),
            if (details.trailer != null || details.streaming.isNotEmpty) const Divider(height: 24),
          ],
          if (details.trailer != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: OutlinedButton.icon(
                onPressed: () => _open(details.trailer!.url),
                icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
                label: const Text('Watch trailer'),
              ),
            ),
          if (details.streaming.isNotEmpty) ...[
            Text('Where to watch', style: context.text.labelMedium?.copyWith(color: c.inkFaint)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final l in details.streaming)
                ActionChip(
                  avatar: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: Text(l.site),
                  onPressed: () => _open(l.url),
                ),
            ]),
            const SizedBox(height: 4),
            Text('Official streaming services. Availability depends on your country.',
                style: context.text.labelSmall?.copyWith(color: c.inkFaint)),
          ],
        ]),
      ),
    );
  }
}

class _RelatedRail extends StatelessWidget {
  const _RelatedRail({required this.items});
  final List<RelatedManga> items;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 116 * 1.5 + 62,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: Space.md),
          itemBuilder: (_, i) => MangaCard(
            manga: items[i].manga,
            width: 116,
            heroPrefix: 'rel',
            subtitle: '${items[i].relationLabel} · ${items[i].manga.typeLabel}',
          ),
        ),
      );
}

class _ReviewsSection extends ConsumerWidget {
  const _ReviewsSection({required this.manga});
  final Manga manga;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!Env.hasBackend) return const SizedBox.shrink();
    final args = (mangaId: manga.id, userId: null, sort: ReviewSort.helpful);
    final feed = ref.watch(reviewsFeedProvider(args));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader(
        kicker: 'Reviews',
        jp: 'レビュー',
        title: manga.isAnime ? 'What fans think' : 'What readers think',
        onSeeAll: feed.items.isEmpty ? null : () => context.push('/manga/${manga.id}/reviews', extra: manga),
      ),
      if (feed.isInitialLoading)
        const ListSkeleton(count: 2, height: 150)
      else if (feed.error != null)
        InlineError(error: feed.error!, onRetry: () => ref.read(reviewsFeedProvider(args).notifier).refresh())
      else if (feed.items.isEmpty)
        EmptyState(
          compact: true,
          glyph: '評',
          title: 'No reviews yet',
          message: 'Share what you thought of ${manga.displayTitle}.',
          actionLabel: 'Write the first review',
          onAction: () async {
            if (await requireAuth(context, ref, reason: 'to write reviews') && context.mounted) Routes.writeReview(context, manga: manga);
          },
        )
      else
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: Column(children: [
            for (final r in feed.items.take(3)) ...[
              ReviewCard(review: r, onDeleted: () => ref.read(reviewsFeedProvider(args).notifier).removeWhere((x) => x.id == r.id)),
              const SizedBox(height: Space.md),
            ],
          ]),
        ),
    ]);
  }
}

class _DiscussionsSection extends ConsumerWidget {
  const _DiscussionsSection({required this.manga});
  final Manga manga;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!Env.hasBackend) return const SizedBox.shrink();
    final args = (sort: DiscussionSort.latest, category: null, mangaId: manga.id, userId: null, search: null);
    final feed = ref.watch(discussionsFeedProvider(args));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader(
        kicker: 'Discussions',
        jp: '議論',
        title: 'Talk about it',
        seeAllLabel: 'New thread',
        onSeeAll: () async {
          if (await requireAuth(context, ref, reason: 'to start discussions') && context.mounted) Routes.newDiscussion(context, manga: manga);
        },
      ),
      if (feed.isInitialLoading)
        const ListSkeleton(count: 1, height: 130)
      else if (feed.error != null)
        InlineError(error: feed.error!, onRetry: () => ref.read(discussionsFeedProvider(args).notifier).refresh())
      else if (feed.items.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: Text('No threads about this ${manga.noun} yet. Start one!', style: context.text.bodySmall),
        )
      else
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: Column(children: [
            for (final d in feed.items.take(4)) ...[DiscussionCard(discussion: d), const SizedBox(height: Space.md)],
          ]),
        ),
    ]);
  }
}

/// Reading progress for manga on your shelf (tracking only — no reading in-app).
class _ProgressPanel extends ConsumerWidget {
  const _ProgressPanel({required this.manga});
  final Manga manga;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref.watch(libraryEntryProvider(manga.id));
    if (entry == null) return const SizedBox.shrink();
    final lib = ref.read(libraryProvider.notifier);

    Future<void> save({int? chapters, int? volumes}) async {
      try {
        await lib.setProgress(manga.id, chapters: chapters, volumes: volumes);
        final total = manga.isAnime ? manga.episodes : manga.chapters;
        if (chapters != null && total != null && chapters >= total && entry.status != LibraryStatus.completed && context.mounted) {
          showSnack(context, manga.isAnime ? "That's the last episode!" : "That's the last chapter!", actionLabel: 'Mark completed',
              onAction: () => lib.setStatus(manga, LibraryStatus.completed));
        }
      } catch (e) {
        if (context.mounted) showError(context, e);
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 0),
      child: Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Your progress', style: context.text.titleMedium),
            const Spacer(),
            Text('Tracking only', style: context.text.labelSmall?.copyWith(color: context.mv.inkFaint)),
          ]),
          const SizedBox(height: Space.md),
          ProgressStepper(
            label: manga.unitLabel,
            value: entry.progressChapters ?? 0,
            total: manga.progressTotal,
            onChanged: (v) => save(chapters: v),
          ),
          if (!manga.isAnime && (manga.volumes != null || (entry.progressVolumes ?? 0) > 0)) ...[
            const SizedBox(height: Space.md),
            ProgressStepper(
              label: 'Volumes',
              value: entry.progressVolumes ?? 0,
              total: manga.volumes,
              onChanged: (v) => save(volumes: v),
            ),
          ],
        ]),
      ),
    );
  }
}
