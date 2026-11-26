import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/env.dart';
import '../../core/errors.dart';
import '../models/manga.dart';
import 'manga_query.dart';

const _card = '''
fragment card on Media {
  id
  title { romaji english native userPreferred }
  coverImage { extraLarge large color }
  bannerImage
  genres
  averageScore
  meanScore
  popularity
  trending
  favourites
  format
  status
  countryOfOrigin
  chapters
  volumes
  isAdult
  startDate { year }
  type
  episodes
  duration
  season
  seasonYear
  nextAiringEpisode { episode airingAt }
}
''';

/// Thin, cached, rate-limit-aware client for the public AniList GraphQL API.
///
/// * No API key required (public read-only data).
/// * Keeps under AniList's per-minute budget with a sliding window.
/// * Retries once on HTTP 429 honouring `Retry-After`.
/// * De-duplicates identical in-flight requests.
/// * Memory cache (TTL) + persistent cache used as a stale fallback offline.
class AniListService {
  AniListService({http.Client? client, Future<SharedPreferences>? prefs})
      : _client = client ?? http.Client(),
        _prefsOverride = prefs;

  final http.Client _client;
  final Future<SharedPreferences>? _prefsOverride;
  Future<SharedPreferences>? _prefsFuture;

  /// Lazily opened — only needed for the persistent stale-if-error cache.
  Future<SharedPreferences> get _prefs => _prefsFuture ??= _prefsOverride ?? SharedPreferences.getInstance();

  static const _budgetPerMinute = 75;
  final _sent = <DateTime>[];
  final _inflight = <String, Future<Map<String, dynamic>>>{};
  final _memory = <String, _CacheEntry>{};
  static const _memoryCap = 250;

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  Future<HomeFeed> homeFeed([MediaKind kind = MediaKind.manga]) async {
    if (kind == MediaKind.anime) return _animeHomeFeed();
    const q = '''
query {
  trending: Page(perPage: 16) { media(type: MANGA, isAdult: false, format_not_in: [NOVEL], sort: [TRENDING_DESC, POPULARITY_DESC]) { ...card } }
  popular: Page(perPage: 16) { media(type: MANGA, isAdult: false, format_not_in: [NOVEL], sort: POPULARITY_DESC) { ...card } }
  fresh: Page(perPage: 16) { media(type: MANGA, isAdult: false, format_not_in: [NOVEL], status_in: [RELEASING, FINISHED], popularity_greater: 1500, sort: START_DATE_DESC) { ...card } }
}
$_card''';
    final data = await _run(q, const {}, ttl: const Duration(minutes: 20), persist: true);
    return HomeFeed(
      trending: _media(data['trending']),
      popular: _media(data['popular']),
      fresh: _media(data['fresh']),
    );
  }

  /// Anime home: trending, all-time popular and this season's shows.
  Future<HomeFeed> _animeHomeFeed() async {
    final (season, year) = currentSeason(DateTime.now());
    final q = '''
query {
  trending: Page(perPage: 16) { media(type: ANIME, isAdult: false, sort: [TRENDING_DESC, POPULARITY_DESC]) { ...card } }
  popular: Page(perPage: 16) { media(type: ANIME, isAdult: false, sort: POPULARITY_DESC) { ...card } }
  fresh: Page(perPage: 16) { media(type: ANIME, isAdult: false, season: $season, seasonYear: $year, sort: POPULARITY_DESC) { ...card } }
}
$_card''';
    final data = await _run(q, const {}, ttl: const Duration(minutes: 20), persist: true);
    return HomeFeed(
      trending: _media(data['trending']),
      popular: _media(data['popular']),
      fresh: _media(data['fresh']),
    );
  }

  /// The anime season [now] falls in, as AniList names it.
  static (String, int) currentSeason(DateTime now) {
    final m = now.month;
    final season = m <= 3 ? 'WINTER' : m <= 6 ? 'SPRING' : m <= 9 ? 'SUMMER' : 'FALL';
    return (season, now.year);
  }

