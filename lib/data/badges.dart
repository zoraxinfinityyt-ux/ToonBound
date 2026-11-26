import 'package:flutter/material.dart';

import '../core/backend.dart';
import '../core/l10n.dart';

/// Aggregate numbers behind badges (from the `badge_stats` RPC).
class BadgeStats {
  const BadgeStats(this._m);
  final Map<String, dynamic> _m;

  int? _n(String k) => (_m[k] as num?)?.toInt();
  DateTime? get joinedAt => _m['joined_at'] == null ? null : DateTime.tryParse(_m['joined_at'] as String);
  bool get libraryVisible => _m['library_visible'] == true;
  int? get libraryTotal => _n('library_total');
  int? get completed => _n('completed');
  int? get chaptersLogged => _n('chapters_logged');
  int? get episodesLogged => _n('episodes_logged');
  int? get genresCompleted => _n('genres_completed');
  int get ratings => _n('ratings') ?? 0;
  int get reviews => _n('reviews') ?? 0;
  int get reviewLikes => _n('review_likes') ?? 0;
  int get discussions => _n('discussions') ?? 0;
  int get replies => _n('replies') ?? 0;
  int get discussionLikes => _n('discussion_likes') ?? 0;
  int get followers => _n('followers') ?? 0;
  int get shelves => _n('shelves') ?? 0;

  static Future<BadgeStats?> fetch(String userId) => guard(() async {
        final res = await sb.rpc('badge_stats', params: {'p_user': userId});
        if (res == null) return null;
        return BadgeStats(Map<String, dynamic>.from(res as Map));
      });
}

/// One badge track with tiered thresholds (bronze → silver → gold → ink).
class BadgeDef {
  const BadgeDef({
    required this.id,
    required this.name,
    required this.icon,
    required this.unit,
    required this.tiers,
    required this.value,
  });
  final String id;
  final String name;
  final IconData icon;
  final String unit;
  final List<int> tiers;
  final int? Function(BadgeStats s) value;
}

List<String> get tierNames => [tr.badgeTierBronze, tr.badgeTierSilver, tr.badgeTierGold, tr.badgeTierInk];

class EarnedBadge {
  const EarnedBadge({required this.def, required this.value, required this.tier});
  final BadgeDef def;
  final int value;

  /// -1 = not earned yet, 0..3 = tier index.
  final int tier;
  bool get earned => tier >= 0;
  int? get nextTarget => tier + 1 < def.tiers.length ? def.tiers[tier + 1] : null;
  String get tierName => earned ? tierNames[tier] : tr.badgeLocked;
  double get progressToNext {
    final next = nextTarget;
    if (next == null) return 1;
    final prev = earned ? def.tiers[tier] : 0;
    return ((value - prev) / (next - prev)).clamp(0, 1).toDouble();
  }

  String get description {
    final next = nextTarget;
    if (next == null) return '$value ${def.unit} — top tier reached';
    return '$value / $next ${def.unit}';
  }
}

int _daysSince(DateTime? d) => d == null ? 0 : DateTime.now().difference(d).inDays;

final badgeDefs = <BadgeDef>[
  BadgeDef(id: 'collector', name: 'Collector', icon: Icons.collections_bookmark_outlined, unit: 'titles in library', tiers: const [10, 50, 150, 500], value: (s) => s.libraryTotal),
  BadgeDef(id: 'finisher', name: 'Finisher', icon: Icons.task_alt_rounded, unit: 'completed', tiers: const [5, 25, 75, 200], value: (s) => s.completed),
  BadgeDef(id: 'page_turner', name: 'Page turner', icon: Icons.auto_stories_outlined, unit: 'chapters logged', tiers: const [100, 1000, 5000, 20000], value: (s) => s.chaptersLogged),
  BadgeDef(id: 'binge_watcher', name: 'Binge watcher', icon: Icons.live_tv_outlined, unit: 'episodes logged', tiers: const [50, 500, 2000, 8000], value: (s) => s.episodesLogged),
  BadgeDef(id: 'explorer', name: 'Genre explorer', icon: Icons.explore_outlined, unit: 'genres completed', tiers: const [3, 6, 10, 15], value: (s) => s.genresCompleted),
  BadgeDef(id: 'critic', name: 'Critic', icon: Icons.rate_review_outlined, unit: 'reviews', tiers: const [1, 10, 30, 100], value: (s) => s.reviews),
  BadgeDef(id: 'trusted', name: 'Trusted voice', icon: Icons.thumb_up_alt_outlined, unit: 'likes on reviews', tiers: const [10, 50, 250, 1000], value: (s) => s.reviewLikes),
  BadgeDef(id: 'judge', name: 'Judge', icon: Icons.star_outline_rounded, unit: 'ratings', tiers: const [10, 50, 200, 500], value: (s) => s.ratings),
  BadgeDef(id: 'conversationalist', name: 'Conversationalist', icon: Icons.forum_outlined, unit: 'posts and replies', tiers: const [5, 50, 200, 1000], value: (s) => s.discussions + s.replies),
  BadgeDef(id: 'curator', name: 'Curator', icon: Icons.shelves, unit: 'public shelves', tiers: const [1, 3, 10, 25], value: (s) => s.shelves),
  BadgeDef(id: 'following', name: 'Has a following', icon: Icons.groups_2_outlined, unit: 'followers', tiers: const [5, 25, 100, 500], value: (s) => s.followers),
  BadgeDef(id: 'veteran', name: 'Veteran', icon: Icons.cake_outlined, unit: 'days on ToonBound', tiers: const [30, 180, 365, 1095], value: (s) => _daysSince(s.joinedAt)),
];

/// Evaluates every badge track. Tracks hidden by privacy (private library) are left out.
List<EarnedBadge> evaluateBadges(BadgeStats s) {
  final out = <EarnedBadge>[];
  for (final d in badgeDefs) {
    final v = d.value(s);
    if (v == null) continue;
    var tier = -1;
    for (var i = 0; i < d.tiers.length; i++) {
      if (v >= d.tiers[i]) tier = i;
    }
    out.add(EarnedBadge(def: d, value: v, tier: tier));
  }
  out.sort((a, b) => b.tier.compareTo(a.tier) != 0 ? b.tier.compareTo(a.tier) : b.progressToNext.compareTo(a.progressToNext));
  return out;
}
