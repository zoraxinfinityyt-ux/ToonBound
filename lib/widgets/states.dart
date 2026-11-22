import 'package:flutter/material.dart';

import '../core/l10n.dart';

import '../core/errors.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import 'primitives.dart';

/// Pulsing skeleton block.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height, this.radius = Radii.r6});
  final double? width;
  final double? height;
  final BorderRadius radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mv = context.mv;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: widget.radius,
          color: Color.lerp(mv.surface, mv.surfaceHigh, Curves.easeInOut.transform(_c.value)),
        ),
      ),
    );
  }
}

class CoverRailSkeleton extends StatelessWidget {
  const CoverRailSkeleton({super.key, this.itemWidth = 128});
  final double itemWidth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: itemWidth * 1.5 + 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
        itemCount: 8,
        separatorBuilder: (_, _) => const SizedBox(width: Space.md),
        itemBuilder: (_, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Skeleton(width: itemWidth, height: itemWidth * 1.5),
          const SizedBox(height: 8),
          Skeleton(width: itemWidth * 0.85, height: 12, radius: Radii.r4),
          const SizedBox(height: 6),
          Skeleton(width: itemWidth * 0.5, height: 10, radius: Radii.r4),
        ]),
      ),
    );
  }
}

class CoverGridSkeleton extends StatelessWidget {
  const CoverGridSkeleton({super.key, this.count = 12});
  final int count;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = Breakpoints.coverColumns(c.maxWidth);
      return GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(Space.gutter),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          // Matches mangaCardExtent() so the skeleton has the real grid's rhythm.
          mainAxisExtent: (c.maxWidth - Space.gutter * 2 - Space.md * (cols - 1)) / cols * 1.5 + 62,
          crossAxisSpacing: Space.md,
          mainAxisSpacing: Space.lg,
        ),
        itemCount: count,
        itemBuilder: (_, _) => const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(aspectRatio: 2 / 3, child: Skeleton()),
          SizedBox(height: 8),
          Skeleton(height: 12, radius: Radii.r4),
          SizedBox(height: 6),
          Skeleton(width: 60, height: 10, radius: Radii.r4),
        ]),
      );
    });
  }
}

class ListSkeleton extends StatelessWidget {
  const ListSkeleton({super.key, this.count = 4, this.height = 110});
  final int count;
  final double height;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.gutter, vertical: Space.sm),
        child: Column(children: [
          for (var i = 0; i < count; i++) ...[
            Skeleton(height: height),
            const SizedBox(height: Space.md),
          ],
        ]),
      );
}

/// Designed empty state with an optional call to action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.auto_stories_outlined,
    this.glyph,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? glyph;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: Space.xxl, vertical: compact ? Space.xl : Space.xxxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: compact ? 84 : 112,
              height: compact ? 84 : 112,
              child: Stack(alignment: Alignment.center, children: [
                Positioned.fill(
                  child: ClipOval(child: Halftone(color: c.accent.withValues(alpha: 0.35), fade: HalftoneFade.radial, spacing: 6, maxRadius: 1.8)),
                ),
                if (glyph != null)
                  Text(glyph!, style: MvType.native(c.ink, size: compact ? 34 : 44).copyWith(fontWeight: FontWeight.w900))
                else
                  Icon(icon, size: compact ? 32 : 40, color: c.ink),
              ]),
            ),
            SizedBox(height: compact ? Space.md : Space.lg),
            Text(title, textAlign: TextAlign.center, style: context.text.titleLarge),
            const SizedBox(height: Space.sm),
            Text(message, textAlign: TextAlign.center, style: context.text.bodyMedium?.copyWith(color: c.inkMuted)),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: Space.xl),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ]),
        ),
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.error, this.onRetry, this.compact = false});
  final Object error;
  final VoidCallback? onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final e = AppException.from(error);
    final (title, icon) = switch (e.kind) {
      AppErrorKind.network => (tr.offlineTitle, Icons.wifi_off_rounded),
      AppErrorKind.notConfigured => ('Backend not connected', Icons.cloud_off_outlined),
      AppErrorKind.notFound => (tr.notFound, Icons.search_off_rounded),
      AppErrorKind.rateLimited => ('Taking a breather', Icons.hourglass_bottom_rounded),
      _ => (tr.somethingWentWrong, Icons.error_outline_rounded),
    };
    return EmptyState(
      title: title,
      message: e.message,
      icon: icon,
      compact: compact,
      actionLabel: onRetry != null && e.kind != AppErrorKind.notConfigured && e.kind != AppErrorKind.notFound ? tr.tryAgain : null,
      onAction: onRetry,
    );
  }
}

/// Inline error line for small sections (e.g. inside a rail).
class InlineError extends StatelessWidget {
  const InlineError({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.gutter, vertical: Space.sm),
      child: Panel(
        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
        child: Row(children: [
          Icon(AppException.from(error).isOffline ? Icons.wifi_off_rounded : Icons.error_outline, color: c.inkMuted, size: 20),
          const SizedBox(width: Space.md),
          Expanded(child: Text(AppException.from(error).message, style: context.text.bodySmall)),
          if (onRetry != null) TextButton(onPressed: onRetry, child: Text(tr.retry)),
        ]),
      ),
    );
  }
}

void showSnack(BuildContext context, String message, {bool error = false, String? actionLabel, VoidCallback? onAction}) {
  final c = context.mv;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        Icon(error ? Icons.error_outline : Icons.check_circle_rounded, size: 18, color: error ? c.danger : c.success),
        const SizedBox(width: 10),
        Expanded(child: Text(message)),
      ]),
      action: actionLabel != null && onAction != null ? SnackBarAction(label: actionLabel, onPressed: onAction) : null,
      duration: Duration(milliseconds: error ? 4000 : 2600),
    ));
}

void showError(BuildContext context, Object e) => showSnack(context, AppException.from(e).message, error: true);