  Future<PageResult<Manga>> search(MangaQuery query, {int page = 1, int perPage = 24}) async {
    const q = '''
query (\$type: MediaType, \$page: Int, \$perPage: Int, \$search: String, \$genres: [String], \$tags: [String],
       \$status: MediaStatus, \$format: MediaFormat, \$country: CountryCode, \$yearGreater: FuzzyDateInt,
       \$yearLesser: FuzzyDateInt, \$minScore: Int, \$minPopularity: Int, \$maxPopularity: Int,
       \$maxChapters: Int, \$maxEpisodes: Int, \$formatNotIn: [MediaFormat], \$sort: [MediaSort]) {
  Page(page: \$page, perPage: \$perPage) {
    pageInfo { hasNextPage currentPage }
    media(type: \$type, isAdult: false, search: \$search, genre_in: \$genres, tag_in: \$tags, status: \$status,
          format: \$format, countryOfOrigin: \$country, startDate_greater: \$yearGreater,
          startDate_lesser: \$yearLesser, averageScore_greater: \$minScore, popularity_greater: \$minPopularity,
          popularity_lesser: \$maxPopularity, chapters_lesser: \$maxChapters, episodes_lesser: \$maxEpisodes,
          format_not_in: \$formatNotIn,
          sort: \$sort) { ...card }
  }
}
$_card''';
    final vars = {...query.toVariables(), 'page': page, 'perPage': perPage};
    final data = await _run(q, vars, ttl: const Duration(minutes: 10));
    final p = data['Page'] as Map<String, dynamic>;
    return PageResult(
      items: _media(p),
      page: page,
      hasNext: (p['pageInfo']?['hasNextPage'] ?? false) as bool,
    );
  }

  /// Authors/artists matching [search], with their best-known manga.
  Future<List<StaffResult>> searchStaff(String search) async {
    const q = '''
query (\$search: String) {
  Page(perPage: 8) {
    staff(search: \$search, sort: [SEARCH_MATCH, FAVOURITES_DESC]) {
      id
      name { full native }
      image { large }
      primaryOccupations
      staffMedia(type: MANGA, sort: POPULARITY_DESC, perPage: 10) { nodes { ...card } }
    }
  }
}
$_card''';
    final data = await _run(q, {'search': search}, ttl: const Duration(minutes: 10));
    final list = (data['Page']?['staff'] as List?) ?? const [];
    return list
        .map((s) => StaffResult(
              id: s['id'] as int,
              name: (s['name']?['full'] ?? 'Unknown') as String,
              nativeName: s['name']?['native'] as String?,
              imageUrl: s['image']?['large'] as String?,
              occupations: ((s['primaryOccupations'] as List?) ?? const []).cast<String>(),
              manga: (((s['staffMedia']?['nodes']) as List?) ?? const [])
                  .where((m) => m['isAdult'] != true)
                  .map((m) => Manga.fromAniList(m as Map<String, dynamic>))
                  .toList(),
            ))
        .where((s) => s.manga.isNotEmpty)
        .toList();
  }

  Future<MangaDetails> details(int id) async {
    const q = '''
query (\$id: Int) {
  Media(id: \$id) {
    ...card
    description(asHtml: false)
    studios(isMain: true) { nodes { name } }
    trailer { id site }
    externalLinks { site url type }
    synonyms
    source
    siteUrl
    endDate { year }
    tags { name rank category isMediaSpoiler }
    staff(perPage: 10, sort: [RELEVANCE, ROLE]) { edges { role node { id name { full } image { large } } } }
    relations { edges { relationType node { ...card type } } }
    recommendations(perPage: 14, sort: [RATING_DESC]) { nodes { mediaRecommendation { ...card } } }
  }
}
$_card''';
    final data = await _run(q, {'id': id}, ttl: const Duration(hours: 1), persist: true);
    final media = data['Media'];
    if (media == null) {
      throw const AppException('This title could not be found.', kind: AppErrorKind.notFound);
    }
    if (media['isAdult'] == true) {
      throw const AppException('This title is not available on ToonBound.', kind: AppErrorKind.notFound);
    }
    return MangaDetails.fromAniList(media as Map<String, dynamic>);
  }

