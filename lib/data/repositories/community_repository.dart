import 'dart:async';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/backend.dart';
import '../../core/errors.dart';
import '../models/manga.dart';
import '../models/social.dart';
import 'library_repository.dart';

enum ReviewSort {
  helpful('Most helpful'),
  recent('Most recent'),
  highest('Highest rated'),
  lowest('Lowest rated');

  const ReviewSort(this.label);
  final String label;
}

enum DiscussionSort {
  trending('Trending'),
  latest('Latest'),
  mostLiked('Most liked'),
  mostDiscussed('Most discussed');

  const DiscussionSort(this.label);
  final String label;
}

const kPageSize = 20;

class ReviewRepository {
  ReviewRepository(this._cache);
  final MangaCacheRepository _cache;

  Future<List<Review>> list({
    int? mangaId,
    String? userId,
    List<String>? userIds,
    ReviewSort sort = ReviewSort.recent,
    int page = 0,
    int pageSize = kPageSize,
  }) =>
      guard(() async {
        var q = sb.from('reviews').select(Review.select);
        if (mangaId != null) q = q.eq('manga_id', mangaId);
        if (userId != null) q = q.eq('user_id', userId);
        if (userIds != null) q = q.inFilter('user_id', userIds);
        final ordered = switch (sort) {
          ReviewSort.helpful => q.order('like_count', ascending: false).order('created_at', ascending: false),
          ReviewSort.recent => q.order('created_at', ascending: false),
          ReviewSort.highest => q.order('rating', ascending: false).order('like_count', ascending: false),
          ReviewSort.lowest => q.order('rating', ascending: true).order('like_count', ascending: false),
        };
        final rows = await ordered.range(page * pageSize, page * pageSize + pageSize - 1);
        return _withLikes(rows.map(Review.fromJson).toList());
      });

  Future<Review> get(String id) => guard(() async {
        final row = await sb.from('reviews').select(Review.select).eq('id', id).maybeSingle();
        if (row == null) throw const AppException('This review was removed.', kind: AppErrorKind.notFound);
        return (await _withLikes([Review.fromJson(row)])).first;
      });

  Future<Review?> mineFor(int mangaId) => guard(() async {
        final uid = currentUid;
        if (uid == null) return null;
        final row =
            await sb.from('reviews').select(Review.select).eq('user_id', uid).eq('manga_id', mangaId).maybeSingle();
        return row == null ? null : Review.fromJson(row);
      });

  Future<Review> create({
    required Manga manga,
    required int rating,
    required String title,
    required String body,
    required bool spoiler,
  }) =>
      guard(() async {
        final uid = requireUid();
        await _cache.ensure(manga);
        final row = await sb
            .from('reviews')
            .insert({
              'user_id': uid,
              'manga_id': manga.id,
              'rating': rating,
              'title': title.trim(),
              'body': body.trim(),
              'spoiler': spoiler,
            })
            .select(Review.select)
            .single();
        return Review.fromJson(row);
      });

  Future<Review> update(String id, {required int rating, required String title, required String body, required bool spoiler}) =>
      guard(() async {
        final row = await sb
            .from('reviews')
            .update({'rating': rating, 'title': title.trim(), 'body': body.trim(), 'spoiler': spoiler})
            .eq('id', id)
            .eq('user_id', requireUid())
            .select(Review.select)
            .single();
        return Review.fromJson(row);
      });

  Future<void> delete(String id) => guard(() => sb.from('reviews').delete().eq('id', id).eq('user_id', requireUid()));

  Future<void> like(String id) => guard(() async {
        try {
          await sb.from('review_likes').insert({'user_id': requireUid(), 'review_id': id});
        } on PostgrestException catch (e) {
          if (e.code != '23505') rethrow; // already liked — idempotent
        }
      });

  Future<void> unlike(String id) =>
      guard(() => sb.from('review_likes').delete().eq('user_id', requireUid()).eq('review_id', id));

