-- =====================================================================
-- MangaVerse — initial schema
-- Run this whole file once in Supabase Dashboard → SQL Editor (or `supabase db push`).
-- Safe defaults: every table has RLS enabled; counters & notifications are
-- maintained by SECURITY DEFINER triggers so clients can never forge them.
-- =====================================================================

create extension if not exists citext with schema extensions;

-- ---------------------------------------------------------------------
-- Enums
-- ---------------------------------------------------------------------
do $$ begin
  create type library_status as enum ('reading', 'want_to_read', 'completed', 'dropped');
exception when duplicate_object then null; end $$;

do $$ begin
  create type discussion_category as enum (
    'general', 'recommendations', 'theories', 'characters',
    'manga_specific', 'reviews_opinions', 'new_discoveries');
exception when duplicate_object then null; end $$;

do $$ begin
  create type moderation_status as enum ('visible', 'hidden', 'removed');
exception when duplicate_object then null; end $$;

do $$ begin
  create type report_entity as enum ('review', 'discussion', 'reply', 'profile');
exception when duplicate_object then null; end $$;

do $$ begin
  create type notification_type as enum (
    'review_like', 'discussion_like', 'discussion_reply', 'reply_reply', 'reply_like', 'follow');
exception when duplicate_object then null; end $$;

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------
create or replace function public.touch_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

-- ---------------------------------------------------------------------
-- Profiles
-- ---------------------------------------------------------------------
create table if not exists public.profiles (
  id               uuid primary key references auth.users (id) on delete cascade,
  username         extensions.citext not null unique
                   check (username ~ '^[a-zA-Z0-9_]{3,20}$'),
  display_name     text check (char_length(display_name) <= 40),
  bio              text check (char_length(bio) <= 300),
  avatar_url       text,
  favorite_genres  text[] not null default '{}' check (cardinality(favorite_genres) <= 12),
  favorite_manga   int[]  not null default '{}' check (cardinality(favorite_manga) <= 12),
  preferred_formats text[] not null default '{}',
  onboarded        boolean not null default false,
  library_public   boolean not null default true,
  role             text not null default 'user' check (role in ('user', 'moderator', 'admin')),
  moderation_status moderation_status not null default 'visible',
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

create trigger profiles_touch before update on public.profiles
  for each row execute function public.touch_updated_at();

create or replace function public.is_moderator() returns boolean
language sql stable security definer set search_path = public, extensions as $$
  select exists (select 1 from public.profiles
                 where id = auth.uid() and role in ('moderator', 'admin'));
$$;

-- Users may not promote themselves or change their own moderation status.
create or replace function public.protect_profile_columns() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
begin
  if not public.is_moderator() then
    new.role := old.role;
    new.moderation_status := old.moderation_status;
  end if;
  new.id := old.id;
  new.created_at := old.created_at;
  return new;
end $$;

create trigger profiles_protect before update on public.profiles
  for each row execute function public.protect_profile_columns();

-- Create a profile automatically for every new auth user.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare
  wanted text := coalesce(new.raw_user_meta_data ->> 'username', '');
  final  text;
begin
  if wanted !~ '^[a-zA-Z0-9_]{3,20}$' then
    wanted := 'reader_' || substr(replace(new.id::text, '-', ''), 1, 8);
  end if;
  final := wanted;
  -- Fallback if a race let two signups pick the same name.
  if exists (select 1 from public.profiles where username = final) then
    final := left(wanted, 14) || '_' || substr(replace(new.id::text, '-', ''), 1, 5);
  end if;
  insert into public.profiles (id, username, display_name)
  values (new.id, final, coalesce(nullif(new.raw_user_meta_data ->> 'display_name', ''), wanted));
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.username_available(name text) returns boolean
language sql stable security definer set search_path = public, extensions as $$
  select name ~ '^[a-zA-Z0-9_]{3,20}$'
     and not exists (select 1 from public.profiles where username = name::citext);
$$;

-- ---------------------------------------------------------------------
-- Manga metadata cache (AniList is the source of truth)
-- ---------------------------------------------------------------------
create table if not exists public.manga_cache (
  id            int primary key,          -- AniList media id
  source        text not null default 'anilist',
  title         text not null check (char_length(title) <= 300),
  title_english text,
  title_native  text,
  cover_url     text,
  cover_color   text,
  banner_url    text,
  genres        text[] not null default '{}',
  format        text,
  status        text,
  start_year    int,
  average_score int,
  updated_at    timestamptz not null default now()
);

create trigger manga_cache_touch before update on public.manga_cache
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- Library
-- ---------------------------------------------------------------------
create table if not exists public.library_entries (
  user_id    uuid not null references public.profiles (id) on delete cascade,
  manga_id   int  not null references public.manga_cache (id),
  status     library_status not null default 'want_to_read',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, manga_id)
);
create index if not exists library_user_status_idx on public.library_entries (user_id, status, updated_at desc);
create index if not exists library_manga_idx on public.library_entries (manga_id);

