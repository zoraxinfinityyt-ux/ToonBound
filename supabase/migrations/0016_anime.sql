-- 0016: anime alongside manga.
-- AniList media ids are unique across anime and manga, so anime rows live in the
-- same manga_cache / library / ratings / reviews / discussions tables. For anime,
-- library progress_chapters/seen_chapters count episodes.
alter table public.manga_cache
  add column if not exists media_type text not null default 'MANGA',
  add column if not exists episodes int;

do $$ begin
  alter table public.manga_cache
    add constraint manga_cache_media_type_chk check (media_type in ('MANGA', 'ANIME'));
exception when duplicate_object then null; end $$;

create index if not exists manga_cache_media_type_idx on public.manga_cache (media_type);

-- Badge stats: chapters count manga only; episodes are reported separately.
create or replace function public.badge_stats(p_user uuid)
returns json language sql stable security definer set search_path = public as $$
  with p as (
    select id, created_at, (library_public or id = auth.uid()) as lib_visible
    from public.profiles where id = p_user and moderation_status = 'visible'
  )
  select json_build_object(
    'joined_at', p.created_at,
    'library_visible', p.lib_visible,
    'library_total', case when p.lib_visible then (select count(*) from public.library_entries where user_id = p.id) end,
    'completed', case when p.lib_visible then (select count(*) from public.library_entries where user_id = p.id and status = 'completed') end,
    'chapters_logged', case when p.lib_visible then (
        select coalesce(sum(le.progress_chapters), 0) from public.library_entries le
        join public.manga_cache m on m.id = le.manga_id
        where le.user_id = p.id and m.media_type = 'MANGA') end,
    'episodes_logged', case when p.lib_visible then (
        select coalesce(sum(le.progress_chapters), 0) from public.library_entries le
        join public.manga_cache m on m.id = le.manga_id
        where le.user_id = p.id and m.media_type = 'ANIME') end,
    'genres_completed', case when p.lib_visible then (
        select count(distinct g) from public.library_entries le
        join public.manga_cache m on m.id = le.manga_id
        cross join lateral unnest(m.genres) g
        where le.user_id = p.id and le.status = 'completed') end,
    'ratings', (select count(*) from public.ratings where user_id = p.id),
    'reviews', (select count(*) from public.reviews where user_id = p.id and moderation_status = 'visible'),
    'review_likes', (select coalesce(sum(like_count), 0) from public.reviews where user_id = p.id and moderation_status = 'visible'),
    'discussions', (select count(*) from public.discussions where user_id = p.id and moderation_status = 'visible'),
    'replies', (select count(*) from public.discussion_replies where user_id = p.id and moderation_status = 'visible'),
    'discussion_likes', (select coalesce(sum(like_count), 0) from public.discussions where user_id = p.id and moderation_status = 'visible'),
    'followers', (select count(*) from public.follows where following_id = p.id),
    'shelves', (select count(*) from public.shelves where user_id = p.id and is_public)
  )
  from p;
$$;
grant execute on function public.badge_stats(uuid) to anon, authenticated;

-- Community top list for one media type.
create or replace function public.community_top_media(p_type text default 'MANGA', min_ratings int default 1, max_rows int default 20)
returns table (manga_id int, average numeric, rating_count int)
language sql stable set search_path = public as $$
  select r.manga_id, round(avg(r.score)::numeric, 2), count(*)::int
  from public.ratings r
  join public.manga_cache m on m.id = r.manga_id
  where m.media_type = p_type
  group by r.manga_id
  having count(*) >= min_ratings
  order by avg(r.score) desc, count(*) desc
  limit max_rows;
$$;
grant execute on function public.community_top_media(text, int, int) to anon, authenticated;