  Future<List<Review>> _withLikes(List<Review> reviews) async {
    final uid = currentUid;
    if (uid == null || reviews.isEmpty) return reviews;
    final rows = await sb
        .from('review_likes')
        .select('review_id')
        .eq('user_id', uid)
        .inFilter('review_id', reviews.map((r) => r.id).toList());
    final liked = {for (final r in rows) r['review_id'] as String};
    return [for (final r in reviews) r.copyWith(likedByMe: liked.contains(r.id))];
  }
}

class DiscussionRepository {
  DiscussionRepository(this._cache);
  final MangaCacheRepository _cache;

  Future<List<Discussion>> list({
    DiscussionSort sort = DiscussionSort.latest,
    DiscussionCategory? category,
    int? mangaId,
    String? userId,
    List<String>? userIds,
    String? search,
    int page = 0,
    int pageSize = kPageSize,
  }) =>
      guard(() async {
        final from = page * pageSize;
        final to = from + pageSize - 1;
        List<Map<String, dynamic>> rows;
        if (sort == DiscussionSort.trending && mangaId == null && userId == null && userIds == null && (search?.isEmpty ?? true)) {
          rows = await sb
              .rpc('trending_discussions', params: {'category_filter': category?.db})
              .select(Discussion.select)
              .range(from, to);
        } else {
          var q = sb.from('discussions').select(Discussion.select);
          if (category != null) q = q.eq('category', category.db);
          if (mangaId != null) q = q.eq('manga_id', mangaId);
          if (userId != null) q = q.eq('user_id', userId);
          if (userIds != null) q = q.inFilter('user_id', userIds);
          final s = search?.replaceAll(RegExp(r'[,()%*]'), ' ').trim();
          if (s != null && s.isNotEmpty) q = q.or('title.ilike.%$s%,body.ilike.%$s%');
          final ordered = switch (sort) {
            DiscussionSort.trending ||
            DiscussionSort.latest =>
              q.order('created_at', ascending: false),
            DiscussionSort.mostLiked => q.order('like_count', ascending: false).order('created_at', ascending: false),
            DiscussionSort.mostDiscussed =>
              q.order('reply_count', ascending: false).order('created_at', ascending: false),
          };
          rows = await ordered.range(from, to);
        }
        return _withLikes(rows.map(Discussion.fromJson).toList());
      });

  Future<Discussion> get(String id) => guard(() async {
        final row = await sb.from('discussions').select(Discussion.select).eq('id', id).maybeSingle();
        if (row == null) throw const AppException('This discussion was removed.', kind: AppErrorKind.notFound);
        return (await _withLikes([Discussion.fromJson(row)])).first;
      });

  Future<Discussion> create({
    required String title,
    required String body,
    required DiscussionCategory category,
    required List<String> tags,
    required bool spoiler,
    Manga? manga,
    List<String> imageUrls = const [],
    String? artCredit,
  }) =>
      guard(() async {
        final uid = requireUid();
        if (manga != null) await _cache.ensure(manga);
        final row = await sb
            .from('discussions')
            .insert({
              'user_id': uid,
              'title': title.trim(),
              'body': body.trim(),
              'category': category.db,
              'tags': tags,
              'spoiler': spoiler,
              'manga_id': manga?.id,
              'image_urls': imageUrls,
              if (category == DiscussionCategory.fanArt) 'art_credit': _credit(artCredit),
            })
            .select(Discussion.select)
            .single();
        final d = Discussion.fromJson(row);
        return d.isFanArt ? await _checked(d) : d;
      });

  Future<Discussion> update(
    String id, {
    required String title,
    required String body,
    required DiscussionCategory category,
    required List<String> tags,
    required bool spoiler,
    Manga? manga,
    List<String> imageUrls = const [],
    List<String> removedImageUrls = const [],
    String? artCredit,
  }) =>
      guard(() async {
        if (manga != null) await _cache.ensure(manga);
        final row = await sb
            .from('discussions')
            .update({
              'title': title.trim(),
              'body': body.trim(),
              'category': category.db,
              'tags': tags,
              'spoiler': spoiler,
              'manga_id': manga?.id,
              'image_urls': imageUrls,
              if (category == DiscussionCategory.fanArt) 'art_credit': _credit(artCredit),
            })
            .eq('id', id)
            .eq('user_id', requireUid())
            .select(Discussion.select)
            .single();
        await _removeImages(removedImageUrls);
        final d = Discussion.fromJson(row);
        return d.isFanArt && d.artStatus == 'checking' ? await _checked(d) : d;
      });

