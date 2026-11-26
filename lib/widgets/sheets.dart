import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/env.dart';
import '../core/l10n.dart';
import '../core/routes.dart';
import '../core/theme/tokens.dart';
import '../data/anilist/manga_query.dart';
import '../data/models/manga.dart';
import '../data/models/social.dart';
import '../data/repositories/community_repository.dart';
import '../state/providers.dart';
import 'manga_widgets.dart';
import 'primitives.dart';
import 'states.dart';

/// Returns true if signed in; otherwise invites the user to sign in.
Future<bool> requireAuth(BuildContext context, WidgetRef ref, {String reason = 'to save manga and join the community'}) async {
  if (ref.read(sessionProvider).signedIn) return true;
  await showModalBottomSheet<void>(
    context: context,
    builder: (ctx) {
      final c = ctx.mv;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Kicker('Join ToonBound', jp: '参加'),
            const SizedBox(height: Space.md),
            Text('Sign in $reason.', style: ctx.text.headlineSmall),
            const SizedBox(height: Space.sm),
            Text(
              Env.hasBackend
                  ? 'Build your library, rate and review manga, and talk with other readers.'
                  : 'This build has no Supabase backend configured, so accounts are unavailable. See README → Setup.',
              style: ctx.text.bodyMedium?.copyWith(color: c.inkMuted),
            ),
            const SizedBox(height: Space.xl),
            if (Env.hasBackend) ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Routes.signup(context);
                  },
                  child: const Text('Create account'),
                ),
              ),
              const SizedBox(height: Space.sm),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Routes.login(context);
                  },
                  child: const Text('I already have an account'),
                ),
              ),
            ],
          ]),
        ),
      );
    },
  );
  return false;
}

Future<bool> confirm(BuildContext context, {required String title, required String message, String action = 'Delete', bool destructive = true}) async {
  final c = context.mv;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel', style: TextStyle(color: c.inkMuted))),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Bottom sheet to add / change status / remove a manga from the library.
Future<void> showLibrarySheet(BuildContext context, WidgetRef ref, Manga manga) async {
  if (!await requireAuth(context, ref, reason: 'to build your library')) return;
  if (!context.mounted) return;
  HapticFeedback.selectionClick();
  final current = ref.read(libraryEntryProvider(manga.id))?.status;
  final result = await showModalBottomSheet<Object>(
    context: context,
    builder: (ctx) {
      final c = ctx.mv;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.lg),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.sm),
              child: Row(children: [
                SizedBox(width: 44, child: MangaCover(manga: manga, memWidth: 90)),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(manga.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: ctx.text.titleMedium),
                    Text(current == null ? 'Add to your library' : 'In your library · ${current.labelFor(manga.kind)}', style: ctx.text.bodySmall),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: Space.lg),
            for (final s in LibraryStatus.values)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: Material(
                  color: s == current ? s.color(c).withValues(alpha: 0.12) : c.surfaceHigh,
                  shape: RoundedRectangleBorder(
                    borderRadius: Radii.r6,
                    side: BorderSide(color: s == current ? s.color(c) : Colors.transparent),
                  ),
                  child: ListTile(
                    leading: Icon(s.icon, color: s.color(c)),
                    title: Text(s.labelFor(manga.kind), style: ctx.text.titleMedium),
                    trailing: s == current ? Icon(Icons.check_rounded, color: s.color(c)) : null,
                    onTap: () => Navigator.pop(ctx, s),
                  ),
                ),
              ),
            if (current != null)
              TextButton.icon(
                onPressed: () => Navigator.pop(ctx, 'remove'),
                style: TextButton.styleFrom(foregroundColor: c.danger),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remove from library'),
              ),
          ]),
        ),
      );
    },
  );
  if (result == null || !context.mounted) return;
  final lib = ref.read(libraryProvider.notifier);
  try {
    if (result == 'remove') {
      await lib.remove(manga.id);
      if (context.mounted) {
        showSnack(context, 'Removed from your library', actionLabel: 'Undo', onAction: () => lib.setStatus(manga, current!));
      }
    } else if (result is LibraryStatus && result != current) {
      HapticFeedback.lightImpact();
      await lib.setStatus(manga, result);
      if (context.mounted) showSnack(context, current == null ? 'Added to ${result.labelFor(manga.kind)}' : 'Moved to ${result.labelFor(manga.kind)}');
    }
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

/// Report flow for reviews, discussions, replies and profiles.
Future<void> showReportSheet(BuildContext context, WidgetRef ref, ReportTarget target, String id) async {
  if (!await requireAuth(context, ref, reason: 'to report content')) return;
  if (!context.mounted) return;
  ReportReason? reason;
  final details = TextEditingController();
  final submitted = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      return Padding(
        padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, MediaQuery.viewInsetsOf(ctx).bottom + Space.xl),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Report ${target.name}', style: ctx.text.headlineSmall),
          const SizedBox(height: 4),
          Text('Reports are private and reviewed by moderators.', style: ctx.text.bodySmall),
          const SizedBox(height: Space.lg),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final r in ReportReason.values)
              ChoiceChip(label: Text(r.label), selected: reason == r, onSelected: (_) => set(() => reason = r)),
          ]),
          const SizedBox(height: Space.lg),
          TextField(
            controller: details,
            maxLength: 500,
            maxLines: 3,
            decoration: const InputDecoration(hintText: 'Add details (optional)'),
          ),
          const SizedBox(height: Space.sm),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: reason == null ? null : () => Navigator.pop(ctx, true), child: const Text('Submit report')),
          ),
        ]),
      );
    }),
  );
  if (submitted != true || reason == null || !context.mounted) return;
  try {
    await ref.read(reportRepoProvider).report(target, id, reason!, details: details.text);
    if (context.mounted) showSnack(context, 'Thanks — our moderators will take a look.');
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

/// Search-as-you-type picker returning a [Manga] (used by compose screens & onboarding).
Future<Manga?> showMangaPicker(BuildContext context, {String title = 'Choose a manga', bool allowAnime = true}) {
  return showModalBottomSheet<Manga>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.85,
      child: _MangaPicker(title: title, allowAnime: allowAnime),
    ),
  );
}

