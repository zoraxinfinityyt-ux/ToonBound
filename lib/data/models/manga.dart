/// Manga metadata. Source of truth is AniList; a slim copy is mirrored into the
/// `manga_cache` table so library/review rows can render without API calls.
class Manga {
  const Manga({
    required this.id,
    required this.title,
    this.titleEnglish,
    this.titleNative,
    this.coverUrl,
    this.coverColor,
    this.bannerUrl,
    this.genres = const [],
    this.format,
    this.status,
    this.country,
    this.startYear,
    this.averageScore,
    this.popularity,
    this.trending,
    this.favourites,
    this.chapters,
    this.volumes,
  });

  final int id;

  /// Romaji / user-preferred title.
  final String title;
  final String? titleEnglish;
  final String? titleNative;
  final String? coverUrl;
  final String? coverColor;
  final String? bannerUrl;
  final List<String> genres;
  final String? format;
  final String? status;
  final String? country;
  final int? startYear;

  /// AniList weighted score, 0–100.
  final int? averageScore;
  final int? popularity;
  final int? trending;
  final int? favourites;
  final int? chapters;
  final int? volumes;

  String get displayTitle => (titleEnglish?.trim().isNotEmpty ?? false) ? titleEnglish! : title;

  /// Secondary title shown under the main one, if it differs.
  String? get altTitle {
    if (displayTitle.toLowerCase() != title.toLowerCase()) return title;
    return null;
  }

  /// Native title, unless it just repeats a title already shown.
  String? get distinctNativeTitle {
    final n = titleNative?.trim();
    if (n == null || n.isEmpty) return null;
    final lower = n.toLowerCase();
    if (lower == displayTitle.toLowerCase() || lower == title.toLowerCase()) return null;
    return n;
  }

  /// Score on ToonBound's 10-point scale.
  double? get score10 => averageScore == null ? null : averageScore! / 10;

  String get typeLabel {
    if (format == 'NOVEL') return 'Light Novel';
    if (format == 'ONE_SHOT') return 'One-shot';
    switch (country) {
      case 'KR':
        return 'Manhwa';
      case 'CN':
        return 'Manhua';
      case 'TW':
        return 'Manhua';
    }
    return 'Manga';
  }

  String? get statusLabel => statusLabelFor(status);

  static String? statusLabelFor(String? s) => switch (s) {
        'RELEASING' => 'Publishing',
        'FINISHED' => 'Completed',
        'HIATUS' => 'On Hiatus',
        'CANCELLED' => 'Cancelled',
        'NOT_YET_RELEASED' => 'Upcoming',
        _ => null,
      };

  factory Manga.fromAniList(Map<String, dynamic> j) {
    final t = (j['title'] as Map?) ?? const {};
    final cover = (j['coverImage'] as Map?) ?? const {};
    final start = (j['startDate'] as Map?) ?? const {};
    return Manga(
      id: j['id'] as int,
      title: (t['userPreferred'] ?? t['romaji'] ?? t['english'] ?? 'Untitled') as String,
      titleEnglish: t['english'] as String?,
      titleNative: t['native'] as String?,
      coverUrl: (cover['extraLarge'] ?? cover['large'] ?? cover['medium']) as String?,
      coverColor: cover['color'] as String?,
      bannerUrl: j['bannerImage'] as String?,
      genres: ((j['genres'] as List?) ?? const []).cast<String>(),
      format: j['format'] as String?,
      status: j['status'] as String?,
      country: j['countryOfOrigin'] as String?,
      startYear: start['year'] as int?,
      averageScore: (j['averageScore'] ?? j['meanScore']) as int?,
      popularity: j['popularity'] as int?,
      trending: j['trending'] as int?,
      favourites: j['favourites'] as int?,
      chapters: j['chapters'] as int?,
      volumes: j['volumes'] as int?,
    );
  }

  factory Manga.fromCache(Map<String, dynamic> j) => Manga(
        id: j['id'] as int,
        title: j['title'] as String,
        titleEnglish: j['title_english'] as String?,
        titleNative: j['title_native'] as String?,
        coverUrl: j['cover_url'] as String?,
        coverColor: j['cover_color'] as String?,
        bannerUrl: j['banner_url'] as String?,
        genres: ((j['genres'] as List?) ?? const []).cast<String>(),
        format: j['format'] as String?,
        status: j['status'] as String?,
        startYear: j['start_year'] as int?,
        averageScore: j['average_score'] as int?,
        chapters: j['chapters'] as int?,
        volumes: j['volumes'] as int?,
      );

