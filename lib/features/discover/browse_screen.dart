import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/anilist/manga_query.dart';
import '../../data/models/manga.dart';
import '../../state/paged.dart';
import '../../state/providers.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/states.dart';

/// Full discovery browser: combinable filters, sort, grid/list, infinite scroll.
class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({super.key, this.genre});
  final String? genre;

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  late MangaQuery _query = MangaQuery(genres: widget.genre == null ? const [] : [widget.genre!]);
  bool _grid = true;

  /// The query for the current Manga/Anime switch. Format filters belong to one
  /// side, so switching drops them.
  MangaQuery _effective(MediaKind kind) =>
      _query.kind == kind ? _query : _query.copyWith(kind: kind, type: () => null);

  Future<void> _openFilters() async {
    final next = await showModalBottomSheet<MangaQuery>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FilterSheet(initial: _effective(ref.read(mediaKindProvider))),
    );
    if (next != null) setState(() => _query = next);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    _query = _effective(ref.watch(mediaKindProvider));
    final g = widget.genre == null ? null : Genres.info(widget.genre!);
    final title = g?.name ?? 'Browse';
    return Scaffold(
      body: PagedMangaView(
        args: MangaSearchArgs(_query),
        grid: _grid,
        heroPrefix: 'browse',
        header: [
          SliverAppBar(leading: const BackOrHome(), 
            pinned: true,
            expandedHeight: g != null ? 150 : null,
            title: Text(title),
            flexibleSpace: g == null
                ? null
                : FlexibleSpaceBar(
                    background: Stack(fit: StackFit.expand, children: [
                      ColoredBox(color: g.color.withValues(alpha: 0.18)),
                      Halftone(color: g.color.withValues(alpha: 0.35), fade: HalftoneFade.down),
                      Positioned(
                        right: 16,
                        bottom: -26,
                        child: Text(g.glyph, style: MvType.native(g.color.withValues(alpha: 0.6), size: 130).copyWith(fontWeight: FontWeight.w900)),
                      ),
                    ]),
                  ),
            actions: [
              IconButton(
                tooltip: _grid ? 'List view' : 'Grid view',
                onPressed: () => setState(() => _grid = !_grid),
                icon: Icon(_grid ? Icons.view_list_rounded : Icons.grid_view_rounded),
              ),
            ],
          ),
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
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, Space.md, Space.gutter, Space.md),
                child: Row(children: [
                  Badge(
                    isLabelVisible: _query.activeFilterCount > 0,
                    label: Text('${_query.activeFilterCount}'),
                    backgroundColor: c.accent,
                    textColor: c.onAccent,
                    child: OutlinedButton.icon(onPressed: _openFilters, icon: const Icon(Icons.tune_rounded, size: 18), label: const Text('Filters')),
                  ),
                  const SizedBox(width: Space.sm),
                  PopupMenuButton<MangaSort>(
                    tooltip: 'Sort',
                    initialValue: _query.sort,
                    onSelected: (s) => setState(() => _query = _query.copyWith(sort: s)),
                    itemBuilder: (_) => [for (final s in MangaSort.values) PopupMenuItem(value: s, child: Text(s.label))],
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(border: Border.all(color: c.line), borderRadius: Radii.r6),
                      child: Row(children: [
                        const Icon(Icons.swap_vert_rounded, size: 18),
                        const SizedBox(width: 6),
                        Text(_query.sort.label, style: context.text.labelLarge),
                      ]),
                    ),
                  ),
                  const Spacer(),
                  if (_query.activeFilterCount > 0)
                    TextButton(onPressed: () => setState(() => _query = _query.clearedFilters()), child: const Text('Clear')),
                ]),
              ),
            ),
          ),
          if (_query.activeFilterCount > 0)
            SliverToBoxAdapter(
              child: MaxWidth(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final g in _query.genres)
                      InputChip(label: Text(g), onDeleted: () => setState(() => _query = _query.copyWith(genres: [..._query.genres]..remove(g)))),
                    if (_query.status != null)
                      InputChip(label: Text(_query.status!.labelFor(_query.kind)), onDeleted: () => setState(() => _query = _query.copyWith(status: () => null))),
                    if (_query.type != null)
                      InputChip(label: Text(_query.type!.label), onDeleted: () => setState(() => _query = _query.copyWith(type: () => null))),
                    if (_query.demographic != null)
                      InputChip(label: Text(_query.demographic!), onDeleted: () => setState(() => _query = _query.copyWith(demographic: () => null))),
                    if (_query.minScore != null)
                      InputChip(label: Text('Score ${(_query.minScore! / 10).toStringAsFixed(1)}+'), onDeleted: () => setState(() => _query = _query.copyWith(minScore: () => null))),
                    if (_query.minPopularity != null)
                      InputChip(label: Text('${compactNumber(_query.minPopularity!)}+ ${_query.isAnime ? 'watchers' : 'readers'}'), onDeleted: () => setState(() => _query = _query.copyWith(minPopularity: () => null))),
                    if (_query.yearFrom != null || _query.yearTo != null)
                      InputChip(
                        label: Text('${_query.yearFrom ?? '…'}–${_query.yearTo ?? 'now'}'),
                        onDeleted: () => setState(() => _query = _query.copyWith(yearFrom: () => null, yearTo: () => null)),
                      ),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Infinite grid/list for a [MangaSearchArgs] with all loading/empty/error states.
class PagedMangaView extends ConsumerStatefulWidget {
  const PagedMangaView({super.key, required this.args, required this.header, this.grid = true, this.heroPrefix = 'paged'});
  final MangaSearchArgs args;
  final List<Widget> header;
  final bool grid;
  final String heroPrefix;

  @override
  ConsumerState<PagedMangaView> createState() => _PagedMangaViewState();
}

class _PagedMangaViewState extends ConsumerState<PagedMangaView> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 800) {
        ref.read(mangaSearchProvider(widget.args).notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Paged<Manga> feed = ref.watch(mangaSearchProvider(widget.args));
    final notifier = ref.read(mangaSearchProvider(widget.args).notifier);
    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: CustomScrollView(controller: _scroll, slivers: [
        ...widget.header,
        if (feed.isInitialLoading)
          const SliverToBoxAdapter(child: MaxWidth(child: CoverGridSkeleton()))
        else if (feed.error != null && feed.items.isEmpty)
          SliverFillRemaining(hasScrollBody: false, child: ErrorState(error: feed.error!, onRetry: notifier.refresh))
        else if (feed.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyState(glyph: '空', title: 'Nothing matches', message: 'Loosen a filter or two and try again.', icon: Icons.filter_alt_off),
          )
        else if (widget.grid)
          SliverMangaGrid(items: feed.items, heroPrefix: widget.heroPrefix)
        else
          SliverList.builder(
            itemCount: feed.items.length,
            itemBuilder: (_, i) => MaxWidth(child: MangaListTile(manga: feed.items[i], heroPrefix: widget.heroPrefix)),
          ),
        SliverToBoxAdapter(
          child: feed.loading && feed.loadedOnce
              ? const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()))
              : feed.error != null && feed.items.isNotEmpty
                  ? InlineError(error: feed.error!, onRetry: notifier.loadMore)
                  : const SizedBox(height: Space.xxxl),
        ),
      ]),
    );
  }
}

