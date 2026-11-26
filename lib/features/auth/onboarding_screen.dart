import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/anilist/manga_query.dart';
import '../../data/models/manga.dart';
import '../../data/models/social.dart';
import '../../state/providers.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/sheets.dart';
import '../../widgets/states.dart';

/// Optional 3-step taste setup that seeds personalization.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

enum _Pick { enjoyed, completed }

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  final _genres = <String>{};
  final _picked = <int, (Manga, _Pick)>{};
  final _formats = <String>{};
  final _demos = <String>{};
  final _extra = <Manga>[];
  bool _saving = false;

  Future<void> _finish({bool skipped = false}) async {
    setState(() => _saving = true);
    try {
      final lib = ref.read(libraryProvider.notifier);
      if (!skipped) {
        for (final (m, kind) in _picked.values) {
          await lib.setStatus(m, kind == _Pick.completed ? LibraryStatus.completed : LibraryStatus.reading);
        }
      }
      final p = await ref.read(profileRepoProvider).update(
            onboarded: true,
            favoriteGenres: skipped ? null : _genres.toList(),
            favoriteManga: skipped ? null : _picked.values.where((v) => v.$2 == _Pick.enjoyed).map((v) => v.$1.id).take(12).toList(),
            preferredFormats: skipped ? null : [..._formats, ..._demos],
          );
      ref.read(sessionProvider.notifier).setProfile(p);
      if (mounted) context.go('/');
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final steps = [_genreStep(), _mangaStep(), _formatStep()];
    final canNext = switch (_step) { 0 => _genres.length >= 2, _ => true };
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Row(children: [
          for (var i = 0; i < 3; i++)
            Expanded(
              child: AnimatedContainer(
                duration: Motion.base,
                height: 3,
                margin: const EdgeInsets.only(right: 6),
                color: i <= _step ? c.accent : c.line,
              ),
            ),
        ]),
        actions: [TextButton(onPressed: _saving ? null : () => _finish(skipped: true), child: const Text('Skip'))],
      ),
      body: MaxWidth(
        max: 900,
        child: AnimatedSwitcher(duration: Motion.base, child: KeyedSubtree(key: ValueKey(_step), child: steps[_step])),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, Space.sm, Space.gutter, Space.md),
          child: MaxWidth(
            max: 900,
            child: Row(children: [
              if (_step > 0) OutlinedButton(onPressed: () => setState(() => _step--), child: const Text('Back')),
              const Spacer(),
              FilledButton(
                onPressed: !canNext || _saving
                    ? null
                    : () => _step < 2 ? setState(() => _step++) : _finish(),
                child: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(_step < 2 ? (canNext ? 'Continue' : 'Pick at least 2') : 'Finish setup'),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _header(String kicker, String jp, String title, String sub) => Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.lg, Space.gutter, Space.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Kicker(kicker, jp: jp),
          const SizedBox(height: Space.md),
          Text(title.toUpperCase(), style: MvType.display(context.mv.ink, size: 38)),
          const SizedBox(height: Space.sm),
          Text(sub, style: context.text.bodyMedium?.copyWith(color: context.mv.inkMuted)),
        ]),
      );

  Widget _genreStep() {
    return CustomScrollView(slivers: [
      SliverToBoxAdapter(child: _header('Step 1 of 3', '好み', 'What do you love?', 'Pick a few genres. We use these to tune your Home feed.')),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 200, mainAxisExtent: 72, crossAxisSpacing: 10, mainAxisSpacing: 10),
          delegate: SliverChildBuilderDelegate((_, i) {
            final g = Genres.all[i];
            final on = _genres.contains(g.name);
            return GenreTile(info: g, selected: on, onTap: () => setState(() => on ? _genres.remove(g.name) : _genres.add(g.name)));
          }, childCount: Genres.all.length),
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
    ]);
  }

  Widget _mangaStep() {
    final feed = ref.watch(homeFeedProvider);
    return CustomScrollView(slivers: [
      SliverToBoxAdapter(
        child: _header('Step 2 of 3', '既読', "What have you read?",
            'Tap once for "enjoyed", twice for "completed". These go straight into your library.'),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.lg),
          child: OutlinedButton.icon(
            onPressed: () async {
              final m = await showMangaPicker(context, title: 'Find a manga you read', allowAnime: false);
              if (m != null) {
                setState(() {
                  if (!_extra.contains(m)) _extra.insert(0, m);
                  _picked[m.id] = (m, _Pick.enjoyed);
                });
              }
            },
            icon: const Icon(Icons.search),
            label: const Text('Search for a title'),
          ),
        ),
      ),
      ...feed.when(
        loading: () => [const SliverToBoxAdapter(child: CoverGridSkeleton())],
        error: (e, _) => [SliverToBoxAdapter(child: ErrorState(error: e, compact: true, onRetry: () => ref.invalidate(homeFeedProvider)))],
        data: (f) {
          final items = [..._extra, ...f.popular.where((m) => !_extra.contains(m)), ...f.trending.where((m) => !_extra.contains(m) && !f.popular.contains(m))];
          return [
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 130, childAspectRatio: 0.54, crossAxisSpacing: 10, mainAxisSpacing: 14),
                delegate: SliverChildBuilderDelegate((_, i) {
                  final m = items[i];
                  final pick = _picked[m.id]?.$2;
                  return _PickableCover(
                    manga: m,
                    pick: pick,
                    onTap: () => setState(() {
                      if (pick == null) {
                        _picked[m.id] = (m, _Pick.enjoyed);
                      } else if (pick == _Pick.enjoyed) {
                        _picked[m.id] = (m, _Pick.completed);
                      } else {
                        _picked.remove(m.id);
                      }
                    }),
                  );
                }, childCount: items.length),
              ),
            ),
          ];
        },
      ),
      const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
    ]);
  }

  Widget _formatStep() {
    Widget group(String title, List<String> options, Set<String> into) => Padding(
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xl),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: context.text.titleMedium),
            const SizedBox(height: Space.md),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final o in options)
                FilterChip(
                  label: Text(o),
                  selected: into.contains(o),
                  onSelected: (v) => setState(() => v ? into.add(o) : into.remove(o)),
                ),
            ]),
          ]),
        );
    return ListView(children: [
      _header('Step 3 of 3', '形式', 'How do you read?', 'Optional — helps us balance what we suggest.'),
      group('Formats', MangaType.values.map((t) => t.label).toList(), _formats),
      group('Demographics', kDemographics, _demos),
    ]);
  }
}

