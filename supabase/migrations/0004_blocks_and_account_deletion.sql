-- =====================================================================
-- ToonBound — user blocking + self-service account deletion
-- =====================================================================

-- ---------------------------------------------------------------------
-- Blocks: a user hides another user's content and stops notifications.
-- ---------------------------------------------------------------------
create table if not exists public.blocks (
  blocker_id uuid not null references public.profiles (id) on delete cascade,
  blocked_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
create index if not exists blocks_blocked_idx on public.blocks (blocked_id);

alter table public.blocks enable row level security;

-- Only the blocker can see or change their own block list.
create policy blocks_read on public.blocks for select to authenticated
  using (blocker_id = (select auth.uid()));
create policy blocks_insert on public.blocks for insert to authenticated
  with check (blocker_id = (select auth.uid()));
create policy blocks_delete on public.blocks for delete to authenticated
  using (blocker_id = (select auth.uid()));

-- True when the current user has blocked [author]. SECURITY DEFINER so the
-- check works inside other tables' RLS without exposing the blocks table.
create or replace function public.is_blocked_by_me(author uuid) returns boolean
language sql stable security definer set search_path = public, extensions as $$
  select exists (select 1 from public.blocks
                 where blocker_id = auth.uid() and blocked_id = author);
$$;
revoke execute on function public.is_blocked_by_me(uuid) from public, anon;
grant execute on function public.is_blocked_by_me(uuid) to authenticated;

-- Blocking also removes any follow relationship in both directions.
create or replace function public.on_block() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
begin
  delete from public.follows
   where (follower_id = new.blocker_id and following_id = new.blocked_id)
      or (follower_id = new.blocked_id and following_id = new.blocker_id);
  return null;
end $$;
revoke execute on function public.on_block() from public, anon, authenticated;
create trigger blocks_unfollow after insert on public.blocks
  for each row execute function public.on_block();

-- Blocked users' content disappears from the blocker's view. Anonymous
-- visitors have no blocks, so the extra check is skipped for them.
drop policy reviews_read on public.reviews;
create policy reviews_read on public.reviews for select
  using ((moderation_status = 'visible' or user_id = (select auth.uid()) or (select public.is_moderator()))
         and ((select auth.uid()) is null or not public.is_blocked_by_me(user_id)));

drop policy discussions_read on public.discussions;
create policy discussions_read on public.discussions for select
  using ((moderation_status = 'visible' or user_id = (select auth.uid()) or (select public.is_moderator()))
         and ((select auth.uid()) is null or not public.is_blocked_by_me(user_id)));

drop policy replies_read on public.discussion_replies;
create policy replies_read on public.discussion_replies for select
  using ((moderation_status = 'visible' or user_id = (select auth.uid()) or (select public.is_moderator()))
         and ((select auth.uid()) is null or not public.is_blocked_by_me(user_id)));

-- No notifications from people you've blocked.
create or replace function public.notify(recipient uuid, actor uuid, kind notification_type,
                                         entity uuid, manga int, txt text) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin
  if recipient is null or recipient = actor then return; end if;
  if exists (select 1 from public.blocks where blocker_id = recipient and blocked_id = actor) then
    return;
  end if;
  insert into public.notifications (recipient_id, actor_id, type, entity_id, manga_id, preview)
  values (recipient, actor, kind, entity, manga, left(txt, 140));
end $$;
revoke execute on function public.notify(uuid, uuid, notification_type, uuid, int, text) from public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Account deletion (required by Google Play). Deleting the auth user
-- cascades to the profile and everything that references it: library,
-- ratings, reviews, discussions, replies, likes, follows, blocks,
-- notifications and reports. Counters on other people's posts are
-- kept consistent by the existing delete triggers.
-- Avatar files are removed by the app through the Storage API first,
-- because Supabase does not allow deleting storage objects from SQL.
-- ---------------------------------------------------------------------
create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  delete from auth.users where id = uid;
end $$;
revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
