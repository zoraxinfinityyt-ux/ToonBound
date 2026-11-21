-- =====================================================================
-- ONE-TIME RESET for a Supabase project that still holds tables from an
-- earlier, incompatible version of this app.
--
-- !! DESTRUCTIVE: permanently deletes these tables AND ALL THEIR DATA. !!
-- Auth users (auth.users) are NOT touched.
--
-- Run this in the SQL Editor, then run migrations/0001_init.sql.
-- =====================================================================

drop view if exists public.manga_rating_stats cascade;

drop table if exists
  public.reports,
  public.notifications,
  public.follows,
  public.reply_likes,
  public.discussion_likes,
  public.discussion_replies,
  public.discussions,
  public.review_likes,
  public.reviews,
  public.ratings,
  public.library_entries,
  public.manga_cache,
  public.profiles
cascade;

drop trigger if exists on_auth_user_created on auth.users;

drop function if exists
  public.handle_new_user() ,
  public.username_available(text),
  public.is_moderator(),
  public.touch_updated_at(),
  public.trending_discussions(discussion_category),
  public.community_top_manga(int, int)
cascade;

drop type if exists library_status, discussion_category, moderation_status,
  report_entity, notification_type cascade;

-- Old storage policies on the avatars bucket (recreated by 0001_init.sql).
drop policy if exists avatars_read on storage.objects;
drop policy if exists avatars_insert on storage.objects;
drop policy if exists avatars_update on storage.objects;
drop policy if exists avatars_delete on storage.objects;

