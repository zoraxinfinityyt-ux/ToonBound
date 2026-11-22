-- =====================================================================
-- ToonBound — notify readers @mentioned in discussions and replies
-- Up to 5 distinct existing usernames per post; no self-mentions; the
-- thread author isn't double-notified for a reply they already hear about;
-- blocks are honoured by notify().
-- =====================================================================
create or replace function public.notify_mentions() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare
  txt text;
  disc uuid;
  manga int;
  thread_author uuid;
  r record;
begin
  if tg_table_name = 'discussions' then
    txt := new.title || ' ' || new.body;
    disc := new.id;
    manga := new.manga_id;
    thread_author := new.user_id;
  else
    txt := new.body;
    disc := new.discussion_id;
    select d.manga_id, d.user_id into manga, thread_author from public.discussions d where d.id = disc;
  end if;

  for r in
    select p.id
      from public.profiles p
     where lower(p.username::text) in (
             select distinct lower(m[1]) from regexp_matches(txt, '@([A-Za-z0-9_]{3,20})', 'g') as m limit 10)
       and p.id <> new.user_id
       and not (tg_table_name = 'discussion_replies' and p.id = thread_author)
     limit 5
  loop
    perform public.notify(r.id, new.user_id, 'mention', disc, manga, new.body);
  end loop;
  return null;
end $$;
revoke execute on function public.notify_mentions() from public, anon, authenticated;

drop trigger if exists discussions_mentions on public.discussions;
create trigger discussions_mentions after insert on public.discussions
  for each row execute function public.notify_mentions();
drop trigger if exists replies_mentions on public.discussion_replies;
create trigger replies_mentions after insert on public.discussion_replies
  for each row execute function public.notify_mentions();
