-- 0019: direct messages can be reported (own statement: a new enum value can't
-- be used in the same transaction that adds it). See 0020 for DMs.
alter type public.report_entity add value if not exists 'message';
