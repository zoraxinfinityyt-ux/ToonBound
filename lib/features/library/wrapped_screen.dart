import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/manga.dart';
import '../../data/models/social.dart';
import '../../data/repositories/community_repository.dart';
import '../../state/providers.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/states.dart';

/// A reader's year, computed from their real activity.
class YearStats {
  const YearStats({
    required this.year,
    required this.added,
    required this.completed,
    required this.topGenres,
    required this.ratingsGiven,
    required this.averageRating,
    required this.favourites,
    required this.reviews,
    required this.likesReceived,
    required this.discussions,
    required this.chaptersTracked,
  });

  final int year;
  final List<LibraryEntry> added;
  final List<LibraryEntry> completed;
  final List<(String, int)> topGenres;
  final int ratingsGiven;
  final double? averageRating;

  /// Highest-rated manga this year (top 5).
  final List<Manga> favourites;
  final int reviews;
  final int likesReceived;
  final int discussions;
  final int chaptersTracked;

  bool get isEmpty => added.isEmpty && completed.isEmpty && ratingsGiven == 0 && reviews == 0 && discussions == 0;

  String get personality {
    final g = topGenres.isEmpty ? null : topGenres.first.$1;
    if (completed.length >= 25) return 'The Completionist';
    if (reviews >= 10) return 'The Critic';
    if (discussions >= 10) return 'The Theorist';
    return switch (g) {
      'Action' => 'The Adrenaline Seeker',
      'Romance' => 'The Hopeless Romantic',
      'Psychological' || 'Mystery' || 'Thriller' => 'The Detective',
      'Fantasy' || 'Isekai' => 'The World Hopper',
      'Comedy' || 'Slice of Life' => 'The Comfort Reader',
      'Horror' => 'The Brave Soul',
      'Sports' => 'The Team Player',
      'Drama' => 'The Feeler',
      _ => 'The Explorer',
    };
  }

  String shareText() {
    final lines = [
      'My $year on ToonBound — $personality',
      '📚 ${added.length} manga added · ✅ ${completed.length} completed',
      if (chaptersTracked > 0) '📖 $chaptersTracked chapters tracked',
      if (topGenres.isNotEmpty) '🏷️ Top genres: ${topGenres.take(3).map((g) => g.$1).join(', ')}',
      if (averageRating != null) '⭐ Average rating ${averageRating!.toStringAsFixed(1)} across $ratingsGiven ratings',
      if (favourites.isNotEmpty) '❤️ Favourite: ${favourites.first.displayTitle}',
      if (reviews > 0) '✍️ $reviews review${reviews == 1 ? '' : 's'}',
    ];
    return lines.join('\n');
  }
}

final yearStatsProvider = FutureProvider.autoDispose.family<YearStats, int>((ref, year) async {
  final uid = ref.watch(uidProvider);
  if (uid == null) throw StateError('signed out');
  final library = await ref.watch(libraryProvider.future);
  bool inYear(DateTime? d) => d != null && d.toLocal().year == year;

  final added = library.where((e) => inYear(e.createdAt)).toList();
  final completed = library.where((e) => inYear(e.completedAt)).toList()..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));

  final genreCounts = <String, int>{};
  for (final e in {...added, ...completed}) {
    for (final g in e.manga.genres) {
      genreCounts[g] = (genreCounts[g] ?? 0) + 1;
    }
  }
  final topGenres = [for (final e in genreCounts.entries) (e.key, e.value)]..sort((a, b) => b.$2.compareTo(a.$2));

  final ratings = (await ref.read(ratingRepoProvider).history(uid)).where((r) => inYear(r.at)).toList()
    ..sort((a, b) => b.score.compareTo(a.score));
  final byId = {for (final e in library) e.manga.id: e.manga};
  final favourites = [for (final r in ratings.take(5)) ?byId[r.mangaId]];

  final reviews = (await ref.read(reviewRepoProvider).list(userId: uid, sort: ReviewSort.recent, pageSize: 300))
      .where((r) => inYear(r.createdAt))
      .toList();
  final discussions = (await ref.read(discussionRepoProvider).list(userId: uid, sort: DiscussionSort.latest, pageSize: 300))
      .where((d) => inYear(d.createdAt))
      .length;

  return YearStats(
    year: year,
    added: added,
    completed: completed,
    topGenres: topGenres.take(5).toList(),
    ratingsGiven: ratings.length,
    averageRating: ratings.isEmpty ? null : ratings.map((r) => r.score).reduce((a, b) => a + b) / ratings.length,
    favourites: favourites,
    reviews: reviews.length,
    likesReceived: reviews.fold(0, (s, r) => s + r.likeCount),
    discussions: discussions,
    chaptersTracked: library.where((e) => inYear(e.updatedAt)).fold(0, (s, e) => s + (e.progressChapters ?? 0)),
  );
});

class WrappedScreen extends ConsumerStatefulWidget {
  const WrappedScreen({super.key});

  @override
  ConsumerState<WrappedScreen> createState() => _WrappedScreenState();
}

