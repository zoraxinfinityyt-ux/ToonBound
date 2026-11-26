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

  /// Bulk version for imports; always refreshes the cached metadata.
  Future<void> ensureMany(List<Manga> manga) => guard(() async {
        for (var i = 0; i < manga.length; i += 200) {
          final chunk = manga.sublist(i, (i + 200).clamp(0, manga.length));
          await sb.from('manga_cache').upsert([for (final m in chunk) m.toCacheRow()], onConflict: 'id');
          _synced.addAll(chunk.map((m) => m.id));
        }
      });

  /// Refreshes cached metadata that changed upstream (e.g. new volumes).
  Future<void> refresh(List<Manga> manga) => guard(() async {
        if (manga.isEmpty) return;
        await sb.from('manga_cache').upsert([for (final m in manga) m.toCacheRow()], onConflict: 'id');
      });
}

class LibraryRepository {
  LibraryRepository(this._cache);
  final MangaCacheRepository _cache;

  Future<List<LibraryEntry>> forUser(String userId) => guard(() async {
        final rows = await sb
            .from('library_entries')
            .select(LibraryEntry.select)
            .eq('user_id', userId)
            .order('updated_at', ascending: false)
            .limit(2000);
        final ratings = await sb.from('ratings').select('manga_id, score').eq('user_id', userId).limit(5000);
        final byManga = {for (final r in ratings) r['manga_id'] as int: r['score'] as int};
        return rows
            .where((r) => r['manga'] != null)
            .map((r) => LibraryEntry.fromJson(r, myRating: byManga[(r['manga'] as Map)['id'] as int]))
            .toList();
      });

  /// Adds or moves a manga. The "seen" snapshot is taken now, so update
  /// alerts only report changes that happen after this.
  Future<void> setStatus(Manga manga, LibraryStatus status) => guard(() async {
        final uid = requireUid();
        await _cache.ensure(manga);
        await sb.from('library_entries').upsert(
          {
            'user_id': uid,
            'manga_id': manga.id,
            'status': status.db,
            'seen_status': manga.status,
            'seen_chapters': manga.chapters,
            'seen_volumes': manga.volumes,
          },
          onConflict: 'user_id,manga_id',
        );
      });

  Future<void> setProgress(int mangaId, {int? chapters, int? volumes}) => guard(() async {
        await sb
            .from('library_entries')
            .update({'progress_chapters': ?chapters, 'progress_volumes': ?volumes})
            .eq('user_id', requireUid())
            .eq('manga_id', mangaId);
      });

  /// Records that the reader has seen the latest metadata for these manga.
  Future<void> markSeen(List<Manga> fresh) => guard(() async {
        final uid = requireUid();
        for (final m in fresh) {
          await sb
              .from('library_entries')
              .update({'seen_status': m.status, 'seen_chapters': m.chapters, 'seen_volumes': m.volumes})
              .eq('user_id', uid)
              .eq('manga_id', m.id);
        }
      });

  /// Bulk add used by imports. Existing entries are left untouched unless
  /// [overwrite] is set.
  Future<int> importEntries(List<({Manga manga, LibraryStatus status, int? chapters, int? volumes})> items,
          {bool overwrite = false}) =>
      guard(() async {
        if (items.isEmpty) return 0;
        final uid = requireUid();
        await _cache.ensureMany([for (final i in items) i.manga]);
        var written = 0;
        for (var i = 0; i < items.length; i += 200) {
          final chunk = items.sublist(i, (i + 200).clamp(0, items.length));
          final rows = [
            for (final it in chunk)
              {
                'user_id': uid,
                'manga_id': it.manga.id,
                'status': it.status.db,
                'progress_chapters': it.chapters,
                'progress_volumes': it.volumes,
                'seen_status': it.manga.status,
                'seen_chapters': it.manga.chapters,
                'seen_volumes': it.manga.volumes,
              },
          ];
          final res = await sb
              .from('library_entries')
              .upsert(rows, onConflict: 'user_id,manga_id', ignoreDuplicates: !overwrite)
              .select('manga_id');
          written += res.length;
        }
        return written;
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

  /// Bulk ratings for imports (manga must already be cached). Existing
  /// ratings win unless [overwrite] is set.
  Future<void> importRatings(Map<int, int> scoreByManga, {bool overwrite = false}) => guard(() async {
        final uid = requireUid();
        final rows = [
          for (final e in scoreByManga.entries)
            if (e.value >= 1 && e.value <= 10) {'user_id': uid, 'manga_id': e.key, 'score': e.value},
        ];
        for (var i = 0; i < rows.length; i += 200) {
          await sb
              .from('ratings')
              .upsert(rows.sublist(i, (i + 200).clamp(0, rows.length)), onConflict: 'user_id,manga_id', ignoreDuplicates: !overwrite);
        }
      });

  /// All of a user's ratings with when they were last set (for Year in review).
  Future<List<({int mangaId, int score, DateTime at})>> history(String userId) => guard(() async {
        final rows = await sb.from('ratings').select('manga_id, score, updated_at').eq('user_id', userId).limit(5000);
        return [
          for (final r in rows) (mangaId: r['manga_id'] as int, score: r['score'] as int, at: DateTime.parse(r['updated_at'] as String)),
        ];
      });

  Future<List<({Manga manga, double average, int count})>> communityTop([MediaKind kind = MediaKind.manga]) =>
      guard(() async {
        final rows = await sb.rpc('community_top_media', params: {'p_type': kind.api, 'min_ratings': 1, 'max_rows': 20});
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
