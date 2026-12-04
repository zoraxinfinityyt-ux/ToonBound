-- 0018: fan art columns, rules and storage (see 0017 for the flow).

alter table public.discussions
  add column if not exists art_status text check (art_status in ('checking', 'approved', 'blocked', 'review')),
  add column if not exists art_credit text check (char_length(art_credit) <= 200),
  add column if not exists art_scores jsonb;

-- Fan art: short titles and captions are fine; it must carry 1-4 images.
alter table public.discussions drop constraint if exists discussions_title_check;
alter table public.discussions add constraint discussions_title_check check (
  char_length(btrim(title)) <= 150 and (char_length(btrim(title)) >= 5 or (category = 'fan_art' and char_length(btrim(title)) >= 1)));
alter table public.discussions drop constraint if exists discussions_body_check;
alter table public.discussions add constraint discussions_body_check check (
  char_length(btrim(body)) <= 10000 and (char_length(btrim(body)) >= 10 or category = 'fan_art'));
alter table public.discussions add constraint discussions_fan_art_images_check check (
  category <> 'fan_art' or cardinality(image_urls) between 1 and 4);

create index if not exists discussions_fan_art_idx on public.discussions (created_at desc)
  where category = 'fan_art' and moderation_status = 'visible';

-- Server-owned copies of approved art. Public to read; no one but the server can
-- write, so approved images can't be replaced. Owners may delete their own.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fan-art', 'fan-art', true, 5242880, array['image/jpeg', 'image/png', 'image/webp', 'image/gif'])
on conflict (id) do nothing;

drop policy if exists fan_art_owner_delete on storage.objects;
create policy fan_art_owner_delete on storage.objects for delete to authenticated using (
  bucket_id = 'fan-art' and (storage.foldername(name))[1] = (select auth.uid())::text);

create or replace function public.protect_discussion_columns() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare
  -- The Edge Function (service role) and moderators may set statuses directly.
  trusted boolean := public.is_moderator() or coalesce(auth.role(), '') not in ('anon', 'authenticated');
  own_prefix text;
  u text;
begin
  if tg_op = 'INSERT' then
    new.like_count := 0;
    new.reply_count := 0;
    new.last_activity_at := now();
    if not trusted then
      new.moderation_status := 'visible';
      new.art_status := null;
      new.art_scores := null;
    end if;
  else
    if current_setting('mv.counter_update', true) is distinct from 'on' then
      new.like_count := old.like_count;
      new.reply_count := old.reply_count;
      new.last_activity_at := old.last_activity_at;
    end if;
    if not trusted then
      new.moderation_status := old.moderation_status;
      new.art_status := old.art_status;
      new.art_scores := old.art_scores;
      -- A post can't move into or out of fan art after it's created.
      if (old.category = 'fan_art') <> (new.category = 'fan_art') then new.category := old.category; end if;
    end if;
    new.user_id := old.user_id;
    new.created_at := old.created_at;
  end if;

  -- New or changed fan art images must be the author's own uploads, and get checked.
  if new.category = 'fan_art' and not trusted
     and (tg_op = 'INSERT' or new.image_urls is distinct from old.image_urls) then
    -- After the user_id reset above, so an update can't point at someone else's folder.
    own_prefix := 'https://iajkfkzenqtodmlnoftf.supabase.co/storage/v1/object/public/post-images/' || new.user_id || '/';
    foreach u in array new.image_urls loop
      if left(u, char_length(own_prefix)) <> own_prefix then
        raise exception 'Fan art images must be uploaded from the app.' using errcode = '22023';
      end if;
    end loop;
    if tg_op = 'INSERT' or old.moderation_status <> 'removed' then
      new.moderation_status := 'hidden';
    end if;
    new.art_status := 'checking';
    new.art_scores := null;
  end if;
  return new;
end $$;

-- Fan art the check couldn't decide on joins the moderation queue.
create or replace function public.moderation_queue(include_resolved boolean default false, max_rows integer default 100)
returns table(entity_type report_entity, entity_id uuid, report_count bigint, reasons text[], details text[],
              latest_at timestamptz, report_status text, content_status moderation_status, author_id uuid,
              author_username text, title text, preview text, discussion_id uuid, manga_id integer)
language plpgsql stable security definer set search_path to 'public' as $function$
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
  ), art as (
    select 'discussion'::report_entity as entity_type, d.id as entity_id, 0::bigint as report_count,
           array['art_check'] as reasons, array['Automatic art check could not decide. Review the images.'] as details,
           d.updated_at as latest_at, 'open' as report_status
    from public.discussions d
    where d.category = 'fan_art' and d.art_status = 'review' and d.moderation_status = 'hidden'
      and not exists (select 1 from grouped g where g.entity_type = 'discussion' and g.entity_id = d.id)
  ), q as (select * from grouped union all select * from art)
  select g.entity_type, g.entity_id, g.report_count, g.reasons, g.details[1:3], g.latest_at, g.report_status,
         coalesce(rv.moderation_status, d.moderation_status, rp.moderation_status, p.moderation_status),
         coalesce(rv.user_id, d.user_id, rp.user_id, p.id),
         coalesce(pa.username, p.username)::text,
         coalesce(rv.title, d.title, ('Reply in: ' || rpd.title), p.display_name),
         left(coalesce(rv.body, d.body, rp.body, p.bio, ''), 400),
         coalesce(d.id, rp.discussion_id),
         coalesce(rv.manga_id, d.manga_id)
  from q g
  left join public.reviews rv on g.entity_type = 'review' and rv.id = g.entity_id
  left join public.discussions d on g.entity_type = 'discussion' and d.id = g.entity_id
  left join public.discussion_replies rp on g.entity_type = 'reply' and rp.id = g.entity_id
  left join public.discussions rpd on rpd.id = rp.discussion_id
  left join public.profiles p on g.entity_type = 'profile' and p.id = g.entity_id
  left join public.profiles pa on pa.id = coalesce(rv.user_id, d.user_id, rp.user_id)
  order by (g.report_status = 'open') desc, g.report_count desc, g.latest_at desc
  limit greatest(1, least(max_rows, 500));
end $function$;