create trigger library_touch before update on public.library_entries
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- Ratings (exactly one per user per manga)
-- ---------------------------------------------------------------------
create table if not exists public.ratings (
  user_id    uuid not null references public.profiles (id) on delete cascade,
  manga_id   int  not null references public.manga_cache (id),
  score      smallint not null check (score between 1 and 10),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, manga_id)
);
create index if not exists ratings_manga_idx on public.ratings (manga_id);

create trigger ratings_touch before update on public.ratings
  for each row execute function public.touch_updated_at();

create or replace view public.manga_rating_stats
with (security_invoker = true) as
  select manga_id,
         round(avg(score)::numeric, 2) as average,
         count(*)::int                 as rating_count
  from public.ratings
  group by manga_id;

-- ---------------------------------------------------------------------
-- Reviews
-- ---------------------------------------------------------------------
create table if not exists public.reviews (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles (id) on delete cascade,
  manga_id    int  not null references public.manga_cache (id),
  rating      smallint not null check (rating between 1 and 10),
  title       text not null check (char_length(btrim(title)) between 3 and 120),
  body        text not null check (char_length(btrim(body)) between 30 and 8000),
  spoiler     boolean not null default false,
  like_count  int not null default 0,
  moderation_status moderation_status not null default 'visible',
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (user_id, manga_id)
);
create index if not exists reviews_manga_idx on public.reviews (manga_id, created_at desc);
create index if not exists reviews_user_idx  on public.reviews (user_id, created_at desc);
create index if not exists reviews_recent_idx on public.reviews (created_at desc);

create trigger reviews_touch before update on public.reviews
  for each row execute function public.touch_updated_at();

-- Clients cannot write counters or moderation fields.
create or replace function public.protect_review_columns() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
begin
  if tg_op = 'INSERT' then
    new.like_count := 0;
    if not public.is_moderator() then new.moderation_status := 'visible'; end if;
  else
    if current_setting('mv.counter_update', true) is distinct from 'on' then
      new.like_count := old.like_count;
    end if;
    if not public.is_moderator() then new.moderation_status := old.moderation_status; end if;
    new.user_id := old.user_id;
    new.manga_id := old.manga_id;
    new.created_at := old.created_at;
  end if;
  return new;
end $$;
create trigger reviews_protect before insert or update on public.reviews
  for each row execute function public.protect_review_columns();

-- A review's rating is the user's rating for that manga.
create or replace function public.sync_review_rating() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
begin
  insert into public.ratings (user_id, manga_id, score)
  values (new.user_id, new.manga_id, new.rating)
  on conflict (user_id, manga_id) do update set score = excluded.score;
  return new;
end $$;
create trigger reviews_sync_rating after insert or update of rating on public.reviews
  for each row execute function public.sync_review_rating();

create table if not exists public.review_likes (
  user_id    uuid not null references public.profiles (id) on delete cascade,
  review_id  uuid not null references public.reviews (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, review_id)
);
create index if not exists review_likes_review_idx on public.review_likes (review_id);

