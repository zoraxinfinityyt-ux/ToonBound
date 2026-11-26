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
import '../../widgets/community_widgets.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';

enum LibrarySort {
  updated('Recently updated'),
  added('Recently added'),
  alphabetical('Alphabetical'),
  rating('Highest rated'),
  status('Status');

  const LibrarySort(this.label);
  final String label;
}

/// Filters/sorts a library in memory (libraries are bounded per user).
List<LibraryEntry> applyLibraryView(
  List<LibraryEntry> all, {
  LibraryStatus? status,
  String query = '',
  String? genre,
  LibrarySort sort = LibrarySort.updated,
}) {
  final q = query.trim().toLowerCase();
  final out = all.where((e) {
    if (status != null && e.status != status) return false;
    if (genre != null && !e.manga.genres.contains(genre)) return false;
    if (q.isNotEmpty) {
      final m = e.manga;
      final hay = '${m.title} ${m.titleEnglish ?? ''} ${m.titleNative ?? ''}'.toLowerCase();
      if (!hay.contains(q)) return false;
    }
    return true;
  }).toList();
  switch (sort) {
    case LibrarySort.updated:
      out.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    case LibrarySort.added:
      out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    case LibrarySort.alphabetical:
      out.sort((a, b) => a.manga.displayTitle.toLowerCase().compareTo(b.manga.displayTitle.toLowerCase()));
    case LibrarySort.rating:
      out.sort((a, b) {
        final r = (b.myRating ?? -1).compareTo(a.myRating ?? -1);
        return r != 0 ? r : (b.manga.averageScore ?? 0).compareTo(a.manga.averageScore ?? 0);
      });
    case LibrarySort.status:
      out.sort((a, b) {
        final s = a.status.index.compareTo(b.status.index);
        return s != 0 ? s : b.updatedAt.compareTo(a.updatedAt);
      });
  }
  return out;
}

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 5, vsync: this)..addListener(() => setState(() {}));
  final _search = TextEditingController();
  LibrarySort _sort = LibrarySort.updated;
  String? _genre;
  bool _grid = true;

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  LibraryStatus? get _status => _tabs.index == 0 ? null : LibraryStatus.values[_tabs.index - 1];

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final signedIn = ref.watch(uidProvider) != null;
    if (!signedIn) {
      return Scaffold(
        body: SafeArea(
          child: EmptyState(
            glyph: '棚',
            title: 'Your manga shelf',
            message: Env.hasBackend
                ? 'Sign in to track what you\'re reading, what\'s next, and everything you\'ve finished.'
                : 'Libraries need the Supabase backend. Configure env.json to enable accounts.',
            actionLabel: Env.hasBackend ? 'Sign in' : null,
            onAction: Env.hasBackend ? () => Routes.login(context) : null,
          ),
        ),
      );
    }

    final lib = ref.watch(libraryProvider);
    final kind = ref.watch(mediaKindProvider);
    final anime = kind == MediaKind.anime;
    final all = (lib.value ?? const <LibraryEntry>[]).where((e) => e.manga.kind == kind).toList();
    final counts = {for (final s in LibraryStatus.values) s: all.where((e) => e.status == s).length};
    final genres = {for (final e in all) ...e.manga.genres}.toList()..sort();
    final items = applyLibraryView(all, status: _status, query: _search.text, genre: _genre, sort: _sort);

    return Scaffold(
      body: NestedScrollView(
        headerSliverBuilder: (_, _) => [
          SliverToBoxAdapter(
            child: SafeArea(
              bottom: false,
              child: MaxWidth(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.gutter, 0),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Kicker('Library', jp: '本棚'),
                        const SizedBox(height: Space.sm),
                        Text('MY SHELF', style: MvType.display(c.ink, size: 40)),
                        Text('${all.length} ${anime ? 'anime' : 'manga'} · ${counts[LibraryStatus.completed]} completed', style: context.text.bodySmall),
                      ]),
                    ),
                    IconButton(
                      tooltip: _grid ? 'List view' : 'Grid view',
                      onPressed: () => setState(() => _grid = !_grid),
                      icon: Icon(_grid ? Icons.view_list_rounded : Icons.grid_view_rounded),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'More',
                      onSelected: (v) => context.push(v),
                      itemBuilder: (_) => [
                        PopupMenuItem(value: '/shelves', child: _MenuLine(Icons.bookmarks_outlined, 'My shelves')),
                        PopupMenuItem(value: '/wrapped', child: _MenuLine(Icons.auto_awesome_outlined, 'Year in review')),
                        PopupMenuItem(value: '/import', child: _MenuLine(Icons.download_outlined, 'Import from AniList / MAL')),
                      ],
                    ),
                  ]),
                ),
              ),
            ),
          ),
          const SliverToBoxAdapter(
            child: MaxWidth(
              child: Padding(
                padding: EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, 0),
                child: Align(alignment: Alignment.centerLeft, child: MediaKindSwitch()),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: MaxWidth(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 0),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Search your library',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear',
                                onPressed: () => setState(_search.clear),
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  PopupMenuButton<LibrarySort>(
                    tooltip: 'Sort',
                    initialValue: _sort,
                    onSelected: (s) => setState(() => _sort = s),
                    itemBuilder: (_) => [for (final s in LibrarySort.values) PopupMenuItem(value: s, child: Text(s.label))],
                    child: _SquareButton(icon: Icons.swap_vert_rounded, label: _sort.label),
                  ),
                  const SizedBox(width: Space.sm),
                  PopupMenuButton<String>(
                    tooltip: 'Filter by genre',
                    onSelected: (g) => setState(() => _genre = g == '__all' ? null : g),
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: '__all', child: Text('All genres')),
                      for (final g in genres) PopupMenuItem(value: g, child: Text(g)),
                    ],
                    child: _SquareButton(icon: Icons.filter_list_rounded, label: _genre ?? 'Genre', active: _genre != null),
                  ),
                ]),
              ),
            ),
          ),
          const SliverToBoxAdapter(child: MaxWidth(child: LibraryUpdatesBanner())),
          SliverToBoxAdapter(
            child: MaxWidth(
              child: TabBar(
                controller: _tabs,
                isScrollable: true,
                padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                tabs: [
                  Tab(text: 'All ${all.length}'),
                  for (final s in LibraryStatus.values) Tab(text: '${s.labelFor(kind)} ${counts[s]}'),
                ],
              ),
            ),
          ),
        ],
        body: RefreshIndicator(
          onRefresh: () => ref.refresh(libraryProvider.future),
          child: lib.isLoading && !lib.hasValue
              ? const SingleChildScrollView(child: MaxWidth(child: CoverGridSkeleton()))
              : lib.hasError && !lib.hasValue
                  ? ListView(children: [ErrorState(error: lib.error!, onRetry: () => ref.invalidate(libraryProvider))])
                  : items.isEmpty
                      ? ListView(children: [_emptyFor(context, all.isEmpty, anime)])
                      : CustomScrollView(slivers: [
                          const SliverToBoxAdapter(child: SizedBox(height: Space.lg)),
                          if (_grid)
                            SliverMangaGrid(
                              items: [for (final e in items) e.manga],
                              heroPrefix: 'lib',
                              statusFor: (m) {
                                final e = items.firstWhere((x) => x.manga.id == m.id);
                                return e.progressLabel ?? (e.myRating != null ? 'You rated ${e.myRating}/10' : e.statusLabel);
                              },
                            )
                          else
                            SliverList.builder(
                              itemCount: items.length,
                              itemBuilder: (_, i) => MaxWidth(child: _LibraryRow(entry: items[i])),
                            ),
                          const SliverToBoxAdapter(child: SizedBox(height: Space.xxxl)),
                        ]),
        ),
      ),
    );
  }

  Widget _emptyFor(BuildContext context, bool libraryEmpty, bool anime) {
    void explore() => context.go('/discover');
    if (anime && _search.text.isEmpty && _genre == null) {
      return switch (_status) {
        null => EmptyState(glyph: '映', title: 'No anime on your shelf yet', message: 'Find a show you love and add it — Watching, Want to Watch, Completed.', actionLabel: 'Explore anime', onAction: explore),
        LibraryStatus.reading => EmptyState(glyph: '観', title: 'Nothing in progress', message: 'Mark an anime as Watching to keep it front and center on Home.', actionLabel: 'Find something to watch', onAction: explore),
        LibraryStatus.wantToRead => EmptyState(glyph: '願', title: 'Watchlist is empty', message: 'Save shows you want to watch next.', actionLabel: 'Explore', onAction: explore),
        LibraryStatus.completed => const EmptyState(glyph: '完', title: 'No finished shows yet', message: 'Completed anime land here — along with your ratings.'),
        LibraryStatus.dropped => const EmptyState(glyph: '止', title: 'Nothing dropped', message: "Anime you've stopped watching will show up here."),
      };
    }
    if (_search.text.isNotEmpty || _genre != null) {
      return EmptyState(
        glyph: '無',
        title: 'No matches on your shelf',
        message: 'Nothing in this view matches your search or genre filter.',
        actionLabel: 'Clear filters',
        onAction: () => setState(() {
          _search.clear();
          _genre = null;
        }),
      );
    }
    return switch (_status) {
      null => Column(mainAxisSize: MainAxisSize.min, children: [
          EmptyState(glyph: '棚', title: 'Your shelf is empty', message: 'Find a manga you love and add it — your collection starts here.', actionLabel: 'Explore manga', onAction: explore),
          TextButton.icon(onPressed: () => context.push('/import'), icon: const Icon(Icons.download_outlined), label: const Text('Or import your AniList / MyAnimeList list')),
        ]),
      LibraryStatus.reading => EmptyState(glyph: '読', title: 'Nothing in progress', message: 'Mark a manga as Reading to keep it front and center on Home.', actionLabel: 'Find something to read', onAction: explore),
      LibraryStatus.wantToRead => EmptyState(glyph: '願', title: 'Wishlist is empty', message: 'Your reading wishlist is empty. Discover manga and save your next adventure.', actionLabel: 'Explore', onAction: explore),
      LibraryStatus.completed => EmptyState(glyph: '完', title: 'No finished series yet', message: 'Completed manga land here — along with your ratings.', actionLabel: 'Browse completed series', onAction: () => Routes.collection(context, 'completedSeries')),
      LibraryStatus.dropped => const EmptyState(glyph: '止', title: 'Nothing dropped', message: "Manga you've stopped reading will show up here. Clean slate!"),
    };
  }
}

