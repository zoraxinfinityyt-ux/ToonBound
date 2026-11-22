import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/tokens.dart';
import '../../data/badges.dart';
import '../../data/models/social.dart';
import '../../widgets/primitives.dart';

final badgeStatsProvider = FutureProvider.autoDispose.family<BadgeStats?, String>((ref, userId) => BadgeStats.fetch(userId));

Color _tierColor(MvColors c, int tier) => switch (tier) {
      0 => const Color(0xFFB0753E),
      1 => const Color(0xFF9EA7B3),
      2 => c.gold,
      3 => c.accent,
      _ => c.inkFaint,
    };

/// Earned badges row on a profile, with a sheet listing every track.
class ProfileBadges extends ConsumerWidget {
  const ProfileBadges({super.key, required this.profile});
  final Profile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(badgeStatsProvider(profile.id)).value;
    if (stats == null) return const SizedBox.shrink();
    final all = evaluateBadges(stats);
    final earned = all.where((b) => b.earned).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader(
        kicker: 'Badges',
        jp: '勲章',
        title: earned.isEmpty ? 'Badges' : '${earned.length} badge${earned.length == 1 ? '' : 's'} earned',
        onSeeAll: () => showBadgesSheet(context, all),
        seeAllLabel: 'All badges',
      ),
      if (earned.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
          child: Text('No badges yet — they unlock as the library, reviews and discussions grow.', style: context.text.bodySmall),
        )
      else
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            itemCount: earned.length,
            separatorBuilder: (_, _) => const SizedBox(width: Space.md),
            itemBuilder: (_, i) => BadgeMedal(badge: earned[i], onTap: () => showBadgesSheet(context, all)),
          ),
        ),
    ]);
  }
}

class BadgeMedal extends StatelessWidget {
  const BadgeMedal({super.key, required this.badge, this.onTap});
  final EarnedBadge badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.mv;
    final color = _tierColor(c, badge.tier);
    return Semantics(
      button: onTap != null,
      label: '${badge.def.name}, ${badge.tierName}. ${badge.description}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 84,
          child: Column(children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: badge.earned ? color.withValues(alpha: 0.16) : c.surfaceHigh,
                border: Border.all(color: badge.earned ? color : c.line, width: 2),
              ),
              child: Icon(badge.def.icon, color: badge.earned ? color : c.inkFaint, size: 28),
            ),
            const SizedBox(height: 6),
            Text(badge.def.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: context.text.labelMedium),
            Text(badge.tierName, style: context.text.labelSmall?.copyWith(color: badge.earned ? color : c.inkFaint)),
          ]),
        ),
      ),
    );
  }
}

Future<void> showBadgesSheet(BuildContext context, List<EarnedBadge> all) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final c = context.mv;
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.xl),
          children: [
            Text('Badges', style: context.text.headlineSmall),
            const SizedBox(height: 4),
            Text('Each track has four tiers: Bronze, Silver, Gold and Ink. They are computed from real activity.',
                style: context.text.bodySmall),
            const SizedBox(height: Space.lg),
            for (final b in all)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.md),
                child: Row(children: [
                  BadgeMedal(badge: b),
                  const SizedBox(width: Space.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(b.description, style: context.text.bodyMedium),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: b.progressToNext,
                          minHeight: 6,
                          backgroundColor: c.surfaceHigh,
                          color: _tierColor(c, b.nextTarget == null ? b.tier : b.tier + 1),
                          semanticsLabel: '${b.def.name} progress',
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        b.nextTarget == null ? 'Maxed out' : 'Next: ${tierNames[b.tier + 1]} at ${b.nextTarget} ${b.def.unit}',
                        style: context.text.labelSmall?.copyWith(color: c.inkFaint),
                      ),
                    ]),
                  ),
                ]),
              ),
          ],
        ),
      );
    },
  );
}
