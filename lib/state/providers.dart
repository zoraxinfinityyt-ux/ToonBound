import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/backend.dart';
import '../core/env.dart';
import '../core/errors.dart';
import '../data/anilist/anilist_service.dart';
import '../data/anilist/manga_query.dart';
import '../data/models/manga.dart';
import '../data/models/social.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/community_repository.dart';
import '../data/repositories/library_repository.dart';
import '../data/repositories/profile_repository.dart';
import 'paged.dart';

// -----------------------------------------------------------------------------
// Services & repositories
// -----------------------------------------------------------------------------

final prefsProvider = FutureProvider<SharedPreferences>((ref) => SharedPreferences.getInstance());
final anilistProvider = Provider((ref) => AniListService());
final mangaCacheRepoProvider = Provider((ref) => MangaCacheRepository());
final authRepoProvider = Provider((ref) => AuthRepository());
final profileRepoProvider = Provider((ref) => ProfileRepository());
final libraryRepoProvider = Provider((ref) => LibraryRepository(ref.watch(mangaCacheRepoProvider)));
final ratingRepoProvider = Provider((ref) => RatingRepository(ref.watch(mangaCacheRepoProvider)));
final reviewRepoProvider = Provider((ref) => ReviewRepository(ref.watch(mangaCacheRepoProvider)));
final discussionRepoProvider = Provider((ref) => DiscussionRepository(ref.watch(mangaCacheRepoProvider)));
final notificationRepoProvider = Provider((ref) => NotificationRepository());
final reportRepoProvider = Provider((ref) => ReportRepository());

// -----------------------------------------------------------------------------
// Theme
// -----------------------------------------------------------------------------

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _key = 'mv.theme';

  @override
  ThemeMode build() {
    ref.watch(prefsProvider.future).then((p) {
      final v = p.getString(_key);
      if (v == 'light') state = ThemeMode.light;
      if (v == 'system') state = ThemeMode.system;
    });
    return ThemeMode.dark;
  }

  Future<void> set(ThemeMode mode) async {
    state = mode;
    final p = await ref.read(prefsProvider.future);
    await p.setString(_key, mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

/// Whether the first-run welcome screen was shown. Seeded from prefs in main().
class WelcomeSeen extends Notifier<bool> {
  WelcomeSeen([this.initial = false]);
  final bool initial;

  @override
  bool build() => initial;

  Future<void> markSeen() async {
    state = true;
    (await ref.read(prefsProvider.future)).setBool('mv.welcomeSeen', true);
  }
}

final welcomeSeenProvider = NotifierProvider<WelcomeSeen, bool>(WelcomeSeen.new);

// -----------------------------------------------------------------------------
// Session
// -----------------------------------------------------------------------------

enum SessionPhase { loading, guest, signedIn }

class SessionState {
  const SessionState({required this.phase, this.user, this.profile, this.recovering = false, this.profileError});
  final SessionPhase phase;
  final User? user;
  final Profile? profile;

  /// True after the user opened a password-reset link.
  final bool recovering;
  final AppException? profileError;

  bool get signedIn => phase == SessionPhase.signedIn && user != null;
  String? get uid => user?.id;
  bool get needsOnboarding => signedIn && profile != null && !profile!.onboarded;
}

class SessionNotifier extends Notifier<SessionState> {
  StreamSubscription<AuthState>? _sub;

  @override
  SessionState build() {
    if (!Env.hasBackend) return const SessionState(phase: SessionPhase.guest);
    _sub = sb.auth.onAuthStateChange.listen(_onAuth, onError: (Object e) => debugPrint('auth stream: $e'));
    ref.onDispose(() => _sub?.cancel());
    final user = sb.auth.currentUser;
    if (user == null) return const SessionState(phase: SessionPhase.guest);
    Future.microtask(() => _loadProfile(user));
    return SessionState(phase: SessionPhase.loading, user: user);
  }

  void _onAuth(AuthState s) {
    switch (s.event) {
      case AuthChangeEvent.signedOut:
        state = const SessionState(phase: SessionPhase.guest);
      case AuthChangeEvent.passwordRecovery:
        state = SessionState(phase: SessionPhase.signedIn, user: s.session?.user, profile: state.profile, recovering: true);
        if (s.session?.user != null) _loadProfile(s.session!.user, keepRecovering: true);
      case AuthChangeEvent.signedIn || AuthChangeEvent.initialSession || AuthChangeEvent.userUpdated:
        final user = s.session?.user;
        if (user == null) return;
        if (state.uid == user.id && state.profile != null) {
          state = SessionState(phase: SessionPhase.signedIn, user: user, profile: state.profile, recovering: state.recovering);
          return;
        }
        _loadProfile(user);
      default:
        break;
    }
  }

  Future<void> _loadProfile(User user, {bool keepRecovering = false}) async {
    final recovering = keepRecovering || state.recovering;
    try {
      // The profile row is created by a DB trigger; retry briefly right after sign-up.
      Profile? p;
      for (var i = 0; i < 3 && p == null; i++) {
        try {
          p = await ref.read(profileRepoProvider).byId(user.id);
        } on AppException catch (e) {
          if (i == 2 || e.isOffline) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 600));
        }
      }
      state = SessionState(phase: SessionPhase.signedIn, user: user, profile: p, recovering: recovering);
    } on AppException catch (e) {
      state = SessionState(phase: SessionPhase.signedIn, user: user, profileError: e, recovering: recovering);
    }
  }

  Future<void> reloadProfile() async {
    final u = state.user;
    if (u != null) await _loadProfile(u);
  }

  void setProfile(Profile p) => state = SessionState(
        phase: SessionPhase.signedIn,
        user: state.user,
        profile: p,
        recovering: state.recovering,
      );

  void finishRecovery() => state = SessionState(phase: state.phase, user: state.user, profile: state.profile);
}