-- ---------------------------------------------------------------------
-- Discussions
-- ---------------------------------------------------------------------
create table if not exists public.discussions (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles (id) on delete cascade,
  manga_id    int references public.manga_cache (id),
  category    discussion_category not null default 'general',
  title       text not null check (char_length(btrim(title)) between 5 and 150),
  body        text not null check (char_length(btrim(body)) between 10 and 10000),
  tags        text[] not null default '{}' check (cardinality(tags) <= 5),
  spoiler     boolean not null default false,
  like_count  int not null default 0,
  reply_count int not null default 0,
  last_activity_at timestamptz not null default now(),
  moderation_status moderation_status not null default 'visible',
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists discussions_recent_idx   on public.discussions (created_at desc);
create index if not exists discussions_activity_idx on public.discussions (last_activity_at desc);
create index if not exists discussions_user_idx     on public.discussions (user_id, created_at desc);
create index if not exists discussions_manga_idx    on public.discussions (manga_id, created_at desc);
create index if not exists discussions_category_idx on public.discussions (category, created_at desc);

create trigger discussions_touch before update on public.discussions
  for each row execute function public.touch_updated_at();

create or replace function public.protect_discussion_columns() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
begin
  if tg_op = 'INSERT' then
    new.like_count := 0;
    new.reply_count := 0;
    new.last_activity_at := now();
    if not public.is_moderator() then new.moderation_status := 'visible'; end if;
  else
    if current_setting('mv.counter_update', true) is distinct from 'on' then
      new.like_count := old.like_count;
      new.reply_count := old.reply_count;
      new.last_activity_at := old.last_activity_at;
    end if;
    if not public.is_moderator() then new.moderation_status := old.moderation_status; end if;
    new.user_id := old.user_id;
    new.created_at := old.created_at;
  end if;
  return new;
end $$;
create trigger discussions_protect before insert or update on public.discussions
  for each row execute function public.protect_discussion_columns();

create table if not exists public.discussion_replies (
  id              uuid primary key default gen_random_uuid(),
  discussion_id   uuid not null references public.discussions (id) on delete cascade,
  user_id         uuid not null references public.profiles (id) on delete cascade,
  parent_reply_id uuid references public.discussion_replies (id) on delete set null,
  body            text not null check (char_length(btrim(body)) between 1 and 4000),
  like_count      int not null default 0,
  moderation_status moderation_status not null default 'visible',
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create index if not exists replies_discussion_idx on public.discussion_replies (discussion_id, created_at);
create index if not exists replies_user_idx on public.discussion_replies (user_id);

create trigger replies_touch before update on public.discussion_replies
  for each row execute function public.touch_updated_at();

create or replace function public.protect_reply_columns() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
begin
  if tg_op = 'INSERT' then
    new.like_count := 0;
    if not public.is_moderator() then new.moderation_status := 'visible'; end if;
  else
    if current_setting('mv.counter_update', true) is distinct from 'on' then
      new.like_count := old.like_count;
    end if;
    if not public.is_moderator() then new.moderation_status := old.moderation_status; end if;
    new.user_id := old.user_id;
    new.discussion_id := old.discussion_id;
    new.created_at := old.created_at;
  end if;
  return new;
end $$;
create trigger replies_protect before insert or update on public.discussion_replies
  for each row execute function public.protect_reply_columns();

create table if not exists public.discussion_likes (
  user_id       uuid not null references public.profiles (id) on delete cascade,
  discussion_id uuid not null references public.discussions (id) on delete cascade,
  created_at    timestamptz not null default now(),
  primary key (user_id, discussion_id)
);
create index if not exists discussion_likes_discussion_idx on public.discussion_likes (discussion_id);

create table if not exists public.reply_likes (
  user_id    uuid not null references public.profiles (id) on delete cascade,
  reply_id   uuid not null references public.discussion_replies (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, reply_id)
);
create index if not exists reply_likes_reply_idx on public.reply_likes (reply_id);

-- ---------------------------------------------------------------------
-- Follows
-- ---------------------------------------------------------------------
create table if not exists public.follows (
  follower_id  uuid not null references public.profiles (id) on delete cascade,
  following_id uuid not null references public.profiles (id) on delete cascade,
  created_at   timestamptz not null default now(),
  primary key (follower_id, following_id),
  check (follower_id <> following_id)
);
create index if not exists follows_following_idx on public.follows (following_id);

-- ---------------------------------------------------------------------
-- Notifications
-- ---------------------------------------------------------------------
create table if not exists public.notifications (
  id           uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.profiles (id) on delete cascade,
  actor_id     uuid not null references public.profiles (id) on delete cascade,
  type         notification_type not null,
  entity_id    uuid,                      -- review / discussion id
  manga_id     int,
  preview      text,
  read_at      timestamptz,
  created_at   timestamptz not null default now()
);
create index if not exists notifications_recipient_idx on public.notifications (recipient_id, created_at desc);

-- ---------------------------------------------------------------------
-- Reports (moderation queue)
-- ---------------------------------------------------------------------
create table if not exists public.reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles (id) on delete cascade,
  entity_type report_entity not null,
  entity_id   uuid not null,
  reason      text not null check (reason in ('spam', 'harassment', 'spoilers', 'inappropriate', 'off_topic', 'other')),
  details     text check (char_length(details) <= 500),
  status      text not null default 'open' check (status in ('open', 'reviewed', 'dismissed', 'actioned')),
  created_at  timestamptz not null default now(),
  unique (reporter_id, entity_type, entity_id)
);
create index if not exists reports_status_idx on public.reports (status, created_at);

-- ---------------------------------------------------------------------
-- Counter + notification triggers
-- ---------------------------------------------------------------------
create or replace function public.notify(recipient uuid, actor uuid, kind notification_type,
                                         entity uuid, manga int, txt text) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin
  if recipient is null or recipient = actor then return; end if;
  insert into public.notifications (recipient_id, actor_id, type, entity_id, manga_id, preview)
  values (recipient, actor, kind, entity, manga, left(txt, 140));
end $$;

create or replace function public.on_review_like() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare r record;
begin
  perform set_config('mv.counter_update', 'on', true);
  if tg_op = 'INSERT' then
    update public.reviews set like_count = like_count + 1 where id = new.review_id
      returning user_id, manga_id, title into r;
    perform public.notify(r.user_id, new.user_id, 'review_like', new.review_id, r.manga_id, r.title);
  else
    update public.reviews set like_count = greatest(like_count - 1, 0) where id = old.review_id;
  end if;
  perform set_config('mv.counter_update', 'off', true);
  return null;
end $$;
create trigger review_likes_count after insert or delete on public.review_likes
  for each row execute function public.on_review_like();

create or replace function public.on_discussion_like() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare d record;
begin
  perform set_config('mv.counter_update', 'on', true);
  if tg_op = 'INSERT' then
    update public.discussions set like_count = like_count + 1 where id = new.discussion_id
      returning user_id, manga_id, title into d;
    perform public.notify(d.user_id, new.user_id, 'discussion_like', new.discussion_id, d.manga_id, d.title);
  else
    update public.discussions set like_count = greatest(like_count - 1, 0) where id = old.discussion_id;
  end if;
  perform set_config('mv.counter_update', 'off', true);
  return null;
end $$;
create trigger discussion_likes_count after insert or delete on public.discussion_likes
  for each row execute function public.on_discussion_like();

create or replace function public.on_reply_like() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare rp record;
begin
  perform set_config('mv.counter_update', 'on', true);
  if tg_op = 'INSERT' then
    update public.discussion_replies set like_count = like_count + 1 where id = new.reply_id
      returning user_id, discussion_id, body into rp;
    perform public.notify(rp.user_id, new.user_id, 'reply_like', rp.discussion_id, null, rp.body);
  else
    update public.discussion_replies set like_count = greatest(like_count - 1, 0) where id = old.reply_id;
  end if;
  perform set_config('mv.counter_update', 'off', true);
  return null;
end $$;
create trigger reply_likes_count after insert or delete on public.reply_likes
  for each row execute function public.on_reply_like();

create or replace function public.on_reply_change() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare d record; parent_author uuid;
begin
  perform set_config('mv.counter_update', 'on', true);
  if tg_op = 'INSERT' then
    update public.discussions
       set reply_count = reply_count + 1, last_activity_at = now()
     where id = new.discussion_id
     returning user_id, manga_id into d;
    if new.parent_reply_id is not null then
      select user_id into parent_author from public.discussion_replies where id = new.parent_reply_id;
      perform public.notify(parent_author, new.user_id, 'reply_reply', new.discussion_id, d.manga_id, new.body);
    end if;
    if parent_author is distinct from d.user_id then
      perform public.notify(d.user_id, new.user_id, 'discussion_reply', new.discussion_id, d.manga_id, new.body);
    end if;
  else
    update public.discussions set reply_count = greatest(reply_count - 1, 0) where id = old.discussion_id;
  end if;
  perform set_config('mv.counter_update', 'off', true);
  return null;
end $$;
create trigger replies_count after insert or delete on public.discussion_replies
  for each row execute function public.on_reply_change();

create or replace function public.on_follow() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
begin
  perform public.notify(new.following_id, new.follower_id, 'follow', null, null, null);
  return null;
end $$;
create trigger follows_notify after insert on public.follows
  for each row execute function public.on_follow();

-- ---------------------------------------------------------------------
-- Basic anti-spam: per-user write rate limits
-- ---------------------------------------------------------------------
create or replace function public.rate_limit() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare recent int; max_allowed int;
begin
  if tg_table_name = 'discussions' then
    select count(*) into recent from public.discussions
     where user_id = new.user_id and created_at > now() - interval '10 minutes';
    max_allowed := 5;
  elsif tg_table_name = 'discussion_replies' then
    select count(*) into recent from public.discussion_replies
     where user_id = new.user_id and created_at > now() - interval '1 minute';
    max_allowed := 8;
  elsif tg_table_name = 'reviews' then
    select count(*) into recent from public.reviews
     where user_id = new.user_id and created_at > now() - interval '10 minutes';
    max_allowed := 6;
  elsif tg_table_name = 'reports' then
    select count(*) into recent from public.reports
     where reporter_id = new.reporter_id and created_at > now() - interval '10 minutes';
    max_allowed := 10;
  end if;
  if recent >= max_allowed then
    raise exception 'RATE_LIMITED: You are posting too quickly. Please wait a moment.'
      using errcode = 'P0429';
  end if;
  return new;
end $$;
create trigger discussions_rate before insert on public.discussions for each row execute function public.rate_limit();
create trigger replies_rate     before insert on public.discussion_replies for each row execute function public.rate_limit();
create trigger reviews_rate     before insert on public.reviews for each row execute function public.rate_limit();
create trigger reports_rate     before insert on public.reports for each row execute function public.rate_limit();

-- ---------------------------------------------------------------------
-- Trending discussions (hot score)
-- ---------------------------------------------------------------------
create or replace function public.trending_discussions(category_filter discussion_category default null)
returns setof public.discussions
language sql stable set search_path = public, extensions as $$
  select * from public.discussions
  where (category_filter is null or category = category_filter)
    and created_at > now() - interval '60 days'
  order by (like_count + reply_count * 2 + 1)
           / power(extract(epoch from (now() - last_activity_at)) / 3600 + 2, 1.4) desc,
           created_at desc;
$$;

-- Community-favorite manga, computed from MangaVerse ratings.
create or replace function public.community_top_manga(min_ratings int default 2, max_rows int default 20)
returns table (manga_id int, average numeric, rating_count int)
language sql stable set search_path = public, extensions as $$
  select manga_id, round(avg(score)::numeric, 2), count(*)::int
  from public.ratings group by manga_id
  having count(*) >= min_ratings
  order by avg(score) desc, count(*) desc
  limit max_rows;
$$;

-- =====================================================================
-- Row Level Security
-- =====================================================================
alter table public.profiles           enable row level security;
alter table public.manga_cache        enable row level security;
alter table public.library_entries    enable row level security;
alter table public.ratings            enable row level security;
alter table public.reviews            enable row level security;
alter table public.review_likes       enable row level security;
alter table public.discussions        enable row level security;
alter table public.discussion_replies enable row level security;
alter table public.discussion_likes   enable row level security;
alter table public.reply_likes        enable row level security;
alter table public.follows            enable row level security;
alter table public.notifications      enable row level security;
alter table public.reports            enable row level security;

-- Profiles: public read (except removed), owner update. Inserts happen via trigger.
create policy profiles_read on public.profiles for select
  using (moderation_status <> 'removed' or id = auth.uid() or public.is_moderator());
create policy profiles_update on public.profiles for update to authenticated
  using (id = auth.uid() or public.is_moderator())
  with check (id = auth.uid() or public.is_moderator());

-- Manga cache: public read; signed-in users may cache metadata they view.
create policy manga_cache_read on public.manga_cache for select using (true);
create policy manga_cache_insert on public.manga_cache for insert to authenticated with check (true);
create policy manga_cache_update on public.manga_cache for update to authenticated using (true) with check (true);

-- Library: owner full access; others can read when the owner's library is public.
create policy library_read on public.library_entries for select
  using (user_id = auth.uid()
         or exists (select 1 from public.profiles p where p.id = user_id and p.library_public));
create policy library_insert on public.library_entries for insert to authenticated
  with check (user_id = auth.uid());
create policy library_update on public.library_entries for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy library_delete on public.library_entries for delete to authenticated
  using (user_id = auth.uid());

-- Ratings: public read (aggregates), owner write.
create policy ratings_read on public.ratings for select using (true);
create policy ratings_insert on public.ratings for insert to authenticated with check (user_id = auth.uid());
create policy ratings_update on public.ratings for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy ratings_delete on public.ratings for delete to authenticated
  using (user_id = auth.uid()
         and not exists (select 1 from public.reviews r
                         where r.user_id = ratings.user_id and r.manga_id = ratings.manga_id));

-- Reviews
create policy reviews_read on public.reviews for select
  using (moderation_status = 'visible' or user_id = auth.uid() or public.is_moderator());
create policy reviews_insert on public.reviews for insert to authenticated with check (user_id = auth.uid());
create policy reviews_update on public.reviews for update to authenticated
  using (user_id = auth.uid() or public.is_moderator())
  with check (user_id = auth.uid() or public.is_moderator());
create policy reviews_delete on public.reviews for delete to authenticated
  using (user_id = auth.uid() or public.is_moderator());

-- Discussions
create policy discussions_read on public.discussions for select
  using (moderation_status = 'visible' or user_id = auth.uid() or public.is_moderator());
create policy discussions_insert on public.discussions for insert to authenticated with check (user_id = auth.uid());
create policy discussions_update on public.discussions for update to authenticated
  using (user_id = auth.uid() or public.is_moderator())
  with check (user_id = auth.uid() or public.is_moderator());
create policy discussions_delete on public.discussions for delete to authenticated
  using (user_id = auth.uid() or public.is_moderator());

-- Replies
create policy replies_read on public.discussion_replies for select
  using (moderation_status = 'visible' or user_id = auth.uid() or public.is_moderator());
create policy replies_insert on public.discussion_replies for insert to authenticated with check (user_id = auth.uid());
create policy replies_update on public.discussion_replies for update to authenticated
  using (user_id = auth.uid() or public.is_moderator())
  with check (user_id = auth.uid() or public.is_moderator());
create policy replies_delete on public.discussion_replies for delete to authenticated
  using (user_id = auth.uid() or public.is_moderator());

-- Likes (public counts, owner toggles)
create policy review_likes_read on public.review_likes for select using (true);
create policy review_likes_insert on public.review_likes for insert to authenticated with check (user_id = auth.uid());
create policy review_likes_delete on public.review_likes for delete to authenticated using (user_id = auth.uid());

create policy discussion_likes_read on public.discussion_likes for select using (true);
create policy discussion_likes_insert on public.discussion_likes for insert to authenticated with check (user_id = auth.uid());
create policy discussion_likes_delete on public.discussion_likes for delete to authenticated using (user_id = auth.uid());

create policy reply_likes_read on public.reply_likes for select using (true);
create policy reply_likes_insert on public.reply_likes for insert to authenticated with check (user_id = auth.uid());
create policy reply_likes_delete on public.reply_likes for delete to authenticated using (user_id = auth.uid());

-- Follows
create policy follows_read on public.follows for select using (true);
create policy follows_insert on public.follows for insert to authenticated with check (follower_id = auth.uid());
create policy follows_delete on public.follows for delete to authenticated using (follower_id = auth.uid());

-- Notifications: recipient only. Inserted exclusively by triggers.
create policy notifications_read on public.notifications for select to authenticated using (recipient_id = auth.uid());
create policy notifications_update on public.notifications for update to authenticated
  using (recipient_id = auth.uid()) with check (recipient_id = auth.uid());
create policy notifications_delete on public.notifications for delete to authenticated using (recipient_id = auth.uid());

-- Reports: reporters can file and see their own; moderators see all.
create policy reports_insert on public.reports for insert to authenticated with check (reporter_id = auth.uid());
create policy reports_read on public.reports for select to authenticated
  using (reporter_id = auth.uid() or public.is_moderator());
create policy reports_update on public.reports for update to authenticated
  using (public.is_moderator()) with check (public.is_moderator());

-- Lock down helper functions that must not be called directly.
revoke execute on function public.notify(uuid, uuid, notification_type, uuid, int, text) from public, anon, authenticated;

-- =====================================================================
-- Storage: avatars bucket (public read, owner-folder write)
-- =====================================================================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy avatars_read on storage.objects for select using (bucket_id = 'avatars');
create policy avatars_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy avatars_update on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy avatars_delete on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

-- Realtime for notifications (live badge).
alter publication supabase_realtime add table public.notifications;

-- Backfill profiles for any auth users created before this schema existed.
insert into public.profiles (id, username, display_name)
select id, 'reader_' || substr(replace(id::text, '-', ''), 1, 8), null
from auth.users
on conflict (id) do nothing;
