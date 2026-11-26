import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/env.dart';
import '../../core/routes.dart';
import '../../core/theme/tokens.dart';
import '../../data/anilist/manga_query.dart';
import '../../data/models/manga.dart';
import '../../data/models/social.dart';
import '../../state/providers.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/states.dart';

enum SearchMode { titles, anime, authors, readers }

final _readerSearchProvider = FutureProvider.autoDispose.family<List<Profile>, String>((ref, q) {
  if (!Env.hasBackend || q.trim().length < 2) return Future.value(const <Profile>[]);
  return ref.watch(profileRepoProvider).search(q);
});

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialQuery});
  final String? initialQuery;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final _ctrl = TextEditingController(text: widget.initialQuery ?? '');
  final _focus = FocusNode();
  final _scroll = ScrollController();
  Timer? _debounce;
  late String _q = widget.initialQuery?.trim() ?? '';
  late SearchMode _mode =
      ref.read(mediaKindProvider) == MediaKind.anime ? SearchMode.anime : SearchMode.titles;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  MangaSearchArgs get _args => MangaSearchArgs(
      MangaQuery(search: _q, kind: _mode == SearchMode.anime ? MediaKind.anime : MediaKind.manga));

  void _onScroll() {
    if ((_mode != SearchMode.titles && _mode != SearchMode.anime) || _q.isEmpty) return;
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) {
      ref.read(mangaSearchProvider(_args).notifier).loadMore();
    }
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 380), () {
      if (mounted) setState(() => _q = v.trim());
    });
    setState(() {}); // update clear button
  }

  void _submit(String v) {
    _debounce?.cancel();
    setState(() => _q = v.trim());
    ref.read(recentSearchesProvider.notifier).add(v);
  }

  void _use(String v) {
    _ctrl.text = v;
    _ctrl.selection = TextSelection.collapsed(offset: v.length);
    _submit(v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return Scaffold(
      appBar: AppBar(leading: const BackOrHome(), 
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: Space.md),
          child: Hero(
            tag: 'search-field',
            child: Material(
              color: Colors.transparent,
              child: TextField(
                controller: _ctrl,
                focusNode: _focus,
                autofocus: widget.initialQuery == null,
                textInputAction: TextInputAction.search,
                onChanged: _onChanged,
                onSubmitted: _submit,
                decoration: InputDecoration(
                  hintText: switch (_mode) {
                    SearchMode.titles || SearchMode.anime => 'Title, romaji or 日本語',
                    SearchMode.authors => 'Author or artist',
                    SearchMode.readers => 'Username',
                  },
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _ctrl.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            _ctrl.clear();
                            setState(() => _q = '');
                            _focus.requestFocus();
                          },
                        ),
                ),
              ),
            ),
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, 8),
              child: Row(children: [
                for (final m in SearchMode.values)
                  if (m != SearchMode.readers || Env.hasBackend)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(switch (m) {
                          SearchMode.titles => 'Manga',
                          SearchMode.anime => 'Anime',
                          SearchMode.authors => 'Authors',
                          SearchMode.readers => 'Readers',
                        }),
                        selected: _mode == m,
                        onSelected: (_) => setState(() => _mode = m),
                      ),
                    ),
              ]),
            ),
          ),
        ),
      ),
      body: MaxWidth(
        max: 900,
        child: AnimatedSwitcher(
          duration: Motion.fast,
          child: _q.isEmpty ? _Idle(key: const ValueKey('idle'), onPick: _use) : KeyedSubtree(key: ValueKey('$_mode$_q'), child: _results(c)),
        ),
      ),
    );
  }

  Widget _results(MvColors c) {
    switch (_mode) {
      case SearchMode.titles || SearchMode.anime:
        final feed = ref.watch(mangaSearchProvider(_args));
        if (feed.isInitialLoading) return const ListSkeleton(count: 6, height: 96);
        if (feed.error != null && feed.items.isEmpty) {
          return ErrorState(error: feed.error!, onRetry: () => ref.invalidate(mangaSearchProvider(_args)));
        }
        if (feed.isEmpty) {
          return EmptyState(
            glyph: '無',
            title: 'No manga found',
            message: 'Nothing matches "$_q". Try the romaji or Japanese title, or search authors instead.',
            actionLabel: 'Search authors',
            onAction: () => setState(() => _mode = SearchMode.authors),
          );
        }
        return ListView.builder(
          controller: _scroll,
          itemCount: feed.items.length + 1,
          itemBuilder: (_, i) {
            if (i == feed.items.length) {
              if (feed.loading) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
              if (feed.error != null) return InlineError(error: feed.error!, onRetry: () => ref.read(mangaSearchProvider(_args).notifier).loadMore());
              return const SizedBox(height: 40);
            }
            return MangaListTile(
              manga: feed.items[i],
              heroPrefix: 'search',
              onTap: () {
                ref.read(recentSearchesProvider.notifier).add(_q);
                Routes.manga(context, feed.items[i]);
              },
            );
          },
        );
      case SearchMode.authors:
        return ref.watch(staffSearchProvider(_q)).when(
              loading: () => const ListSkeleton(count: 3, height: 220),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(staffSearchProvider(_q))),
              data: (list) => list.isEmpty
                  ? EmptyState(glyph: '著', title: 'No authors found', message: 'No manga creators match "$_q".')
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final s = list[i];
                        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, Space.md),
                            child: Row(children: [
                              ClipOval(child: SizedBox(width: 44, height: 44, child: MvImage(url: s.imageUrl, memWidth: 44))),
                              const SizedBox(width: Space.md),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(s.name, style: context.text.titleMedium),
                                  Text(
                                    [?s.nativeName, if (s.occupations.isNotEmpty) s.occupations.join(', ')].join(' · '),
                                    style: context.text.bodySmall,
                                  ),
                                ]),
                              ),
                            ]),
                          ),
                          MangaRail(items: s.manga, itemWidth: 110, heroPrefix: 'staff${s.id}'),
                        ]);
                      },
                    ),
            );
      case SearchMode.readers:
        return ref.watch(_readerSearchProvider(_q)).when(
              loading: () => const ListSkeleton(count: 4, height: 64),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(_readerSearchProvider(_q))),
              data: (list) => list.isEmpty
                  ? EmptyState(glyph: '人', title: 'No readers found', message: 'No ToonBound members match "$_q".')
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) => ListTile(
                        leading: Avatar(profile: list[i]),
                        title: Text(list[i].name),
                        subtitle: Text('@${list[i].username}'),
                        onTap: () => Routes.user(context, list[i].username),
                      ),
                    ),
            );
    }
  }
}