final sessionProvider = NotifierProvider<SessionNotifier, SessionState>(SessionNotifier.new);
final uidProvider = Provider<String?>((ref) => ref.watch(sessionProvider.select((s) => s.signedIn ? s.uid : null)));
final myProfileProvider = Provider<Profile?>((ref) => ref.watch(sessionProvider.select((s) => s.profile)));

// -----------------------------------------------------------------------------
// Manga discovery
// -----------------------------------------------------------------------------

final homeFeedProvider = FutureProvider<HomeFeed>((ref) => ref.watch(anilistProvider).homeFeed());

final mangaDetailsProvider = FutureProvider.autoDispose.family<MangaDetails, int>((ref, id) {
  final link = ref.keepAlive();
  final timer = Timer(const Duration(minutes: 5), link.close);
  ref.onDispose(timer.cancel);
  return ref.watch(anilistProvider).details(id);
});

final collectionsProvider =
    FutureProvider<Map<DiscoveryCollection, List<Manga>>>((ref) => ref.watch(anilistProvider).collections());

final mangaByIdsProvider = FutureProvider.autoDispose.family<List<Manga>, String>((ref, csv) {
  final ids = csv.isEmpty ? <int>[] : csv.split(',').map(int.parse).toList();
  return ref.watch(anilistProvider).byIds(ids);
});

final communityTopProvider = FutureProvider.autoDispose((ref) {
  if (!Env.hasBackend) return Future.value(const <({Manga manga, double average, int count})>[]);
  return ref.watch(ratingRepoProvider).communityTop();
});

class MangaSearchArgs {
  const MangaSearchArgs(this.query);
  final MangaQuery query;
  @override
  bool operator ==(Object other) => other is MangaSearchArgs && other.query == query;
  @override
  int get hashCode => query.hashCode;
}

class MangaSearchFeed extends PagedNotifier<Manga> {
  MangaSearchFeed(this.args);
  final MangaSearchArgs args;
  bool _hasNext = true;

  @override
  int get pageSize => 24;

  @override
  Future<List<Manga>> fetch(int page) async {
    final res = await ref.read(anilistProvider).search(args.query, page: page + 1, perPage: pageSize);
    _hasNext = res.hasNext;
    return res.items;
  }

  @override
  bool hasMoreAfter(List<Manga> page) => _hasNext;
}

final mangaSearchProvider =
    NotifierProvider.autoDispose.family<MangaSearchFeed, Paged<Manga>, MangaSearchArgs>(MangaSearchFeed.new);

final staffSearchProvider = FutureProvider.autoDispose.family<List<StaffResult>, String>((ref, q) {
  if (q.trim().length < 2) return Future.value(const <StaffResult>[]);
  return ref.watch(anilistProvider).searchStaff(q.trim());
});

