import 'package:flutter/material.dart';

import '../models/manga.dart';

/// Genres shown in ToonBound. AniList models some of these (e.g. Isekai,
/// Historical) as *tags* rather than genres — [Genres.isTag] handles routing.
class Genres {
  const Genres._();

  static const all = <GenreInfo>[
    GenreInfo('Action', '動', Color(0xFFFF4B36)),
    GenreInfo('Adventure', '冒', Color(0xFFFF9F43)),
    GenreInfo('Comedy', '笑', Color(0xFFFFD23F)),
    GenreInfo('Drama', '劇', Color(0xFFB57BFF)),
    GenreInfo('Fantasy', '幻', Color(0xFF7C8CFF)),
    GenreInfo('Horror', '怖', Color(0xFFD9475A)),
    GenreInfo('Mystery', '謎', Color(0xFF3FB8AF)),
    GenreInfo('Romance', '恋', Color(0xFFFF6F91)),
    GenreInfo('Sci-Fi', '科', Color(0xFF3AA0FF)),
    GenreInfo('Slice of Life', '日', Color(0xFF7BD389)),
    GenreInfo('Sports', '競', Color(0xFF2EC4B6)),
    GenreInfo('Supernatural', '霊', Color(0xFF9D4EDD)),
    GenreInfo('Psychological', '心', Color(0xFFE76F51)),
    GenreInfo('Thriller', '緊', Color(0xFFD62828)),
    GenreInfo('Historical', '史', Color(0xFFBC8A5F), isTag: true),
    GenreInfo('Isekai', '異', Color(0xFF00B4D8), isTag: true),
    GenreInfo('Mecha', '機', Color(0xFF8D99AE)),
    GenreInfo('Music', '音', Color(0xFFF15BB5)),
    GenreInfo('Mahou Shoujo', '魔', Color(0xFFFF99C8)),
  ];

  static final _tagNames = {for (final g in all) if (g.isTag) g.name};

  static bool isTag(String name) => _tagNames.contains(name);

  static GenreInfo info(String name) =>
      all.firstWhere((g) => g.name == name, orElse: () => GenreInfo(name, '本', const Color(0xFF8A8794)));
}

class GenreInfo {
  const GenreInfo(this.name, this.glyph, this.color, {this.isTag = false});
  final String name;

  /// A single kanji used as the genre's visual mark.
  final String glyph;
  final Color color;
  final bool isTag;
}

enum MangaSort {
  popularity('Popularity', ['POPULARITY_DESC']),
  score('Highest rated', ['SCORE_DESC']),
  trending('Trending', ['TRENDING_DESC', 'POPULARITY_DESC']),
  added('Recently added', ['ID_DESC']),
  updated('Recently updated', ['UPDATED_AT_DESC']),
  newest('Newest releases', ['START_DATE_DESC']),
  alphabetical('Alphabetical', ['TITLE_ROMAJI']);

  const MangaSort(this.label, this.api);
  final String label;
  final List<String> api;
}

enum MangaType {
  manga('Manga', format: 'MANGA', country: 'JP'),
  manhwa('Manhwa', format: 'MANGA', country: 'KR'),
  manhua('Manhua', format: 'MANGA', country: 'CN'),
  novel('Light Novel', format: 'NOVEL'),
  oneShot('One-shot', format: 'ONE_SHOT'),
  tv('TV series', format: 'TV', kind: MediaKind.anime),
  movie('Movie', format: 'MOVIE', kind: MediaKind.anime),
  ova('OVA', format: 'OVA', kind: MediaKind.anime),
  ona('ONA (web)', format: 'ONA', kind: MediaKind.anime),
  donghua('Donghua', country: 'CN', kind: MediaKind.anime);

  const MangaType(this.label, {this.format, this.country, this.kind = MediaKind.manga});
  final String label;
  final String? format;
  final String? country;
  final MediaKind kind;

  /// Format filters that apply to [k].
  static List<MangaType> forKind(MediaKind k) => values.where((t) => t.kind == k).toList();
}

enum PubStatus {
  releasing('Publishing', 'RELEASING'),
  finished('Completed', 'FINISHED'),
  hiatus('On Hiatus', 'HIATUS'),
  cancelled('Cancelled', 'CANCELLED'),
  upcoming('Upcoming', 'NOT_YET_RELEASED');

  const PubStatus(this.label, this.api);
  final String label;
  final String api;

