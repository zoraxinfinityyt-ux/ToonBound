import 'package:flutter/material.dart';

import '../../core/l10n.dart';

import '../../core/theme/tokens.dart';
import 'manga.dart';

const kProfileColumns =
    'id, username, display_name, bio, avatar_url, favorite_genres, favorite_manga, '
    'preferred_formats, onboarded, library_public, role, created_at';
const kAuthorColumns = 'id, username, display_name, avatar_url';

class Profile {
  const Profile({
    required this.id,
    required this.username,
    this.displayName,
    this.bio,
    this.avatarUrl,
    this.favoriteGenres = const [],
    this.favoriteManga = const [],
    this.preferredFormats = const [],
    this.onboarded = false,
    this.libraryPublic = true,
    this.role = 'user',
    this.createdAt,
  });

  final String id;
  final String username;
  final String? displayName;
  final String? bio;
  final String? avatarUrl;
  final List<String> favoriteGenres;
  final List<int> favoriteManga;
  final List<String> preferredFormats;
  final bool onboarded;
  final bool libraryPublic;
  final String role;
  final DateTime? createdAt;

  String get name => (displayName?.trim().isNotEmpty ?? false) ? displayName!.trim() : username;
  String get initials {
    final n = name.trim();
    if (n.isEmpty) return '?';
    final parts = n.split(RegExp(r'\s+'));
    if (parts.length > 1) return (parts[0][0] + parts[1][0]).toUpperCase();
    return n.substring(0, n.length >= 2 ? 2 : 1).toUpperCase();
  }

  bool get isModerator => role == 'moderator' || role == 'admin';

  Profile copyWithAvatar(String? url) => Profile(
        id: id,
        username: username,
        displayName: displayName,
        bio: bio,
        avatarUrl: url,
        favoriteGenres: favoriteGenres,
        favoriteManga: favoriteManga,
        preferredFormats: preferredFormats,
        onboarded: onboarded,
        libraryPublic: libraryPublic,
        role: role,
        createdAt: createdAt,
      );

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'] as String,
        username: j['username'] as String,
        displayName: j['display_name'] as String?,
        bio: j['bio'] as String?,
        avatarUrl: j['avatar_url'] as String?,
        favoriteGenres: ((j['favorite_genres'] as List?) ?? const []).cast<String>(),
        favoriteManga: ((j['favorite_manga'] as List?) ?? const []).cast<int>(),
        preferredFormats: ((j['preferred_formats'] as List?) ?? const []).cast<String>(),
        onboarded: (j['onboarded'] ?? false) as bool,
        libraryPublic: (j['library_public'] ?? true) as bool,
        role: (j['role'] ?? 'user') as String,
        createdAt: j['created_at'] == null ? null : DateTime.parse(j['created_at'] as String),
      );
}

enum LibraryStatus {
  reading('reading', Icons.auto_stories_outlined),
  wantToRead('want_to_read', Icons.bookmark_outline),
  completed('completed', Icons.task_alt),
  dropped('dropped', Icons.do_not_disturb_on_outlined);

  const LibraryStatus(this.db, this.icon);
  final String db;
  final IconData icon;

  String get label => switch (this) {
        reading => tr.statusReading,
        wantToRead => tr.statusWantToRead,
        completed => tr.statusCompleted,
        dropped => tr.statusDropped,
      };

  /// The same status worded for anime (Watching, Want to Watch) or manga.
  String labelFor(MediaKind kind) => kind == MediaKind.manga
      ? label
      : switch (this) {
          reading => tr.statusWatching,
          wantToRead => tr.statusWantToWatch,
          completed => tr.statusCompletedWatching,
          dropped => tr.statusDropped,
        };

  IconData iconFor(MediaKind kind) =>
      kind == MediaKind.anime && this == reading ? Icons.live_tv_outlined : icon;

  static LibraryStatus fromDb(String v) => values.firstWhere((s) => s.db == v, orElse: () => wantToRead);

  Color color(MvColors c) => switch (this) {
        reading => c.reading,
        wantToRead => c.wantToRead,
        completed => c.completed,
        dropped => c.dropped,
      };
}

class LibraryEntry {
  const LibraryEntry({
    required this.manga,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.myRating,
    this.progressChapters,
    this.progressVolumes,
    this.completedAt,
    this.seenStatus,
    this.seenChapters,
    this.seenVolumes,
  });

  final Manga manga;
  final LibraryStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int? myRating;