class RecentSearches extends Notifier<List<String>> {
  static const _key = 'mv.recentSearches';

  @override
  List<String> build() {
    ref.watch(prefsProvider.future).then((p) => state = p.getStringList(_key) ?? const []);
    return const [];
  }

  Future<void> add(String q) async {
    final t = q.trim();
    if (t.length < 2) return;
    state = [t, ...state.where((s) => s.toLowerCase() != t.toLowerCase())].take(12).toList();
    (await ref.read(prefsProvider.future)).setStringList(_key, state);
  }

  Future<void> remove(String q) async {
    state = state.where((s) => s != q).toList();
    (await ref.read(prefsProvider.future)).setStringList(_key, state);
  }

  Future<void> clear() async {
    state = const [];
    (await ref.read(prefsProvider.future)).remove(_key);
  }
}

final recentSearchesProvider = NotifierProvider<RecentSearches, List<String>>(RecentSearches.new);

// -----------------------------------------------------------------------------
// Library (current user) — optimistic updates
// -----------------------------------------------------------------------------

class LibraryNotifier extends AsyncNotifier<List<LibraryEntry>> {
  @override
  Future<List<LibraryEntry>> build() async {
    final uid = ref.watch(uidProvider);
    if (uid == null) return const [];
    return ref.read(libraryRepoProvider).forUser(uid);
  }

  List<LibraryEntry> get _items => state.value ?? const [];

  /// Waits for the initial fetch before mutating. Otherwise an in-flight
  /// build (started before the write) would finish later and overwrite the
  /// optimistic state with stale data.
  Future<List<LibraryEntry>> _loaded() async {
    try {
      await future;
    } catch (_) {
      // Load failed: mutate on top of whatever we have.
    }
    return _items;
  }

  Future<void> setStatus(Manga manga, LibraryStatus status) async {
    final before = await _loaded();
    final idx = before.indexWhere((e) => e.manga.id == manga.id);
    final now = DateTime.now();
    final updated = idx >= 0
        ? before[idx].copyWith(status: status)
        : LibraryEntry(manga: manga, status: status, createdAt: now, updatedAt: now);
    state = AsyncData([updated, ...before.where((e) => e.manga.id != manga.id)]);
    try {
      await ref.read(libraryRepoProvider).setStatus(manga, status);
    } catch (e) {
      state = AsyncData(before);
      rethrow;
    }
  }

  Future<void> remove(int mangaId) async {
    final before = await _loaded();
    state = AsyncData(before.where((e) => e.manga.id != mangaId).toList());
    try {
      await ref.read(libraryRepoProvider).remove(mangaId);
    } catch (e) {
      state = AsyncData(before);
      rethrow;
    }
  }

  /// Keep the cached rating on library entries in sync after rating changes.
  void syncRating(int mangaId, int? score) {
    if (state.value == null) return; // still loading: the fetch will include the rating
    state = AsyncData([
      for (final e in _items)
        if (e.manga.id == mangaId) e.copyWith(myRating: score, clearRating: score == null) else e,
    ]);
  }
}

final libraryProvider = AsyncNotifierProvider<LibraryNotifier, List<LibraryEntry>>(LibraryNotifier.new);

final libraryEntryProvider = Provider.family<LibraryEntry?, int>((ref, mangaId) {
  final list = ref.watch(libraryProvider).value;
  if (list == null) return null;
  for (final e in list) {
    if (e.manga.id == mangaId) return e;
  }
  return null;
});

final userLibraryProvider = FutureProvider.autoDispose.family<List<LibraryEntry>, String>(
    (ref, userId) => ref.watch(libraryRepoProvider).forUser(userId));

// -----------------------------------------------------------------------------
// Ratings
// -----------------------------------------------------------------------------

final ratingStatsProvider = FutureProvider.autoDispose.family<RatingStats, int>((ref, mangaId) {
  if (!Env.hasBackend) return Future.value(const RatingStats(average: null, count: 0));
  return ref.watch(ratingRepoProvider).stats(mangaId);
});

class MyRating extends AsyncNotifier<int?> {
  MyRating(this.mangaId);
  final int mangaId;

