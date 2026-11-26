import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/manga.dart';
import '../data/models/social.dart';
import 'providers.dart';

class Recommendations {
  const Recommendations({required this.items, required this.personalized, this.becauseOf, this.topGenres = const []});
  final List<Manga> items;

  /// False when we had too little user signal and fell back to trending.
  final bool personalized;
  final String? becauseOf;
  final List<String> topGenres;
}

/// Weighted-genre + seed-similarity recommender.
///
/// Signals: favourite genres (onboarding/profile), library genres by status,
/// ratings given, favourite manga. Candidates come from AniList (top titles
/// in the user's strongest genres + community recommendations for the
/// user's best-rated manga), then are re-ranked locally and filtered to
/// exclude anything already in the library.
final recommendationsProvider = FutureProvider.autoDispose<Recommendations>((ref) async {
  final profile = ref.watch(myProfileProvider);
  final kind = ref.watch(mediaKindProvider);
  final allEntries = ref.watch(libraryProvider).value ?? const <LibraryEntry>[];
  // Recommend from the same side: anime picks from your anime, manga from manga.
  final library = allEntries.where((e) => e.manga.kind == kind).toList();
  final anilist = ref.read(anilistProvider);

  final weights = genreWeights(profile, library);
  final seeds = _seeds(kind == MediaKind.manga ? profile : null, library);

  if (weights.isEmpty && seeds.isEmpty) {
    final feed = await ref.watch(homeFeedProvider.future);
    return Recommendations(items: feed.popular.take(14).toList(), personalized: false);
  }

  final topGenres = (weights.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
      .where((e) => e.value > 0)
      .map((e) => e.key)
      .take(3)
      .toList();

  final candidates = await anilist.recommendationCandidates(
    genres: topGenres,
    seedIds: seeds.map((m) => m.id).toList(),
    kind: kind,
  );

  final owned = {for (final e in allEntries) e.manga.id, ...?profile?.favoriteManga};
  final appearances = <int, int>{};
  final byId = <int, Manga>{};
  for (final m in candidates) {
    if (owned.contains(m.id)) continue;
    appearances[m.id] = (appearances[m.id] ?? 0) + 1;
    byId[m.id] = m;
  }

  double score(Manga m) {
    var s = 0.0;
    for (final g in m.genres) {
      s += weights[g] ?? 0;
    }
    s += (m.averageScore ?? 60) / 18;
    s += (appearances[m.id]! - 1) * 2.5;
    return s;
  }

  final ranked = byId.values.toList()..sort((a, b) => score(b).compareTo(score(a)));
  if (ranked.isEmpty) {
    final feed = await ref.watch(homeFeedProvider.future);
    return Recommendations(items: feed.popular.where((m) => !owned.contains(m.id)).take(14).toList(), personalized: false);
  }
  return Recommendations(
    items: ranked.take(16).toList(),
    personalized: true,
    // Seeds from onboarding favourites carry only an id; never show a blank title.
    becauseOf: seeds.map((m) => m.displayTitle.trim()).where((t) => t.isNotEmpty).firstOrNull,
    topGenres: topGenres,
  );
});

Map<String, double> genreWeights(Profile? profile, List<LibraryEntry> library) {
  final w = <String, double>{};
  void add(Iterable<String> genres, double v) {
    for (final g in genres) {
      w[g] = (w[g] ?? 0) + v;
    }
  }

  if (profile != null) add(profile.favoriteGenres, 3);
  for (final e in library) {
    final base = switch (e.status) {
      LibraryStatus.completed => 1.5,
      LibraryStatus.reading => 1.3,
      LibraryStatus.wantToRead => 0.8,
      LibraryStatus.dropped => -1.0,
    };
    add(e.manga.genres, base);
    final r = e.myRating;
    if (r != null) {
      if (r >= 8) add(e.manga.genres, 2);
      if (r <= 4) add(e.manga.genres, -1.5);
    }
  }
  return w;
}

List<Manga> _seeds(Profile? profile, List<LibraryEntry> library) {
  final rated = library.where((e) => (e.myRating ?? 0) >= 8).toList()
    ..sort((a, b) => (b.myRating ?? 0).compareTo(a.myRating ?? 0));
  final engaged = library
      .where((e) => e.status == LibraryStatus.completed || e.status == LibraryStatus.reading)
      .toList();
  final seen = <int>{};
  final out = <Manga>[];
  for (final e in [...rated, ...engaged]) {
    if (seen.add(e.manga.id)) out.add(e.manga);
    if (out.length == 2) break;
  }
  // Favourite manga picked in onboarding (only ids known) — handled via profile ids.
  if (out.length < 2 && profile != null) {
    for (final id in profile.favoriteManga) {
      if (seen.add(id)) out.add(Manga(id: id, title: ''));
      if (out.length == 3) break;
    }
  }
  return out;
}