  /// Chapters / volumes the reader has got through (tracking only).
  final int? progressChapters;
  final int? progressVolumes;
  final DateTime? completedAt;

  /// Manga metadata as of the reader's last look, used to detect updates.
  final String? seenStatus;
  final int? seenChapters;
  final int? seenVolumes;

  String get statusLabel => status.labelFor(manga.kind);
  IconData get statusIcon => status.iconFor(manga.kind);

  /// 0..1 when the total chapter (or episode) count is known.
  double? get progressFraction {
    final total = manga.progressTotal;
    final done = progressChapters;
    if (total == null || total <= 0 || done == null) return null;
    return (done / total).clamp(0.0, 1.0);
  }

  String? get progressLabel {
    final ch = progressChapters;
    if (ch == null || ch == 0) return null;
    final total = manga.progressTotal;
    final unit = manga.isAnime ? 'Ep.' : 'Ch.';
    return total != null ? '$unit $ch / $total' : '$unit $ch';
  }

  static const select = 'status, created_at, updated_at, progress_chapters, progress_volumes, completed_at, '
      'seen_status, seen_chapters, seen_volumes, manga:manga_cache(*)';

  factory LibraryEntry.fromJson(Map<String, dynamic> r, {int? myRating}) => LibraryEntry(
        manga: Manga.fromCache(r['manga'] as Map<String, dynamic>),
        status: LibraryStatus.fromDb(r['status'] as String),
        createdAt: DateTime.parse(r['created_at'] as String),
        updatedAt: DateTime.parse(r['updated_at'] as String),
        myRating: myRating,
        progressChapters: r['progress_chapters'] as int?,
        progressVolumes: r['progress_volumes'] as int?,
        completedAt: r['completed_at'] == null ? null : DateTime.parse(r['completed_at'] as String),
        seenStatus: r['seen_status'] as String?,
        seenChapters: r['seen_chapters'] as int?,
        seenVolumes: r['seen_volumes'] as int?,
      );

  /// Same shape as [LibraryEntry.fromJson] reads, for the on-device cache.
  Map<String, dynamic> toJson() => {
        'status': status.db,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
        'progress_chapters': progressChapters,
        'progress_volumes': progressVolumes,
        'completed_at': completedAt?.toIso8601String(),
        'seen_status': seenStatus,
        'seen_chapters': seenChapters,
        'seen_volumes': seenVolumes,
        'my_rating': myRating,
        'manga': manga.toCacheRow(),
      };

  LibraryEntry copyWith({
    LibraryStatus? status,
    int? myRating,
    bool clearRating = false,
    Manga? manga,
    int? progressChapters,
    int? progressVolumes,
    String? seenStatus,
    int? seenChapters,
    int? seenVolumes,
  }) {
    final newStatus = status ?? this.status;
    return LibraryEntry(
      manga: manga ?? this.manga,
      status: newStatus,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
      myRating: clearRating ? null : (myRating ?? this.myRating),
      progressChapters: progressChapters ?? this.progressChapters,
      progressVolumes: progressVolumes ?? this.progressVolumes,
      completedAt: newStatus == LibraryStatus.completed ? (completedAt ?? DateTime.now()) : null,
      seenStatus: seenStatus ?? this.seenStatus,
      seenChapters: seenChapters ?? this.seenChapters,
      seenVolumes: seenVolumes ?? this.seenVolumes,
    );
  }
}

/// A change AniList reports for a manga on the reader's shelf since they last looked.
class LibraryUpdate {
  const LibraryUpdate({required this.entry, required this.fresh, required this.changes});
  final LibraryEntry entry;
  final Manga fresh;
  final List<String> changes;
}

class Review {
  const Review({
    required this.id,
    required this.userId,
    required this.mangaId,
    required this.rating,
    required this.title,
    required this.body,
    required this.spoiler,
    required this.likeCount,
    required this.createdAt,
    required this.updatedAt,
    this.author,
    this.manga,
    this.likedByMe = false,
  });

  final String id;
  final String userId;
  final int mangaId;
  final int rating;
  final String title;
  final String body;
  final bool spoiler;
  final int likeCount;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Profile? author;
  final Manga? manga;
  final bool likedByMe;

  bool get edited => updatedAt.difference(createdAt).inMinutes > 1;

  static const select = '*, author:profiles!reviews_user_id_fkey($kAuthorColumns), manga:manga_cache(*)';