  @override
  Future<int?> build() {
    final uid = ref.watch(uidProvider);
    if (uid == null) return Future.value(null);
    return ref.read(ratingRepoProvider).mine(mangaId);
  }

  Future<void> set(Manga manga, int score) async {
    final before = state.value;
    state = AsyncData(score);
    try {
      await ref.read(ratingRepoProvider).set(manga, score);
      ref.read(libraryProvider.notifier).syncRating(mangaId, score);
      ref.invalidate(ratingStatsProvider(mangaId));
    } catch (e) {
      state = AsyncData(before);
      rethrow;
    }
  }

  Future<void> remove() async {
    final before = state.value;
    state = const AsyncData(null);
    try {
      await ref.read(ratingRepoProvider).remove(mangaId);
      // RLS keeps the rating if a review exists — re-read the truth.
      final actual = await ref.read(ratingRepoProvider).mine(mangaId);
      state = AsyncData(actual);
      ref.read(libraryProvider.notifier).syncRating(mangaId, actual);
      ref.invalidate(ratingStatsProvider(mangaId));
      if (actual != null) {
        throw const AppException('Your review sets this rating. Edit or delete the review to change it.');
      }
    } catch (e) {
      if (state.value == null) state = AsyncData(before);
      rethrow;
    }
  }
}

final myRatingProvider = AsyncNotifierProvider.autoDispose.family<MyRating, int?, int>(MyRating.new);

// -----------------------------------------------------------------------------
// Likes — one source of truth across every screen
// -----------------------------------------------------------------------------

class LikeState {
  const LikeState(this.liked, this.count);
  final bool liked;
  final int count;
}

enum LikeKind { review, discussion, reply }

class LikeStore extends Notifier<Map<String, LikeState>> {
  @override
  Map<String, LikeState> build() {
    ref.watch(uidProvider); // reset on account switch
    return const {};
  }

  static String key(LikeKind k, String id) => '${k.name}:$id';

  Future<void> toggle(LikeKind kind, String id, LikeState current) async {
    final k = key(kind, id);
    final next = LikeState(!current.liked, (current.count + (current.liked ? -1 : 1)).clamp(0, 1 << 30));
    state = {...state, k: next};
    try {
      final reviews = ref.read(reviewRepoProvider);
      final discussions = ref.read(discussionRepoProvider);
      switch ((kind, next.liked)) {
        case (LikeKind.review, true):
          await reviews.like(id);
        case (LikeKind.review, false):
          await reviews.unlike(id);
        case (LikeKind.discussion, true):
          await discussions.like(id);
        case (LikeKind.discussion, false):
          await discussions.unlike(id);
        case (LikeKind.reply, true):
          await discussions.likeReply(id);
        case (LikeKind.reply, false):
          await discussions.unlikeReply(id);
      }
    } catch (e) {
      state = {...state, k: current};
      rethrow;
    }
  }
}

final likeStoreProvider = NotifierProvider<LikeStore, Map<String, LikeState>>(LikeStore.new);

// -----------------------------------------------------------------------------
// Reviews & discussions feeds
// -----------------------------------------------------------------------------

typedef ReviewFeedArgs = ({int? mangaId, String? userId, ReviewSort sort});

class ReviewsFeed extends PagedNotifier<Review> {
  ReviewsFeed(this.args);
  final ReviewFeedArgs args;

  @override
  Future<List<Review>> fetch(int page) {
    if (!Env.hasBackend) return Future.value(const <Review>[]);
    return ref.read(reviewRepoProvider).list(
          mangaId: args.mangaId,
          userId: args.userId,
          sort: args.sort,
          page: page,
          pageSize: pageSize,
        );
  }
}

final reviewsFeedProvider =
    NotifierProvider.autoDispose.family<ReviewsFeed, Paged<Review>, ReviewFeedArgs>(ReviewsFeed.new);

final myReviewProvider = FutureProvider.autoDispose.family<Review?, int>((ref, mangaId) {
  final uid = ref.watch(uidProvider);
  if (uid == null) return Future.value(null);
  return ref.watch(reviewRepoProvider).mineFor(mangaId);
});

final reviewProvider =
    FutureProvider.autoDispose.family<Review, String>((ref, id) => ref.watch(reviewRepoProvider).get(id));