class _SquareButton extends StatelessWidget {
  const _SquareButton({required this.icon, required this.label, this.active = false});
  final IconData icon;
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final wide = Breakpoints.isWide(context);
    return Container(
      height: 48,
      padding: EdgeInsets.symmetric(horizontal: wide ? 12 : 12),
      decoration: BoxDecoration(
        color: active ? c.accentSoft : c.surface,
        border: Border.all(color: active ? c.accent : c.line),
        borderRadius: Radii.r6,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 18, color: active ? c.accent : c.ink),
        if (wide) ...[const SizedBox(width: 6), Text(label, style: context.text.labelLarge)],
      ]),
    );
  }
}

class _LibraryRow extends ConsumerWidget {
  const _LibraryRow({required this.entry});
  final LibraryEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    return MangaListTile(
      manga: entry.manga,
      heroPrefix: 'libl',
      extra: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Tag(entry.statusLabel, icon: entry.statusIcon, color: entry.status.color(c), onTap: () => showLibrarySheet(context, ref, entry.manga)),
            const SizedBox(width: 8),
            if (entry.myRating != null) Tag('You: ${entry.myRating}/10', color: c.gold),
            const Spacer(),
            Text(entry.progressLabel ?? ago(entry.updatedAt), style: context.text.labelSmall?.copyWith(color: c.inkFaint)),
          ]),
          if (entry.progressFraction != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: ClipRRect(borderRadius: Radii.r4, child: LinearProgressIndicator(value: entry.progressFraction, minHeight: 4)),
            ),
        ]),
      ),
      trailing: IconButton(
        tooltip: 'Change status',
        icon: Icon(Icons.more_vert, color: c.inkMuted),
        onPressed: () => showLibrarySheet(context, ref, entry.manga),
      ),
    );
  }
}