  Future<List<Manga>> byIds(List<int> ids) async {
    if (ids.isEmpty) return const [];
    const q = '''
query (\$ids: [Int]) {
  Page(perPage: 50) { media(id_in: \$ids, isAdult: false) { ...card } }
}
$_card''';
    final data = await _run(q, {'ids': ids.take(50).toList()}, ttl: const Duration(hours: 1), persist: true);
    final found = {for (final m in _media(data['Page'])) m.id: m};
    return [for (final id in ids) ?found[id]];
  }

  /// A public AniList user's manga list, for importing.
  Future<List<ImportItem>> userMangaList(String userName) async {
    const q = '''
query (\$name: String) {
  MediaListCollection(userName: \$name, type: MANGA) {
    lists { entries { status progress progressVolumes score(format: POINT_10) media { ...card } } }
  }
}
$_card''';
    Map<String, dynamic> data;
    try {
      data = await _run(q, {'name': userName.trim()}, ttl: const Duration(minutes: 2));
    } on AppException catch (e) {
      if (e.kind == AppErrorKind.notFound) {
        throw const AppException("We couldn't find that AniList user, or their list is private.", kind: AppErrorKind.notFound);
      }
      rethrow;
    }
    final lists = (data['MediaListCollection']?['lists'] as List?) ?? const [];
    final out = <int, ImportItem>{};
    for (final l in lists) {
      for (final e in (l['entries'] as List? ?? const [])) {
        final media = e['media'];
        if (media == null || media['isAdult'] == true) continue;
        final m = Manga.fromAniList(media as Map<String, dynamic>);
        out[m.id] = ImportItem(
          manga: m,
          sourceStatus: e['status'] as String? ?? 'PLANNING',
          chapters: e['progress'] as int?,
          volumes: e['progressVolumes'] as int?,
          score: (e['score'] as num?)?.round(),
        );
      }
    }
    return out.values.toList();
  }

  /// AniList entries for MyAnimeList ids (batches of 50).
  Future<Map<int, Manga>> byMalIds(List<int> malIds) async {
    const q = '''
query (\$ids: [Int]) {
  Page(perPage: 50) { media(idMal_in: \$ids, type: MANGA) { idMal ...card } }
}
$_card''';
    final result = <int, Manga>{};
    for (var i = 0; i < malIds.length; i += 50) {
      final chunk = malIds.sublist(i, (i + 50).clamp(0, malIds.length));
      final data = await _run(q, {'ids': chunk}, ttl: const Duration(hours: 1));
      for (final m in ((data['Page']?['media'] as List?) ?? const [])) {
        if (m['isAdult'] == true || m['idMal'] == null) continue;
        result[m['idMal'] as int] = Manga.fromAniList(m as Map<String, dynamic>);
      }
    }
    return result;
  }

  /// Data-driven discovery shelves, one round-trip.
  Future<Map<DiscoveryCollection, List<Manga>>> collections([MediaKind kind = MediaKind.manga]) async {
    final buf = StringBuffer('query {\n');
    for (final c in DiscoveryCollection.values) {
      if (c.query == null) continue;
      buf.writeln('  ${c.name}: Page(perPage: 14) { media(${c.query!.forKind(kind).toInlineArgs()}) { ...card } }');
    }
    buf
      ..writeln('}')
      ..write(_card);
    final data = await _run(buf.toString(), const {}, ttl: const Duration(minutes: 30), persist: true);
    return {
      for (final c in DiscoveryCollection.values)
        if (c.query != null) c: _media(data[c.name]),
    };
  }