  factory Review.fromJson(Map<String, dynamic> j) => Review(
        id: j['id'] as String,
        userId: j['user_id'] as String,
        mangaId: j['manga_id'] as int,
        rating: j['rating'] as int,
        title: j['title'] as String,
        body: j['body'] as String,
        spoiler: j['spoiler'] as bool,
        likeCount: j['like_count'] as int,
        createdAt: DateTime.parse(j['created_at'] as String),
        updatedAt: DateTime.parse(j['updated_at'] as String),
        author: j['author'] == null ? null : Profile.fromJson(j['author'] as Map<String, dynamic>),
        manga: j['manga'] == null ? null : Manga.fromCache(j['manga'] as Map<String, dynamic>),
      );

  Review copyWith({bool? likedByMe, int? likeCount}) => Review(
        id: id,
        userId: userId,
        mangaId: mangaId,
        rating: rating,
        title: title,
        body: body,
        spoiler: spoiler,
        likeCount: likeCount ?? this.likeCount,
        createdAt: createdAt,
        updatedAt: updatedAt,
        author: author,
        manga: manga,
        likedByMe: likedByMe ?? this.likedByMe,
      );
}

enum DiscussionCategory {
  general('general', 'General', Icons.forum_outlined),
  recommendations('recommendations', 'Recommendations', Icons.recommend_outlined),
  theories('theories', 'Theories', Icons.psychology_alt_outlined),
  characters('characters', 'Characters', Icons.person_search_outlined),
  mangaSpecific('manga_specific', 'Manga Talk', Icons.menu_book_outlined),
  reviewsOpinions('reviews_opinions', 'Opinions', Icons.rate_review_outlined),
  newDiscoveries('new_discoveries', 'New Finds', Icons.explore_outlined),
  fanArt('fan_art', 'Fan Art', Icons.palette_outlined);

  const DiscussionCategory(this.db, this.label, this.icon);
  final String db;
  final String label;
  final IconData icon;

  static DiscussionCategory fromDb(String v) => values.firstWhere((c) => c.db == v, orElse: () => general);
}

class Discussion {
  const Discussion({
    required this.id,
    required this.userId,
    required this.category,
    required this.title,
    required this.body,
    required this.tags,
    required this.spoiler,
    required this.likeCount,
    required this.replyCount,
    required this.createdAt,
    required this.updatedAt,
    this.mangaId,
    this.author,
    this.manga,
    this.likedByMe = false,
    this.imageUrls = const [],
    this.artStatus,
    this.artCredit,
  });

  final String id;
  final String userId;
  final int? mangaId;
  final DiscussionCategory category;
  final String title;
  final String body;
  final List<String> tags;
  final bool spoiler;
  final int likeCount;
  final int replyCount;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Profile? author;
  final Manga? manga;
  final bool likedByMe;
  final List<String> imageUrls;

  /// Fan art only: checking / approved / blocked / review (see migration 0017).
  final String? artStatus;

  /// Fan art only: the artist to credit; null means the poster made it.
  final String? artCredit;

  bool get isFanArt => category == DiscussionCategory.fanArt;

  /// Short label for fan art that isn't public yet.
  String? get artStatusLabel => switch (artStatus) {
        'checking' => 'Checking…',
        'review' => 'In review',
        'blocked' => 'Removed',
        _ => null,
      };

  bool get edited => updatedAt.difference(createdAt).inMinutes > 1;

  static const select = '*, author:profiles!discussions_user_id_fkey($kAuthorColumns), manga:manga_cache(*)';

  factory Discussion.fromJson(Map<String, dynamic> j) => Discussion(
        id: j['id'] as String,
        userId: j['user_id'] as String,
        mangaId: j['manga_id'] as int?,
        category: DiscussionCategory.fromDb(j['category'] as String),
        title: j['title'] as String,
        body: j['body'] as String,
        tags: ((j['tags'] as List?) ?? const []).cast<String>(),
        spoiler: j['spoiler'] as bool,
        likeCount: j['like_count'] as int,
        replyCount: j['reply_count'] as int,
        createdAt: DateTime.parse(j['created_at'] as String),
        updatedAt: DateTime.parse(j['updated_at'] as String),
        author: j['author'] == null ? null : Profile.fromJson(j['author'] as Map<String, dynamic>),
        manga: j['manga'] == null ? null : Manga.fromCache(j['manga'] as Map<String, dynamic>),
        imageUrls: ((j['image_urls'] as List?) ?? const []).cast<String>(),
        artStatus: j['art_status'] as String?,
        artCredit: j['art_credit'] as String?,
      );

