-- Total chapter/volume counts on cached manga, for progress bars.
alter table public.manga_cache
  add column if not exists chapters int,
  add column if not exists volumes int;
