-- 0020: 1-on-1 direct messages.
--
-- Rules
-- * People who follow each other chat directly; anyone else starts a *request*
--   that lands in the other person's Requests box. Replying or tapping Accept
--   accepts it; Decline deletes it.
-- * Blocking either way stops new chats and messages.
-- * Only the two people in a chat can read it (moderators too are locked out);
--   a reported message is shown to moderators through moderation_queue only.
-- * Text only, 1-2000 characters. 30 messages a minute, 5 new requests a day.
-- * All writes go through the SECURITY DEFINER functions below; clients have
--   no direct insert/update/delete on these tables.

create table if not exists public.conversations (
  id               uuid primary key default gen_random_uuid(),
  user_a           uuid not null references public.profiles (id) on delete cascade,
  user_b           uuid not null references public.profiles (id) on delete cascade,
  status           text not null default 'active' check (status in ('active', 'request')),
  requested_by     uuid references public.profiles (id) on delete cascade,
  created_at       timestamptz not null default now(),
  last_message_at  timestamptz,
  last_message     text,
  last_sender_id   uuid,
  a_read_at        timestamptz,
  b_read_at        timestamptz,
  a_muted          boolean not null default false,
  b_muted          boolean not null default false,
  a_cleared_at     timestamptz,
  b_cleared_at     timestamptz,
  check (user_a < user_b),
  unique (user_a, user_b)
);
create index if not exists conversations_a_idx on public.conversations (user_a, last_message_at desc);
create index if not exists conversations_b_idx on public.conversations (user_b, last_message_at desc);

create table if not exists public.messages (
  id                uuid primary key default gen_random_uuid(),
  conversation_id   uuid not null references public.conversations (id) on delete cascade,
  sender_id         uuid not null references public.profiles (id) on delete cascade,
  body              text not null check (char_length(btrim(body)) between 1 and 2000),
  moderation_status moderation_status not null default 'visible',
  created_at        timestamptz not null default now()
);
create index if not exists messages_conversation_idx on public.messages (conversation_id, created_at desc);
create index if not exists messages_sender_idx on public.messages (sender_id, created_at desc);

alter table public.conversations enable row level security;
alter table public.messages enable row level security;
revoke insert, update, delete on public.conversations, public.messages from anon, authenticated;

create or replace function public.is_conversation_member(conv uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.conversations c where c.id = conv and auth.uid() in (c.user_a, c.user_b));
$$;
revoke all on function public.is_conversation_member(uuid) from public, anon;
grant execute on function public.is_conversation_member(uuid) to authenticated;

drop policy if exists conversations_read on public.conversations;
create policy conversations_read on public.conversations for select to authenticated
  using ((select auth.uid()) in (user_a, user_b));

-- Members read messages, except ones they cleared and ones a moderator removed.
drop policy if exists messages_read on public.messages;
create policy messages_read on public.messages for select to authenticated using (
  public.is_conversation_member(conversation_id)
  and moderation_status <> 'removed'
  and created_at > coalesce((
    select case when c.user_a = (select auth.uid()) then c.a_cleared_at else c.b_cleared_at end
    from public.conversations c where c.id = conversation_id), '-infinity'));

-- Live updates for the inbox and open chats (Realtime applies the policies above).
do $$ begin
  alter publication supabase_realtime add table public.conversations;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.messages;
exception when duplicate_object then null; end $$;

create or replace function public._dm_blocked(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.blocks
                 where (blocker_id = a and blocked_id = b) or (blocker_id = b and blocked_id = a));
$$;
revoke all on function public._dm_blocked(uuid, uuid) from public, anon, authenticated;

create or replace function public._dm_require_active_author() returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Sign in to send messages.' using errcode = '42501'; end if;
  if (select moderation_status from public.profiles where id = auth.uid()) is distinct from 'visible' then
    raise exception 'SUSPENDED: Your account is suspended from messaging.' using errcode = 'P0403';
  end if;