  Map<String, dynamic> toCacheRow() => {
        'id': id,
        'source': 'anilist',
        'title': title,
        'title_english': titleEnglish,
        'title_native': titleNative,
        'cover_url': coverUrl,
        'cover_color': coverColor,
        'banner_url': bannerUrl,
        'genres': genres,
        'format': format,
        'status': status,
        'start_year': startYear,
        'average_score': averageScore,
        'chapters': chapters,
        'volumes': volumes,
      };

  @override
  bool operator ==(Object other) => other is Manga && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class MangaTag {
  const MangaTag({required this.name, required this.rank, required this.category, required this.isSpoiler});
  final String name;
  final int rank;
  final String category;
  final bool isSpoiler;
}

class StaffCredit {
  const StaffCredit({required this.id, required this.name, required this.role, this.imageUrl});
  final int id;
  final String name;
  final String role;
  final String? imageUrl;

  bool get isStory => role.toLowerCase().contains('story');
  bool get isArt => role.toLowerCase().contains('art');
}

class RelatedManga {
  const RelatedManga(this.relation, this.manga);
  final String relation;
  final Manga manga;

  String get relationLabel => relation
      .split('_')
      .map((w) => w.isEmpty ? w : w[0] + w.substring(1).toLowerCase())
      .join(' ');
}

class MangaDetails {
  const MangaDetails({
    required this.manga,
    this.description,
    this.synonyms = const [],
    this.tags = const [],
    this.staff = const [],
    this.relations = const [],
    this.recommendations = const [],
    this.endYear,
    this.source,
    this.meanScore,
    this.siteUrl,
  });

  final Manga manga;
  final String? description;
  final List<String> synonyms;
  final List<MangaTag> tags;
  final List<StaffCredit> staff;
  final List<RelatedManga> relations;
  final List<Manga> recommendations;
  final int? endYear;
  final String? source;
  final int? meanScore;
  final String? siteUrl;

  String? get demographic {
    for (final t in tags) {
      if (t.category.toLowerCase().contains('demographic')) return t.name;
    }
    return null;
  }

  List<StaffCredit> get authors => staff.where((s) => s.isStory).toList();
  List<StaffCredit> get artists => staff.where((s) => s.isArt && !s.isStory).toList();

  factory MangaDetails.fromAniList(Map<String, dynamic> j) {
    final end = (j['endDate'] as Map?) ?? const {};
    final staffEdges = ((j['staff'] as Map?)?['edges'] as List?) ?? const [];
    final relEdges = ((j['relations'] as Map?)?['edges'] as List?) ?? const [];
    final recNodes = ((j['recommendations'] as Map?)?['nodes'] as List?) ?? const [];
    return MangaDetails(
      manga: Manga.fromAniList(j),
      description: cleanDescription(j['description'] as String?),
      synonyms: ((j['synonyms'] as List?) ?? const []).cast<String>(),
      tags: ((j['tags'] as List?) ?? const [])
          .map((t) => MangaTag(
                name: t['name'] as String,
                rank: (t['rank'] ?? 0) as int,
                category: (t['category'] ?? '') as String,
                isSpoiler: (t['isMediaSpoiler'] ?? false) as bool,
              ))
          .toList(),
      staff: staffEdges
          .where((e) => e['node'] != null)
          .map((e) => StaffCredit(
                id: e['node']['id'] as int,
                name: (e['node']['name']?['full'] ?? 'Unknown') as String,
                role: (e['role'] ?? '') as String,
                imageUrl: e['node']['image']?['large'] as String?,
              ))
          .toList(),
      relations: relEdges
          .where((e) => e['node'] != null && e['node']['type'] == 'MANGA' && e['node']['isAdult'] != true)
          .map((e) => RelatedManga(e['relationType'] as String? ?? 'RELATED', Manga.fromAniList(e['node'])))
          .toList(),
      recommendations: recNodes
          .map((n) => n['mediaRecommendation'])
          .where((m) => m != null && m['isAdult'] != true)
          .map<Manga>((m) => Manga.fromAniList(m as Map<String, dynamic>))
          .toList(),
      endYear: end['year'] as int?,
      source: j['source'] as String?,
      meanScore: j['meanScore'] as int?,
      siteUrl: j['siteUrl'] as String?,
    );
  }

  static String? cleanDescription(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    var s = raw.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
    s = s.replaceAll(RegExp(r'<[^>]+>'), '');
    s = s
        .replaceAll('&quot;', '"')
        .replaceAll('&amp;', '&')
        .replaceAll('&#039;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&mdash;', '—');
    s = s.replaceAll(RegExp(r'~!.*?!~', dotAll: true), '[spoiler hidden]');
    s = s.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    return s;
  }
}

/// A page of results from a paginated source.
class PageResult<T> {
  const PageResult({required this.items, required this.page, required this.hasNext});
  final List<T> items;
  final int page;
  final bool hasNext;
}
