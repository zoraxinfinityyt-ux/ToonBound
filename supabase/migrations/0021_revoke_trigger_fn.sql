-- 0021: the message-report trigger function is not an API endpoint.
revoke all on function public.check_message_report() from public, anon, authenticated;
