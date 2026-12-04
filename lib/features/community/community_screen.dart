import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/env.dart';
import '../../core/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/social.dart';
import '../../data/repositories/community_repository.dart';
import '../../state/providers.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';
import '../reviews/review_screens.dart';
import '../fan_art/fan_art_widgets.dart';

class CommunityScreen extends ConsumerStatefulWidget {
  const CommunityScreen({super.key});

  @override
  ConsumerState<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends ConsumerState<CommunityScreen> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 4, vsync: this);
  DiscussionSort _sort = DiscussionSort.trending;
  DiscussionCategory? _category;
  ReviewSort _reviewSort = ReviewSort.recent;
  final _search = TextEditingController();
  String _q = '';
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  DiscussionFeedArgs get _args => (sort: _q.isEmpty ? _sort : DiscussionSort.latest, category: _category, mangaId: null, userId: null, search: _q.isEmpty ? null : _q);

  Future<void> _compose() async {
    if (await requireAuth(context, ref, reason: 'to start discussions') && mounted) Routes.newDiscussion(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    if (!Env.hasBackend) {
      return const Scaffold(
        body: SafeArea(
          child: EmptyState(
            glyph: '話',
            title: 'Community is offline',
            message: 'Discussions and reviews need the Supabase backend. Add your project keys to env.json and rebuild (see README).',
          ),
        ),
      );
    }
    final onDiscussions = _tabs.index == 0;
    final onArt = _tabs.index == 1;
    final onReviews = _tabs.index == 2;
    return Scaffold(
      floatingActionButton: onArt
          ? FloatingActionButton.extended(
              onPressed: () => postFanArt(context, ref),
              backgroundColor: c.accent,
              foregroundColor: c.onAccent,
              shape: const RoundedRectangleBorder(borderRadius: Radii.r6),
              icon: const Icon(Icons.palette_outlined),
              label: const Text('Post fan art'),
            )
          : !onReviews
          ? FloatingActionButton.extended(
              onPressed: _compose,
              backgroundColor: c.accent,
              foregroundColor: c.onAccent,
              shape: const RoundedRectangleBorder(borderRadius: Radii.r6),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('New thread'),
            )
          : FloatingActionButton.extended(
              onPressed: () async {
                if (await requireAuth(context, ref, reason: 'to write reviews') && context.mounted) Routes.writeReview(context);
              },
              backgroundColor: c.accent,
              foregroundColor: c.onAccent,
              shape: const RoundedRectangleBorder(borderRadius: Radii.r6),
              icon: const Icon(Icons.rate_review_outlined),
              label: const Text('Write review'),
            ),
      body: NestedScrollView(
        headerSliverBuilder: (_, _) => [
          SliverToBoxAdapter(
            child: SafeArea(
              bottom: false,
              child: MaxWidth(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, Space.sm),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Kicker('Community', jp: '仲間'),
                    const SizedBox(height: Space.sm),
                    Text('THE READING ROOM', style: MvType.display(c.ink, size: 40)),
                    Text('Theories, recommendations and hot takes from fellow readers.', style: context.text.bodySmall),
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
                tabs: const [Tab(text: 'Discussions'), Tab(text: 'Fan Art'), Tab(text: 'Reviews'), Tab(text: 'Following')],
              ),
            ),
          ),
          if (onDiscussions) ...[
            SliverToBoxAdapter(
              child: MaxWidth(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 0),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _search,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Search discussions',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _q.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear',
                                  icon: const Icon(Icons.close),
                                  onPressed: () => setState(() {
                                    _search.clear();
                                    _q = '';
                                  }),
                                ),
                        ),
                        onChanged: (v) {
                          _debounce?.cancel();
                          _debounce = Timer(const Duration(milliseconds: 400), () => setState(() => _q = v.trim()));
                        },
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    PopupMenuButton<DiscussionSort>(
                      tooltip: 'Sort',
                      initialValue: _sort,
                      onSelected: (s) => setState(() => _sort = s),
                      itemBuilder: (_) => [for (final s in DiscussionSort.values) PopupMenuItem(value: s, child: Text(s.label))],
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(border: Border.all(color: c.line), borderRadius: Radii.r6, color: c.surface),
                        child: Row(children: [
                          const Icon(Icons.swap_vert_rounded, size: 18),
                          const SizedBox(width: 6),
                          Text(_sort.label, style: context.text.labelLarge),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: MaxWidth(
                child: SizedBox(
                  height: 52,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(Space.gutter, 10, Space.gutter, 0),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(label: const Text('All'), selected: _category == null, onSelected: (_) => setState(() => _category = null)),
                      ),
                      for (final cat in DiscussionCategory.values.where((c) => c != DiscussionCategory.fanArt))
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            avatar: Icon(cat.icon, size: 15),
                            label: Text(cat.label),
                            selected: _category == cat,
                            onSelected: (v) => setState(() => _category = v ? cat : null),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ] else if (onReviews)
            SliverToBoxAdapter(
              child: MaxWidth(
                child: SizedBox(
                  height: 52,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(Space.gutter, 10, Space.gutter, 0),
                    children: [
                      for (final s in ReviewSort.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(label: Text(s.label), selected: _reviewSort == s, onSelected: (_) => setState(() => _reviewSort = s)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
        body: TabBarView(controller: _tabs, children: [
          DiscussionFeedList(
            args: _args,
            emptyTitle: _q.isNotEmpty ? 'No matching threads' : 'No discussions yet',
            emptyMessage: _q.isNotEmpty ? 'Nothing matches "$_q".' : 'Be the first to start a conversation in this space.',
            onCompose: _q.isEmpty ? _compose : null,
          ),
          FanArtGallery(args: fanArtArgs(), onPost: () => postFanArt(context, ref)),
          ReviewFeedList(
            args: (mangaId: null, userId: null, sort: _reviewSort),
            emptyMessage: 'No one has reviewed anything yet. Your take could be the first.',
          ),
          const FollowingFeedList(),
        ]),
      ),
    );
  }
}

class DiscussionFeedList extends ConsumerWidget {
  const DiscussionFeedList({super.key, required this.args, this.emptyTitle = 'No discussions yet', this.emptyMessage = '', this.onCompose});
  final DiscussionFeedArgs args;
  final String emptyTitle;
  final String emptyMessage;
  final VoidCallback? onCompose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = ref.watch(discussionsFeedProvider(args));
    final n = ref.read(discussionsFeedProvider(args).notifier);
    if (feed.isInitialLoading) return const ListSkeleton(count: 4, height: 150);
    if (feed.error != null && feed.items.isEmpty) return ErrorState(error: feed.error!, onRetry: n.refresh);
    if (feed.isEmpty) {
      return EmptyState(glyph: '話', title: emptyTitle, message: emptyMessage, actionLabel: onCompose == null ? null : 'Start a discussion', onAction: onCompose);
    }
    return RefreshIndicator(
      onRefresh: n.refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (s) {
          if (s.metrics.pixels > s.metrics.maxScrollExtent - 500) n.loadMore();
          return false;
        },
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 96),
          itemCount: feed.items.length + 1,
          separatorBuilder: (_, _) => const SizedBox(height: Space.md),
          itemBuilder: (_, i) {
            if (i == feed.items.length) {
              if (feed.loading) return const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()));
              if (feed.error != null) return InlineError(error: feed.error!, onRetry: n.loadMore);
              return const SizedBox.shrink();
            }
            return MaxWidth(max: 820, child: DiscussionCard(discussion: feed.items[i]));
          },
        ),
      ),
    );
  }
}

/// Reviews and discussions from the people you follow.
class FollowingFeedList extends ConsumerWidget {
  const FollowingFeedList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(uidProvider) == null) {
      return EmptyState(
        glyph: '友',
        title: 'Follow readers you like',
        message: 'Sign in and follow people to see their reviews and threads here.',
        actionLabel: 'Sign in',
        onAction: () => requireAuth(context, ref, reason: 'to follow readers'),
      );
    }
    final feed = ref.watch(followingFeedProvider);
    return feed.when(
      loading: () => const ListSkeleton(count: 4, height: 150),
      error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(followingFeedProvider)),
      data: (items) => items.isEmpty
          ? EmptyState(
              glyph: '友',
              title: 'Nothing here yet',
              message: "When readers you follow post reviews or start threads, they'll show up here. Find people in the Discussions and Reviews tabs, then tap Follow on their profile.",
              actionLabel: 'Find readers',
              onAction: () => Routes.search(context),
            )
          : RefreshIndicator(
              onRefresh: () => ref.refresh(followingFeedProvider.future),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 96),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: Space.md),
                itemBuilder: (_, i) {
                  final it = items[i];
                  return MaxWidth(
                    max: 820,
                    child: it.review != null
                        ? ReviewCard(review: it.review!, showManga: true)
                        : DiscussionCard(discussion: it.discussion!),
                  );
                },
              ),
            ),
    );
  }
}