/// Recent searches + trending suggestions.
class _Idle extends ConsumerWidget {
  const _Idle({super.key, required this.onPick});
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final recent = ref.watch(recentSearchesProvider);
    final trending = ref.watch(homeFeedProvider).value?.trending ?? const [];
    return ListView(padding: const EdgeInsets.only(bottom: Space.xxl), children: [
      if (recent.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.sm, Space.xs),
          child: Row(children: [
            Expanded(child: Text('Recent searches', style: context.text.titleMedium)),
            TextButton(onPressed: () => ref.read(recentSearchesProvider.notifier).clear(), child: const Text('Clear all')),
          ]),
        ),
        for (final r in recent)
          ListTile(
            dense: true,
            leading: Icon(Icons.history_rounded, color: c.inkMuted),
            title: Text(r, style: context.text.bodyMedium),
            trailing: IconButton(
              tooltip: 'Remove',
              icon: Icon(Icons.close_rounded, size: 18, color: c.inkFaint),
              onPressed: () => ref.read(recentSearchesProvider.notifier).remove(r),
            ),
            onTap: () => onPick(r),
          ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, Space.md),
        child: Text('Trending searches', style: context.text.titleMedium),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in trending.take(10))
            ActionChip(
              avatar: Icon(Icons.trending_up_rounded, size: 16, color: c.accent),
              label: Text(m.displayTitle, overflow: TextOverflow.ellipsis),
              onPressed: () => onPick(m.displayTitle),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, Space.md),
        child: Text('Jump into a genre', style: context.text.titleMedium),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final g in Genres.all.take(12)) Tag(g.name, color: g.color, onTap: () => Routes.genre(context, g.name)),
        ]),
      ),
    ]);
  }
}