  static String? _credit(String? s) => (s?.trim().isEmpty ?? true) ? null : s!.trim();

  /// Runs the explicit-content check (Edge Function moderate-fan-art) and returns
  /// the post as it stands afterwards. If the check can't be reached the post
  /// simply stays hidden and shows up in the moderation queue.
  Future<Discussion> _checked(Discussion d) async {
    try {
      await sb.functions.invoke('moderate-fan-art', body: {'discussion_id': d.id});
      return await get(d.id);
    } catch (_) {
      return d;
    }
  }

  Future<void> delete(String id, {List<String> imageUrls = const []}) => guard(() async {
        await sb.from('discussions').delete().eq('id', id).eq('user_id', requireUid());
        await _removeImages(imageUrls);
      });

  static const maxImages = 4;
  static const maxImageBytes = 5 * 1024 * 1024;

  /// Uploads one image for a post into the reader's own Storage folder.
  Future<String> uploadPostImage(Uint8List bytes, String extension) => guard(() async {
        final uid = requireUid();
        var ext = extension.toLowerCase();
        if (ext == 'jpg') ext = 'jpeg';
        if (!['jpeg', 'png', 'webp', 'gif'].contains(ext)) {
          throw const AppException('Please choose a JPEG, PNG, WebP or GIF image.');
        }
        if (bytes.lengthInBytes > maxImageBytes) {
          throw const AppException('Images must be under 5 MB.');
        }
        final path = '$uid/${DateTime.now().microsecondsSinceEpoch}.$ext';
        await sb.storage.from('post-images').uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(contentType: 'image/$ext'),
            );
        return sb.storage.from('post-images').getPublicUrl(path);
      });

  /// Best-effort cleanup of images that are no longer attached to a post.
  Future<void> discardImages(List<String> urls) => _removeImages(urls);

  Future<void> _removeImages(List<String> urls) async {
    final uid = currentUid;
    if (uid == null || urls.isEmpty) return;
    // Post images, and approved fan art copies (the fan-art bucket).
    for (final bucket in const ['post-images', 'fan-art']) {
      final marker = '/$bucket/';
      final paths = [
        for (final u in urls)
          if (u.contains(marker)) Uri.decodeComponent(u.substring(u.indexOf(marker) + marker.length).split('?').first),
      ].where((p) => p.startsWith('$uid/')).toList();
      if (paths.isEmpty) continue;
      try {
        await sb.storage.from(bucket).remove(paths);
      } catch (_) {
        // Orphaned files are harmless; never fail the user's action over them.
      }
    }
  }

  Future<void> like(String id) => guard(() async {
        try {
          await sb.from('discussion_likes').insert({'user_id': requireUid(), 'discussion_id': id});
        } on PostgrestException catch (e) {
          if (e.code != '23505') rethrow;
        }
      });

  Future<void> unlike(String id) =>
      guard(() => sb.from('discussion_likes').delete().eq('user_id', requireUid()).eq('discussion_id', id));

  // Replies ------------------------------------------------------------------

  Future<List<Reply>> replies(String discussionId) => guard(() async {
        final rows = await sb
            .from('discussion_replies')
            .select(Reply.select)
            .eq('discussion_id', discussionId)
            .order('created_at', ascending: true) // postgrest-dart defaults to descending
            .limit(500);
        final replies = rows.map(Reply.fromJson).toList();
        final uid = currentUid;
        if (uid == null || replies.isEmpty) return replies;
        final liked = await sb
            .from('reply_likes')
            .select('reply_id')
            .eq('user_id', uid)
            .inFilter('reply_id', replies.map((r) => r.id).toList());
        final set = {for (final r in liked) r['reply_id'] as String};
        return [for (final r in replies) r.copyWith(likedByMe: set.contains(r.id))];
      });

  Future<Reply> addReply(String discussionId, String body, {String? parentReplyId}) => guard(() async {
        final row = await sb
            .from('discussion_replies')
            .insert({
              'discussion_id': discussionId,
              'user_id': requireUid(),
              'body': body.trim(),
              'parent_reply_id': parentReplyId,
            })
            .select(Reply.select)
            .single();
        return Reply.fromJson(row);
      });

  Future<Reply> updateReply(String id, String body) => guard(() async {
        final row = await sb
            .from('discussion_replies')
            .update({'body': body.trim()})
            .eq('id', id)
            .eq('user_id', requireUid())
            .select(Reply.select)
            .single();
        return Reply.fromJson(row);
      });

  Future<void> deleteReply(String id) =>
      guard(() => sb.from('discussion_replies').delete().eq('id', id).eq('user_id', requireUid()));

  Future<void> likeReply(String id) => guard(() async {
        try {
          await sb.from('reply_likes').insert({'user_id': requireUid(), 'reply_id': id});
        } on PostgrestException catch (e) {
          if (e.code != '23505') rethrow;
        }
      });

  Future<void> unlikeReply(String id) =>
      guard(() => sb.from('reply_likes').delete().eq('user_id', requireUid()).eq('reply_id', id));

  Future<List<Discussion>> _withLikes(List<Discussion> items) async {
    final uid = currentUid;
    if (uid == null || items.isEmpty) return items;
    final rows = await sb
        .from('discussion_likes')
        .select('discussion_id')
        .eq('user_id', uid)
        .inFilter('discussion_id', items.map((d) => d.id).toList());
    final liked = {for (final r in rows) r['discussion_id'] as String};
    return [for (final d in items) d.copyWith(likedByMe: liked.contains(d.id))];
  }
}