typedef DiscussionFeedArgs = ({
  DiscussionSort sort,
  DiscussionCategory? category,
  int? mangaId,
  String? userId,
  String? search,
});

class DiscussionsFeed extends PagedNotifier<Discussion> {
  DiscussionsFeed(this.args);
  final DiscussionFeedArgs args;

  @override
  Future<List<Discussion>> fetch(int page) {
    if (!Env.hasBackend) return Future.value(const <Discussion>[]);
    return ref.read(discussionRepoProvider).list(
          sort: args.sort,
          category: args.category,
          mangaId: args.mangaId,
          userId: args.userId,
          search: args.search,
          page: page,
          pageSize: pageSize,
        );
  }
}

final discussionsFeedProvider =
    NotifierProvider.autoDispose.family<DiscussionsFeed, Paged<Discussion>, DiscussionFeedArgs>(DiscussionsFeed.new);

final discussionProvider =
    FutureProvider.autoDispose.family<Discussion, String>((ref, id) => ref.watch(discussionRepoProvider).get(id));

class RepliesNotifier extends AsyncNotifier<List<Reply>> {
  RepliesNotifier(this.discussionId);
  final String discussionId;

  @override
  Future<List<Reply>> build() => ref.read(discussionRepoProvider).replies(discussionId);

  Future<void> add(String body, {String? parentId}) async {
    final r = await ref.read(discussionRepoProvider).addReply(discussionId, body, parentReplyId: parentId);
    state = AsyncData([...?state.value, r]);
  }

  Future<void> edit(String id, String body) async {
    final r = await ref.read(discussionRepoProvider).updateReply(id, body);
    state = AsyncData([for (final x in state.value ?? const <Reply>[]) x.id == id ? r.copyWith(likedByMe: x.likedByMe) : x]);
  }

  Future<void> delete(String id) async {
    await ref.read(discussionRepoProvider).deleteReply(id);
    state = AsyncData((state.value ?? const <Reply>[]).where((x) => x.id != id).toList());
  }
}

final repliesProvider =
    AsyncNotifierProvider.autoDispose.family<RepliesNotifier, List<Reply>, String>(RepliesNotifier.new);

// Home: lightweight community snapshot.
final recentReviewsProvider = FutureProvider.autoDispose<List<Review>>((ref) {
  if (!Env.hasBackend) return Future.value(const <Review>[]);
  return ref.watch(reviewRepoProvider).list(sort: ReviewSort.recent, pageSize: 8);
});

final hotDiscussionsProvider = FutureProvider.autoDispose<List<Discussion>>((ref) {
  if (!Env.hasBackend) return Future.value(const <Discussion>[]);
  return ref.watch(discussionRepoProvider).list(sort: DiscussionSort.trending, pageSize: 6);
});

// -----------------------------------------------------------------------------
// Profiles & social
// -----------------------------------------------------------------------------

final profileByUsernameProvider = FutureProvider.autoDispose.family<Profile, String>(
    (ref, username) => ref.watch(profileRepoProvider).byUsername(username));

final profileStatsProvider =
    FutureProvider.autoDispose.family<ProfileStats, String>((ref, id) => ref.watch(profileRepoProvider).stats(id));

class FollowNotifier extends AsyncNotifier<bool> {
  FollowNotifier(this.targetId);
  final String targetId;

  @override
  Future<bool> build() {
    ref.watch(uidProvider);
    return ref.read(profileRepoProvider).isFollowing(targetId);
  }

  Future<void> toggle() async {
    final was = state.value ?? false;
    state = AsyncData(!was);
    try {
      if (was) {
        await ref.read(profileRepoProvider).unfollow(targetId);
      } else {
        await ref.read(profileRepoProvider).follow(targetId);
      }
      ref.invalidate(profileStatsProvider(targetId));
    } catch (e) {
      state = AsyncData(was);
      rethrow;
    }
  }
}

final followProvider = AsyncNotifierProvider.autoDispose.family<FollowNotifier, bool, String>(FollowNotifier.new);

/// IDs of readers the current user has blocked.
class BlockedUsers extends AsyncNotifier<List<Profile>> {
  @override
  Future<List<Profile>> build() {
    final uid = ref.watch(uidProvider);
    if (uid == null) return Future.value(const []);
    return ref.read(profileRepoProvider).blockedProfiles();
  }

