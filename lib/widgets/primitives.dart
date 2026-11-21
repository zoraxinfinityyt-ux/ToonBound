import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';

/// Breakpoints and width-constrained layout helpers.
class Breakpoints {
  const Breakpoints._();
  static const tablet = 720.0;
  static const desktop = 1080.0;
  static const maxContent = 1240.0;

  static bool isWide(BuildContext c) => MediaQuery.sizeOf(c).width >= tablet;
  static bool isDesktop(BuildContext c) => MediaQuery.sizeOf(c).width >= desktop;

  /// Grid columns for manga covers at the given width.
  static int coverColumns(double width) => math.max(2, (width / 160).floor()).clamp(2, 8);
}

class MaxWidth extends StatelessWidget {
  const MaxWidth({super.key, required this.child, this.max = Breakpoints.maxContent});
  final Widget child;
  final double max;

  @override
  // heightFactor: 1 keeps the height of the child; a plain Center would expand
  // to fill all available height (e.g. swallowing a Scaffold's bottom bar).
  // The child always gets the full available width (capped at [max]) so
  // left-aligned content stays left-aligned instead of shrink-wrapping.
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth.isFinite ? math.min(c.maxWidth, max) : max;
        return Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: SizedBox(width: w, child: child),
        );
      });
}

/// Screentone dots — MangaVerse's signature texture. Used sparingly behind
/// heroes, empty states and missing covers.
class Halftone extends StatelessWidget {
  const Halftone({super.key, this.color, this.spacing = 7, this.maxRadius = 1.6, this.fade = HalftoneFade.down});
  final Color? color;
  final double spacing;
  final double maxRadius;
  final HalftoneFade fade;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          painter: _HalftonePainter(color ?? context.mv.ink.withValues(alpha: 0.10), spacing, maxRadius, fade),
          size: Size.infinite,
        ),
      );
}

enum HalftoneFade { down, up, radial, none }

class _HalftonePainter extends CustomPainter {
  _HalftonePainter(this.color, this.spacing, this.maxRadius, this.fade);
  final Color color;
  final double spacing;
  final double maxRadius;
  final HalftoneFade fade;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final cx = size.width / 2, cy = size.height / 2;
    final maxD = math.sqrt(cx * cx + cy * cy);
    var row = 0;
    for (var y = 0.0; y < size.height + spacing; y += spacing, row++) {
      final offset = row.isOdd ? spacing / 2 : 0.0;
      for (var x = offset; x < size.width + spacing; x += spacing) {
        final t = switch (fade) {
          HalftoneFade.down => 1 - (y / size.height),
          HalftoneFade.up => y / size.height,
          HalftoneFade.radial => 1 - (math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)) / maxD),
          HalftoneFade.none => 1.0,
        };
        final r = maxRadius * t.clamp(0.0, 1.0);
        if (r > 0.25) canvas.drawCircle(Offset(x, y), r, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_HalftonePainter old) => old.color != color || old.spacing != spacing || old.fade != fade;
}

/// AppBar leading: a normal back button, or "home" when the page was opened
/// directly (deep link / refresh) and there's nothing to go back to.
class BackOrHome extends StatelessWidget {
  const BackOrHome({super.key});

  @override
  Widget build(BuildContext context) {
    if (Navigator.of(context).canPop()) return const BackButton();
    return IconButton(
      tooltip: 'Home',
      icon: const Icon(Icons.home_outlined),
      onPressed: () => GoRouter.of(context).go('/'),
    );
  }
}

Color? parseHex(String? hex) {
  if (hex == null || hex.length < 7) return null;
  final v = int.tryParse(hex.substring(1), radix: 16);
  return v == null ? null : Color(0xFF000000 | v);
}

/// Network image with cache, tinted placeholder and graceful fallback.
class MvImage extends StatelessWidget {
  const MvImage({super.key, required this.url, this.fit = BoxFit.cover, this.placeholderColor, this.fallback, this.memWidth});
  final String? url;
  final BoxFit fit;
  final Color? placeholderColor;
  final Widget? fallback;
  final int? memWidth;