  Discussion copyWith({bool? likedByMe, int? likeCount, int? replyCount}) => Discussion(
        id: id,
        userId: userId,
        mangaId: mangaId,
        category: category,
        title: title,
        body: body,
        tags: tags,
        spoiler: spoiler,
        likeCount: likeCount ?? this.likeCount,
        replyCount: replyCount ?? this.replyCount,
        createdAt: createdAt,
        updatedAt: updatedAt,
        author: author,
        manga: manga,
        likedByMe: likedByMe ?? this.likedByMe,
        artStatus: artStatus,
        artCredit: artCredit,
        imageUrls: imageUrls,
      );
}

class Reply {
  const Reply({
    required this.id,
    required this.discussionId,
    required this.userId,
    required this.body,
    required this.likeCount,
    required this.createdAt,
    required this.updatedAt,
    this.parentReplyId,
    this.author,
    this.likedByMe = false,
  });

  final String id;
  final String discussionId;
  final String userId;
  final String? parentReplyId;
  final String body;
  final int likeCount;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Profile? author;
  final bool likedByMe;

  static const select = '*, author:profiles!discussion_replies_user_id_fkey($kAuthorColumns)';

  factory Reply.fromJson(Map<String, dynamic> j) => Reply(
        id: j['id'] as String,
        discussionId: j['discussion_id'] as String,
        userId: j['user_id'] as String,
        parentReplyId: j['parent_reply_id'] as String?,
        body: j['body'] as String,
        likeCount: j['like_count'] as int,
        createdAt: DateTime.parse(j['created_at'] as String),
        updatedAt: DateTime.parse(j['updated_at'] as String),
        author: j['author'] == null ? null : Profile.fromJson(j['author'] as Map<String, dynamic>),
      );

  Reply copyWith({bool? likedByMe, int? likeCount}) => Reply(
        id: id,
        discussionId: discussionId,
        userId: userId,
        parentReplyId: parentReplyId,
        body: body,
        likeCount: likeCount ?? this.likeCount,
        createdAt: createdAt,
        updatedAt: updatedAt,
        author: author,
        likedByMe: likedByMe ?? this.likedByMe,
      );
}

enum NotificationType { reviewLike, discussionLike, discussionReply, replyReply, replyLike, follow, mention }

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.createdAt,
    this.actor,
    this.entityId,
    this.mangaId,
    this.preview,
    this.readAt,
  });

  final String id;
  final NotificationType type;
  final Profile? actor;
  final String? entityId;
  final int? mangaId;
  final String? preview;
  final DateTime? readAt;
  final DateTime createdAt;

  bool get isRead => readAt != null;

  static const select = '*, actor:profiles!notifications_actor_id_fkey($kAuthorColumns)';

  static NotificationType _type(String v) => switch (v) {
        'review_like' => NotificationType.reviewLike,
        'discussion_like' => NotificationType.discussionLike,
        'discussion_reply' => NotificationType.discussionReply,
        'reply_reply' => NotificationType.replyReply,
        'reply_like' => NotificationType.replyLike,
        'mention' => NotificationType.mention,
        _ => NotificationType.follow,
      };

  String get verb => switch (type) {
        NotificationType.reviewLike => 'liked your review',
        NotificationType.discussionLike => 'liked your discussion',
        NotificationType.discussionReply => 'replied to your discussion',
        NotificationType.replyReply => 'responded to your comment',
        NotificationType.replyLike => 'liked your comment',
        NotificationType.follow => 'started following you',
        NotificationType.mention => 'mentioned you',
      };

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'] as String,
        type: _type(j['type'] as String),
        actor: j['actor'] == null ? null : Profile.fromJson(j['actor'] as Map<String, dynamic>),
        entityId: j['entity_id'] as String?,
        mangaId: j['manga_id'] as int?,
        preview: j['preview'] as String?,
        readAt: j['read_at'] == null ? null : DateTime.parse(j['read_at'] as String),
        createdAt: DateTime.parse(j['created_at'] as String),
      );
}

class ProfileStats {
  const ProfileStats({
    required this.byStatus,
    required this.reviews,
    required this.discussions,
    required this.followers,
    required this.following,
  });

  final Map<LibraryStatus, int> byStatus;
  final int reviews;
  final int discussions;
  final int followers;
  final int following;

  int get total => byStatus.values.fold(0, (a, b) => a + b);
}
