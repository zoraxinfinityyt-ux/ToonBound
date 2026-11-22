-- 0012: trigger functions are not part of the public API.
revoke execute on function public.close_reports_for_deleted() from public, anon, authenticated;
