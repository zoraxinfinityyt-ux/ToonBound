-- =====================================================================
-- ToonBound — reader features
--  * chapter/volume progress, completion date, "seen" snapshot for updates
--  * custom shelves
--  * @mentions (notification type + triggers)
--  * images on discussions (+ storage bucket)
--  * terms acceptance timestamp
-- =====================================================================

-- ---------------------------------------------------------------------
-- Library: progress, completion date, last-seen metadata for update alerts
-- ---------------------------------------------------------------------
alter table public.library_entries
  add column if not exists progress_chapters int check (progress_chapters between 0 and 100000),
  add column if not exists progress_volumes int check (progress_volumes between 0 and 10000),
  add column if not exists completed_at timestamptz,
  add column if not exists seen_status text,
  add column if not exists seen_chapters int,
  add column if not exists seen_volumes int;

create or replace function public.library_completion() returns trigger
language plpgsql set search_path = public, extensions as $$
begin
  if new.status = 'completed' and (tg_op = 'INSERT' or old.status is distinct from 'completed') then
    new.completed_at := now();
  elsif new.status <> 'completed' then
    new.completed_at := null;
  end if;
  return new;
end $$;
revoke execute on function public.library_completion() from public, anon, authenticated;
drop trigger if exists library_completion on public.library_entries;
create trigger library_completion before insert or update of status on public.library_entries
  for each row execute function public.library_completion();

create index if not exists library_completed_idx on public.library_entries (user_id, completed_at desc);

-- Backfill: entries already completed count from their last update.
update public.library_entries set completed_at = updated_at where status = 'completed' and completed_at is null;

-- ---------------------------------------------------------------------
-- Custom shelves
-- ---------------------------------------------------------------------
create table if not exists public.shelves (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles (id) on delete cascade,
  name        text not null check (char_length(btrim(name)) between 1 and 60),
  description text check (char_length(description) <= 280),
  is_public   boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (user_id, name)
);
create index if not exists shelves_user_idx on public.shelves (user_id, created_at desc);
create trigger shelves_touch before update on public.shelves for each row execute function public.touch_updated_at();

create table if not exists public.shelf_items (
  shelf_id uuid not null references public.shelves (id) on delete cascade,
  manga_id int  not null references public.manga_cache (id),
  position int  not null default 0,
  added_at timestamptz not null default now(),
  primary key (shelf_id, manga_id)
);
create index if not exists shelf_items_manga_idx on public.shelf_items (manga_id);

-- Keep shelves bounded.
create or replace function public.shelf_limits() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
begin
  if tg_table_name = 'shelves' then
    if (select count(*) from public.shelves where user_id = new.user_id) >= 50 then
      raise exception 'SHELF_LIMIT: You can have up to 50 shelves.' using errcode = 'P0429';
    end if;
  else
    if (select count(*) from public.shelf_items where shelf_id = new.shelf_id) >= 500 then
      raise exception 'SHELF_LIMIT: A shelf can hold up to 500 manga.' using errcode = 'P0429';
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.shelf_limits() from public, anon, authenticated;
create trigger shelves_limit before insert on public.shelves for each row execute function public.shelf_limits();
create trigger shelf_items_limit before insert on public.shelf_items for each row execute function public.shelf_limits();

alter table public.shelves enable row level security;
alter table public.shelf_items enable row level security;

create policy shelves_read on public.shelves for select
  using (is_public or user_id = (select auth.uid()));
create policy shelves_insert on public.shelves for insert to authenticated with check (user_id = (select auth.uid()));
create policy shelves_update on public.shelves for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy shelves_delete on public.shelves for delete to authenticated using (user_id = (select auth.uid()));

create policy shelf_items_read on public.shelf_items for select
  using (exists (select 1 from public.shelves s where s.id = shelf_id and (s.is_public or s.user_id = (select auth.uid()))));
create policy shelf_items_insert on public.shelf_items for insert to authenticated
  with check (exists (select 1 from public.shelves s where s.id = shelf_id and s.user_id = (select auth.uid())));
create policy shelf_items_update on public.shelf_items for update to authenticated
  using (exists (select 1 from public.shelves s where s.id = shelf_id and s.user_id = (select auth.uid())));
create policy shelf_items_delete on public.shelf_items for delete to authenticated
  using (exists (select 1 from public.shelves s where s.id = shelf_id and s.user_id = (select auth.uid())));

-- ---------------------------------------------------------------------
-- Discussion images
-- ---------------------------------------------------------------------
alter table public.discussions
  add column if not exists image_urls text[] not null default '{}' check (cardinality(image_urls) <= 4);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('post-images', 'post-images', true, 5242880, array['image/jpeg', 'image/png', 'image/webp', 'image/gif'])
on conflict (id) do nothing;

create policy post_images_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'post-images' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy post_images_delete on storage.objects for delete to authenticated
  using (bucket_id = 'post-images' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- ---------------------------------------------------------------------
-- Terms acceptance
-- ---------------------------------------------------------------------
alter table public.profiles add column if not exists terms_accepted_at timestamptz;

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
  if exists (select 1 from public.profiles where username = final) then
    final := left(wanted, 14) || '_' || substr(replace(new.id::text, '-', ''), 1, 5);
  end if;
  insert into public.profiles (id, username, display_name, terms_accepted_at)
  values (new.id, final, coalesce(nullif(new.raw_user_meta_data ->> 'display_name', ''), wanted),
          case when (new.raw_user_meta_data ->> 'accepted_terms') = 'true' then now() end);
  return new;
end $$;
revoke execute on function public.handle_new_user() from public, anon, authenticated;
