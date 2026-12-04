import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/manga.dart';
import '../../data/models/social.dart';
import '../../data/repositories/community_repository.dart';
import '../../state/providers.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';

DiscussionFeedArgs fanArtArgs({int? mangaId, String? userId, DiscussionSort sort = DiscussionSort.latest}) =>
    (sort: sort, category: DiscussionCategory.fanArt, mangaId: mangaId, userId: userId, search: null);

Future<void> postFanArt(BuildContext context, WidgetRef ref, {Manga? manga}) async {
  if (await requireAuth(context, ref, reason: 'to post fan art') && context.mounted) Routes.newFanArt(context, manga: manga);
}

/// One fan art tile: the first image, title and artist. Your own posts show
/// their check status ("Checking…", "Removed").
class FanArtTile extends StatelessWidget {
  const FanArtTile({super.key, required this.post});
  final Discussion post;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final status = post.artStatusLabel;
    return Semantics(
      button: true,
      label: 'Fan art: ${post.title} by ${post.author?.name ?? 'a reader'}',
      child: Material(
        color: c.surface,
        borderRadius: Radii.r6,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Routes.discussion(context, post.id),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Stack(fit: StackFit.expand, children: [
                post.imageUrls.isEmpty
                    ? ColoredBox(color: c.surfaceHigh, child: Icon(Icons.palette_outlined, color: c.inkFaint))
                    : MvImage(url: post.imageUrls.first, memWidth: 480),
                if (post.imageUrls.length > 1)
                  Positioned(top: 6, right: 6, child: _Badge('+${post.imageUrls.length - 1}', Colors.black54)),
                if (status != null) Positioned(left: 6, top: 6, child: _Badge(status, post.artStatus == 'blocked' ? c.danger : Colors.black87)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(post.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                Text(
                  [if (post.author != null) '@${post.author!.username}', if (post.likeCount > 0) '♥ ${post.likeCount}'].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall?.copyWith(color: c.inkMuted),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: color, borderRadius: Radii.r4),
        child: Text(text, style: context.text.labelSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
      );
}

const _gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 220,
  childAspectRatio: 0.72,
  crossAxisSpacing: 10,
  mainAxisSpacing: 10,
);

/// Infinite fan art gallery (Community tab, profile Art tab).
class FanArtGallery extends ConsumerWidget {
  const FanArtGallery({super.key, required this.args, this.emptyMessage = 'Drew something from a manga or anime you love? Share it here.', this.onPost});
  final DiscussionFeedArgs args;
  final String emptyMessage;
  final VoidCallback? onPost;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(discussionsFeedProvider(args));
    final n = ref.read(discussionsFeedProvider(args).notifier);
    if (feed.isInitialLoading) return const CoverGridSkeleton();
    if (feed.error != null && feed.items.isEmpty) return ErrorState(error: feed.error!, onRetry: n.refresh);
    if (feed.isEmpty) {
      return EmptyState(glyph: '絵', title: 'No fan art yet', message: emptyMessage, actionLabel: onPost == null ? null : 'Post fan art', onAction: onPost);
    }
    return RefreshIndicator(
      onRefresh: n.refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (s) {
          if (s.metrics.pixels > s.metrics.maxScrollExtent - 600) n.loadMore();
          return false;
        },
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 96),
          gridDelegate: _gridDelegate,
          itemCount: feed.items.length,
          itemBuilder: (_, i) => FanArtTile(post: feed.items[i]),
        ),
      ),
    );
  }
}

/// "Fan art" block on a manga / anime page: up to 6 pieces and a post button.
class FanArtSection extends ConsumerWidget {
  const FanArtSection({super.key, required this.manga});
  final Manga manga;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final args = fanArtArgs(mangaId: manga.id);
    final feed = ref.watch(discussionsFeedProvider(args));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader(
        kicker: 'Fan art',
        jp: '絵',
        title: 'Fan art',
        seeAllLabel: 'Post yours',
        onSeeAll: () => postFanArt(context, ref, manga: manga),
      ),
      if (feed.isInitialLoading)
        const ListSkeleton(count: 1, height: 160)
      else if (feed.error != null)
        InlineError(error: feed.error!, onRetry: () => ref.read(discussionsFeedProvider(args).notifier).refresh())
      else if (feed.items.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: Text('No fan art for ${manga.displayTitle} yet. Drew something? Share it!', style: context.text.bodySmall),
        )
      else
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          gridDelegate: _gridDelegate,
          itemCount: feed.items.length.clamp(0, 6),
          itemBuilder: (_, i) => FanArtTile(post: feed.items[i]),
        ),
    ]);
  }
}

/// On a fan art post: who made it, and (for the author) where the check stands.
class FanArtInfo extends StatelessWidget {
  const FanArtInfo({super.key, required this.post, required this.isMine});
  final Discussion post;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final (IconData, String, Color)? banner = !isMine
        ? null
        : switch (post.artStatus) {
            'checking' => (Icons.hourglass_top_rounded, 'We\'re checking your art. It goes public in a moment if it follows the rules.', c.gold),
            'review' => (Icons.visibility_outlined, 'A moderator is reviewing your art before it goes public.', c.gold),
            'blocked' => (Icons.block_rounded, 'Removed: explicit content isn\'t allowed as fan art. Suggestive art is fine; nudity and sexual content aren\'t.', c.danger),
            _ => null,
          };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.brush_outlined, size: 16, color: c.inkMuted),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            post.artCredit == null ? 'Original art by @${post.author?.username ?? 'the poster'}' : 'Art by ${post.artCredit}',
            style: context.text.labelMedium?.copyWith(color: c.inkMuted),
          ),
        ),
      ]),
      if (banner != null) ...[
        const SizedBox(height: Space.sm),
        Panel(
          borderColor: banner.$3,
          child: Row(children: [
            Icon(banner.$1, color: banner.$3, size: 20),
            const SizedBox(width: Space.sm),
            Expanded(child: Text(banner.$2, style: context.text.bodySmall?.copyWith(color: c.ink))),
          ]),
        ),
      ],
    ]);
  }
}