class FilterSheet extends StatefulWidget {
  const FilterSheet({super.key, required this.initial});
  final MangaQuery initial;

  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  late MangaQuery q = widget.initial;
  static final _thisYear = DateTime.now().year;

  @override
  Widget build(BuildContext context) {
    Widget section(String title, Widget child) => Padding(
          padding: const EdgeInsets.only(bottom: Space.xl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: context.text.titleMedium),
            const SizedBox(height: Space.md),
            child,
          ]),
        );
    final years = RangeValues((q.yearFrom ?? 1970).toDouble(), (q.yearTo ?? _thisYear).toDouble());
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.sm, Space.sm),
          child: Row(children: [
            Expanded(child: Text('Filters', style: context.text.headlineSmall)),
            TextButton(onPressed: () => setState(() => q = q.clearedFilters()), child: const Text('Reset')),
          ]),
        ),
        Expanded(
          child: ListView(controller: scroll, padding: const EdgeInsets.symmetric(horizontal: Space.gutter), children: [
            section(
              'Genres',
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final g in Genres.all)
                  FilterChip(
                    label: Text(g.name),
                    selected: q.genres.contains(g.name),
                    onSelected: (v) => setState(() => q = q.copyWith(genres: v ? [...q.genres, g.name] : ([...q.genres]..remove(g.name)))),
                  ),
              ]),
            ),
            section(
              q.isAnime ? 'Airing status' : 'Publication status',
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final s in PubStatus.values)
                  ChoiceChip(label: Text(s.labelFor(q.kind)), selected: q.status == s, onSelected: (v) => setState(() => q = q.copyWith(status: () => v ? s : null))),
              ]),
            ),
            section(
              'Type',
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in MangaType.forKind(q.kind))
                  ChoiceChip(label: Text(t.label), selected: q.type == t, onSelected: (v) => setState(() => q = q.copyWith(type: () => v ? t : null))),
              ]),
            ),
            section(
              'Demographic',
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final d in kDemographics)
                  ChoiceChip(label: Text(d), selected: q.demographic == d, onSelected: (v) => setState(() => q = q.copyWith(demographic: () => v ? d : null))),
              ]),
            ),
            section(
              'Minimum score: ${q.minScore == null ? 'any' : (q.minScore! / 10).toStringAsFixed(1)}',
              Slider(
                value: (q.minScore ?? 0).toDouble(),
                max: 90,
                divisions: 18,
                label: q.minScore == null ? 'Any' : (q.minScore! / 10).toStringAsFixed(1),
                onChanged: (v) => setState(() => q = q.copyWith(minScore: () => v == 0 ? null : v.round())),
              ),
            ),
            section(
              'Popularity',
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final p in const [1000, 10000, 50000, 100000])
                  ChoiceChip(
                    label: Text('${compactNumber(p)}+ ${q.isAnime ? 'watchers' : 'readers'}'),
                    selected: q.minPopularity == p,
                    onSelected: (v) => setState(() => q = q.copyWith(minPopularity: () => v ? p : null)),
                  ),
              ]),
            ),
            section(
              'Release year: ${q.yearFrom ?? 'any'} – ${q.yearTo ?? 'now'}',
              RangeSlider(
                values: years,
                min: 1970,
                max: _thisYear.toDouble(),
                divisions: _thisYear - 1970,
                labels: RangeLabels('${years.start.round()}', '${years.end.round()}'),
                onChanged: (r) => setState(() => q = q.copyWith(
                      yearFrom: () => r.start.round() <= 1970 ? null : r.start.round(),
                      yearTo: () => r.end.round() >= _thisYear ? null : r.end.round(),
                    )),
              ),
            ),
            section(
              'Sort by',
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final s in MangaSort.values)
                  ChoiceChip(label: Text(s.label), selected: q.sort == s, onSelected: (_) => setState(() => q = q.copyWith(sort: s))),
              ]),
            ),
            if (!q.isAnime) Text('Tip: to filter by author, use Search → Authors.', style: context.text.bodySmall),
            const SizedBox(height: Space.xl),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.md),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: () => Navigator.pop(context, q), child: const Text('Show results')),
            ),
          ),
        ),
      ]),
    );
  }
}

