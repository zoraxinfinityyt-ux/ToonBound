import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/android_app_link.dart';
import '../../core/env.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../state/providers.dart';
import '../../widgets/manga_widgets.dart';
import '../../widgets/primitives.dart';
import '../shell/app_shell.dart';

/// First-run screen: what ToonBound is + entry points.
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final wide = Breakpoints.isDesktop(context);

    Future<void> explore() async {
      await ref.read(welcomeSeenProvider.notifier).markSeen();
      if (context.mounted) context.go('/');
    }

    final copy = Padding(
      padding: const EdgeInsets.fromLTRB(Space.xl, Space.xl, Space.xl, Space.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BrandMark(size: 34),
          const SizedBox(height: Space.xxl),
          Text('FIND YOUR\nNEXT\nOBSESSION.', style: MvType.display(c.ink, size: wide ? 76 : 56)),
          const SizedBox(height: Space.lg),
          Text(
            'Discover manga and anime by mood, genre and community buzz. Track what you read '
            'and watch, rate and review it, and argue theories with people who get it.',
            style: context.text.bodyLarge?.copyWith(color: c.inkMuted),
          ),
          const SizedBox(height: Space.lg),
          const Wrap(spacing: 8, runSpacing: 8, children: [
            _Pill(Icons.explore_outlined, 'Discover'),
            _Pill(Icons.collections_bookmark_outlined, 'Collect'),
            _Pill(Icons.star_outline_rounded, 'Rate & review'),
            _Pill(Icons.forum_outlined, 'Discuss'),
          ]),
          const SizedBox(height: Space.xxl),
          if (Env.hasBackend) ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: () => context.push('/auth/signup'), child: const Text('Create free account')),
            ),
            const SizedBox(height: Space.sm),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(onPressed: () => context.push('/auth/login'), child: const Text('Log in')),
            ),
            const SizedBox(height: Space.sm),
            Center(child: TextButton(onPressed: explore, child: const Text('Explore as a guest'))),
          ] else
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: explore, child: const Text('Start exploring')),
            ),
          if (showAndroidAppLink) const Center(child: GetAndroidAppLink()),
        ],
      ),
    );

    return Scaffold(
      body: wide
          ? Row(children: [
              const Expanded(flex: 6, child: CoverCollage()),
              Expanded(flex: 5, child: Center(child: SingleChildScrollView(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: copy)))),
            ])
          : Stack(children: [
              const Positioned(left: 0, right: 0, top: 0, height: 360, child: CoverCollage(fadeBottom: true)),
              SafeArea(
                child: SingleChildScrollView(
                  child: Column(children: [const SizedBox(height: 200), copy]),
                ),
              ),
            ]),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Tag(label, icon: icon, color: context.mv.ink);
}

/// Tilted wall of trending covers with screentone overlay. Purely decorative.
class CoverCollage extends ConsumerWidget {
  const CoverCollage({super.key, this.fadeBottom = false});
  final bool fadeBottom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.mv;
    final feed = ref.watch(homeFeedProvider).value;
    final covers = [...?feed?.trending, ...?feed?.popular].where((m) => m.coverUrl != null).take(24).toList();
    return ClipRect(
      child: Stack(fit: StackFit.expand, children: [
        ColoredBox(color: c.surface),
        if (covers.isNotEmpty)
          OverflowBox(
            maxWidth: double.infinity,
            maxHeight: double.infinity,
            child: Transform.rotate(
              angle: -0.18,
              child: SizedBox(
                width: 900,
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [for (final m in covers) SizedBox(width: 140, child: MangaCover(manga: m, memWidth: 160))],
                ),
              ),
            ),
          ),
        Halftone(color: c.bg.withValues(alpha: 0.55), spacing: 5, maxRadius: 2.2, fade: HalftoneFade.up),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: fadeBottom ? Alignment.topCenter : Alignment.centerLeft,
              end: fadeBottom ? Alignment.bottomCenter : Alignment.centerRight,
              colors: [c.bg.withValues(alpha: 0.1), c.bg.withValues(alpha: fadeBottom ? 1 : 0.85)],
            ),
          ),
        ),
      ]),
    );
  }
}