class _PickableCover extends StatelessWidget {
  const _PickableCover({required this.manga, required this.pick, required this.onTap});
  final Manga manga;
  final _Pick? pick;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final color = pick == _Pick.completed ? c.completed : c.accent;
    return GestureDetector(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Stack(children: [
          AnimatedOpacity(duration: Motion.fast, opacity: pick == null ? 1 : 0.55, child: MangaCover(manga: manga, memWidth: 150)),
          if (pick != null)
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(borderRadius: Radii.r6, border: Border.all(color: color, width: 2.5)),
                alignment: Alignment.center,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: color, borderRadius: Radii.r4),
                  child: Text(pick == _Pick.completed ? 'COMPLETED' : 'ENJOYED',
                      style: context.text.labelSmall?.copyWith(color: Colors.black, fontWeight: FontWeight.w900)),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 6),
        Text(manga.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.labelMedium?.copyWith(color: c.ink)),
      ]),
    );
  }
}

/// Genre selector tile with its kanji mark.
class GenreTile extends StatelessWidget {
  const GenreTile({super.key, required this.info, this.selected = false, required this.onTap});
  final GenreInfo info;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return Material(
      color: selected ? info.color.withValues(alpha: 0.18) : c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: Radii.r6,
        side: BorderSide(color: selected ? info.color : c.line, width: selected ? 1.6 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(children: [
          Positioned(
            right: -6,
            bottom: -16,
            child: Text(info.glyph, style: MvType.native(info.color.withValues(alpha: selected ? 0.55 : 0.25), size: 64).copyWith(fontWeight: FontWeight.w900)),
          ),
          Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Row(children: [
              Expanded(child: Text(info.name, style: context.text.titleSmall)),
              AnimatedSwitcher(
                duration: Motion.fast,
                child: selected ? Icon(Icons.check_circle, key: const ValueKey(1), size: 18, color: info.color) : const SizedBox(key: ValueKey(0)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
