import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/routes.dart';
import '../core/theme/app_theme.dart';
import '../core/l10n.dart';
import '../core/theme/tokens.dart';
import '../data/models/manga.dart';
import '../data/models/social.dart';
import '../state/providers.dart';
import 'primitives.dart';
import 'sheets.dart';

/// Cover art at 2:3, with a designed fallback when artwork is missing.
class MangaCover extends StatelessWidget {
  const MangaCover({super.key, required this.manga, this.heroTag, this.status, this.showScore = false, this.memWidth = 220});
  final Manga manga;
  final Object? heroTag;
  final LibraryStatus? status;
  final bool showScore;
  final int memWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final tint = parseHex(manga.coverColor);
    Widget img = ClipRRect(
      borderRadius: Radii.r6,
      child: Stack(fit: StackFit.expand, children: [
        MvImage(
          url: manga.coverUrl,
          memWidth: memWidth,
          placeholderColor: tint,
          fallback: _FallbackCover(manga: manga, tint: tint),
        ),
        // Inner hairline gives covers a printed-panel edge on any background.
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: Radii.r6,
            border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
          ),
        ),
        if (showScore && manga.score10 != null)
          Positioned(
            left: 6,
            bottom: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: Radii.r4),
              child: ScoreBadge(manga.score10, size: 11, onDark: true),
            ),
          ),
        if (status != null)
          Positioned(
            right: 0,
            top: 8,
            child: Container(
              padding: const EdgeInsets.fromLTRB(6, 3, 6, 3),
              decoration: BoxDecoration(
                color: status!.color(c),
                borderRadius: const BorderRadius.horizontal(left: Radius.circular(4)),
              ),
              child: Icon(status!.icon, size: 13, color: Colors.black.withValues(alpha: 0.85)),
            ),
          ),
      ]),
    );
    if (heroTag != null) img = Hero(tag: heroTag!, child: img);
    return AspectRatio(aspectRatio: 2 / 3, child: img);
  }
}

class _FallbackCover extends StatelessWidget {
  const _FallbackCover({required this.manga, this.tint});
  final Manga manga;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return ColoredBox(
      color: Color.alphaBlend((tint ?? c.accent).withValues(alpha: 0.25), c.surfaceHigh),
      child: Stack(children: [
        const Positioned.fill(child: Halftone(fade: HalftoneFade.up)),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Text(
              manga.displayTitle.toUpperCase(),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: MvType.display(c.ink, size: 18),
            ),
          ),
        ),
      ]),
    );
  }
}

/// Vertical card used in rails and grids.
class MangaCard extends ConsumerWidget {
  const MangaCard({super.key, required this.manga, this.width, this.heroPrefix = 'c', this.subtitle, this.rank});
  final Manga manga;
  final double? width;
  final String heroPrefix;
  final String? subtitle;
  final int? rank;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final entry = ref.watch(libraryEntryProvider(manga.id));
    final sub = subtitle ?? (manga.genres.isNotEmpty ? manga.genres.take(2).join(' · ') : manga.typeLabel);
    return SizedBox(
      width: width,
      child: _Pressable(
        onTap: () => Routes.manga(context, manga),
        onLongPress: () => showLibrarySheet(context, ref, manga),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Stack(children: [
            MangaCover(manga: manga, status: entry?.status, showScore: true),
            if (rank != null)
              Positioned(
                left: 0,
                top: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
                  decoration: BoxDecoration(
                    color: c.accent,
                    borderRadius: const BorderRadius.only(topLeft: Radius.circular(6), bottomRight: Radius.circular(6)),
                  ),
                  child: Text('$rank', style: MvType.display(c.onAccent, size: 18)),
                ),
              ),
          ]),
          const SizedBox(height: 8),
          Text(manga.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall?.copyWith(height: 1.25)),
          const SizedBox(height: 3),
          Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.labelSmall?.copyWith(color: c.inkFaint)),
        ]),
      ),
    );
  }
}