  /// Personalized candidates: top titles in the user's weighted genres plus
  /// AniList community recommendations for manga the user rated highly.
  Future<List<Manga>> recommendationCandidates({
    required List<String> genres,
    required List<int> seedIds,
    MediaKind kind = MediaKind.manga,
  }) async {
    final type = kind.api;
    final noNovels = kind == MediaKind.manga ? 'format_not_in: [NOVEL], ' : '';
    final minPop = kind == MediaKind.anime ? 12000 : 4000;
    if (genres.isEmpty && seedIds.isEmpty) return const [];
    final vars = <String, dynamic>{};
    final defs = <String>[];
    final buf = StringBuffer();
    for (var i = 0; i < genres.length && i < 3; i++) {
      final g = genres[i];
      final isTag = Genres.isTag(g);
      defs.add('\$g$i: [String]');
      vars['g$i'] = [g];
      buf.writeln('  g$i: Page(perPage: 18) { media(type: $type, isAdult: false, $noNovels'
          '${isTag ? 'tag_in' : 'genre_in'}: \$g$i, popularity_greater: $minPop, sort: [SCORE_DESC]) { ...card } }');
    }
    for (var i = 0; i < seedIds.length && i < 3; i++) {
      buf.writeln('  s$i: Media(id: ${seedIds[i]}) { recommendations(perPage: 10, sort: [RATING_DESC]) '
          '{ nodes { mediaRecommendation { ...card } } } }');
    }
    final q = 'query${defs.isEmpty ? '' : '(${defs.join(', ')})'} {\n$buf}\n$_card';
    final data = await _run(q, vars, ttl: const Duration(minutes: 30));
    final out = <Manga>[];
    data.forEach((key, value) {
      if (key.startsWith('g')) {
        out.addAll(_media(value));
      } else if (value is Map) {
        final nodes = (value['recommendations']?['nodes'] as List?) ?? const [];
        for (final n in nodes) {
          final m = n['mediaRecommendation'];
          if (m != null && m['isAdult'] != true && (m['type'] ?? 'MANGA') == type) {
            out.add(Manga.fromAniList(m as Map<String, dynamic>));
          }
        }
      }
    });
    return out;
  }

  // ---------------------------------------------------------------------------
  // Transport
  // ---------------------------------------------------------------------------

  List<Manga> _media(dynamic page) {
    final list = (page is Map ? page['media'] as List? : null) ?? const [];
    return list
        .where((m) => m != null && m['isAdult'] != true)
        .map((m) => Manga.fromAniList(m as Map<String, dynamic>))
        .toList();
  }

  Future<Map<String, dynamic>> _run(
    String query,
    Map<String, dynamic> variables, {
    required Duration ttl,
    bool persist = false,
  }) {
    final key = '${query.hashCode}:${jsonEncode(variables)}';
    final hit = _memory[key];
    if (hit != null && DateTime.now().difference(hit.at) < ttl) {
      return Future.value(hit.data);
    }
    // Note: the callback must not return the removed future, or whenComplete
    // would wait on itself and never finish.
    return _inflight[key] ??= _fetch(query, variables, key, persist).whenComplete(() {
      _inflight.remove(key);
    });
  }

