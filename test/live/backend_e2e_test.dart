// End-to-end test of ToonBound's data layer against a REAL Supabase project.
//
// Not part of the default suite. Run with:
//   flutter test test/live --dart-define-from-file=test/live/live.local.json
// where live.local.json (git-ignored) holds SUPABASE_URL, SUPABASE_ANON_KEY and
// two pre-confirmed test accounts (MV_TEST_EMAIL_1/2, MV_TEST_PASSWORD_1/2).
@Tags(['live'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toonbound/core/env.dart';
import 'package:toonbound/core/errors.dart';
import 'package:toonbound/data/badges.dart';
import 'package:toonbound/data/models/manga.dart';
import 'package:toonbound/data/models/social.dart';
import 'package:toonbound/data/repositories/community_repository.dart';
import 'package:toonbound/data/repositories/message_repository.dart';
import 'package:toonbound/state/paged.dart';
import 'package:toonbound/state/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _email1 = String.fromEnvironment('MV_TEST_EMAIL_1');
const _pass1 = String.fromEnvironment('MV_TEST_PASSWORD_1');
const _email2 = String.fromEnvironment('MV_TEST_EMAIL_2');
const _pass2 = String.fromEnvironment('MV_TEST_PASSWORD_2');

Future<T> _until<T>(T Function() read, bool Function(T) ok, {Duration timeout = const Duration(seconds: 20)}) async {
  final end = DateTime.now().add(timeout);
  while (true) {
    final v = read();
    if (ok(v)) return v;
    if (DateTime.now().isAfter(end)) throw TimeoutException('condition not met; last value: $v');
    await Future<void>.delayed(const Duration(milliseconds: 150));
  }
}

class TimeoutException implements Exception {
  TimeoutException(this.message);
  final String message;
  @override
  String toString() => message;
}

void main() {
  final enabled = Env.hasBackend && _email1.isNotEmpty && _email2.isNotEmpty;

  late ProviderContainer c;
  late Manga berserk;
  late Manga onePiece;
  late String uid1;
  late String uid2;
  final created = <String, String>{};

  Future<void> signInAs(String email, String pass) async {
    await Supabase.instance.client.auth.signOut();
    await c.read(authRepoProvider).signIn(email: email, password: pass);
    await _until(() => c.read(sessionProvider), (s) => s.signedIn && s.profile != null && s.uid != null);
  }

  /// Removes everything the signed-in test account owns, so each run starts clean.
  Future<void> purgeCurrentUser() async {
    final db = Supabase.instance.client;
    final uid = db.auth.currentUser!.id;
    await db.from('follows').delete().eq('follower_id', uid);
    await db.from('blocks').delete().eq('blocker_id', uid);
    await db.from('review_likes').delete().eq('user_id', uid);
    await db.from('discussion_likes').delete().eq('user_id', uid);
    await db.from('reply_likes').delete().eq('user_id', uid);
    await db.from('discussion_replies').delete().eq('user_id', uid);
    await db.from('reviews').delete().eq('user_id', uid);
    await db.from('discussions').delete().eq('user_id', uid);
    await db.from('ratings').delete().eq('user_id', uid);
    await db.from('library_entries').delete().eq('user_id', uid);
    await db.from('notifications').delete().eq('recipient_id', uid);
    await db.from('shelves').delete().eq('user_id', uid);
    final files = await db.storage.from('post-images').list(path: uid);
    if (files.isNotEmpty) await db.storage.from('post-images').remove([for (final f in files) '$uid/${f.name}']);
  }

  setUpAll(() async {
    if (!enabled) return;
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null; // allow real network in this file only
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: Env.supabaseUrl,
      publishableKey: Env.supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), detectSessionInUri: false),
    );
    c = ProviderContainer(retry: (_, _) => null);
    c.listen(sessionProvider, (_, _) {});
    c.listen(libraryProvider, (_, _) {});
    final anilist = c.read(anilistProvider);
    berserk = (await anilist.details(30002)).manga;
    onePiece = (await anilist.details(30013)).manga;

    final auth = Supabase.instance.client.auth;
    for (final (email, pass) in [(_email2, _pass2), (_email1, _pass1)]) {
      await auth.signInWithPassword(email: email, password: pass);
      await purgeCurrentUser();
      await auth.signOut();
    }
  });

  tearDownAll(() async {
    if (!enabled) return;
    c.dispose();
  });

  test('0. guests (signed out) can read public community content', () async {
    final db = Supabase.instance.client;
    expect(db.auth.currentUser, isNull);
    // Each read evaluates the RLS policies (incl. is_blocked_by_me) as the anon role.
    for (final table in ['reviews', 'discussions', 'discussion_replies', 'profiles', 'shelves']) {
      await db.from(table).select('id').limit(1);
    }
    await db.rpc('trending_discussions');
    await c.read(discussionRepoProvider).list(sort: DiscussionSort.latest);
    await c.read(reviewRepoProvider).list(mangaId: berserk.id);
  }, skip: !enabled);

  test('1. sign in as user 1 → profile loads, onboarding required', () async {
    await signInAs(_email1, _pass1);
    // Make the run repeatable: return the account to its fresh-signup state.
    await c.read(profileRepoProvider).update(onboarded: false);
    await c.read(sessionProvider.notifier).reloadProfile();
    final s = c.read(sessionProvider);
    uid1 = s.uid!;
    expect(s.profile!.username, 'mv_tester_one');
    // A fresh account must go through onboarding (router redirects on this flag).
    expect(s.needsOnboarding, isTrue);
  }, skip: !enabled);

  test('2. onboarding saves taste profile', () async {
    final p = await c.read(profileRepoProvider).update(
          onboarded: true,
          favoriteGenres: ['Action', 'Psychological', 'Fantasy'],
          favoriteManga: [berserk.id],
          displayName: 'Tester One',
          bio: 'Seinen enjoyer. Testing ToonBound.',
        );
    c.read(sessionProvider.notifier).setProfile(p);
    expect(c.read(sessionProvider).needsOnboarding, isFalse);
    expect(p.favoriteGenres, contains('Psychological'));
    expect(p.favoriteManga, [berserk.id]);
  }, skip: !enabled);

  test('3. username availability reflects taken names', () async {
    final repo = c.read(authRepoProvider);
    expect(await repo.usernameAvailable('mv_tester_one'), isFalse);
    expect(await repo.usernameAvailable('MV_TESTER_ONE'), isFalse, reason: 'case-insensitive');
    expect(await repo.usernameAvailable('definitely_free_42'), isTrue);
  }, skip: !enabled);

  test('4. library add → move → remove → re-add persists', () async {
    final lib = c.read(libraryProvider.notifier);
    await lib.setStatus(berserk, LibraryStatus.reading);
    await lib.setStatus(onePiece, LibraryStatus.wantToRead);
    await lib.setStatus(berserk, LibraryStatus.completed);

    var server = await c.read(libraryRepoProvider).forUser(uid1);
    expect({for (final e in server) e.manga.id: e.status}, {
      berserk.id: LibraryStatus.completed,
      onePiece.id: LibraryStatus.wantToRead,
    });
    expect(server.firstWhere((e) => e.manga.id == berserk.id).manga.displayTitle, berserk.displayTitle,
        reason: 'manga_cache join returns metadata');

    await lib.remove(onePiece.id);
    server = await c.read(libraryRepoProvider).forUser(uid1);
    expect(server.map((e) => e.manga.id), [berserk.id]);

    await lib.setStatus(onePiece, LibraryStatus.reading);
    expect(c.read(libraryEntryProvider(onePiece.id))?.status, LibraryStatus.reading);
  }, skip: !enabled);

  test('5. rating: set, update (one per user), community stats computed', () async {
    final sub = c.listen(myRatingProvider(onePiece.id), (_, _) {});
    await c.read(myRatingProvider(onePiece.id).future);
    await c.read(myRatingProvider(onePiece.id).notifier).set(onePiece, 7);
    await c.read(myRatingProvider(onePiece.id).notifier).set(onePiece, 9);
    expect(await c.read(ratingRepoProvider).mine(onePiece.id), 9);
    final stats = await c.read(ratingRepoProvider).stats(onePiece.id);
    expect(stats.count, 1);
    expect(stats.average, 9.0);
    expect(c.read(libraryEntryProvider(onePiece.id))?.myRating, 9, reason: 'library entry synced');
    sub.close();
  }, skip: !enabled);

  test('6. review: create syncs rating; duplicate blocked; rating locked while review exists', () async {
    final reviews = c.read(reviewRepoProvider);
    final r = await reviews.create(
      manga: berserk,
      rating: 10,
      title: 'A towering dark fantasy',
      body: 'Miura built a world of staggering detail and despair, and Guts is unforgettable.',
      spoiler: true,
    );
    created['review'] = r.id;
    expect(r.likeCount, 0);
    expect(r.author?.username, 'mv_tester_one');
    expect(await c.read(ratingRepoProvider).mine(berserk.id), 10, reason: 'review rating syncs to ratings');

    await expectLater(
      reviews.create(manga: berserk, rating: 5, title: 'Second one', body: 'x' * 40, spoiler: false),
      throwsA(isA<AppException>().having((e) => e.message, 'message', contains('already reviewed'))),
    );

    final sub = c.listen(myRatingProvider(berserk.id), (_, _) {});
    await c.read(myRatingProvider(berserk.id).future);
    await expectLater(
      c.read(myRatingProvider(berserk.id).notifier).remove(),
      throwsA(isA<AppException>().having((e) => e.message, 'message', contains('review sets this rating'))),
    );
    expect(await c.read(ratingRepoProvider).mine(berserk.id), 10);

    final edited = await reviews.update(r.id, rating: 9, title: 'A towering dark fantasy', body: r.body, spoiler: true);
    expect(edited.rating, 9);
    expect(await c.read(ratingRepoProvider).mine(berserk.id), 9);
    sub.close();
  }, skip: !enabled);

  test('7. review validation errors are friendly', () async {
    await expectLater(
      c.read(reviewRepoProvider).create(manga: onePiece, rating: 8, title: 'ok', body: 'too short', spoiler: false),
      throwsA(isA<AppException>().having((e) => e.message, 'message', contains('invalid'))),
    );
  }, skip: !enabled);

  test('8. discussion: create, appears in trending/latest/search/manga feeds, edit', () async {
    final repo = c.read(discussionRepoProvider);
    final d = await repo.create(
      title: 'Is the Eclipse the darkest arc in manga?',
      body: 'Rewatched the Golden Age arc and I am still not okay. Thoughts?',
      category: DiscussionCategory.theories,
      tags: ['berserk', 'goldenage'],
      spoiler: true,
      manga: berserk,
    );
    created['discussion'] = d.id;
    expect(d.tags, ['berserk', 'goldenage']);

    final trending = await repo.list(sort: DiscussionSort.trending);
    expect(trending.map((x) => x.id), contains(d.id));
    final byCategory = await repo.list(sort: DiscussionSort.trending, category: DiscussionCategory.theories);
    expect(byCategory.every((x) => x.category == DiscussionCategory.theories), isTrue);
    final search = await repo.list(search: 'Eclipse');
    expect(search.map((x) => x.id), contains(d.id));
    final forManga = await repo.list(mangaId: berserk.id);
    expect(forManga.single.manga?.id, berserk.id);

    final edited = await repo.update(d.id,
        title: 'Is the Eclipse the darkest arc in all of manga?',
        body: d.body,
        category: d.category,
        tags: d.tags,
        spoiler: true,
        manga: berserk);
    expect(edited.title, contains('all of manga'));

    // Paginated feed provider (the one the Community tab uses) loads it too.
    const args = (sort: DiscussionSort.latest, category: null, mangaId: null, userId: null, search: null);
    final sub = c.listen(discussionsFeedProvider(args), (_, _) {});
    final feed = await _until<Paged<Discussion>>(() => c.read(discussionsFeedProvider(args)), (p) => p.loadedOnce);
    expect(feed.error, isNull);
    expect(feed.items.first.id, d.id);
    sub.close();

    final reply = await repo.addReply(d.id, 'Opening the thread: Griffith did nothing wrong (joking).');
    created['reply1'] = reply.id;
  }, skip: !enabled);

  test('9. user 2: likes, replies, reply-to-reply, follow, report', () async {
    await signInAs(_email2, _pass2);
    uid2 = c.read(sessionProvider).uid!;
    expect(c.read(libraryProvider).value ?? const [], isEmpty, reason: 'library resets on account switch');

    final likes = c.read(likeStoreProvider.notifier);
    await likes.toggle(LikeKind.review, created['review']!, const LikeState(false, 0));
    await likes.toggle(LikeKind.discussion, created['discussion']!, const LikeState(false, 0));
    await likes.toggle(LikeKind.reply, created['reply1']!, const LikeState(false, 0));

    final review = await c.read(reviewRepoProvider).get(created['review']!);
    expect(review.likeCount, 1);
    expect(review.likedByMe, isTrue);

    final repo = c.read(discussionRepoProvider);
    final r2 = await repo.addReply(created['discussion']!, 'Honestly the Conviction arc hits harder.', parentReplyId: created['reply1']);
    created['reply2'] = r2.id;
    final replies = await repo.replies(created['discussion']!);
    expect(replies.length, 2);
    expect(replies.last.parentReplyId, created['reply1']);
    final d = await repo.get(created['discussion']!);
    expect(d.replyCount, 2);
    expect(d.likeCount, 1);
    expect(d.edited, isFalse, reason: 'likes/replies must not mark the post as edited');
    expect(replies.first.likeCount, 1);
    expect(replies.first.updatedAt, replies.first.createdAt, reason: 'a like is not an edit');

    await c.read(profileRepoProvider).follow(uid1);
    expect(await c.read(profileRepoProvider).isFollowing(uid1), isTrue);

    await c.read(reportRepoProvider).report(ReportTarget.review, created['review']!, ReportReason.spoilers, details: 'live e2e test');
    await expectLater(
      c.read(reportRepoProvider).report(ReportTarget.review, created['review']!, ReportReason.spam),
      throwsA(isA<AppException>().having((e) => e.message, 'message', contains('already reported'))),
    );

    // User 2 cannot edit or delete user 1's content.
    await expectLater(
      repo.update(created['discussion']!, title: 'hijacked title', body: 'nope nope nope', category: DiscussionCategory.general, tags: const [], spoiler: false),
      throwsA(isA<AppException>()),
    );
    await c.read(reviewRepoProvider).delete(created['review']!); // silently affects 0 rows under RLS
    expect((await c.read(reviewRepoProvider).get(created['review']!)).id, created['review']);
  }, skip: !enabled);

  test('10. user 1: notifications from real events; unread count; mark read', () async {
    await signInAs(_email1, _pass1);
    final items = await c.read(notificationRepoProvider).list();
    final types = items.map((n) => n.type).toSet();
    expect(types, containsAll({
      NotificationType.reviewLike,
      NotificationType.discussionLike,
      NotificationType.replyLike,
      NotificationType.replyReply,
      NotificationType.follow,
    }));
    // User 1 is both thread author and parent-reply author: only the reply_reply fires, not a duplicate.
    expect(items.where((n) => n.type == NotificationType.discussionReply), isEmpty);
    expect(items.every((n) => n.actor?.username == 'mv_tester_two'), isTrue);

    expect(await c.read(notificationRepoProvider).unreadCount(), greaterThanOrEqualTo(5));
    await c.read(notificationRepoProvider).markRead(items.first.id);
    final after = await c.read(notificationRepoProvider).unreadCount();
    expect(after, items.length - 1);
    await c.read(notificationRepoProvider).markAllRead();
    expect(await c.read(notificationRepoProvider).unreadCount(), 0);
  }, skip: !enabled);

  test('11. profile stats are computed from real data', () async {
    final s = await c.read(profileRepoProvider).stats(uid1);
    expect(s.byStatus[LibraryStatus.completed], 1);
    expect(s.byStatus[LibraryStatus.reading], 1);
    expect(s.total, 2);
    expect(s.reviews, 1);
    expect(s.discussions, greaterThanOrEqualTo(1));
    expect(s.followers, 1);
    final followers = await c.read(profileRepoProvider).followList(uid1, followers: true);
    expect(followers.single.id, uid2);
    expect(followers.single.username, 'mv_tester_two');
    final byName = await c.read(profileRepoProvider).byUsername('MV_TESTER_ONE');
    expect(byName.id, uid1);
  }, skip: !enabled);

  test('12. community favourites + review feed + recent activity', () async {
    final top = await c.read(ratingRepoProvider).communityTop();
    expect(top.map((t) => t.manga.id), containsAll([berserk.id, onePiece.id]));
    final reviews = await c.read(reviewRepoProvider).list(mangaId: berserk.id, sort: ReviewSort.helpful);
    expect(reviews.single.likeCount, 1);
    final recent = await c.read(reviewRepoProvider).list(sort: ReviewSort.recent, pageSize: 5);
    expect(recent.first.manga?.id, berserk.id);
  }, skip: !enabled);

  test('12b. blocking hides content, removes follows, and unblocking restores it', () async {
    await signInAs(_email2, _pass2);
    final profiles = c.read(profileRepoProvider);
    final discussions = c.read(discussionRepoProvider);
    final reviews = c.read(reviewRepoProvider);
    expect(await profiles.isFollowing(uid1), isTrue, reason: 'set up in step 9');

    final author = await profiles.byId(uid1);
    await c.read(blockedUsersProvider.notifier).block(author);
    expect(c.read(isBlockedProvider(uid1)), isTrue);
    expect((await profiles.blockedProfiles()).single.id, uid1);

    // Their content is filtered out by RLS for the blocker.
    expect((await discussions.list(sort: DiscussionSort.latest)).map((d) => d.id), isNot(contains(created['discussion'])));
    await expectLater(discussions.get(created['discussion']!),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', AppErrorKind.notFound)));
    expect(await reviews.list(mangaId: berserk.id), isEmpty);
    expect((await discussions.replies(created['discussion']!)).map((r) => r.userId), isNot(contains(uid1)));
    // Blocking removed the follow in both directions.
    expect(await profiles.isFollowing(uid1), isFalse);

    await c.read(blockedUsersProvider.notifier).unblock(uid1);
    expect(c.read(isBlockedProvider(uid1)), isFalse);
    expect((await discussions.get(created['discussion']!)).id, created['discussion']);
    expect((await reviews.list(mangaId: berserk.id)).single.userId, uid1);
  }, skip: !enabled);

  test('12c. mentions notify, post images upload and clean up, shelves and badges work', () async {
    final db = Supabase.instance.client;
    // user 2 posts a thread with an image that mentions user 1
    await signInAs(_email2, _pass2);
    final discussions = c.read(discussionRepoProvider);
    // 1x1 transparent PNG
    final png = Uint8List.fromList(const [
      137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 13,
      73, 68, 65, 84, 120, 156, 99, 248, 15, 4, 0, 9, 251, 3, 253, 227, 85, 242, 156, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
    ]);
    await expectLater(discussions.uploadPostImage(png, 'exe'), throwsA(isA<AppException>()));
    final url = await discussions.uploadPostImage(png, 'png');
    expect(url, contains('/post-images/$uid2/'));
    final d = await discussions.create(
      title: 'Mention test thread',
      body: 'Hey @mv_tester_one what did you think of **this** ||ending||?',
      category: DiscussionCategory.general,
      tags: const [],
      spoiler: false,
      imageUrls: [url],
    );
    expect(d.imageUrls, [url]);
    expect((await db.storage.from('post-images').list(path: uid2)).length, 1);

    // user 1 got a mention notification; badge stats are aggregate numbers
    await signInAs(_email1, _pass1);
    final notes = await c.read(notificationRepoProvider).list();
    expect(notes.where((n) => n.type == NotificationType.mention && n.actor?.username == 'mv_tester_two'), hasLength(1));
    final stats = await BadgeStats.fetch(uid1);
    expect(stats, isNotNull);
    expect(stats!.reviews, 1);
    expect(stats.libraryTotal, greaterThanOrEqualTo(1));
    expect(evaluateBadges(stats).firstWhere((b) => b.def.id == 'critic').earned, isTrue);

    // shelves: create, add, reorder, read back publicly as user 2
    final shelves = c.read(shelfRepoProvider);
    final s = await shelves.create(name: 'Test shelf', description: 'live test');
    await shelves.add(s.id, berserk);
    await shelves.add(s.id, onePiece);
    await shelves.reorder(s.id, [onePiece.id, berserk.id]);
    expect((await shelves.get(s.id)).items.map((m) => m.id), [onePiece.id, berserk.id]);
    expect(await shelves.containing(berserk.id), contains(s.id));

    // non-moderators can't reach the moderation RPCs
    await expectLater(db.rpc('moderation_queue'), throwsA(isA<PostgrestException>()));
    await expectLater(
        db.rpc('moderate', params: {'p_type': 'discussion', 'p_id': d.id, 'p_action': 'remove'}), throwsA(isA<PostgrestException>()));

    await signInAs(_email2, _pass2);
    expect((await shelves.forUser(uid1)).single.items, hasLength(2));
    // deleting the thread removes its image from Storage
    await discussions.delete(d.id, imageUrls: d.imageUrls);
    expect(await db.storage.from('post-images').list(path: uid2), isEmpty);

    await signInAs(_email1, _pass1);
    await shelves.delete(s.id);
  }, skip: !enabled);

  test('12d. fan art is checked before it goes public and can\'t bypass the check', () async {
    final db = Supabase.instance.client;
    await signInAs(_email1, _pass1);
    final repo = c.read(discussionRepoProvider);

    // Only the author's own uploads are accepted as fan art.
    await expectLater(
      db.from('discussions').insert({
        'user_id': uid1, 'title': 'Sneaky', 'body': '', 'category': 'fan_art',
        'image_urls': ['https://example.com/x.png'],
      }),
      throwsA(isA<PostgrestException>()),
    );

    // A real, safe picture: a manga cover from AniList.
    final bytes = (await HttpClient().getUrl(Uri.parse(berserk.coverUrl!)).then((r) => r.close()).then(
          (res) => res.fold<List<int>>(<int>[], (a, b) => a..addAll(b)),
        ));
    final url = await repo.uploadPostImage(Uint8List.fromList(bytes), 'jpeg');
    final art = await repo.create(
      title: 'Guts', body: '', category: DiscussionCategory.fanArt, tags: const [], spoiler: false,
      manga: berserk, imageUrls: [url], artCredit: 'Kentaro Miura (cover art)',
    );
    expect(art.isFanArt, isTrue);
    expect(art.artCredit, 'Kentaro Miura (cover art)');
    // approved when the Sightengine keys are set; review (held for a moderator) when not.
    expect(art.artStatus, isIn(['approved', 'review']));

    // The author can't publish it themselves.
    await db.from('discussions').update({'art_status': 'approved', 'moderation_status': 'visible'}).eq('id', art.id);
    final row = await db.from('discussions').select('art_status, moderation_status').eq('id', art.id).single();
    expect(row['art_status'], art.artStatus);

    await signInAs(_email2, _pass2);
    final seen = await db.from('discussions').select('id').eq('id', art.id);
    if (art.artStatus == 'approved') {
      expect(art.imageUrls.single, contains('/fan-art/$uid1/${art.id}/'), reason: 'moved to the server-owned bucket');
      expect(seen, hasLength(1));
    } else {
      expect(seen, isEmpty, reason: 'unchecked art stays hidden');
    }

    await signInAs(_email1, _pass1);
    await repo.delete(art.id, imageUrls: art.imageUrls);
    expect(await db.storage.from('post-images').list(path: uid1), isEmpty);
    // ignore: avoid_print
    print('fan art check result: ${art.artStatus}');
  }, skip: !enabled);

  test('12e. direct messages: requests, blocks and privacy', () async {
    final db = Supabase.instance.client;
    final dms = MessageRepository();
    await signInAs(_email1, _pass1);

    // Clients can't write chats or messages directly.
    await expectLater(db.from('messages').insert({'conversation_id': '00000000-0000-0000-0000-000000000000', 'sender_id': uid1, 'body': 'x'}),
        throwsA(isA<PostgrestException>()));
    await expectLater(dms.start(uid1), throwsA(isA<AppException>()), reason: 'no chatting with yourself');

    final id = await dms.start(uid2);
    expect(await dms.start(uid2), id, reason: 'one chat per pair');
    final conv = await dms.conversation(id);
    if (conv.isRequest) expect(conv.requestedByMe, isTrue);
    final hi = await dms.send(id, '  hi from the live test  ');
    expect(hi.body, 'hi from the live test');

    // The other person sees it (in Requests if it was a request) and accepts by replying.
    await signInAs(_email2, _pass2);
    final inbox = await dms.inbox();
    final mine = inbox.firstWhere((c) => c.id == id);
    expect(mine.other.id, uid1);
    expect(mine.unread, isTrue);
    expect(mine.isIncomingRequest, conv.isRequest);
    final reply = await dms.send(id, 'hey!');
    expect((await dms.conversation(id)).isRequest, isFalse, reason: 'replying accepts a request');
    await dms.markRead(id);
    expect((await dms.inbox()).firstWhere((c) => c.id == id).unread, isFalse);

    // Blocking stops messages both ways.
    await db.from('blocks').insert({'blocker_id': uid2, 'blocked_id': uid1});
    await signInAs(_email1, _pass1);
    await expectLater(dms.send(id, 'are you there?'), throwsA(isA<AppException>()));
    // Only messages in your own chats can be reported; the other person's message can.
    await c.read(reportRepoProvider).report(ReportTarget.message, reply.id, ReportReason.harassment);
    await expectLater(
      c.read(reportRepoProvider).report(ReportTarget.message, '00000000-0000-0000-0000-000000000001', ReportReason.spam),
      throwsA(isA<AppException>()),
    );
    await db.from('reports').delete().eq('reporter_id', uid1).eq('entity_type', 'message');

    await signInAs(_email2, _pass2);
    await db.from('blocks').delete().eq('blocker_id', uid2).eq('blocked_id', uid1);

    // "Delete chat" clears it for me only.
    await dms.clear(id);
    expect(await dms.messages(id), isEmpty);
    await signInAs(_email1, _pass1);
    expect((await dms.messages(id)).map((m) => m.body), containsAll(['hi from the live test', 'hey!']));
    await dms.clear(id);
  }, skip: !enabled);

  test('13. cleanup: owners delete their content; counters stay consistent', () async {
    // user 2 removes their reply and follow
    await signInAs(_email2, _pass2);
    await c.read(discussionRepoProvider).deleteReply(created['reply2']!);
    await c.read(profileRepoProvider).unfollow(uid1);
    final d = await c.read(discussionRepoProvider).get(created['discussion']!);
    expect(d.replyCount, 1, reason: 'reply_count decremented by trigger');

    // user 1 deletes review (rating stays) then rating, discussion, library
    await signInAs(_email1, _pass1);
    await c.read(reviewRepoProvider).delete(created['review']!);
    expect(await c.read(ratingRepoProvider).mine(berserk.id), 9, reason: 'rating survives review deletion');
    await c.read(ratingRepoProvider).remove(berserk.id);
    expect(await c.read(ratingRepoProvider).mine(berserk.id), isNull);
    await c.read(ratingRepoProvider).remove(onePiece.id);
    await c.read(discussionRepoProvider).delete(created['discussion']!);
    await c.read(libraryProvider.notifier).remove(berserk.id);
    await c.read(libraryProvider.notifier).remove(onePiece.id);
    await c.read(notificationRepoProvider).clearAll();
    expect(await c.read(notificationRepoProvider).list(), isEmpty);
    await Supabase.instance.client.auth.signOut();
    await _until(() => c.read(sessionProvider), (s) => s.phase == SessionPhase.guest);
  }, skip: !enabled);
}
