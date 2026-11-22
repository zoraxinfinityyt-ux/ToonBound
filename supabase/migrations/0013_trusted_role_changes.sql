-- 0013: let trusted contexts (SQL editor, service role) set profile role and
-- moderation status, so promoting a moderator is a plain UPDATE. App clients
-- (anon / authenticated JWTs) still can't change these unless they are moderators.
create or replace function public.protect_profile_columns()
returns trigger language plpgsql set search_path = public as $$
begin
  if coalesce(auth.role(), '') in ('anon', 'authenticated') and not public.is_moderator() then
    new.role := old.role;
    new.moderation_status := old.moderation_status;
  end if;
  new.id := old.id;
  new.created_at := old.created_at;
  return new;
end $$;
