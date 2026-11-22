import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/backend.dart';
import '../../core/errors.dart';
import '../models/social.dart';

class ProfileRepository {
  Future<Profile> byId(String id) => guard(() async {
        final row = await sb.from('profiles').select(kProfileColumns).eq('id', id).single();
        return Profile.fromJson(row);
      });

  Future<Profile> byUsername(String username) => guard(() async {
        final row = await sb.from('profiles').select(kProfileColumns).ilike('username', username).maybeSingle();
        if (row == null) throw const AppException('This reader does not exist.', kind: AppErrorKind.notFound);
        return Profile.fromJson(row);
      });

  Future<List<Profile>> search(String q) => guard(() async {
        final safe = q.replaceAll(RegExp(r'[^a-zA-Z0-9_ ]'), '');
        if (safe.trim().length < 2) return const <Profile>[];
        final rows = await sb
            .from('profiles')
            .select(kProfileColumns)
            .or('username.ilike.%$safe%,display_name.ilike.%$safe%')
            .limit(10);
        return rows.map(Profile.fromJson).toList();
      });

  Future<Profile> update({
    String? username,
    String? displayName,
    String? bio,
    String? avatarUrl,
    List<String>? favoriteGenres,
    List<int>? favoriteManga,
    List<String>? preferredFormats,
    bool? onboarded,
    bool? libraryPublic,
    bool clearAvatar = false,
  }) =>
      guard(() async {
        final uid = requireUid();
        final patch = <String, dynamic>{
          if (clearAvatar) 'avatar_url': null,
          'username': ?username,
          'display_name': ?displayName,
          'bio': ?bio,
          'avatar_url': ?avatarUrl,
          'favorite_genres': ?favoriteGenres,
          'favorite_manga': ?favoriteManga,
          'preferred_formats': ?preferredFormats,
          'onboarded': ?onboarded,
          'library_public': ?libraryPublic,
        };
        final row = await sb.from('profiles').update(patch).eq('id', uid).select(kProfileColumns).single();
        return Profile.fromJson(row);
      });

  Future<String> uploadAvatar(Uint8List bytes, String extension) => guard(() async {
        final uid = requireUid();
        final ext = extension.toLowerCase().replaceAll('jpg', 'jpeg');
        if (!['jpeg', 'png', 'webp'].contains(ext)) {
          throw const AppException('Please choose a JPEG, PNG or WebP image.');
        }
        if (bytes.lengthInBytes > 2 * 1024 * 1024) {
          throw const AppException('Images must be under 2 MB.');
        }
        final path = '$uid/avatar-${DateTime.now().millisecondsSinceEpoch}.$ext';
        await sb.storage.from('avatars').uploadBinary(
              path,
              bytes,
              fileOptions: FileOptions(contentType: 'image/$ext', upsert: true),
            );
        return sb.storage.from('avatars').getPublicUrl(path);
      });

  Future<ProfileStats> stats(String userId) => guard(() async {
        Future<int> count(String table, String column, {String? status}) async {
          var q = sb.from(table).count(CountOption.exact).eq(column, userId);
          if (status != null) q = q.eq('status', status);
          return await q;
        }

        final results = await Future.wait([
          for (final s in LibraryStatus.values) count('library_entries', 'user_id', status: s.db),
          count('reviews', 'user_id'),
          count('discussions', 'user_id'),
          count('follows', 'following_id'),
          count('follows', 'follower_id'),
        ]);
        return ProfileStats(
          byStatus: {for (var i = 0; i < LibraryStatus.values.length; i++) LibraryStatus.values[i]: results[i]},
          reviews: results[4],
          discussions: results[5],
          followers: results[6],
          following: results[7],
        );
      });

  Future<bool> isFollowing(String targetId) => guard(() async {
        final uid = currentUid;
        if (uid == null) return false;
        final row = await sb
            .from('follows')
            .select('follower_id')
            .eq('follower_id', uid)
            .eq('following_id', targetId)
            .maybeSingle();
        return row != null;
      });

  Future<void> follow(String targetId) =>
      guard(() => sb.from('follows').insert({'follower_id': requireUid(), 'following_id': targetId}));

  Future<void> unfollow(String targetId) => guard(
      () => sb.from('follows').delete().eq('follower_id', requireUid()).eq('following_id', targetId));

  // Blocking ---------------------------------------------------------------

  Future<List<Profile>> blockedProfiles() => guard(() async {
        final rows = await sb
            .from('blocks')
            .select('p:profiles!blocks_blocked_id_fkey($kProfileColumns)')
            .eq('blocker_id', requireUid())
            .order('created_at', ascending: false);
        return rows.where((r) => r['p'] != null).map((r) => Profile.fromJson(r['p'] as Map<String, dynamic>)).toList();
      });

  Future<void> block(String userId) => guard(() async {
        try {
          await sb.from('blocks').insert({'blocker_id': requireUid(), 'blocked_id': userId});
        } on PostgrestException catch (e) {
          if (e.code != '23505') rethrow; // already blocked
        }
      });

  Future<void> unblock(String userId) =>
      guard(() => sb.from('blocks').delete().eq('blocker_id', requireUid()).eq('blocked_id', userId));

  // Account deletion -------------------------------------------------------

  /// Permanently deletes the signed-in account and everything it owns.
  /// Avatar files go first (Storage API), then the database cascade runs.
  Future<void> deleteAccount() => guard(() async {
        final uid = requireUid();
        for (final name in ['avatars', 'post-images']) {
          final bucket = sb.storage.from(name);
          final files = await bucket.list(path: uid, searchOptions: const SearchOptions(limit: 1000));
          if (files.isNotEmpty) {
            await bucket.remove([for (final f in files) '$uid/${f.name}']);
          }
        }
        await sb.rpc('delete_my_account');
        await sb.auth.signOut();
      });

  Future<List<Profile>> followList(String userId, {required bool followers}) => guard(() async {
        final rows = followers
            ? await sb
                .from('follows')
                .select('p:profiles!follows_follower_id_fkey($kProfileColumns)')
                .eq('following_id', userId)
                .order('created_at', ascending: false)
                .limit(100)
            : await sb
                .from('follows')
                .select('p:profiles!follows_following_id_fkey($kProfileColumns)')
                .eq('follower_id', userId)
                .order('created_at', ascending: false)
                .limit(100);
        return rows.where((r) => r['p'] != null).map((r) => Profile.fromJson(r['p'] as Map<String, dynamic>)).toList();
      });
}