/// "What's new on your shelf": AniList changes since the reader last looked.
class LibraryUpdatesBanner extends ConsumerWidget {
  const LibraryUpdatesBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updates = ref.watch(libraryUpdatesProvider).value ?? const <LibraryUpdate>[];
    if (updates.isEmpty) return const SizedBox.shrink();
    final c = context.mv;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, 0),
      child: Panel(
        borderColor: c.accent.withValues(alpha: 0.5),
        onTap: () => showUpdatesSheet(context, ref, updates),
        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
        child: Row(children: [
          Icon(Icons.new_releases_outlined, color: c.accent),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${updates.length} update${updates.length == 1 ? '' : 's'} on your shelf', style: context.text.titleSmall),
              Text(
                updates.take(2).map((u) => '${u.fresh.displayTitle}: ${u.changes.first}').join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall,
              ),
            ]),
          ),
          Icon(Icons.chevron_right, color: c.inkFaint),
        ]),
      ),
    );
  }
}

Future<void> showUpdatesSheet(BuildContext context, WidgetRef ref, List<LibraryUpdate> updates) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (ctx, scroll) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.sm, Space.sm),
          child: Row(children: [
            Expanded(child: Text("What's new", style: ctx.text.headlineSmall)),
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  await ref.read(libraryProvider.notifier).acknowledgeUpdates([for (final u in updates) u.fresh]);
                  ref.invalidate(libraryUpdatesProvider);
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
              child: const Text('Mark all seen'),
            ),
          ]),
        ),
        Expanded(
          child: ListView.builder(
            controller: scroll,
            itemCount: updates.length,
            itemBuilder: (_, i) {
              final u = updates[i];
              return MangaListTile(
                manga: u.fresh,
                heroPrefix: 'upd',
                onTap: () {
                  Navigator.pop(ctx);
                  Routes.manga(context, u.fresh);
                },
                extra: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final ch in u.changes) Tag(ch, color: ctx.mv.accent, icon: Icons.fiber_new_outlined),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    ),
  );
}

class _MenuLine extends StatelessWidget {
  const _MenuLine(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(children: [Icon(icon, size: 18), const SizedBox(width: 12), Text(label)]);
}
