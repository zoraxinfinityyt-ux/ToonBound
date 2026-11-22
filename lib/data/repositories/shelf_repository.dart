import '../../core/backend.dart';
import '../../core/errors.dart';
import '../models/manga.dart';
import 'library_repository.dart';

/// A reader-made list such as "Best fights" or "Comfort reads".
class Shelf {
  const Shelf({
    required this.id,
    required this.userId,
    required this.name,
    required this.isPublic,
    required this.items,
    required this.updatedAt,
    this.description,
    this.ownerUsername,
  });

  final String id;
  final String userId;
  final String name;
  final String? description;
  final bool isPublic;
  final List<Manga> items;
  final DateTime updatedAt;
  final String? ownerUsername;

  static const select =
      'id, user_id, name, description, is_public, updated_at, owner:profiles!shelves_user_id_fkey(username), '
      'shelf_items(position, added_at, manga:manga_cache(*))';

  factory Shelf.fromJson(Map<String, dynamic> j) {
    final rows = ((j['shelf_items'] as List?) ?? const []).cast<Map<String, dynamic>>()
      ..sort((a, b) {
        final p = (a['position'] as int).compareTo(b['position'] as int);
        return p != 0 ? p : (b['added_at'] as String).compareTo(a['added_at'] as String);
      });
    return Shelf(
      id: j['id'] as String,
      userId: j['user_id'] as String,
      name: j['name'] as String,
      description: j['description'] as String?,
      isPublic: j['is_public'] as bool,
      updatedAt: DateTime.parse(j['updated_at'] as String),
      ownerUsername: (j['owner'] as Map?)?['username'] as String?,
      items: [for (final r in rows) if (r['manga'] != null) Manga.fromCache(r['manga'] as Map<String, dynamic>)],
    );
  }
}

class ShelfRepository {
  ShelfRepository(this._cache);
  final MangaCacheRepository _cache;

  Future<List<Shelf>> forUser(String userId) => guard(() async {
        final rows = await sb.from('shelves').select(Shelf.select).eq('user_id', userId).order('updated_at', ascending: false);
        return rows.map(Shelf.fromJson).toList();
      });

  Future<Shelf> get(String id) => guard(() async {
        final row = await sb.from('shelves').select(Shelf.select).eq('id', id).maybeSingle();
        if (row == null) throw const AppException('This shelf is private or was deleted.', kind: AppErrorKind.notFound);
        return Shelf.fromJson(row);
      });

  Future<Shelf> create({required String name, String? description, bool isPublic = true}) => guard(() async {
        final row = await sb
            .from('shelves')
            .insert({'user_id': requireUid(), 'name': name.trim(), 'description': _blankToNull(description), 'is_public': isPublic})
            .select(Shelf.select)
            .single();
        return Shelf.fromJson(row);
      });

  Future<void> update(String id, {required String name, String? description, required bool isPublic}) => guard(() =>
      sb.from('shelves').update({'name': name.trim(), 'description': _blankToNull(description), 'is_public': isPublic}).eq('id', id).eq('user_id', requireUid()));

  Future<void> delete(String id) => guard(() => sb.from('shelves').delete().eq('id', id).eq('user_id', requireUid()));

  Future<void> add(String shelfId, Manga manga) => guard(() async {
        await _cache.ensure(manga);
        await sb.from('shelf_items').upsert({'shelf_id': shelfId, 'manga_id': manga.id}, onConflict: 'shelf_id,manga_id');
        await _touch(shelfId);
      });

  Future<void> remove(String shelfId, int mangaId) => guard(() async {
        await sb.from('shelf_items').delete().eq('shelf_id', shelfId).eq('manga_id', mangaId);
        await _touch(shelfId);
      });

  /// Saves a new order (index = position).
  Future<void> reorder(String shelfId, List<int> mangaIds) => guard(() async {
        await sb.from('shelf_items').upsert(
          [for (var i = 0; i < mangaIds.length; i++) {'shelf_id': shelfId, 'manga_id': mangaIds[i], 'position': i}],
          onConflict: 'shelf_id,manga_id',
        );
      });

  /// IDs of the signed-in reader's shelves that contain [mangaId].
  Future<Set<String>> containing(int mangaId) => guard(() async {
        final uid = currentUid;
        if (uid == null) return <String>{};
        final rows = await sb.from('shelf_items').select('shelf_id, shelves!inner(user_id)').eq('manga_id', mangaId).eq('shelves.user_id', uid);
        return {for (final r in rows) r['shelf_id'] as String};
      });

  // Bumps updated_at so recently changed shelves sort first.
  Future<void> _touch(String shelfId) => sb.from('shelves').update({'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', shelfId);

  static String? _blankToNull(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
}
