import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:toonbound/core/errors.dart';
import 'package:toonbound/data/anilist/anilist_service.dart';
import 'package:toonbound/data/anilist/manga_query.dart';
import 'package:toonbound/data/models/manga.dart';
import 'package:toonbound/data/models/social.dart';
import 'package:toonbound/features/auth/auth_screens.dart';
import 'package:toonbound/features/library/library_screen.dart';
import 'package:toonbound/state/recommendations.dart';
import 'package:toonbound/widgets/manga_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _media(int id, {String title = 'Title', List<String> genres = const ['Action'], int score = 80}) => {
      'id': id,
      'title': {'romaji': '$title romaji', 'english': title, 'native': 'タイトル', 'userPreferred': '$title romaji'},
      'coverImage': {'extraLarge': 'https://img/$id.jpg', 'large': null, 'color': '#e4a15d'},
      'bannerImage': null,
      'genres': genres,
      'averageScore': score,
      'popularity': 1000,
      'format': 'MANGA',
      'status': 'RELEASING',
      'countryOfOrigin': 'JP',
      'chapters': null,
      'volumes': null,
      'isAdult': false,
      'startDate': {'year': 2020},
    };

LibraryEntry _entry(int id, String title, LibraryStatus s, {int? rating, List<String> genres = const ['Action'], int day = 1}) => LibraryEntry(
      manga: Manga(id: id, title: title, genres: genres, averageScore: 70),
      status: s,
      createdAt: DateTime(2026, 1, day),
      updatedAt: DateTime(2026, 2, 30 - day),
      myRating: rating,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Manga parsing', () {
    test('fromAniList maps fields and prefers English display title', () {
      final m = Manga.fromAniList(_media(7, title: 'Blue Lock'));
      expect(m.displayTitle, 'Blue Lock');
      expect(m.altTitle, 'Blue Lock romaji');
      expect(m.score10, 8.0);
      expect(m.typeLabel, 'Manga');
      expect(m.statusLabel, 'Publishing');
      expect(m.coverUrl, 'https://img/7.jpg');
    });

    test('country of origin drives type label', () {
      final j = _media(1)..['countryOfOrigin'] = 'KR';
      expect(Manga.fromAniList(j).typeLabel, 'Manhwa');
    });

    test('cache row round-trips', () {
      final m = Manga.fromAniList(_media(3));
      final back = Manga.fromCache(m.toCacheRow());
      expect(back.id, 3);
      expect(back.displayTitle, m.displayTitle);
      expect(back.genres, m.genres);
    });

    test('description cleaner strips HTML and hides inline spoilers', () {
      const raw = 'Hello<br><br><i>world</i> &amp; friends ~!secret!~';
      expect(MangaDetails.cleanDescription(raw), 'Hello\n\nworld & friends [spoiler hidden]');
      expect(MangaDetails.cleanDescription('   '), isNull);
    });
  });

  group('MangaQuery', () {
    test('routes tag-genres to tags and adds demographic', () {
      const q = MangaQuery(genres: ['Action', 'Isekai'], demographic: 'Seinen');
      final v = q.toVariables();
      expect(v['genres'], ['Action']);
      expect(v['tags'], ['Isekai', 'Seinen']);
    });

    test('search uses SEARCH_MATCH ordering by default', () {
      const q = MangaQuery(search: 'berserk');
      expect(q.toVariables()['sort'], ['SEARCH_MATCH', 'POPULARITY_DESC']);
    });

    test('year range becomes fuzzy dates', () {
      const q = MangaQuery(yearFrom: 2010, yearTo: 2015);
      final v = q.toVariables();
      expect(v['yearGreater'], 20100000);
      expect(v['yearLesser'], 20160000);
    });

    test('equality and filter count', () {
      const a = MangaQuery(genres: ['Drama'], minScore: 70);
      const b = MangaQuery(genres: ['Drama'], minScore: 70);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.activeFilterCount, 2);
      expect(a.clearedFilters().activeFilterCount, 0);
    });

    test('light novels are hidden from curated/browse lists but not from search or an explicit type', () {
      expect(const MangaQuery().toVariables()['formatNotIn'], ['NOVEL']);
      expect(const MangaQuery().toInlineArgs(), contains('format_not_in: [NOVEL]'));
      expect(const MangaQuery(search: 'monogatari').toVariables().containsKey('formatNotIn'), isFalse);
      expect(const MangaQuery(type: MangaType.novel).toVariables().containsKey('formatNotIn'), isFalse);
      expect(const MangaQuery(type: MangaType.novel).toVariables()['format'], 'NOVEL');
    });

    test('inline args never include user strings', () {
      final s = DiscoveryCollection.hiddenGems.query!.toInlineArgs();
      expect(s, contains('averageScore_greater: 78'));
      expect(s, contains('isAdult: false'));
    });
  });

  test('grid card height fits a 2:3 cover plus title block', () {
    // 2 columns in 350px with 12px spacing → 169px wide covers.
    expect(mangaCardExtent(350, 2), closeTo(169 * 1.5 + 62, 0.01));
  });

  group('Library view', () {
    final all = [
      _entry(1, 'Zeta', LibraryStatus.reading, rating: 6, day: 1),
      _entry(2, 'Alpha', LibraryStatus.completed, rating: 9, genres: const ['Romance'], day: 2),
      _entry(3, 'Mid', LibraryStatus.wantToRead, day: 3),
    ];

    test('filters by status', () {
      expect(applyLibraryView(all, status: LibraryStatus.completed).map((e) => e.manga.id), [2]);
    });

    test('filters by genre and search', () {
      expect(applyLibraryView(all, genre: 'Romance').single.manga.id, 2);
      expect(applyLibraryView(all, query: 'zet').single.manga.id, 1);
    });

    test('sorts alphabetically and by rating', () {
      expect(applyLibraryView(all, sort: LibrarySort.alphabetical).map((e) => e.manga.title), ['Alpha', 'Mid', 'Zeta']);
      expect(applyLibraryView(all, sort: LibrarySort.rating).first.manga.id, 2);
      expect(applyLibraryView(all, sort: LibrarySort.added).first.manga.id, 3);
    });
  });

  group('Recommendation weights', () {
    test('combine favourites, statuses and ratings', () {
      const profile = Profile(id: 'u', username: 'reader', favoriteGenres: ['Romance']);
      final w = genreWeights(profile, [
        _entry(1, 'A', LibraryStatus.completed, rating: 9, genres: const ['Action']),
        _entry(2, 'B', LibraryStatus.dropped, rating: 3, genres: const ['Horror']),
      ]);
      expect(w['Romance'], 3);
      expect(w['Action'], 1.5 + 2);
      expect(w['Horror'], lessThan(0));
    });
  });

  group('Validators', () {
    test('username', () {
      expect(Validators.usernameRule('ab'), isNotNull);
      expect(Validators.usernameRule('bad name'), isNotNull);
      expect(Validators.usernameRule('good_name1'), isNull);
    });
    test('password', () {
      expect(Validators.password('short1'), isNotNull);
      expect(Validators.password('allletters'), isNotNull);
      expect(Validators.password('letters123'), isNull);
    });
    test('email', () {
      expect(Validators.email('nope'), isNotNull);
      expect(Validators.email('a@b.co'), isNull);
    });
  });

  group('AniListService', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    http.Response page(List<Map<String, dynamic>> media, {bool next = false}) => _json({
          'data': {
            'Page': {
              'pageInfo': {'hasNextPage': next, 'currentPage': 1},
              'media': media,
            },
          },
        });

    test('search parses a page and filters adult titles', () async {
      final client = MockClient((_) async => page([_media(1), _media(2)..['isAdult'] = true], next: true));
      final s = AniListService(client: client);
      final res = await s.search(const MangaQuery(search: 'x'));
      expect(res.items.map((m) => m.id), [1]);
      expect(res.hasNext, isTrue);
    });

    test('identical requests are cached', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        return page([_media(1)]);
      });
      final s = AniListService(client: client);
      await s.search(const MangaQuery(search: 'one'));
      await s.search(const MangaQuery(search: 'one'));
      expect(calls, 1);
      await s.search(const MangaQuery(search: 'two'));
      expect(calls, 2);
    });

    test('concurrent identical requests are de-duplicated', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return page([_media(1)]);
      });
      final s = AniListService(client: client);
      await Future.wait([s.search(const MangaQuery(search: 'a')), s.search(const MangaQuery(search: 'a'))]);
      expect(calls, 1);
    });

    test('retries once on 429 then succeeds', () async {
      var calls = 0;
      final client = MockClient((_) async {
        calls++;
        if (calls == 1) return http.Response('{}', 429, headers: {'retry-after': '0'});
        return page([_media(5)]);
      });
      final s = AniListService(client: client);
      final res = await s.search(const MangaQuery(search: 'retry'));
      expect(calls, 2);
      expect(res.items.single.id, 5);
    });

    test('network failure maps to an offline AppException', () async {
      final client = MockClient((_) async => throw http.ClientException('Failed host lookup'));
      final s = AniListService(client: client);
      await expectLater(
        s.search(const MangaQuery(search: 'offline')),
        throwsA(isA<AppException>().having((e) => e.isOffline, 'isOffline', true)),
      );
    });

    test('details falls back to persisted copy when offline', () async {
      var online = true;
      final client = MockClient((_) async {
        if (!online) throw http.ClientException('offline');
        return _json({"data": {"Media": {..._media(9), "description": "Desc"}}});
      });
      final first = AniListService(client: client);
      final d = await first.details(9);
      expect(d.description, 'Desc');
      await Future<void>.delayed(const Duration(milliseconds: 50)); // let persistence finish

      online = false;
      final second = AniListService(client: client); // fresh memory cache
      final cached = await second.details(9);
      expect(cached.manga.id, 9);
    });

    test('missing media throws notFound', () async {
      final client = MockClient((_) async => _json({"data": {"Media": null}}));
      final s = AniListService(client: client);
      await expectLater(s.details(1), throwsA(isA<AppException>().having((e) => e.kind, 'kind', AppErrorKind.notFound)));
    });
  });
}

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(utf8.encode(jsonEncode(body)), status);
