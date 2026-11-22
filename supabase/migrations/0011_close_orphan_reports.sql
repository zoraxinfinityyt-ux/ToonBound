-- 0011: when reported content (or a profile) is deleted, close its open reports
-- so the moderation queue only shows things that still need a decision.
-- Reports are kept (status 'reviewed') for history.
create or replace function public.close_reports_for_deleted()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.reports
     set status = 'reviewed', resolved_at = now()
   where entity_id = old.id and status = 'open';
  return old;
end $$;

drop trigger if exists close_reports on public.reviews;
create trigger close_reports after delete on public.reviews for each row execute function public.close_reports_for_deleted();
drop trigger if exists close_reports on public.discussions;
create trigger close_reports after delete on public.discussions for each row execute function public.close_reports_for_deleted();
drop trigger if exists close_reports on public.discussion_replies;
create trigger close_reports after delete on public.discussion_replies for each row execute function public.close_reports_for_deleted();

-- Close reports that are already orphaned.
update public.reports r set status = 'reviewed', resolved_at = now()
 where r.status = 'open' and (
   (r.entity_type = 'review' and not exists (select 1 from public.reviews x where x.id = r.entity_id)) or
   (r.entity_type = 'discussion' and not exists (select 1 from public.discussions x where x.id = r.entity_id)) or
   (r.entity_type = 'reply' and not exists (select 1 from public.discussion_replies x where x.id = r.entity_id)) or
   (r.entity_type = 'profile' and not exists (select 1 from public.profiles x where x.id = r.entity_id))
 );