  String labelFor(MediaKind k) => k == MediaKind.anime && this == releasing ? 'Airing' : label;
}

const kDemographics = ['Shounen', 'Seinen', 'Shoujo', 'Josei', 'Kids'];

/// Immutable description of a discovery query (search + filters + sort).
@immutable
class MangaQuery {
  const MangaQuery({
    this.search,
    this.genres = const [],
    this.status,
    this.type,
    this.demographic,
    this.minScore,
    this.minPopularity,
    this.maxPopularity,
    this.maxChapters,
    this.yearFrom,
    this.yearTo,
    this.sort = MangaSort.popularity,
    this.kind = MediaKind.manga,
  });

  final MediaKind kind;
  final String? search;
  final List<String> genres;
  final PubStatus? status;
  final MangaType? type;
  final String? demographic;
  final int? minScore; // 0-100
  final int? minPopularity;
  final int? maxPopularity;
  final int? maxChapters;
  final int? yearFrom;
  final int? yearTo;
  final MangaSort sort;

  bool get hasSearch => (search?.trim().isNotEmpty ?? false);

  int get activeFilterCount =>
      genres.length +
      (status != null ? 1 : 0) +
      (type != null ? 1 : 0) +
      (demographic != null ? 1 : 0) +
      (minScore != null ? 1 : 0) +
      (minPopularity != null ? 1 : 0) +
      (yearFrom != null || yearTo != null ? 1 : 0);

  MangaQuery copyWith({
    String? search,
    List<String>? genres,
    PubStatus? Function()? status,
    MangaType? Function()? type,
    String? Function()? demographic,
    int? Function()? minScore,
    int? Function()? minPopularity,
    int? Function()? yearFrom,
    int? Function()? yearTo,
    MangaSort? sort,
    MediaKind? kind,
  }) =>
      MangaQuery(
        kind: kind ?? this.kind,
        search: search ?? this.search,
        genres: genres ?? this.genres,
        status: status != null ? status() : this.status,
        type: type != null ? type() : this.type,
        demographic: demographic != null ? demographic() : this.demographic,
        minScore: minScore != null ? minScore() : this.minScore,
        minPopularity: minPopularity != null ? minPopularity() : this.minPopularity,
        maxPopularity: maxPopularity,
        maxChapters: maxChapters,
        yearFrom: yearFrom != null ? yearFrom() : this.yearFrom,
        yearTo: yearTo != null ? yearTo() : this.yearTo,
        sort: sort ?? this.sort,
      );

  MangaQuery clearedFilters() => MangaQuery(search: search, sort: sort, kind: kind);

  bool get isAnime => kind == MediaKind.anime;

  /// The same shelf for anime: anime audiences are larger, so popularity bands
  /// scale up, and series length is counted in episodes (about 5 chapters each).
  MangaQuery forKind(MediaKind k) {
    if (k == kind) return this;
    if (k == MediaKind.manga) return MangaQuery(search: search, genres: genres, status: status, sort: sort, minScore: minScore);
    int? scale(int? v) => v == null ? null : v * 3;
    return MangaQuery(
      kind: k,
      search: search,
      genres: genres,
      status: status,
      minScore: minScore,
      minPopularity: scale(minPopularity),
      maxPopularity: scale(maxPopularity),
      maxChapters: maxChapters,
      yearFrom: yearFrom,
      yearTo: yearTo,
      sort: sort,
    );
  }

  /// Anime counts episodes: a manga-length limit becomes about a fifth.
  int? get _maxEpisodes => maxChapters == null ? null : (maxChapters! / 5).round();

  List<String> get _genreList => genres.where((g) => !Genres.isTag(g)).toList();
  List<String> get _tagList => [
        ...genres.where(Genres.isTag),
        ?demographic,
      ];

  Map<String, dynamic> toVariables() {
    final sortApi = hasSearch && sort == MangaSort.popularity ? ['SEARCH_MATCH', 'POPULARITY_DESC'] : sort.api;
    return {
      'type': kind.api,
      if (hasSearch) 'search': search!.trim(),
      if (_genreList.isNotEmpty) 'genres': _genreList,
      if (_tagList.isNotEmpty) 'tags': _tagList,
      if (status != null) 'status': status!.api,
      if (type?.format != null) 'format': type!.format,
      if (type?.country != null) 'country': type!.country,
      if (yearFrom != null) 'yearGreater': yearFrom! * 10000,
      if (yearTo != null) 'yearLesser': (yearTo! + 1) * 10000,
      if (minScore != null) 'minScore': minScore,
      if (minPopularity != null) 'minPopularity': minPopularity,
      if (maxPopularity != null) 'maxPopularity': maxPopularity,
      if (maxChapters != null && !isAnime) 'maxChapters': maxChapters,
      if (maxChapters != null && isAnime) 'maxEpisodes': _maxEpisodes,
      if (excludesNovels) 'formatNotIn': const ['NOVEL'],
      'sort': sortApi,
    };
  }