/// Subtle press-scale feedback for tappable artwork.
class _Pressable extends StatefulWidget {
  const _Pressable({required this.child, this.onTap, this.onLongPress});
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final scale = _down ? 0.96 : (_hover ? 1.02 : 1.0);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedScale(scale: scale, duration: Motion.fast, curve: Motion.curve, child: widget.child),
      ),
    );
  }
}

/// Horizontal shelf of covers.
class MangaRail extends StatelessWidget {
  const MangaRail({super.key, required this.items, this.itemWidth = 128, this.heroPrefix = 'rail', this.ranked = false});
  final List<Manga> items;
  final double itemWidth;
  final String heroPrefix;
  final bool ranked;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: itemWidth * 1.5 + 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: Space.md),
        itemBuilder: (_, i) => MangaCard(
          manga: items[i],
          width: itemWidth,
          heroPrefix: heroPrefix,
          rank: ranked ? i + 1 : null,
        ),
      ),
    );
  }
}

/// Height of a [MangaCard] in a grid: a 2:3 cover plus room for a two-line
/// title and a subtitle, so rows fit their content instead of leaving gaps.
double mangaCardExtent(double width, int cols, {double spacing = Space.md}) {
  final itemW = (width - spacing * (cols - 1)) / cols;
  return itemW * 1.5 + 62;
}

/// Sliver grid of covers that adapts its column count to the width.
class SliverMangaGrid extends StatelessWidget {
  const SliverMangaGrid({super.key, required this.items, this.heroPrefix = 'grid', this.statusFor});
  final List<Manga> items;
  final String heroPrefix;
  final String? Function(Manga)? statusFor;

  @override
  Widget build(BuildContext context) {
    // Lazily built, centred within the max content width on large screens.
    return SliverLayoutBuilder(builder: (context, constraints) {
      final w = constraints.crossAxisExtent;
      final side = w > Breakpoints.maxContent ? (w - Breakpoints.maxContent) / 2 + Space.gutter : Space.gutter;
      final cols = Breakpoints.coverColumns(w - side * 2);
      return SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: side),
        sliver: SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisExtent: mangaCardExtent(w - side * 2, cols),
            crossAxisSpacing: Space.md,
            mainAxisSpacing: Space.lg,
          ),
          delegate: SliverChildBuilderDelegate(
            (_, i) => MangaCard(manga: items[i], heroPrefix: heroPrefix, subtitle: statusFor?.call(items[i])),
            childCount: items.length,
          ),
        ),
      );
    });
  }
}

/// Row layout used in search results and list views.
class MangaListTile extends ConsumerWidget {
  const MangaListTile({super.key, required this.manga, this.trailing, this.onTap, this.extra, this.heroPrefix = 'tile'});
  final Manga manga;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Widget? extra;
  final String heroPrefix;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final entry = ref.watch(libraryEntryProvider(manga.id));
    final meta = [
      manga.typeLabel,
      if (manga.startYear != null) '${manga.startYear}',
      ?manga.statusLabel,
    ].join(' · ');
    return InkWell(
      onTap: onTap ?? () => Routes.manga(context, manga),
      onLongPress: () => showLibrarySheet(context, ref, manga),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter, vertical: Space.sm),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 64, child: MangaCover(manga: manga, status: entry?.status, memWidth: 120)),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(manga.displayTitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
              if (manga.altTitle != null)
                Text(manga.altTitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
              const SizedBox(height: 4),
              Text(meta, style: context.text.labelSmall?.copyWith(color: c.inkFaint)),
              const SizedBox(height: 6),
              Row(children: [
                if (manga.score10 != null) ...[ScoreBadge(manga.score10), const SizedBox(width: 10)],
                if (manga.genres.isNotEmpty)
                  Expanded(
                    child: Text(manga.genres.take(3).join(' · '),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.labelSmall),
                  ),
              ]),
              ?extra,
            ]),
          ),
          ?trailing,
        ]),
      ),
    );
  }
}

