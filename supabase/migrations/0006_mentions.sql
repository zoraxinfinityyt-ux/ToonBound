-- =====================================================================
-- ToonBound — @mentions in discussions and replies
-- (separate migration: a new enum value must be committed before use)
-- =====================================================================
alter type notification_type add value if not exists 'mention';
