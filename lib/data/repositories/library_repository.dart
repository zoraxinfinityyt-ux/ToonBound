import '../../core/backend.dart';
import '../models/manga.dart';
import '../models/social.dart';

/// Mirrors AniList metadata into `manga_cache` so foreign keys and joins work.
class MangaCacheRepository {
  final _synced = <int>{};

  Future<void> ensure(Manga manga) => guard(() async {
        if (_synced.contains(manga.id)) return;
        await sb.from('manga_cache').upsert(manga.toCacheRow(), onConflict: 'id');
        _synced.add(manga.id);
      });
}

class LibraryRepository {
  LibraryRepository(this._cache);
  final MangaCacheRepository _cache;

  Future<List<LibraryEntry>> forUser(String userId) => guard(() async {
        final rows = await sb
            .from('library_entries')
            .select('status, created_at, updated_at, manga:manga_cache(*)')
            .eq('user_id', userId)
            .order('updated_at', ascending: false)
            .limit(1000);
        final ratings = await sb.from('ratings').select('manga_id, score').eq('user_id', userId).limit(2000);
        final byManga = {for (final r in ratings) r['manga_id'] as int: r['score'] as int};
        return rows.where((r) => r['manga'] != null).map((r) {
          final manga = Manga.fromCache(r['manga'] as Map<String, dynamic>);
          return LibraryEntry(
            manga: manga,
            status: LibraryStatus.fromDb(r['status'] as String),
            createdAt: DateTime.parse(r['created_at'] as String),
            updatedAt: DateTime.parse(r['updated_at'] as String),
            myRating: byManga[manga.id],
          );
        }).toList();
      });

  Future<void> setStatus(Manga manga, LibraryStatus status) => guard(() async {
        final uid = requireUid();
        await _cache.ensure(manga);
        await sb.from('library_entries').upsert(
          {'user_id': uid, 'manga_id': manga.id, 'status': status.db},
          onConflict: 'user_id,manga_id',
        );
      });

  Future<void> remove(int mangaId) =>
      guard(() => sb.from('library_entries').delete().eq('user_id', requireUid()).eq('manga_id', mangaId));
}

class RatingStats {
  const RatingStats({required this.average, required this.count});
  final double? average;
  final int count;
}

class RatingRepository {
  RatingRepository(this._cache);
  final MangaCacheRepository _cache;

  Future<RatingStats> stats(int mangaId) => guard(() async {
        final row = await sb.from('manga_rating_stats').select().eq('manga_id', mangaId).maybeSingle();
        if (row == null) return const RatingStats(average: null, count: 0);
        return RatingStats(
          average: (row['average'] as num?)?.toDouble(),
          count: row['rating_count'] as int,
        );
      });

  Future<int?> mine(int mangaId) => guard(() async {
        final uid = currentUid;
        if (uid == null) return null;
        final row =
            await sb.from('ratings').select('score').eq('user_id', uid).eq('manga_id', mangaId).maybeSingle();
        return row?['score'] as int?;
      });

  Future<void> set(Manga manga, int score) => guard(() async {
        final uid = requireUid();
        await _cache.ensure(manga);
        await sb.from('ratings').upsert(
          {'user_id': uid, 'manga_id': manga.id, 'score': score},
          onConflict: 'user_id,manga_id',
        );
      });

  Future<void> remove(int mangaId) =>
      guard(() => sb.from('ratings').delete().eq('user_id', requireUid()).eq('manga_id', mangaId));

  Future<List<({Manga manga, double average, int count})>> communityTop() => guard(() async {
        final rows = await sb.rpc('community_top_manga', params: {'min_ratings': 1, 'max_rows': 20});
        final list = (rows as List).cast<Map<String, dynamic>>();
        if (list.isEmpty) return const [];
        final ids = list.map((r) => r['manga_id'] as int).toList();
        final cached = await sb.from('manga_cache').select().inFilter('id', ids);
        final byId = {for (final c in cached) c['id'] as int: Manga.fromCache(c)};
        return [
          for (final r in list)
            if (byId[r['manga_id']] != null)
              (
                manga: byId[r['manga_id']]!,
                average: (r['average'] as num).toDouble(),
                count: r['rating_count'] as int,
              ),
        ];
      });
}
