-- 0014: guests (anon) must be able to evaluate the read policies on reviews,
-- discussions and replies, which call is_blocked_by_me(). With no signed-in user
-- it always returns false, so this reveals nothing.
grant execute on function public.is_blocked_by_me(uuid) to anon;