  Future<Map<String, dynamic>> _fetch(String query, Map<String, dynamic> vars, String key, bool persist) async {
    try {
      final data = await _post(query, vars);
      _remember(key, data);
      if (persist) unawaited(_persist(key, data));
      return data;
    } on AppException catch (e) {
      // Stale-if-error: keep the app usable when AniList is down or we're offline.
      final stale = _memory[key]?.data ?? (persist ? await _loadPersisted(key) : null);
      if (stale != null && e.kind != AppErrorKind.notFound) return stale;
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _post(String query, Map<String, dynamic> vars, {int attempt = 0}) async {
    await _throttle();
    http.Response res;
    try {
      res = await _client
          .post(
            Uri.parse(Env.anilistEndpoint),
            headers: const {'Content-Type': 'application/json', 'Accept': 'application/json'},
            body: jsonEncode({'query': query, 'variables': vars}),
          )
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      throw AppException.from(e);
    }

    if (res.statusCode == 429) {
      final wait = int.tryParse(res.headers['retry-after'] ?? '') ?? 5;
      if (attempt < 1 && wait <= 20) {
        await Future<void>.delayed(Duration(seconds: wait));
        return _post(query, vars, attempt: attempt + 1);
      }
      throw const AppException('The manga database is busy right now. Please try again in a moment.',
          kind: AppErrorKind.rateLimited);
    }

    Map<String, dynamic> body;
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw AppException('The manga database returned an unexpected response (${res.statusCode}).',
          kind: AppErrorKind.server);
    }

    final errors = body['errors'] as List?;
    if (errors != null && errors.isNotEmpty) {
      final status = errors.first['status'];
      if (status == 404) {
        // Partial data is still useful for aliased queries.
        if (body['data'] is Map && (body['data'] as Map).values.any((v) => v != null)) {
          return body['data'] as Map<String, dynamic>;
        }
        throw const AppException('Not found.', kind: AppErrorKind.notFound);
      }
      if (res.statusCode >= 500 || body['data'] == null) {
        debugPrint('AniList error: ${errors.first}');
        throw const AppException('The manga database is temporarily unavailable.', kind: AppErrorKind.server);
      }
    }
    if (res.statusCode >= 500) {
      throw const AppException('The manga database is temporarily unavailable.', kind: AppErrorKind.server);
    }
    return (body['data'] as Map<String, dynamic>?) ?? const {};
  }

  Future<void> _throttle() async {
    while (true) {
      final now = DateTime.now();
      _sent.removeWhere((t) => now.difference(t) > const Duration(minutes: 1));
      if (_sent.length < _budgetPerMinute) {
        _sent.add(now);
        return;
      }
      final wait = const Duration(minutes: 1) - now.difference(_sent.first);
      await Future<void>.delayed(wait + const Duration(milliseconds: 50));
    }
  }

  void _remember(String key, Map<String, dynamic> data) {
    _memory.remove(key);
    _memory[key] = _CacheEntry(DateTime.now(), data);
    while (_memory.length > _memoryCap) {
      _memory.remove(_memory.keys.first);
    }
  }

  static const _persistPrefix = 'anilist.cache.';
  static const _persistIndex = 'anilist.cache.index';
  static const _persistCap = 60;

  Future<void> _persist(String key, Map<String, dynamic> data) async {
    try {
      final p = await _prefs;
      final k = '$_persistPrefix${key.hashCode}';
      final index = p.getStringList(_persistIndex) ?? <String>[];
      index
        ..remove(k)
        ..add(k);
      while (index.length > _persistCap) {
        await p.remove(index.removeAt(0));
      }
      await p.setString(k, jsonEncode(data));
      await p.setStringList(_persistIndex, index);
    } catch (e) {
      debugPrint('AniList persist failed: $e');
    }
  }

  Future<Map<String, dynamic>?> _loadPersisted(String key) async {
    try {
      final p = await _prefs;
      final raw = p.getString('$_persistPrefix${key.hashCode}');
      return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }
}

class _CacheEntry {
  _CacheEntry(this.at, this.data);
  final DateTime at;
  final Map<String, dynamic> data;
}

class HomeFeed {
  const HomeFeed({required this.trending, required this.popular, required this.fresh});
  final List<Manga> trending;
  final List<Manga> popular;
  final List<Manga> fresh;
}

/// One entry from an external list (AniList or MyAnimeList) before import.
class ImportItem {
  const ImportItem({required this.manga, required this.sourceStatus, this.chapters, this.volumes, this.score});
  final Manga manga;

  /// The source's own status label (e.g. CURRENT, Plan to Read).
  final String sourceStatus;
  final int? chapters;
  final int? volumes;

  /// 1-10, or null/0 when unscored.
  final int? score;
}

class StaffResult {
  const StaffResult({
    required this.id,
    required this.name,
    required this.manga,
    this.nativeName,
    this.imageUrl,
    this.occupations = const [],
  });
  final int id;
  final String name;
  final String? nativeName;
  final String? imageUrl;
  final List<String> occupations;
  final List<Manga> manga;
}