class _WrappedScreenState extends ConsumerState<WrappedScreen> {
  int _year = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final stats = ref.watch(yearStatsProvider(_year));
    final now = DateTime.now().year;
    return Scaffold(
      appBar: AppBar(
        leading: const BackOrHome(),
        title: const Text('Year in review'),
        actions: [
          if (stats.value != null && !stats.value!.isEmpty)
            IconButton(
              tooltip: 'Share',
              onPressed: () => shareText(context, stats.value!.shareText(), '/'),
              icon: const Icon(Icons.ios_share_rounded, size: 20),
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(Space.gutter), children: [
        MaxWidth(
          max: 720,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 6, children: [
              for (final y in [now, now - 1, now - 2])
                ChoiceChip(label: Text('$y'), selected: _year == y, onSelected: (_) => setState(() => _year = y)),
            ]),
            const SizedBox(height: Space.lg),
            stats.when(
              loading: () => const ListSkeleton(count: 4, height: 140),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(yearStatsProvider(_year))),
              data: (s) => s.isEmpty
                  ? EmptyState(
                      glyph: '年',
                      title: 'No reading logged in $_year',
                      message: 'Add manga to your shelf, rate and review them, and your year will fill in here.',
                      actionLabel: 'Discover manga',
                      onAction: () => context.go('/discover'),
                    )
                  : _WrappedBody(stats: s),
            ),
            const SizedBox(height: Space.xxxl),
            if (stats.value != null && !stats.value!.isEmpty)
              FilledButton.icon(
                onPressed: () => shareText(context, stats.value!.shareText(), '/'),
                icon: const Icon(Icons.ios_share_rounded),
                label: Text('Share my $_year'),
              ),
            Text(
              'Counts come from your ToonBound activity: manga added and completed, ratings, reviews, threads and tracked chapters.',
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(color: c.inkFaint),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _WrappedBody extends StatelessWidget {
  const _WrappedBody({required this.stats});
  final YearStats stats;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final s = stats;
    Widget big(String value, String label, {Color? color}) => Expanded(
          child: Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(value, style: MvType.display(color ?? c.ink, size: 44)),
              Text(label, style: context.text.labelMedium),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Hero card.
      ClipRRect(
        borderRadius: Radii.r10,
        child: Container(
          color: c.accent,
          padding: const EdgeInsets.all(Space.xl),
          child: Stack(children: [
            Positioned(right: -10, bottom: -30, child: Text('${s.year}', style: MvType.display(c.onAccent.withValues(alpha: 0.12), size: 120))),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('YOUR ${s.year} IN MANGA', style: MvType.kicker(c.onAccent)),
              const SizedBox(height: Space.sm),
              Text(s.personality.toUpperCase(), style: MvType.display(c.onAccent, size: 40)),
              const SizedBox(height: Space.sm),
              Text(
                s.topGenres.isEmpty ? 'A year of discovery.' : 'Powered by ${s.topGenres.take(2).map((g) => g.$1).join(' and ')}.',
                style: context.text.bodyLarge?.copyWith(color: c.onAccent),
              ),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: Space.md),
      Row(children: [
        big('${s.added.length}', 'manga added'),
        const SizedBox(width: Space.md),
        big('${s.completed.length}', 'completed', color: c.completed),
      ]),
      const SizedBox(height: Space.md),
      Row(children: [
        big(s.chaptersTracked > 0 ? '${s.chaptersTracked}' : '—', 'chapters tracked'),
        const SizedBox(width: Space.md),
        big(s.averageRating?.toStringAsFixed(1) ?? '—', 'avg rating · ${s.ratingsGiven} rated', color: c.gold),
      ]),
      if (s.favourites.isNotEmpty) ...[
        const SectionHeader(kicker: 'Favourites', jp: '推し', title: 'Your top-rated this year', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.md)),
        SizedBox(
          height: 190,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: s.favourites.length,
            separatorBuilder: (_, _) => const SizedBox(width: Space.md),
            itemBuilder: (_, i) => SizedBox(width: 110, child: MangaCard(manga: s.favourites[i], width: 110, rank: i + 1)),
          ),
        ),
      ],
      if (s.topGenres.isNotEmpty) ...[
        const SectionHeader(kicker: 'Taste', jp: '好み', title: 'Top genres', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.md)),
        for (final (g, n) in s.topGenres)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: Row(children: [
              SizedBox(width: 120, child: Text(g, style: context.text.titleSmall)),
              Expanded(
                child: ClipRRect(
                  borderRadius: Radii.r4,
                  child: LinearProgressIndicator(value: n / s.topGenres.first.$2, minHeight: 10),
                ),
              ),
              SizedBox(width: 36, child: Text('$n', textAlign: TextAlign.end, style: context.text.labelMedium)),
            ]),
          ),
      ],
      if (s.completed.isNotEmpty) ...[
        const SectionHeader(kicker: 'Finished', jp: '完結', title: 'Completed this year', padding: EdgeInsets.fromLTRB(0, Space.xl, 0, Space.md)),
        SizedBox(
          height: 190,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: s.completed.length,
            separatorBuilder: (_, _) => const SizedBox(width: Space.md),
            itemBuilder: (_, i) => SizedBox(width: 110, child: MangaCard(manga: s.completed[i].manga, width: 110)),
          ),
        ),
      ],
      const SizedBox(height: Space.lg),
      Panel(
        child: Row(children: [
          Expanded(child: _Mini(value: '${s.reviews}', label: 'reviews written')),
          Expanded(child: _Mini(value: '${s.likesReceived}', label: 'likes on reviews')),
          Expanded(child: _Mini(value: '${s.discussions}', label: 'threads started')),
        ]),
      ),
      const SizedBox(height: Space.md),
      TextButton(onPressed: () => Routes.collection(context, 'highlyRated'), child: const Text('Find what to read next year →')),
    ]);
  }
}

class _Mini extends StatelessWidget {
  const _Mini({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(children: [
        Text(value, style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        Text(label, textAlign: TextAlign.center, style: context.text.labelSmall),
      ]);
}