/// "See all" destination for discovery shelves.
class CollectionScreen extends ConsumerWidget {
  const CollectionScreen({super.key, required this.collectionKey});
  final String collectionKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final col = DiscoveryCollection.byName(collectionKey);
    if (col == null) {
      return Scaffold(appBar: AppBar(leading: const BackOrHome()), body: const EmptyState(title: 'Collection not found', message: 'This shelf does not exist.'));
    }
    final c = context.mv;
    final kind = ref.watch(mediaKindProvider);
    final header = SliverToBoxAdapter(
      child: MaxWidth(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.lg),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Kicker(col.title, jp: col.kicker),
            const SizedBox(height: Space.sm),
            Text(col.title.toUpperCase(), style: MvType.display(c.ink, size: 40)),
            Text(col.subtitle, style: context.text.bodyMedium?.copyWith(color: c.inkMuted)),
          ]),
        ),
      ),
    );
    if (col.query == null) {
      final top = ref.watch(communityTopProvider);
      return Scaffold(
        appBar: AppBar(leading: const BackOrHome()),
        body: CustomScrollView(slivers: [
          header,
          ...top.when(
            loading: () => [const SliverToBoxAdapter(child: ListSkeleton())],
            error: (e, _) => [SliverToBoxAdapter(child: ErrorState(error: e, onRetry: () => ref.invalidate(communityTopProvider)))],
            data: (list) => list.isEmpty
                ? [
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyState(glyph: '推', title: 'No community ratings yet', message: 'Rate titles you have read or watched — the top picks appear here.'),
                    ),
                  ]
                : [
                    SliverList.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) => MaxWidth(
                        child: MangaListTile(
                          manga: list[i].manga,
                          heroPrefix: 'cf',
                          extra: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'ToonBound ${list[i].average.toStringAsFixed(1)} · ${list[i].count} rating${list[i].count == 1 ? '' : 's'}',
                              style: context.text.labelSmall?.copyWith(color: c.accent),
                            ),
                          ),
                          onTap: () => Routes.manga(context, list[i].manga),
                        ),
                      ),
                    ),
                  ],
          ),
        ]),
      );
    }
    return Scaffold(
      body: PagedMangaView(
        args: MangaSearchArgs(col.query!.forKind(kind)),
        heroPrefix: 'col-${col.name}',
        header: [const SliverAppBar(leading: BackOrHome(), pinned: true), header],
      ),
    );
  }
}
