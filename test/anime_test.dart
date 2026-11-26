import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toonbound/core/l10n.dart';
import 'package:toonbound/data/anilist/anilist_service.dart';
import 'package:toonbound/data/anilist/manga_query.dart';
import 'package:toonbound/data/models/manga.dart';
import 'package:toonbound/data/models/social.dart';

Map<String, dynamic> _anime({String status = 'RELEASING', Map<String, dynamic>? next = const {'episode': 8, 'airingAt': 1900000000}}) => {
      'id': 154587,
      'type': 'ANIME',
      'title': {'userPreferred': 'Sousou no Frieren', 'english': 'Frieren: Beyond Journey’s End'},
      'coverImage': {'large': 'https://example.com/c.jpg'},
      'genres': ['Adventure', 'Drama'],
      'format': 'TV',
      'status': status,
      'episodes': 28,
      'duration': 24,
      'season': 'FALL',
      'seasonYear': 2023,
      'nextAiringEpisode': next,
      'startDate': {'year': 2023},
    };

void main() {
  group('Anime model', () {
    test('parses anime fields and counts aired episodes for progress', () {
      final m = Manga.fromAniList(_anime());
      expect(m.isAnime, isTrue);
      expect(m.kind, MediaKind.anime);
      expect(m.typeLabel, 'Anime');
      expect(m.statusLabel, 'Airing');
      expect(m.seasonLabel, 'Fall 2023');
      expect(m.chapters, 7, reason: 'episode 8 is next, so 7 have aired');
      expect(m.episodes, 28);
      expect(m.progressTotal, 28);
      expect(m.unitLabel, 'Episodes');
      expect(m.nextAiringAt, DateTime.fromMillisecondsSinceEpoch(1900000000 * 1000));
    });

    test('finished anime uses the full episode count', () {
      final m = Manga.fromAniList(_anime(status: 'FINISHED', next: null));
      expect(m.chapters, 28);
      expect(m.statusLabel, 'Completed');
    });

    test('survives the cache round trip as anime', () {
      final m = Manga.fromAniList(_anime());
      final back = Manga.fromCache(m.toCacheRow());
      expect(back.kind, MediaKind.anime);
      expect(back.episodes, 28);
      expect(m.toCacheRow()['media_type'], 'ANIME');
    });

    test('manga stays manga by default', () {
      final m = Manga.fromAniList({'id': 1, 'title': {'romaji': 'Berserk'}, 'format': 'MANGA', 'countryOfOrigin': 'JP', 'status': 'RELEASING', 'chapters': 380});
      expect(m.isAnime, isFalse);
      expect(m.statusLabel, 'Publishing');
      expect(m.toCacheRow()['media_type'], 'MANGA');
      expect(m.progressTotal, 380);
    });

    test('details keep only legal streaming links and parse the trailer', () {
      final d = MangaDetails.fromAniList({
        ..._anime(),
        'studios': {'nodes': [{'name': 'Madhouse'}]},
        'trailer': {'id': 'abc123', 'site': 'youtube'},
        'externalLinks': [
          {'site': 'Crunchyroll', 'url': 'https://www.crunchyroll.com/x', 'type': 'STREAMING'},
          {'site': 'Twitter', 'url': 'https://twitter.com/x', 'type': 'SOCIAL'},
        ],
      });
      expect(d.studios, ['Madhouse']);
      expect(d.trailer?.url, 'https://www.youtube.com/watch?v=abc123');
      expect(d.streaming.map((l) => l.site), ['Crunchyroll']);
    });
  });

  group('Anime queries', () {
    test('search variables carry the media type and episode limits', () {
      final v = const MangaQuery(kind: MediaKind.anime, maxChapters: 130).toVariables();
      expect(v['type'], 'ANIME');
      expect(v['maxEpisodes'], 26);
      expect(v.containsKey('maxChapters'), isFalse);
      expect(v.containsKey('formatNotIn'), isFalse, reason: 'the novel filter is manga-only');
    });

    test('collections scale for anime', () {
      final q = DiscoveryCollection.hiddenGems.query!.forKind(MediaKind.anime);
      expect(q.kind, MediaKind.anime);
      expect(q.minPopularity, 4500);
      expect(q.toInlineArgs(), contains('type: ANIME'));
      expect(DiscoveryCollection.hiddenGems.query!.toInlineArgs(), contains('type: MANGA'));
    });

    test('format filters belong to one side', () {
      expect(MangaType.forKind(MediaKind.anime), contains(MangaType.movie));
      expect(MangaType.forKind(MediaKind.anime), isNot(contains(MangaType.manhwa)));
      expect(PubStatus.releasing.labelFor(MediaKind.anime), 'Airing');
    });

    test('current season follows the calendar', () {
      expect(AniListService.currentSeason(DateTime(2026, 11, 26)), ('FALL', 2026));
      expect(AniListService.currentSeason(DateTime(2027, 2, 1)), ('WINTER', 2027));
    });
  });

  test('library statuses read naturally for anime', () {
    setCurrentL10n(lookupAppLocalizations(const Locale('en')));
    expect(LibraryStatus.reading.labelFor(MediaKind.anime), 'Watching');
    expect(LibraryStatus.wantToRead.labelFor(MediaKind.anime), 'Want to Watch');
    expect(LibraryStatus.reading.labelFor(MediaKind.manga), 'Reading');
  });
}