  bool isBlocked(String userId) => (state.value ?? const []).any((p) => p.id == userId);

  Future<void> block(Profile p) async {
    await ref.read(profileRepoProvider).block(p.id);
    state = AsyncData([p, ...?state.value?.where((x) => x.id != p.id)]);
    _refreshContent(p.id);
  }

  Future<void> unblock(String userId) async {
    await ref.read(profileRepoProvider).unblock(userId);
    state = AsyncData((state.value ?? const <Profile>[]).where((x) => x.id != userId).toList());
    _refreshContent(userId);
  }

  /// Feeds are filtered server-side (RLS), so re-fetch anything that may
  /// include or exclude this person's posts.
  void _refreshContent(String userId) {
    ref.invalidate(reviewsFeedProvider);
    ref.invalidate(discussionsFeedProvider);
    ref.invalidate(recentReviewsProvider);
    ref.invalidate(hotDiscussionsProvider);
    ref.invalidate(discussionProvider);
    ref.invalidate(repliesProvider);
    ref.invalidate(reviewProvider);
    ref.invalidate(followProvider(userId));
    ref.invalidate(profileStatsProvider(userId));
    final me = ref.read(uidProvider);
    if (me != null) ref.invalidate(profileStatsProvider(me));
  }
}

final blockedUsersProvider = AsyncNotifierProvider<BlockedUsers, List<Profile>>(BlockedUsers.new);

final isBlockedProvider = Provider.family<bool, String>(
    (ref, userId) => (ref.watch(blockedUsersProvider).value ?? const []).any((p) => p.id == userId));

final followListProvider =FutureProvider.autoDispose.family<List<Profile>, ({String userId, bool followers})>(
    (ref, a) => ref.watch(profileRepoProvider).followList(a.userId, followers: a.followers));

// -----------------------------------------------------------------------------
// Notifications
// -----------------------------------------------------------------------------

class UnreadCount extends Notifier<int> {
  RealtimeChannel? _channel;

  @override
  int build() {
    final uid = ref.watch(uidProvider);
    ref.onDispose(() {
      final c = _channel;
      if (c != null) sb.removeChannel(c);
      _channel = null;
    });
    if (uid == null) return 0;
    Future.microtask(refresh);
    try {
      _channel = ref.read(notificationRepoProvider).subscribe(() {
        refresh();
        ref.invalidate(notificationsProvider);
      });
    } catch (e) {
      debugPrint('realtime unavailable: $e');
    }
    return 0;
  }

  Future<void> refresh() async {
    try {
      final n = await ref.read(notificationRepoProvider).unreadCount();
      if (ref.mounted) state = n;
    } catch (_) {}
  }

  void set(int n) => state = n;
}

final unreadCountProvider = NotifierProvider<UnreadCount, int>(UnreadCount.new);

class NotificationsNotifier extends AsyncNotifier<List<AppNotification>> {
  @override
  Future<List<AppNotification>> build() {
    final uid = ref.watch(uidProvider);
    if (uid == null) return Future.value(const []);
    return ref.read(notificationRepoProvider).list();
  }

  Future<void> markRead(String id) async {
    final items = state.value ?? const <AppNotification>[];
    state = AsyncData([
      for (final n in items)
        if (n.id == id && !n.isRead)
          AppNotification(
            id: n.id,
            type: n.type,
            actor: n.actor,
            entityId: n.entityId,
            mangaId: n.mangaId,
            preview: n.preview,
            readAt: DateTime.now(),
            createdAt: n.createdAt,
          )
        else
          n,
    ]);
    await ref.read(notificationRepoProvider).markRead(id);
    await ref.read(unreadCountProvider.notifier).refresh();
  }

  Future<void> markAllRead() async {
    await ref.read(notificationRepoProvider).markAllRead();
    ref.read(unreadCountProvider.notifier).set(0);
    ref.invalidateSelf();
  }

  Future<void> clearAll() async {
    await ref.read(notificationRepoProvider).clearAll();
    ref.read(unreadCountProvider.notifier).set(0);
    state = const AsyncData([]);
  }
}

final notificationsProvider =
    AsyncNotifierProvider<NotificationsNotifier, List<AppNotification>>(NotificationsNotifier.new);
