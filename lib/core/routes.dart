import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../data/models/manga.dart';

/// Typed navigation helpers so paths live in one place.
class Routes {
  const Routes._();

  static void manga(BuildContext c, Manga m) => c.push('/manga/${m.id}', extra: m);
  static void mangaId(BuildContext c, int id) => c.push('/manga/$id');
  static void user(BuildContext c, String username) => c.push('/u/$username');
  static void discussion(BuildContext c, String id) => c.push('/discussion/$id');
  static void review(BuildContext c, String id) => c.push('/review/$id');
  static void writeReview(BuildContext c, {Manga? manga, String? editId}) =>
      c.push(editId != null ? '/review/$editId/edit' : '/write-review', extra: manga);
  static void newDiscussion(BuildContext c, {Manga? manga}) => c.push('/new-discussion', extra: manga);
  static void newFanArt(BuildContext c, {Manga? manga}) => c.push('/new-fan-art', extra: manga);
  static void editDiscussion(BuildContext c, String id) => c.push('/discussion/$id/edit');
  static void search(BuildContext c, {String? q}) => c.push(q == null ? '/search' : '/search?q=${Uri.encodeQueryComponent(q)}');
  static void genre(BuildContext c, String g) => c.push('/genre/${Uri.encodeComponent(g)}');
  static void collection(BuildContext c, String key) => c.push('/collection/$key');
  static void browse(BuildContext c) => c.push('/browse');
  static void notifications(BuildContext c) => c.push('/notifications');
  static void chat(BuildContext c, String conversationId) => c.push('/messages/$conversationId');
  static void editProfile(BuildContext c) => c.push('/settings/profile');
  static void settings(BuildContext c) => c.push('/settings');
  static void login(BuildContext c) => c.push('/auth/login');
  static void signup(BuildContext c) => c.push('/auth/signup');
  static void follows(BuildContext c, String username, {required bool followers}) =>
      c.push('/u/$username/${followers ? 'followers' : 'following'}');
}