class NotificationRepository {
  Future<List<AppNotification>> list({int page = 0}) => guard(() async {
        final rows = await sb
            .from('notifications')
            .select(AppNotification.select)
            .eq('recipient_id', requireUid())
            .order('created_at', ascending: false)
            .range(page * 30, page * 30 + 29);
        return rows.map(AppNotification.fromJson).toList();
      });

  Future<int> unreadCount() => guard(() async {
        final uid = currentUid;
        if (uid == null) return 0;
        return await sb.from('notifications').count(CountOption.exact).eq('recipient_id', uid).isFilter('read_at', null);
      });

  Future<void> markRead(String id) => guard(() => sb
      .from('notifications')
      .update({'read_at': DateTime.now().toUtc().toIso8601String()})
      .eq('id', id)
      .eq('recipient_id', requireUid()));

  Future<void> markAllRead() => guard(() => sb
      .from('notifications')
      .update({'read_at': DateTime.now().toUtc().toIso8601String()})
      .eq('recipient_id', requireUid())
      .isFilter('read_at', null));

  Future<void> clearAll() => guard(() => sb.from('notifications').delete().eq('recipient_id', requireUid()));

  /// Fires whenever a new notification is inserted for the current user.
  RealtimeChannel subscribe(void Function() onInsert) {
    final uid = requireUid();
    return sb
        .channel('notifications:$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'recipient_id', value: uid),
          callback: (_) => onInsert(),
        )
        .subscribe();
  }
}

enum ReportReason {
  spam('Spam or advertising'),
  harassment('Harassment or hate'),
  spoilers('Unmarked spoilers'),
  inappropriate('Inappropriate content'),
  offTopic('Off-topic'),
  other('Something else');

  const ReportReason(this.label);
  final String label;

  String get db => this == offTopic ? 'off_topic' : name;
}

enum ReportTarget { review, discussion, reply, profile, message }

class ReportRepository {
  Future<void> report(ReportTarget target, String id, ReportReason reason, {String? details}) => guard(() async {
        await sb.from('reports').insert({
          'reporter_id': requireUid(),
          'entity_type': target.name,
          'entity_id': id,
          'reason': reason.db,
          if (details != null && details.trim().isNotEmpty) 'details': details.trim(),
        });
      });
}
