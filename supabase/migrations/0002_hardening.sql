-- =====================================================================
-- MangaVerse — hardening pass (from Supabase advisors)
--  * pin search_path on touch_updated_at
--  * trigger-only SECURITY DEFINER functions are not callable via RPC
--  * RLS policies evaluate auth.uid()/is_moderator() once per query
--  * index remaining foreign keys
-- =====================================================================

alter function public.touch_updated_at() set search_path = public, extensions;

-- Trigger functions: never meant to be invoked through /rest/v1/rpc.
-- (is_moderator stays executable: RLS policies call it as the requesting role.
--  username_available stays executable: sign-up checks it before an account exists.)
revoke execute on function
  public.handle_new_user(),
  public.protect_profile_columns(),
  public.protect_review_columns(),
  public.protect_discussion_columns(),
  public.protect_reply_columns(),
  public.sync_review_rating(),
  public.on_review_like(),
  public.on_discussion_like(),
  public.on_reply_like(),
  public.on_reply_change(),
  public.on_follow(),
  public.rate_limit(),
  public.touch_updated_at()
from public, anon, authenticated;

create index if not exists replies_parent_idx on public.discussion_replies (parent_reply_id);
create index if not exists notifications_actor_idx on public.notifications (actor_id);

-- ---------------------------------------------------------------------
-- Recreate policies with initplan-friendly (select …) wrappers.
-- ---------------------------------------------------------------------
drop policy profiles_read on public.profiles;
drop policy profiles_update on public.profiles;
create policy profiles_read on public.profiles for select
  using (moderation_status <> 'removed' or id = (select auth.uid()) or (select public.is_moderator()));
create policy profiles_update on public.profiles for update to authenticated
  using (id = (select auth.uid()) or (select public.is_moderator()))
  with check (id = (select auth.uid()) or (select public.is_moderator()));

drop policy library_read on public.library_entries;
drop policy library_insert on public.library_entries;
drop policy library_update on public.library_entries;
drop policy library_delete on public.library_entries;
create policy library_read on public.library_entries for select
  using (user_id = (select auth.uid())
         or exists (select 1 from public.profiles p where p.id = user_id and p.library_public));
create policy library_insert on public.library_entries for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy library_update on public.library_entries for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy library_delete on public.library_entries for delete to authenticated
  using (user_id = (select auth.uid()));

drop policy ratings_insert on public.ratings;
drop policy ratings_update on public.ratings;
drop policy ratings_delete on public.ratings;
create policy ratings_insert on public.ratings for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy ratings_update on public.ratings for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy ratings_delete on public.ratings for delete to authenticated
  using (user_id = (select auth.uid())
         and not exists (select 1 from public.reviews r
                         where r.user_id = ratings.user_id and r.manga_id = ratings.manga_id));

drop policy reviews_read on public.reviews;
drop policy reviews_insert on public.reviews;
drop policy reviews_update on public.reviews;
drop policy reviews_delete on public.reviews;
create policy reviews_read on public.reviews for select
  using (moderation_status = 'visible' or user_id = (select auth.uid()) or (select public.is_moderator()));
create policy reviews_insert on public.reviews for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy reviews_update on public.reviews for update to authenticated
  using (user_id = (select auth.uid()) or (select public.is_moderator()))
  with check (user_id = (select auth.uid()) or (select public.is_moderator()));
create policy reviews_delete on public.reviews for delete to authenticated
  using (user_id = (select auth.uid()) or (select public.is_moderator()));

drop policy discussions_read on public.discussions;
drop policy discussions_insert on public.discussions;
drop policy discussions_update on public.discussions;
drop policy discussions_delete on public.discussions;
create policy discussions_read on public.discussions for select
  using (moderation_status = 'visible' or user_id = (select auth.uid()) or (select public.is_moderator()));
create policy discussions_insert on public.discussions for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy discussions_update on public.discussions for update to authenticated
  using (user_id = (select auth.uid()) or (select public.is_moderator()))
  with check (user_id = (select auth.uid()) or (select public.is_moderator()));
create policy discussions_delete on public.discussions for delete to authenticated
  using (user_id = (select auth.uid()) or (select public.is_moderator()));

drop policy replies_read on public.discussion_replies;
drop policy replies_insert on public.discussion_replies;
drop policy replies_update on public.discussion_replies;
drop policy replies_delete on public.discussion_replies;
create policy replies_read on public.discussion_replies for select
  using (moderation_status = 'visible' or user_id = (select auth.uid()) or (select public.is_moderator()));
create policy replies_insert on public.discussion_replies for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy replies_update on public.discussion_replies for update to authenticated
  using (user_id = (select auth.uid()) or (select public.is_moderator()))
  with check (user_id = (select auth.uid()) or (select public.is_moderator()));
create policy replies_delete on public.discussion_replies for delete to authenticated
  using (user_id = (select auth.uid()) or (select public.is_moderator()));

drop policy review_likes_insert on public.review_likes;
drop policy review_likes_delete on public.review_likes;
create policy review_likes_insert on public.review_likes for insert to authenticated with check (user_id = (select auth.uid()));
create policy review_likes_delete on public.review_likes for delete to authenticated using (user_id = (select auth.uid()));

drop policy discussion_likes_insert on public.discussion_likes;
drop policy discussion_likes_delete on public.discussion_likes;
create policy discussion_likes_insert on public.discussion_likes for insert to authenticated with check (user_id = (select auth.uid()));
create policy discussion_likes_delete on public.discussion_likes for delete to authenticated using (user_id = (select auth.uid()));

drop policy reply_likes_insert on public.reply_likes;
drop policy reply_likes_delete on public.reply_likes;
create policy reply_likes_insert on public.reply_likes for insert to authenticated with check (user_id = (select auth.uid()));
create policy reply_likes_delete on public.reply_likes for delete to authenticated using (user_id = (select auth.uid()));

drop policy follows_insert on public.follows;
drop policy follows_delete on public.follows;
create policy follows_insert on public.follows for insert to authenticated with check (follower_id = (select auth.uid()));
create policy follows_delete on public.follows for delete to authenticated using (follower_id = (select auth.uid()));

drop policy notifications_read on public.notifications;
drop policy notifications_update on public.notifications;
drop policy notifications_delete on public.notifications;
create policy notifications_read on public.notifications for select to authenticated
  using (recipient_id = (select auth.uid()));
create policy notifications_update on public.notifications for update to authenticated
  using (recipient_id = (select auth.uid())) with check (recipient_id = (select auth.uid()));
create policy notifications_delete on public.notifications for delete to authenticated
  using (recipient_id = (select auth.uid()));

drop policy reports_insert on public.reports;
drop policy reports_read on public.reports;
drop policy reports_update on public.reports;
create policy reports_insert on public.reports for insert to authenticated
  with check (reporter_id = (select auth.uid()));
create policy reports_read on public.reports for select to authenticated
  using (reporter_id = (select auth.uid()) or (select public.is_moderator()));
create policy reports_update on public.reports for update to authenticated
  using ((select public.is_moderator())) with check ((select public.is_moderator()));
