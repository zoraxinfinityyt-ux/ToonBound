import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/anilist/manga_query.dart';
import '../../data/models/manga.dart';
import '../../state/providers.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/states.dart';
import '../auth/onboarding_screen.dart';

class DiscoverScreen extends ConsumerWidget {
  const DiscoverScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final collections = ref.watch(collectionsProvider);
    final community = ref.watch(communityTopProvider).value ?? const [];
    final anime = ref.watch(mediaKindProvider) == MediaKind.anime;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(collectionsProvider);
          ref.invalidate(communityTopProvider);
          try {
            await ref.read(collectionsProvider.future);
          } catch (_) {}
        },
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: SafeArea(
              bottom: false,
              child: MaxWidth(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, Space.md),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Kicker('Discover', jp: '探索'),
                    const SizedBox(height: Space.sm),
                    Text(anime ? 'WHAT TO WATCH NEXT' : 'WHAT TO READ NEXT', style: MvType.display(c.ink, size: 40)),
                    const SizedBox(height: Space.md),
                    const MediaKindSwitch(),
                    const SizedBox(height: Space.lg),
                    _SearchEntry(onTap: () => Routes.search(context)),
                    const SizedBox(height: Space.md),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => Routes.browse(context),
                          icon: const Icon(Icons.tune_rounded, size: 18),
                          label: const Text('Filter & sort'),
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => Routes.collection(context, 'highlyRated'),
                          icon: const Icon(Icons.emoji_events_outlined, size: 18),
                          label: const Text('Top rated'),
                        ),
                      ),
                    ]),
                  ]),
                ),
              ),
            ),
          ),
          const SliverToBoxAdapter(
            child: MaxWidth(child: SectionHeader(kicker: 'Genres', jp: 'ジャンル', title: 'Browse by genre')),
          ),
          SliverToBoxAdapter(
            child: MaxWidth(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 190,
                    mainAxisExtent: 64,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: Genres.all.length,
                  itemBuilder: (_, i) => GenreTile(info: Genres.all[i], onTap: () => Routes.genre(context, Genres.all[i].name)),
                ),
              ),
            ),
          ),
          ...collections.when(
            loading: () => [
              for (var i = 0; i < 3; i++) ...[
                const SliverToBoxAdapter(child: MaxWidth(child: SectionHeader(title: '···'))),
                const SliverToBoxAdapter(child: CoverRailSkeleton()),
              ],
            ],
            error: (e, _) => [
              SliverToBoxAdapter(child: ErrorState(error: e, onRetry: () => ref.invalidate(collectionsProvider))),
            ],
            data: (map) => [
              for (final col in DiscoveryCollection.values)
                if (col == DiscoveryCollection.communityFavorites && community.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: MaxWidth(
                      child: SectionHeader(
                        kicker: col.title,
                        jp: col.kicker,
                        title: col.title,
                        subtitle: col.subtitle,
                        onSeeAll: () => Routes.collection(context, col.name),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(child: MaxWidth(child: MangaRail(items: [for (final r in community) r.manga], heroPrefix: col.name))),
                ] else if ((map[col] ?? const []).isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: MaxWidth(
                      child: SectionHeader(
                        kicker: col.title,
                        jp: col.kicker,
                        title: col.title,
                        subtitle: col.subtitle,
                        onSeeAll: () => Routes.collection(context, col.name),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(child: MaxWidth(child: MangaRail(items: map[col]!, heroPrefix: col.name))),
                ],
            ],
          ),
          const SliverToBoxAdapter(child: SizedBox(height: Space.xxxl)),
        ]),
      ),
    );
  }
}

class _SearchEntry extends StatelessWidget {
  const _SearchEntry({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return Hero(
      tag: 'search-field',
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(borderRadius: Radii.r6, side: BorderSide(color: c.line)),
        child: InkWell(
          onTap: onTap,
          borderRadius: Radii.r6,
          child: SizedBox(
            height: 52,
            child: Row(children: [
              const SizedBox(width: 14),
              Icon(Icons.search_rounded, color: c.inkMuted),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Titles, authors, Japanese names…', style: context.text.bodyMedium?.copyWith(color: c.inkFaint)),
              ),
              Container(
                margin: const EdgeInsets.only(right: 10),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(border: Border.all(color: c.line), borderRadius: Radii.r4),
                child: Text('検索', style: MvType.native(c.inkFaint, size: 11)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
