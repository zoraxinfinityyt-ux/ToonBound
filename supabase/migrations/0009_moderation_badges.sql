-- 0009: moderator dashboard (queue + actions + audit log), suspended accounts,
-- and aggregate stats for profile badges.

-- Reports remember who resolved them --------------------------------------
alter table public.reports
  add column if not exists resolved_by uuid references public.profiles(id) on delete set null,
  add column if not exists resolved_at timestamptz;

create index if not exists reports_open_idx on public.reports (entity_type, entity_id) where status = 'open';

-- Audit log of every moderator action (moderators read; only the RPC writes)
create table if not exists public.moderation_actions (
  id uuid primary key default gen_random_uuid(),
  moderator_id uuid references public.profiles(id) on delete set null,
  entity_type public.report_entity not null,
  entity_id uuid not null,
  action text not null check (action in ('hide', 'remove', 'restore', 'dismiss', 'suspend', 'unsuspend')),
  note text check (char_length(note) <= 500),
  created_at timestamptz not null default now()
);
alter table public.moderation_actions enable row level security;
create policy moderation_actions_read on public.moderation_actions
  for select using ((select public.is_moderator()));
create index if not exists moderation_actions_entity_idx on public.moderation_actions (entity_type, entity_id, created_at desc);

-- Suspended accounts (profiles.moderation_status <> 'visible') can't post ---
create or replace function public.rate_limit()
returns trigger language plpgsql security definer set search_path = public as $$
declare recent int; max_allowed int; author uuid; author_status public.moderation_status;
begin
  if tg_table_name = 'reports' then author := new.reporter_id; else author := new.user_id; end if;
  select moderation_status into author_status from public.profiles where id = author;
  if author_status is distinct from 'visible' then
    raise exception 'SUSPENDED: Your account is suspended from posting. Contact support if you think this is a mistake.' using errcode = 'P0403';
  end if;
  if tg_table_name = 'discussions' then
    select count(*) into recent from public.discussions where user_id = new.user_id and created_at > now() - interval '10 minutes';
    max_allowed := 5;
  elsif tg_table_name = 'discussion_replies' then
    select count(*) into recent from public.discussion_replies where user_id = new.user_id and created_at > now() - interval '1 minute';
    max_allowed := 8;
  elsif tg_table_name = 'reviews' then
    select count(*) into recent from public.reviews where user_id = new.user_id and created_at > now() - interval '10 minutes';
    max_allowed := 6;
  elsif tg_table_name = 'reports' then
    select count(*) into recent from public.reports where reporter_id = new.reporter_id and created_at > now() - interval '10 minutes';
    max_allowed := 10;
  end if;
  if recent >= max_allowed then
    raise exception 'RATE_LIMITED: You are posting too quickly. Please wait a moment.' using errcode = 'P0429';
  end if;
  return new;
end $$;