class _MangaPicker extends ConsumerStatefulWidget {
  const _MangaPicker({required this.title, required this.allowAnime});
  final String title;
  final bool allowAnime;

  @override
  ConsumerState<_MangaPicker> createState() => _MangaPickerState();
}

class _MangaPickerState extends ConsumerState<_MangaPicker> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  String _q = '';
  late MediaKind _kind = widget.allowAnime ? ref.read(mediaKindProvider) : MediaKind.manga;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = MangaQuery(
      kind: _kind,
      search: _q.isEmpty ? null : _q,
      sort: _q.isEmpty ? MangaSort.trending : MangaSort.popularity,
    );
    final feed = ref.watch(mangaSearchProvider(MangaSearchArgs(query)));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.title, style: context.text.headlineSmall),
          const SizedBox(height: Space.md),
          if (widget.allowAnime) ...[
            SegmentedButton<MediaKind>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: MediaKind.manga, label: Text(tr.mediaManga)),
                ButtonSegment(value: MediaKind.anime, label: Text(tr.mediaAnime)),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
            const SizedBox(height: Space.md),
          ],
          TextField(
            controller: _ctrl,
            autofocus: true,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search by title'),
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 350), () => setState(() => _q = v.trim()));
            },
          ),
        ]),
      ),
      Expanded(
        child: feed.isInitialLoading
            ? const ListSkeleton(count: 6, height: 96)
            : feed.error != null && feed.items.isEmpty
                ? ErrorState(error: feed.error!, compact: true, onRetry: () => ref.invalidate(mangaSearchProvider(MangaSearchArgs(query))))
                : feed.isEmpty
                    ? const EmptyState(title: 'No matches', message: 'Try a different spelling or the Japanese title.', icon: Icons.search_off, compact: true)
                    : ListView.builder(
                        itemCount: feed.items.length,
                        itemBuilder: (_, i) => MangaListTile(
                          manga: feed.items[i],
                          heroPrefix: 'pick',
                          onTap: () => Navigator.pop(context, feed.items[i]),
                        ),
                      ),
      ),
    ]);
  }
}

const kRatingLabels = {
  1: 'Appalling',
  2: 'Horrible',
  3: 'Very bad',
  4: 'Bad',
  5: 'Average',
  6: 'Fine',
  7: 'Good',
  8: 'Very good',
  9: 'Great',
  10: 'Masterpiece',
};

/// Ten-segment rating input ("power meter").
class RatingMeter extends StatelessWidget {
  const RatingMeter({super.key, required this.value, required this.onChanged, this.height = 34});
  final int? value;
  final ValueChanged<int> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        for (var i = 1; i <= 10; i++) ...[
          Expanded(
            child: Semantics(
              button: true,
              label: 'Rate $i out of 10',
              selected: value == i,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onChanged(i);
                },
                // The touch area is at least 48 dp tall; the visible bar keeps its staircase height.
                child: Container(
                  height: height < 48 ? 48 : height,
                  alignment: Alignment.bottomCenter,
                  child: AnimatedContainer(
                  duration: Motion.fast,
                  curve: Motion.curve,
                  height: height * (0.55 + i * 0.045),
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    borderRadius: Radii.r4,
                    color: value != null && i <= value! ? _segment(c, i) : c.surfaceHigh,
                    border: Border.all(color: value == i ? c.ink : c.line),
                  ),
                  alignment: Alignment.center,
                  child: Text('$i',
                      style: context.text.labelSmall?.copyWith(
                        color: value != null && i <= value! ? _onSegment(_segment(c, i)) : c.inkFaint,
                        fontWeight: FontWeight.w900,
                      )),
                  ),
                ),
              ),
            ),
          ),
        ],
      ]),
      const SizedBox(height: Space.sm),
      AnimatedSwitcher(
        duration: Motion.fast,
        child: Text(
          value == null ? 'Tap to rate' : '$value / 10 · ${kRatingLabels[value]}',
          key: ValueKey(value),
          style: context.text.labelMedium?.copyWith(color: value == null ? c.inkFaint : c.ink),
        ),
      ),
    ]);
  }
}

Color _segment(MvColors c, int i) => Color.lerp(c.gold, c.accent, (i - 1) / 9)!;

/// Readable label colour for a filled meter segment in either theme.
Color _onSegment(Color bg) => bg.computeLuminance() > 0.35 ? Colors.black.withValues(alpha: 0.82) : Colors.white;