  /// AniList files prose light novels under MANGA. Curated lists and browsing
  /// hide them unless the user picks a type; a title search still finds them.
  bool get excludesNovels => !isAnime && type == null && !hasSearch;

  /// For aliased multi-shelf queries (values are enums/ints, so inlining is safe).
  String toInlineArgs() {
    final parts = <String>['type: ${kind.api}', 'isAdult: false'];
    if (status != null) parts.add('status: ${status!.api}');
    if (type?.format != null) parts.add('format: ${type!.format}');
    if (type?.country != null) parts.add('countryOfOrigin: ${type!.country}');
    if (excludesNovels) parts.add('format_not_in: [NOVEL]');
    if (minScore != null) parts.add('averageScore_greater: $minScore');
    if (minPopularity != null) parts.add('popularity_greater: $minPopularity');
    if (maxPopularity != null) parts.add('popularity_lesser: $maxPopularity');
    if (maxChapters != null) parts.add(isAnime ? 'episodes_lesser: $_maxEpisodes' : 'chapters_lesser: $maxChapters');
    parts.add('sort: [${sort.api.join(', ')}]');
    return parts.join(', ');
  }

  @override
  bool operator ==(Object other) =>
      other is MangaQuery &&
      other.kind == kind &&
      other.search == search &&
      _listEq(other.genres, genres) &&
      other.status == status &&
      other.type == type &&
      other.demographic == demographic &&
      other.minScore == minScore &&
      other.minPopularity == minPopularity &&
      other.maxPopularity == maxPopularity &&
      other.maxChapters == maxChapters &&
      other.yearFrom == yearFrom &&
      other.yearTo == yearTo &&
      other.sort == sort;

  @override
  int get hashCode => Object.hash(kind, search, Object.hashAll(genres), status, type, demographic, minScore,
      minPopularity, maxPopularity, maxChapters, yearFrom, yearTo, sort);

  static bool _listEq(List a, List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Curated, data-driven shelves. Each is just a query against AniList — no
/// hand-picked titles. [communityFavorites] comes from ToonBound ratings.
enum DiscoveryCollection {
  trendingNow('Trending Now', '話題', 'What everyone is talking about this week',
      MangaQuery(sort: MangaSort.trending)),
  highlyRated('Highly Rated', '傑作', 'The best-scored series of all time',
      MangaQuery(sort: MangaSort.score, minPopularity: 8000)),
  hiddenGems('Hidden Gems', '秘宝', 'Brilliant scores, small audiences',
      MangaQuery(sort: MangaSort.score, minScore: 78, minPopularity: 1500, maxPopularity: 12000)),
  beginnerFriendly('Beginner Friendly', '入門', 'Hugely popular, well-loved and not too long',
      MangaQuery(sort: MangaSort.popularity, minScore: 76, maxChapters: 130, status: PubStatus.finished)),
  underrated('Underrated', '穴場', 'Loved by fans, overlooked by most',
      MangaQuery(sort: MangaSort.popularity, minScore: 74, minPopularity: 12000, maxPopularity: 30000)),
  completedSeries('Completed Series', '完結', 'Finished stories you can binge start to end',
      MangaQuery(sort: MangaSort.popularity, status: PubStatus.finished)),
  recentlyAdded('Recently Added', '新着', 'Fresh entries in the database',
      MangaQuery(sort: MangaSort.added, minPopularity: 150)),
  communityFavorites('Community Favorites', '推し', 'Top rated by the ToonBound community', null);

  const DiscoveryCollection(this.title, this.kicker, this.subtitle, this.query);
  final String title;
  final String kicker;
  final String subtitle;
  final MangaQuery? query;

  static DiscoveryCollection? byName(String n) {
    for (final c in values) {
      if (c.name == n) return c;
    }
    return null;
  }
}