-- Queue: one row per reported entity (open reports by default) --------------
create or replace function public.moderation_queue(include_resolved boolean default false, max_rows int default 100)
returns table (
  entity_type public.report_entity,
  entity_id uuid,
  report_count bigint,
  reasons text[],
  details text[],
  latest_at timestamptz,
  report_status text,
  content_status public.moderation_status,
  author_id uuid,
  author_username text,
  title text,
  preview text,
  discussion_id uuid,
  manga_id int
)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_moderator() then
    raise exception 'FORBIDDEN: Moderators only.' using errcode = '42501';
  end if;
  return query
  with grouped as (
    select r.entity_type, r.entity_id,
           count(*) as report_count,
           array_agg(distinct r.reason) as reasons,
           array_remove(array_agg(r.details order by r.created_at desc), null) as details,
           max(r.created_at) as latest_at,
           case when bool_or(r.status = 'open') then 'open' else max(r.status) end as report_status
    from public.reports r
    where include_resolved or r.status = 'open'
    group by r.entity_type, r.entity_id
  )
  select g.entity_type, g.entity_id, g.report_count, g.reasons, g.details[1:3], g.latest_at, g.report_status,
         coalesce(rv.moderation_status, d.moderation_status, rp.moderation_status, p.moderation_status),
         coalesce(rv.user_id, d.user_id, rp.user_id, p.id),
         coalesce(pa.username, p.username)::text,
         coalesce(rv.title, d.title, ('Reply in: ' || rpd.title), p.display_name),
         left(coalesce(rv.body, d.body, rp.body, p.bio, ''), 400),
         coalesce(d.id, rp.discussion_id),
         coalesce(rv.manga_id, d.manga_id)
  from grouped g
  left join public.reviews rv on g.entity_type = 'review' and rv.id = g.entity_id
  left join public.discussions d on g.entity_type = 'discussion' and d.id = g.entity_id
  left join public.discussion_replies rp on g.entity_type = 'reply' and rp.id = g.entity_id
  left join public.discussions rpd on rpd.id = rp.discussion_id
  left join public.profiles p on g.entity_type = 'profile' and p.id = g.entity_id
  left join public.profiles pa on pa.id = coalesce(rv.user_id, d.user_id, rp.user_id)
  order by (g.report_status = 'open') desc, g.report_count desc, g.latest_at desc
  limit greatest(1, least(max_rows, 500));
end $$;

-- Actions ------------------------------------------------------------------
create or replace function public.moderate(p_type public.report_entity, p_id uuid, p_action text, p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
declare new_status public.moderation_status; resolved text;
begin
  if not public.is_moderator() then
    raise exception 'FORBIDDEN: Moderators only.' using errcode = '42501';
  end if;
  if p_action not in ('hide', 'remove', 'restore', 'dismiss', 'suspend', 'unsuspend') then
    raise exception 'Unknown moderation action %', p_action;
  end if;
  if p_type = 'profile' and p_action in ('hide', 'remove', 'restore') then
    raise exception 'Use suspend / unsuspend for profiles';
  end if;
  if p_type <> 'profile' and p_action in ('suspend', 'unsuspend') then
    raise exception 'Suspend applies to profiles only';
  end if;
  if p_type = 'profile' and p_id = auth.uid() then
    raise exception 'You cannot suspend yourself';
  end if;

  new_status := case p_action
    when 'hide' then 'hidden' when 'remove' then 'removed' when 'suspend' then 'hidden'
    when 'restore' then 'visible' when 'unsuspend' then 'visible' end;

  if new_status is not null then
    -- Moderation is not an edit: keep updated_at as it was.
    perform set_config('mv.counter_update', 'on', true);
    if p_type = 'review' then update public.reviews set moderation_status = new_status where id = p_id;
    elsif p_type = 'discussion' then update public.discussions set moderation_status = new_status where id = p_id;
    elsif p_type = 'reply' then update public.discussion_replies set moderation_status = new_status where id = p_id;
    elsif p_type = 'profile' then update public.profiles set moderation_status = new_status where id = p_id;
    end if;
    perform set_config('mv.counter_update', 'off', true);
  end if;

  resolved := case when p_action = 'dismiss' then 'dismissed' else 'actioned' end;
  update public.reports
     set status = resolved, resolved_by = auth.uid(), resolved_at = now()
   where entity_type = p_type and entity_id = p_id and status = 'open';

  insert into public.moderation_actions (moderator_id, entity_type, entity_id, action, note)
  values (auth.uid(), p_type, p_id, p_action, nullif(trim(p_note), ''));
end $$;

revoke all on function public.moderation_queue(boolean, int) from public, anon;
revoke all on function public.moderate(public.report_entity, uuid, text, text) from public, anon;
grant execute on function public.moderation_queue(boolean, int) to authenticated;
grant execute on function public.moderate(public.report_entity, uuid, text, text) to authenticated;

-- Badge stats: aggregate numbers only; library numbers respect library_public --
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
    'chapters_logged', case when p.lib_visible then (select coalesce(sum(progress_chapters), 0) from public.library_entries where user_id = p.id) end,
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
