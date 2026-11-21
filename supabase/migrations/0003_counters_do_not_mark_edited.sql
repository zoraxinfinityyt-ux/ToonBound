-- Like/reply counter updates (performed by SECURITY DEFINER triggers with
-- mv.counter_update = 'on') must not bump updated_at — otherwise a post
-- looks "edited" the moment someone likes or replies to it.
create or replace function public.touch_updated_at() returns trigger
language plpgsql set search_path = public, extensions as $$
begin
  if current_setting('mv.counter_update', true) = 'on' then
    new.updated_at = old.updated_at;
  else
    new.updated_at = now();
  end if;
  return new;
end $$;

revoke execute on function public.touch_updated_at() from public, anon, authenticated;

-- Repair rows already affected: a post counts as edited only if its content
-- changed, which we cannot know retroactively, so reset updated_at to
-- created_at for rows touched solely by counters (no content edit path ran
-- for these test-era rows).
alter table public.discussions disable trigger discussions_touch;
alter table public.discussion_replies disable trigger replies_touch;
alter table public.reviews disable trigger reviews_touch;

update public.discussions set updated_at = created_at
  where updated_at <> created_at and like_count + reply_count > 0;
update public.discussion_replies set updated_at = created_at
  where updated_at <> created_at and like_count > 0;
update public.reviews set updated_at = created_at
  where updated_at <> created_at and like_count > 0;

alter table public.discussions enable trigger discussions_touch;
alter table public.discussion_replies enable trigger replies_touch;
alter table public.reviews enable trigger reviews_touch;