end $$;
revoke all on function public._dm_require_active_author() from public, anon, authenticated;

-- Opens (or returns) the chat with another reader.
create or replace function public.start_conversation(other uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  a uuid := least(me, other);
  b uuid := greatest(me, other);
  conv uuid;
  mutual boolean;
  recent int;
begin
  perform public._dm_require_active_author();
  if other is null or other = me then raise exception 'You can''t message yourself.' using errcode = '22023'; end if;
  if not exists (select 1 from public.profiles where id = other and moderation_status = 'visible') then
    raise exception 'This reader can''t be messaged.' using errcode = '22023';
  end if;
  if public._dm_blocked(me, other) then
    raise exception 'BLOCKED: You can''t message this reader.' using errcode = '42501';
  end if;
  select id into conv from public.conversations where user_a = a and user_b = b;
  if conv is not null then return conv; end if;

  mutual := exists (select 1 from public.follows where follower_id = me and following_id = other)
        and exists (select 1 from public.follows where follower_id = other and following_id = me);
  if not mutual then
    select count(*) into recent from public.conversations
      where requested_by = me and created_at > now() - interval '1 day';
    if recent >= 5 then
      raise exception 'RATE_LIMITED: You can send 5 new message requests a day. Try again tomorrow.' using errcode = 'P0429';
    end if;
  end if;

  insert into public.conversations (user_a, user_b, status, requested_by)
  values (a, b, case when mutual then 'active' else 'request' end, case when mutual then null else me end)
  returning id into conv;
  return conv;
end $$;

create or replace function public.send_message(conv uuid, body text) returns public.messages
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  c public.conversations;
  other uuid;
  recent int;
  m public.messages;
begin
  perform public._dm_require_active_author();
  select * into c from public.conversations where id = conv for update;
  if c.id is null or me not in (c.user_a, c.user_b) then
    raise exception 'This chat doesn''t exist.' using errcode = '42501';
  end if;
  other := case when me = c.user_a then c.user_b else c.user_a end;
  if public._dm_blocked(me, other) then
    raise exception 'BLOCKED: You can''t message this reader.' using errcode = '42501';
  end if;
  select count(*) into recent from public.messages where sender_id = me and created_at > now() - interval '1 minute';
  if recent >= 30 then
    raise exception 'RATE_LIMITED: You''re sending messages too quickly. Please wait a moment.' using errcode = 'P0429';
  end if;

  insert into public.messages (conversation_id, sender_id, body) values (conv, me, btrim(body)) returning * into m;
  update public.conversations set
    -- The person who received a request accepts it by replying.
    status = case when status = 'request' and requested_by <> me then 'active' else status end,
    last_message_at = m.created_at,
    last_message = left(m.body, 140),
    last_sender_id = me,
    a_read_at = case when me = user_a then m.created_at else a_read_at end,
    b_read_at = case when me = user_b then m.created_at else b_read_at end
  where id = conv;
  return m;
end $$;

create or replace function public.respond_to_request(conv uuid, accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare c public.conversations;
begin
  select * into c from public.conversations where id = conv;
  if c.id is null or auth.uid() not in (c.user_a, c.user_b) or c.status <> 'request' or c.requested_by = auth.uid() then
    raise exception 'There is no request to answer.' using errcode = '22023';
  end if;
  if accept then
    update public.conversations set status = 'active' where id = conv;
  else
    delete from public.conversations where id = conv;
  end if;
end $$;

create or replace function public.mark_conversation_read(conv uuid) returns void
language sql security definer set search_path = public as $$
  update public.conversations set
    a_read_at = case when auth.uid() = user_a then now() else a_read_at end,
    b_read_at = case when auth.uid() = user_b then now() else b_read_at end
  where id = conv and auth.uid() in (user_a, user_b);
$$;

create or replace function public.set_conversation_muted(conv uuid, muted boolean) returns void
language sql security definer set search_path = public as $$
  update public.conversations set
    a_muted = case when auth.uid() = user_a then muted else a_muted end,
    b_muted = case when auth.uid() = user_b then muted else b_muted end
  where id = conv and auth.uid() in (user_a, user_b);
$$;

-- "Delete chat": hides everything so far for me only; the other person keeps theirs.
create or replace function public.clear_conversation(conv uuid) returns void
language sql security definer set search_path = public as $$
  update public.conversations set
    a_cleared_at = case when auth.uid() = user_a then now() else a_cleared_at end,
    b_cleared_at = case when auth.uid() = user_b then now() else b_cleared_at end,
    a_read_at = case when auth.uid() = user_a then now() else a_read_at end,
    b_read_at = case when auth.uid() = user_b then now() else b_read_at end
  where id = conv and auth.uid() in (user_a, user_b);
$$;

do $$ declare f text; begin
  foreach f in array array['start_conversation(uuid)', 'send_message(uuid, text)', 'respond_to_request(uuid, boolean)',
                           'mark_conversation_read(uuid)', 'set_conversation_muted(uuid, boolean)', 'clear_conversation(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- Only messages you can see can be reported.
create or replace function public.check_message_report() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.entity_type = 'message' and not exists (
    select 1 from public.messages m where m.id = new.entity_id and public.is_conversation_member(m.conversation_id)
  ) then
    raise exception 'You can only report messages in your own chats.' using errcode = '42501';
  end if;
  return new;
end $$;
drop trigger if exists reports_check_message on public.reports;
create trigger reports_check_message before insert on public.reports
  for each row execute function public.check_message_report();

-- Moderators see reported messages (and only those) in the queue, and can remove them.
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
         coalesce(rv.moderation_status, d.moderation_status, rp.moderation_status, msg.moderation_status, p.moderation_status),
         coalesce(rv.user_id, d.user_id, rp.user_id, msg.sender_id, p.id),
         coalesce(pa.username, p.username)::text,
         coalesce(rv.title, d.title, ('Reply in: ' || rpd.title), case when msg.id is not null then 'Direct message' end, p.display_name),
         left(coalesce(rv.body, d.body, rp.body, msg.body, p.bio, ''), 400),
         coalesce(d.id, rp.discussion_id),
         coalesce(rv.manga_id, d.manga_id)
  from q g
  left join public.reviews rv on g.entity_type = 'review' and rv.id = g.entity_id
  left join public.discussions d on g.entity_type = 'discussion' and d.id = g.entity_id
  left join public.discussion_replies rp on g.entity_type = 'reply' and rp.id = g.entity_id
  left join public.discussions rpd on rpd.id = rp.discussion_id
  left join public.messages msg on g.entity_type = 'message' and msg.id = g.entity_id
  left join public.profiles p on g.entity_type = 'profile' and p.id = g.entity_id
  left join public.profiles pa on pa.id = coalesce(rv.user_id, d.user_id, rp.user_id, msg.sender_id)
  order by (g.report_status = 'open') desc, g.report_count desc, g.latest_at desc
  limit greatest(1, least(max_rows, 500));
end $function$;

create or replace function public.moderate(p_type report_entity, p_id uuid, p_action text, p_note text default null)
returns void language plpgsql security definer set search_path to 'public' as $function$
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
    perform set_config('mv.counter_update', 'on', true);
    if p_type = 'review' then update public.reviews set moderation_status = new_status where id = p_id;
    elsif p_type = 'discussion' then update public.discussions set moderation_status = new_status where id = p_id;
    elsif p_type = 'reply' then update public.discussion_replies set moderation_status = new_status where id = p_id;
    elsif p_type = 'message' then
      -- Messages are only ever shown or removed.
      update public.messages set moderation_status = case when new_status = 'visible' then 'visible' else 'removed' end
      where id = p_id;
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
end $function$;