/// Manga / Anime toggle for the discovery screens. Remembered across visits.
class MediaKindSwitch extends ConsumerWidget {
  const MediaKindSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kind = ref.watch(mediaKindProvider);
    return SegmentedButton<MediaKind>(
      showSelectedIcon: false,
      style: const ButtonStyle(visualDensity: VisualDensity.standard),
      segments: [
        ButtonSegment(value: MediaKind.manga, icon: const Icon(Icons.auto_stories_outlined, size: 18), label: Text(tr.mediaManga)),
        ButtonSegment(value: MediaKind.anime, icon: const Icon(Icons.live_tv_outlined, size: 18), label: Text(tr.mediaAnime)),
      ],
      selected: {kind},
      onSelectionChanged: (s) => ref.read(mediaKindProvider.notifier).set(s.first),
    );
  }
}

/// Library add/status button with animated state change.
class LibraryButton extends ConsumerWidget {
  const LibraryButton({super.key, required this.manga, this.expanded = false, this.compact = false});
  final Manga manga;
  final bool expanded;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final entry = ref.watch(libraryEntryProvider(manga.id));
    final status = entry?.status;
    final child = AnimatedSwitcher(
      duration: Motion.base,
      transitionBuilder: (w, a) => ScaleTransition(scale: Tween(begin: 0.6, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: w)),
      child: Row(
        key: ValueKey(status),
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status?.iconFor(manga.kind) ?? Icons.add_rounded, size: 18),
          if (!compact) ...[
            const SizedBox(width: 6),
            Text(status?.labelFor(manga.kind) ?? tr.addToLibrary),
          ],
        ],
      ),
    );
    void onTap() => showLibrarySheet(context, ref, manga);
    final button = status == null
        ? FilledButton(onPressed: onTap, child: child)
        : OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              foregroundColor: status.color(c),
              side: BorderSide(color: status.color(c).withValues(alpha: 0.6)),
              backgroundColor: status.color(c).withValues(alpha: 0.08),
            ),
            child: child,
          );
    return expanded ? SizedBox(width: double.infinity, child: button) : button;
  }
}

/// Chapter / volume counter: − value + with an optional "of N" and bar.
class ProgressStepper extends StatefulWidget {
  const ProgressStepper({super.key, required this.label, required this.value, required this.onChanged, this.total});
  final String label;
  final int value;
  final int? total;
  final ValueChanged<int> onChanged;

  @override
  State<ProgressStepper> createState() => _ProgressStepperState();
}

class _ProgressStepperState extends State<ProgressStepper> {
  Future<void> _edit() async {
    final ctrl = TextEditingController(text: '${widget.value}');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${widget.label} read'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(suffixText: widget.total != null ? 'of ${widget.total}' : null),
          onSubmitted: (s) => Navigator.pop(ctx, int.tryParse(s.trim())),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text.trim())), child: const Text('Save')),
        ],
      ),
    );
    if (v != null && v >= 0) widget.onChanged(widget.total != null ? v.clamp(0, widget.total!) : v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final total = widget.total;
    final atMax = total != null && widget.value >= total;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text(widget.label, style: context.text.labelMedium)),
        IconButton.outlined(
          tooltip: 'One less',
          visualDensity: VisualDensity.compact,
          onPressed: widget.value > 0 ? () => widget.onChanged(widget.value - 1) : null,
          icon: const Icon(Icons.remove, size: 18),
        ),
        InkWell(
          onTap: _edit,
          borderRadius: Radii.r4,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              total != null ? '${widget.value} / $total' : '${widget.value}',
              style: context.text.titleMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
        ),
        IconButton.filled(
          tooltip: 'One more',
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(backgroundColor: c.accent, foregroundColor: c.onAccent),
          onPressed: atMax ? null : () => widget.onChanged(widget.value + 1),
          icon: const Icon(Icons.add, size: 18),
        ),
      ]),
      if (total != null && total > 0)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: ClipRRect(
            borderRadius: Radii.r4,
            child: LinearProgressIndicator(value: (widget.value / total).clamp(0.0, 1.0), minHeight: 5),
          ),
        ),
    ]);
  }
}