  @override
  Widget build(BuildContext context) {
    final bg = placeholderColor?.withValues(alpha: 0.35) ?? context.mv.surfaceHigh;
    final fb = fallback ?? ColoredBox(color: bg, child: const Halftone(fade: HalftoneFade.radial));
    if (url == null || url!.isEmpty) return fb;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return CachedNetworkImage(
      imageUrl: url!,
      fit: fit,
      memCacheWidth: memWidth == null ? null : (memWidth! * dpr).round(),
      fadeInDuration: Motion.base,
      placeholder: (_, _) => ColoredBox(color: bg),
      errorWidget: (_, _, _) => fb,
    );
  }
}

/// Small uppercase label with a vermilion tick, e.g. "話題 · TRENDING".
class Kicker extends StatelessWidget {
  const Kicker(this.text, {super.key, this.jp, this.color});
  final String text;
  final String? jp;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.mv.accent;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 14, height: 2, color: c),
      const SizedBox(width: 8),
      if (jp != null) ...[
        Text(jp!, style: MvType.kicker(c).copyWith(letterSpacing: 1)),
        const SizedBox(width: 6),
      ],
      Text(text.toUpperCase(), style: MvType.kicker(c)),
    ]);
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.kicker, this.jp, this.subtitle, this.onSeeAll, this.seeAllLabel = 'See all', this.padding});
  final String title;
  final String? kicker;
  final String? jp;
  final String? subtitle;
  final VoidCallback? onSeeAll;
  final String seeAllLabel;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(Space.gutter, Space.xl, Space.sm, Space.md),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (kicker != null) ...[Kicker(kicker!, jp: jp), const SizedBox(height: 6)],
            Text(title, style: context.text.headlineSmall),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(subtitle!, style: context.text.bodySmall),
            ],
          ]),
        ),
        if (onSeeAll != null)
          TextButton(
            onPressed: onSeeAll,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(seeAllLabel),
              const SizedBox(width: 2),
              const Icon(Icons.arrow_forward, size: 16),
            ]),
          ),
      ]),
    );
  }
}

/// Bordered surface panel — the base "comic panel" container.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(Space.lg), this.onTap, this.color, this.borderColor});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    return Material(
      color: color ?? c.surface,
      shape: RoundedRectangleBorder(borderRadius: Radii.r6, side: BorderSide(color: borderColor ?? c.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

class Tag extends StatelessWidget {
  const Tag(this.label, {super.key, this.color, this.icon, this.onTap, this.filled = false});
  final String label;
  final Color? color;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.mv.inkMuted;
    return Material(
      color: filled ? c.withValues(alpha: 0.16) : Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: Radii.r4, side: BorderSide(color: c.withValues(alpha: 0.45))),
      child: InkWell(
        onTap: onTap,
        borderRadius: Radii.r4,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 12, color: c), const SizedBox(width: 4)],
            Text(label, style: context.text.labelSmall?.copyWith(color: c)),
          ]),
        ),
      ),
    );
  }
}

/// "8.6" with a gold star — compact score display (10-point scale).
class ScoreBadge extends StatelessWidget {
  const ScoreBadge(this.score, {super.key, this.size = 12, this.onDark = false, this.label});
  final double? score;
  final double size;
  final bool onDark;
  final String? label;

  @override
  Widget build(BuildContext context) {
    if (score == null) return const SizedBox.shrink();
    final c = context.mv;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.star_rounded, size: size + 3, color: c.gold),
      const SizedBox(width: 2),
      Text(
        score!.toStringAsFixed(1),
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w800,
          color: onDark ? Colors.white : c.ink,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      if (label != null) ...[
        const SizedBox(width: 4),
        Text(label!, style: TextStyle(fontSize: size - 1, color: onDark ? Colors.white70 : c.inkMuted)),
      ],
    ]);
  }
}

String compactNumber(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(n >= 10000000 ? 0 : 1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}K';
  return '$n';
}
